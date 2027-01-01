struct seat {
    pthread_t thread;
    pthread_cond_t bell;
    struct seat *next, *outer;
    mrb_task *task;
    struct mrb_context *context;
    struct mrb_jmpbuf *jmp;
    struct RObject *error;
    struct RBasic **arena;
    struct strand *strand;
    void (*wake)(void *);
    void *extra;
    struct stack room;
    struct timeval from;
    long long wait;
    uint32_t tick;
    int capacity, index, line, away, back, woken;
    mrb_bool result;
};

static pthread_mutex_t gate = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t bell = PTHREAD_COND_INITIALIZER;
static struct seat *turn, *seats, *idle, *base;
static __thread struct seat *mine;
static __thread int seated, known;
static mrb_value aside;
static pthread_t first;
static int opened;
static mrb_task *child;
static mrb_value outcome;
static void (*hook_before)(mrb_state *, void *);

#define WORKER_ROOM ((size_t)1 << 26)

#define TICK (MRB_TICK_UNIT * 1000)

static int
waited(struct seat *seat)
{
    struct timeval now;
    long long passed;
    if (seat->wait <= 0 || (uint32_t)(mrb->task.tick - seat->tick) <= (seat->wait / TICK < INT32_MAX ? seat->wait / TICK : INT32_MAX)) return 0;
    gettimeofday(&now, NULL);
    passed = (now.tv_sec - seat->from.tv_sec) * 1000000LL + now.tv_usec - seat->from.tv_usec;
    return passed < 0 || passed >= seat->wait;
}

static int
crowded(mrb_task *task)
{
    int i;
    mrb_task *item;
    for (i = MRB_TASK_QUEUE_READY; i <= MRB_TASK_QUEUE_SUSPENDED; i++) for (item = mrb->task.queues[i]; item; item = item->next) if (item != task) return 1;
    return 0;
}

static void
task_turn(mrb_task *task, uint8_t status)
{
    mrb_task_excl_enter(mrb);
    mrb_task_q_delete(mrb, task);
    task->status = status;
    mrb_task_q_insert(mrb, task);
    mrb_task_excl_exit(mrb);
}

static void
task_rest(mrb_task *task, uint32_t ticks)
{
    mrb_task_excl_enter(mrb);
    mrb_task_q_delete(mrb, task);
    task->status = MRB_TASK_STATUS_WAITING;
    task->reason = MRB_TASK_REASON_SLEEP;
    task->wait.wakeup_tick = mrb_task_normalize_wakeup(mrb->task.tick + ticks);
    mrb->task.wakeup_tick = mrb->task.tick;
    mrb_task_q_insert(mrb, task);
    mrb_task_excl_exit(mrb);
}

static void task_leave(mrb_task *task) { task_rest(task, INT32_MAX / 2); }

static void
seat_keep(struct seat *seat)
{
    mrb_gc *gc = &mrb->gc;
    mrb_value list;
    int i;
    root_keep(&seat->room);
    list = mrb_ary_new_capa(mrb, gc->arena_idx + 1);
    for (i = 0; i < gc->arena_idx; i++) if (gc->arena[i]) mrb_ary_push(mrb, list, mrb_obj_value(gc->arena[i]));
    if (mrb->exc) mrb_ary_push(mrb, list, mrb_obj_value(mrb->exc));
    if (!mrb_test(aside)) {
        aside = mrb_ary_new(mrb);
        mrb_gc_register(mrb, aside);
    }
    for (i = 0; i < RARRAY_LEN(aside) && !mrb_nil_p(RARRAY_PTR(aside)[i]); i++) ;
    mrb_ary_set(mrb, aside, i, list);
    seat->line = i;
    seat->context = mrb->c;
    seat->jmp = mrb->jmp;
    seat->error = mrb->exc;
    seat->strand = strand;
    seat->result = mrb->task.exception_as_result;
    seat->arena = gc->arena, seat->capacity = gc->arena_capa, seat->index = gc->arena_idx;
    mrb->exc = NULL;
    gc->arena = NULL, gc->arena_capa = 0, gc->arena_idx = 0;
}

static void
seat_back(struct seat *seat)
{
    mrb_gc *gc = &mrb->gc;
    gc->arena = seat->arena, gc->arena_capa = seat->capacity, gc->arena_idx = seat->index;
    mrb->c = seat->context;
    mrb->jmp = seat->jmp;
    mrb->exc = seat->error;
    strand = seat->strand;
    mrb->task.exception_as_result = seat->result;
    root_back(&seat->room);
    mrb_ary_set(mrb, aside, seat->line, mrb_nil_value());
}

static void
seat_await(struct seat *seat)
{
    while (turn != seat) pthread_cond_wait(&seat->bell, &gate);
    seated = 1;
}

static void
seat_give(struct seat *next)
{
    seated = 0;
    turn = next;
    pthread_cond_signal(&next->bell);
}

static void
seat_rest(struct seat *seat)
{
    mrb->exc = NULL;
    seat_keep(seat);
    pthread_mutex_lock(&gate);
    seat->next = idle;
    idle = seat;
    pthread_mutex_unlock(&gate);
}

static struct seat *
seat_of(mrb_task *task)
{
    struct seat *seat;
    for (seat = seats; seat && seat->task != task; seat = seat->next) ;
    return seat;
}

static mrb_task *chief, *opener;
static int chosen;
static void (*due)(word *);

static int
task_lives(mrb_task *task)
{
    int i;
    mrb_task *item;
    for (i = 0; i < (int)(sizeof(mrb->task.queues) / sizeof(*mrb->task.queues)); i++) for (item = mrb->task.queues[i]; item; item = item->next) if (item == task) return task->status != MRB_TASK_STATUS_DORMANT;
    return 0;
}

static mrb_value
due_body(mrb_state *state, void *data)
{
    word error = 0;
    ((void (*)(word *))data)(&error);
    return error ? value(error) : mrb_nil_value();
}

static void
task_wait_again(mrb_task *task, const mrb_task *held)
{
    uint8_t status = held->status;
    task->reason = held->reason;
    task->wait = held->wait;
    if (status == MRB_TASK_STATUS_WAITING && task->reason == MRB_TASK_REASON_SLEEP) {
        if ((int32_t)(task->wait.wakeup_tick - mrb->task.tick) <= 0) status = MRB_TASK_STATUS_READY;
        else mrb->task.wakeup_tick = mrb->task.tick;
    }
    else if (status == MRB_TASK_STATUS_WAITING && (task->reason != MRB_TASK_REASON_JOIN || !task_lives((mrb_task *)task->wait.join))) status = MRB_TASK_STATUS_READY;
    if (status == MRB_TASK_STATUS_RUNNING) status = MRB_TASK_STATUS_READY;
    if (status == MRB_TASK_STATUS_READY) task->reason = MRB_TASK_REASON_NONE;
    task_turn(task, status);
}

static void
lead(void)
{
    static int leading;
    mrb_task *task = child ? child : chief, held;
    void (*body)(word *) = due;
    struct seat own, *seat;
    struct mrb_context *parked;
    mrb_bool failed = FALSE;
    mrb_value told;
    due = NULL;
    if (leading || !body || !task_lives(task)) return;
    seat = seat_of(task);
    if (seat && seat->away) {
        if (seat->back) return;
        if (seat->wake) seat->wake(seat->extra);
        pthread_kill(seat->thread, SIGVTALRM);
        return;
    }
    __builtin_unwind_init();
    memset(&own, 0, sizeof(own));
    seat_keep(&own);
    mrb->gc.arena_capa = 256;
    mrb->gc.arena = mrb_calloc(mrb, 256, sizeof(*mrb->gc.arena));
    root_fresh(own.room.high);
    held = *task;
    parked = task->parked;
    mrb->c = seat ? seat->context : parked ? parked : &task->c;
    mrb->jmp = NULL;
    strand = seat ? seat->strand : NULL;
    mrb->task.exception_as_result = FALSE;
    task_turn(task, MRB_TASK_STATUS_RUNNING);
    task->reason = MRB_TASK_REASON_NONE;
    mrb->task.switching = FALSE;
    leading = 1;
    told = mrb_protect_error(mrb, due_body, (void *)body, &failed);
    leading = 0;
    mrb_gc_register(mrb, told);
    mrb_free(mrb, mrb->gc.arena);
    seat_back(&own);
    task->parked = parked;
    task_wait_again(task, &held);
    if (!mrb_nil_p(told)) mrb_funcall(mrb, task->self, "raise", 1, told);
    mrb_gc_unregister(mrb, told);
}

static mrb_value ends;

static mrb_value
ends_run(mrb_state *state, mrb_value self)
{
    root_ended();
    return self;
}

static void
end_look(void)
{
    static int ended;
    mrb_task *task = child ? child : chief;
    if (ended || !chosen || !task || task->status != MRB_TASK_STATUS_DORMANT || mrb->c != mrb->root_c || crowded(task)) return;
    ended = 1;
    mrb_task_init_context(mrb, task->self, mrb_proc_ptr(ends));
    task_turn(task, MRB_TASK_STATUS_READY);
}

static void
turn_hook(mrb_state *state, void *data)
{
    struct seat *seat, own;
    struct timespec limit;
    struct timeval moment;
    mrb_task *task;
    if (hook_before) hook_before(state, data);
    for (;;) {
        if (due) lead();
        end_look();
        if (!seats) return;
        pthread_mutex_lock(&gate);
        for (seat = seats; seat; seat = seat->next) if (seat->away && seat->back) {
            seat->away = 0;
            task_turn(seat->task, MRB_TASK_STATUS_READY);
        }
        else if (seat->task->status == MRB_TASK_STATUS_SUSPENDED && seat_of(seat->task) == seat && waited(seat)) task_turn(seat->task, MRB_TASK_STATUS_READY);
        task = mrb->task.queues[MRB_TASK_QUEUE_READY];
        if (!task) {
            gettimeofday(&moment, NULL);
            limit.tv_sec = moment.tv_sec;
            limit.tv_nsec = moment.tv_usec * 1000L + MRB_TICK_UNIT * 1000000L;
            if (limit.tv_nsec >= 1000000000L) limit.tv_sec++, limit.tv_nsec -= 1000000000L;
            pthread_cond_timedwait(&bell, &gate, &limit);
            pthread_mutex_unlock(&gate);
            if (!mrb->task.queues[MRB_TASK_QUEUE_READY]) {
                mrb_task_excl_enter(mrb);
                mrb_task_excl_exit(mrb);
            }
            continue;
        }
        pthread_mutex_unlock(&gate);
        if (!(seat = seat_of(task))) return;
        if (seat->away) {
            seat->woken = 1;
            task_leave(task);
            if (seat->wake) seat->wake(seat->extra);
            pthread_kill(seat->thread, SIGVTALRM);
            continue;
        }
        __builtin_unwind_init();
        memset(&own, 0, sizeof(own));
        pthread_cond_init(&own.bell, NULL);
        if (pthread_equal(pthread_self(), first)) base = &own;
        seat_rest(&own);
        pthread_mutex_lock(&gate);
        seat_give(seat);
        seat_await(&own);
        pthread_mutex_unlock(&gate);
        seat_back(&own);
        if (base == &own) base = NULL;
        pthread_cond_destroy(&own.bell);
    }
}

static void
seats_over(void)
{
    int i, status = EXIT_SUCCESS;
    if (mrb_exception_p(outcome)) {
        mrb->exc = mrb_obj_ptr(outcome);
        if (MRB_EXC_EXIT_P(mrb->exc)) status = MRB_EXC_EXIT_STATUS(mrb, mrb->exc);
        else {
            mrb_print_error(mrb);
            status = EXIT_FAILURE;
        }
    }
    for (i = mrb->atexit_stack_len; i > 0; i--) mrb->atexit_stack[i - 1](mrb);
    exit(status);
}

static void *
worker(void *data)
{
    struct seat *seat = data;
    char here;
    known = 1;
    pthread_mutex_lock(&gate);
    seat_await(seat);
    pthread_mutex_unlock(&gate);
    pthread_cond_destroy(&seat->bell);
    free(seat);
    root_fresh((uintptr_t)&here + 512);
    for (;;) {
        mrb->c = mrb->root_c;
        mrb->jmp = NULL;
        strand = NULL;
        mrb->task.exception_as_result = FALSE;
        if (!mrb->gc.arena) {
            mrb->gc.arena_capa = 256;
            mrb->gc.arena = mrb_calloc(mrb, 256, sizeof(*mrb->gc.arena));
        }
        mrb->gc.arena_idx = 0;
        mrb_task_run_once(mrb);
        if (mrb->task.queues[MRB_TASK_QUEUE_READY]) continue;
        if (mrb->task.queues[MRB_TASK_QUEUE_WAITING] || mrb->task.queues[MRB_TASK_QUEUE_SUSPENDED]) {
            if (!seats) mrb_hal_task_idle_cpu(mrb);
            continue;
        }
        if (!base) seats_over();
        seat = base;
        pthread_mutex_lock(&gate);
        {
            struct seat **place = &idle;
            while (*place && *place != seat) place = &(*place)->next;
            if (*place) *place = seat->next;
        }
        mrb_free(mrb, mrb->gc.arena);
        mrb->gc.arena = NULL;
        seat_give(seat);
        pthread_mutex_unlock(&gate);
        return NULL;
    }
}

static struct seat *
seat_spare(void)
{
    struct seat *seat;
    pthread_attr_t kind;
    pthread_t thread;
    int failed;
    pthread_mutex_lock(&gate);
    if ((seat = idle)) idle = seat->next;
    pthread_mutex_unlock(&gate);
    if (seat) return seat;
    if (!(seat = calloc(1, sizeof(*seat)))) return NULL;
    pthread_cond_init(&seat->bell, NULL);
    pthread_attr_init(&kind);
    pthread_attr_setstacksize(&kind, WORKER_ROOM);
    pthread_attr_setdetachstate(&kind, PTHREAD_CREATE_DETACHED);
    failed = pthread_create(&thread, &kind, worker, seat);
    pthread_attr_destroy(&kind);
    if (!failed) return seat;
    pthread_cond_destroy(&seat->bell);
    free(seat);
    return NULL;
}

static void
seats_forked(void)
{
    pthread_mutex_init(&gate, NULL);
    pthread_cond_init(&bell, NULL);
    idle = seats = base = NULL;
}

static void
hooks_ready(void)
{
    static int ready;
    if (ready) return;
    ready = 1;
    hook_before = mrb->task.scheduler_hook;
    mrb_task_set_scheduler_hook(mrb, turn_hook, mrb->task.scheduler_hook_ud);
    pthread_atfork(NULL, NULL, seats_forked);
}

static void
seat_leave(mrb_task *task, int away, void (*wake)(void *), void *extra, long long wait)
{
    struct seat *seat, *next;
    hooks_ready();
    if (!(seat = calloc(1, sizeof(*seat)))) mrb_exc_raise(mrb, mrb_obj_value(mrb->nomem_err));
    if (!(next = seat_spare())) {
        free(seat);
        task_turn(task, MRB_TASK_STATUS_RUNNING);
        mrb_raise(mrb, mrb_class_get(mrb, "ThreadError"), "can't create Thread: Resource temporarily unavailable");
    }
    seat->thread = pthread_self();
    pthread_cond_init(&seat->bell, NULL);
    seat->task = task;
    seat->away = away;
    seat->wait = wait;
    seat->tick = mrb->task.tick;
    gettimeofday(&seat->from, NULL);
    seat->wake = wake;
    seat->extra = extra;
    seat->outer = mine;
    mine = seat;
    seat_keep(seat);
    if (away) task_leave(task);
    task->parked = seat->context == &task->c ? NULL : seat->context;
    if (task->parked) mrb_write_barrier(mrb, (struct RBasic *)task->parked->fib);
    pthread_mutex_lock(&gate);
    seat->next = seats;
    seats = seat;
    seat_give(next);
    pthread_mutex_unlock(&gate);
}

static struct RObject *
seat_return(void)
{
    struct seat *seat = mine, **place;
    mrb_task *task = seat->task;
    struct RObject *error;
    pthread_mutex_lock(&gate);
    if (seat->away) {
        seat->back = 1;
        pthread_cond_signal(&bell);
    }
    seat_await(seat);
    for (place = &seats; *place != seat; place = &(*place)->next) ;
    *place = seat->next;
    pthread_mutex_unlock(&gate);
    mine = seat->outer;
    seat_back(seat);
    task->parked = NULL;
    task->reason = MRB_TASK_REASON_NONE;
    task->status = MRB_TASK_STATUS_RUNNING;
    task->timeslice = MRB_TIMESLICE_TICK_COUNT;
    mrb->task.switching = FALSE;
    pthread_cond_destroy(&seat->bell);
    free(seat);
    error = task->raise;
    if (!error || (task->raise_mode == MRB_TASK_RAISE_NEVER)) return NULL;
    task->raise = NULL;
    task->raise_woken = FALSE;
    return error;
}

void
side_open(void)
{
    hooks_ready();
    opened = 1;
    chosen = 0;
    opener = mrb_task_running(mrb);
    ends = mrb_yield(mrb, mrb_load_string(mrb, "->(ended) { -> { ended.call } }"), mrb_obj_value(mrb_proc_new_cfunc(mrb, ends_run)));
    mrb_gc_register(mrb, ends);
}

static void
choose(void)
{
    if (!opened || chosen || (opener && mrb_task_running(mrb) == opener)) return;
    chosen = 1;
    chief = mrb_task_running(mrb);
}

static int passed_over;

static void
over(void)
{
    choose();
    if (mrb_task_running(mrb) == (child ? child : chief)) passed_over = 1;
}

int
side_ended(word *error)
{
    mrb_task *task = child ? child : chief;
    if (passed_over || !task || !mrb_exception_p(task->result)) return 0;
    *error = kept(task->result);
    mrb->c->errinfo = mrb_obj_ptr(task->result);
    return 1;
}

int
side_lead(void (*body)(word *), word *error)
{
    mrb_task *task = child ? child : chief, *here = mrb_task_running(mrb);
    struct RObject *held;
    if (!chosen || !task || !here || here == task || !seated || !task_lives(task) || mrb->task.scheduler_lock) return 0;
    __builtin_unwind_init();
    hooks_ready();
    due = body;
    task_turn(here, MRB_TASK_STATUS_READY);
    seat_leave(here, 0, NULL, NULL, 0);
    if ((held = seat_return())) *error = kept(mrb_obj_value(held));
    return 1;
}

void
side_forked(void)
{
    mrb_task *mine = mrb_task_running(mrb), *task;
    child = mine;
    int i, ended;
    do {
        ended = 0;
        for (i = MRB_TASK_QUEUE_READY; i <= MRB_TASK_QUEUE_SUSPENDED && !ended; i++) {
            for (task = mrb->task.queues[i]; task && task == mine; task = task->next) ;
            if (!task) continue;
            mrb_terminate_task(mrb, task->self);
            ended = task->status == MRB_TASK_STATUS_DORMANT;
        }
    } while (ended);
}

int
side_leave(void (*wake)(void *), void *extra)
{
    mrb_task *task = mrb ? mrb_task_running(mrb) : NULL;
    if (!opened || !task || !seated || mrb->task.scheduler_lock || !crowded(task)) return 0;
    seat_leave(task, 1, wake, extra, 0);
    return 1;
}

void
side_turn(long long wait, word *error)
{
    mrb_task *task = mrb ? mrb_task_running(mrb) : NULL;
    struct RObject *held;
    if (!opened || !seated || mrb->task.scheduler_lock || !task) {
        if (wait) mrb_raise(mrb, mrb_class_get(mrb, "NotImplementedError"), "a wait outside of a thread is not on PicoRuby");
        return;
    }
    if (!wait && !crowded(task)) return;
    __builtin_unwind_init();
    task_turn(task, wait ? MRB_TASK_STATUS_SUSPENDED : MRB_TASK_STATUS_READY);
    seat_leave(task, 0, NULL, NULL, wait);
    if ((held = seat_return())) *error = kept(mrb_obj_value(held));
}

word
side_return(void)
{
    struct RObject *error = seat_return();
    return error ? kept(mrb_obj_value(error)) : 0;
}

int side_seated(void) { return seated; }
int side_known(void) { return known; }
int side_away(void) { return mine && mine->away && !seated; }

#define FRAMES mrb_get_backtrace, mrb_get_packed_backtrace

static int parted(void) { return mrb_task_across_c_boundary(mrb); }

struct waiting {
    mrb_func_t body;
    mrb_value self;
};

static mrb_value
waiting_body(mrb_state *state, void *data)
{
    struct waiting *waiting = data;
    return waiting->body(state, waiting->self);
}

static mrb_value
waiting_call(mrb_state *state, mrb_value self)
{
    struct waiting waiting = {(mrb_func_t)mrb_cptr(mrb_proc_cfunc_env_get(state, 0)), self};
    mrb_task *task = mrb_task_running(state);
    struct mrb_context *context;
    mrb_callinfo *place;
    struct RObject *error;
    uint8_t *marks;
    mrb_bool failed, held;
    mrb_value told;
    int count = 0, i = 0;
    if (!opened || !task || !seated || state->task.scheduler_lock || !parted()) return waiting.body(state, self);
    for (context = state->c; context; context = context == &task->c ? NULL : context->prev) count += (int)(context->ci - context->cibase) + 2;
    marks = alloca(count);
    for (context = state->c; context; context = context == &task->c ? NULL : context->prev) {
        marks[i++] = context->vmexec;
        if (context != &task->c) context->vmexec = FALSE;
        for (place = context->ci; place > context->cibase; place--) marks[i++] = place->cci, place->cci = 0;
    }
    held = state->task.switching;
    state->task.switching = FALSE;
    told = mrb_protect_error(state, waiting_body, &waiting, &failed);
    i = 0;
    for (context = state->c; context; context = context == &task->c ? NULL : context->prev) {
        context->vmexec = marks[i++];
        for (place = context->ci; place > context->cibase; place--) place->cci = marks[i++];
    }
    if (failed) mrb_exc_raise(state, told);
    if (!state->task.switching && task->status == MRB_TASK_STATUS_RUNNING) {
        state->task.switching = held;
        return told;
    }
    if (task->status == MRB_TASK_STATUS_RUNNING) {
        if (!crowded(task)) return told;
        task_turn(task, MRB_TASK_STATUS_READY);
    }
    __builtin_unwind_init();
    mrb_gc_protect(state, told);
    seat_leave(task, 0, NULL, NULL, 0);
    error = seat_return();
    if (error) mrb_exc_raise(state, mrb_obj_value(error));
    return told;
}

struct waiter {
    const char *home, *name;
    mrb_sym word;
};

static void
waiter_wrap(struct RClass *klass, const struct waiter *waiter, mrb_func_t door)
{
    struct RClass *home = klass;
    mrb_method_t method;
    mrb_value body;
    struct RProc *proc;
    if (!mrb_obj_respond_to(mrb, klass, waiter->word)) return;
    method = mrb_method_search_vm(mrb, &home, waiter->word);
    if (home != klass || MRB_METHOD_UNDEF_P(method) || !MRB_METHOD_FUNC_P(method)) return;
    body = mrb_cptr_value(mrb, (void *)MRB_METHOD_FUNC(method));
    proc = mrb_proc_new_cfunc_with_env(mrb, door, 1, &body);
    MRB_METHOD_FROM_PROC(method, proc);
    mrb_define_method_raw(mrb, klass, waiter->word, method);
}

static int
waiter_look(mrb_state *state, struct RBasic *object, void *data)
{
    mrb_value list = *(mrb_value *)data;
    if (!mrb_object_dead_p(state, object) && (object->tt == MRB_TT_CLASS || object->tt == MRB_TT_MODULE)) mrb_ary_push(state, list, mrb_obj_value(object));
    return MRB_EACH_OBJ_OK;
}

static void
doors(const char *const *names, mrb_func_t door)
{
    mrb_value list = mrb_ary_new_capa(mrb, 4096);
    int i;
    mrb_objspace_each_objects(mrb, waiter_look, &list);
    for (; names[0]; names += 2) {
        struct waiter waiter = {names[0], names[1], mrb_intern_cstr(mrb, names[1])};
        size_t size = strlen(names[0]);
        for (i = 0; i < RARRAY_LEN(list); i++) {
            struct RClass *klass = mrb_class_ptr(RARRAY_PTR(list)[i]);
            const char *name = mrb_class_name(mrb, klass);
            size_t length = name ? strlen(name) : 0;
            if (length < size || strcmp(name + length - size, names[0]) || (length > size && name[length - size - 1] != ':')) continue;
            waiter_wrap(klass, &waiter, door);
            mrb_singleton_class_ptr(mrb, mrb_obj_value(klass));
            waiter_wrap(mrb_singleton_class_ptr(mrb, mrb_obj_value(klass)), &waiter, door);
        }
    }
}

void
side_waits(const char *const *names)
{
    seated = known = 1;
    first = pthread_self();
    doors(names, waiting_call);
}

static mrb_sym title_run, title_loaded;

static const char *
file_of(const struct RProc *proc)
{
    return proc && !MRB_PROC_CFUNC_P(proc) && proc->body.irep ? mrb_debug_get_filename(mrb, proc->body.irep, 0) : NULL;
}

static mrb_sym
title_of(mrb_callinfo *place)
{
    const char *file = file_of(place->proc), *around;
    mrb_value given;
    int run;
    if (place->mid || !file) return 0;
    given = mrb_gv_get(mrb, mrb_intern_lit(mrb, "$0"));
    run = mrb_string_p(given) && !strcmp(file, RSTRING_CSTR(mrb, given));
    if (!place->proc->upper) return run ? title_run : title_loaded;
    around = file_of(place->proc->upper);
    return run && (!around || strcmp(file, around)) ? title_run : 0;
}

static mrb_value
titled_call(mrb_state *state, mrb_value self)
{
    struct waiting waiting = {(mrb_func_t)mrb_cptr(mrb_proc_cfunc_env_get(state, 0)), self};
    struct mrb_context *context = state->c;
    ptrdiff_t count = context->ci - context->cibase, i;
    mrb_sym *titles = alloca((count + 1) * sizeof(mrb_sym));
    mrb_bool failed = FALSE;
    mrb_value told;
    for (i = 0; i < count; i++) titles[i] = title_of(context->cibase + i);
    for (i = 0; i < count; i++) if (titles[i]) context->cibase[i].mid = titles[i];
    told = mrb_protect_error(state, waiting_body, &waiting, &failed);
    for (i = 0; i < count; i++) if (titles[i]) context->cibase[i].mid = 0;
    if (failed) mrb_exc_raise(state, told);
    return told;
}

void
side_titles(const char *const *names, const char *const *titles)
{
    title_run = mrb_intern_cstr(mrb, titles[0]);
    title_loaded = mrb_intern_cstr(mrb, titles[1]);
    doors(names, titled_call);
}
