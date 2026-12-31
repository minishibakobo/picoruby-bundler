#define LEAF 4096
#define SLOTS ((long)(LEAF / sizeof(VALUE)))
#define LARGE (SLOTS * 2)

struct sheet {
    struct sheet *next;
    VALUE *place;
    word object;
    long room, count, used, dirty;
    long *turned;
    unsigned char *state;
};

enum { SHUT, SEEN, DIRTY };

static struct sheet *sheets, *spares;
static int spare_count;
static uintptr_t sheet_first = UINTPTR_MAX, sheet_last;
static struct sigaction sheet_before;

static struct sheet *
sheet_of(const void *place)
{
    struct sheet *sheet;
    if ((uintptr_t)place < sheet_first || (uintptr_t)place >= sheet_last) return NULL;
    for (sheet = sheets; sheet; sheet = sheet->next) if ((const VALUE *)place >= sheet->place && (const VALUE *)place < sheet->place + sheet->room) return sheet;
    return NULL;
}

static void
sheet_guard(struct sheet *sheet, long leaf, long count, int kind)
{
    if (mprotect(sheet->place + leaf * SLOTS, count * LEAF, kind)) rb_bug("mprotect");
}

static void
sheet_fill(struct sheet *sheet, long leaf)
{
    const word *words;
    long count, i, first = leaf * SLOTS;
    side_list(sheet->object, &words, &count);
    if (count > sheet->count) count = sheet->count;
    sheet_guard(sheet, leaf, 1, PROT_READ | PROT_WRITE);
    for (i = 0; i < SLOTS; i++) sheet->place[first + i] = first + i < count ? in(words[first + i]) : 0;
}

static void
sheet_fault(int number, siginfo_t *info, void *context)
{
    struct sheet *sheet = sheet_of(info->si_addr);
    int held = errno;
    long leaf;
    if (!sheet) {
        sigaction(number, &sheet_before, NULL);
        return;
    }
    leaf = ((VALUE *)info->si_addr - sheet->place) / SLOTS;
    if (sheet->state[leaf] == SHUT) {
        sheet_fill(sheet, leaf);
        sheet_guard(sheet, leaf, 1, PROT_READ);
        sheet->state[leaf] = SEEN;
        sheet->turned[sheet->used++] = leaf;
    }
    else {
        sheet_guard(sheet, leaf, 1, PROT_READ | PROT_WRITE);
        sheet->state[leaf] = DIRTY;
        sheet->dirty++;
    }
    errno = held;
}

static struct sheet *
sheet_guards(VALUE *place, word object, long count, int kept)
{
    struct sheet *sheet;
    long leaves = (long)(malloc_usable_size(place) / LEAF), i;
    if ((uintptr_t)place % LEAF || leaves * SLOTS < count) return NULL;
    sheet = calloc(1, sizeof(*sheet));
    if (!sheet_last) {
        struct sigaction action = {0};
        action.sa_sigaction = sheet_fault;
        action.sa_flags = SA_SIGINFO | SA_ONSTACK | SA_NODEFER;
        sigemptyset(&action.sa_mask);
        sigaction(SIGSEGV, &action, &sheet_before);
    }
    sheet->place = place;
    sheet->room = leaves * SLOTS;
    sheet->object = object;
    sheet->count = count;
    sheet->state = malloc(leaves);
    memset(sheet->state, kept ? SEEN : SHUT, leaves);
    sheet->turned = malloc(leaves * sizeof(long));
    if (kept) for (i = 0; i < leaves; i++) sheet->turned[sheet->used++] = i;
    sheet->next = sheets;
    sheets = sheet;
    if ((uintptr_t)place < sheet_first) sheet_first = (uintptr_t)place;
    if ((uintptr_t)(place + sheet->room) > sheet_last) sheet_last = (uintptr_t)(place + sheet->room);
    sheet_guard(sheet, 0, leaves, kept ? PROT_READ : PROT_NONE);
    return sheet;
}

static void
sheet_whole(struct sheet *sheet)
{
    struct sheet **place;
    long leaf, leaves = sheet->room / SLOTS;
    for (leaf = 0; leaf < leaves; leaf++) if (sheet->state[leaf] == SHUT && leaf * SLOTS < sheet->count) sheet_fill(sheet, leaf);
    sheet_guard(sheet, 0, leaves, PROT_READ | PROT_WRITE);
    for (place = &sheets; *place != sheet; place = &(*place)->next) ;
    *place = sheet->next;
    free(sheet->state);
    free(sheet->turned);
    free(sheet);
}

static void
sheet_shut(struct sheet *sheet, long count)
{
    long i;
    if (sheet->used > 16) sheet_guard(sheet, 0, sheet->room / SLOTS, PROT_NONE);
    for (i = 0; i < sheet->used; i++) {
        if (sheet->used <= 16) sheet_guard(sheet, sheet->turned[i], 1, PROT_NONE);
        sheet->state[sheet->turned[i]] = SHUT;
    }
    sheet->used = 0;
    sheet->count = count;
}

static void
sheet_send(struct sheet *sheet, long count)
{
    word words[SLOTS];
    long i, n, first, last;
    side_list_length(sheet->object, count);
    sheet->dirty = 0;
    for (i = 0; i < sheet->used; i++) {
        long leaf = sheet->turned[i];
        if (sheet->state[leaf] != DIRTY) continue;
        first = leaf * SLOTS;
        last = first + SLOTS < count ? first + SLOTS : count;
        for (n = first; n < last; n++) words[n - first] = outward(sheet->place[n]);
        if (last > first) side_list_put(sheet->object, first, words, last - first);
        sheet_guard(sheet, leaf, 1, PROT_READ);
        sheet->state[leaf] = SEEN;
    }
    if (count > sheet->count) sheet->count = count;
}

static void *
pages(size_t size)
{
    return size < LARGE * sizeof(VALUE) ? side_allocate(size ? size : 1) : aligned_alloc(LEAF, (size + LEAF - 1) / LEAF * LEAF);
}

static struct sheet *
sheet_spare(word object, long count)
{
    struct sheet **place, *sheet;
    for (place = &spares; (sheet = *place); place = &sheet->next) {
        if (sheet->room <= count || sheet->room / 4 > count) continue;
        *place = sheet->next;
        spare_count--;
        sheet->object = object;
        sheet->count = count;
        sheet->next = sheets;
        return sheets = sheet;
    }
    return NULL;
}

static void
release(void *place)
{
    struct sheet *sheet = sheet_of(place), **slot;
    if (sheet && sheet->place == place && spare_count < 8) {
        sheet_shut(sheet, 0);
        sheet->dirty = 0;
        for (slot = &sheets; *slot != sheet; slot = &(*slot)->next) ;
        *slot = sheet->next;
        sheet->next = spares;
        spares = sheet;
        spare_count++;
        return;
    }
    if (sheet) sheet->count = 0, sheet_whole(sheet);
    side_release(place);
}

static void *
resized(void *place, size_t size)
{
    struct sheet *sheet = sheet_of(place);
    size_t held;
    void *made;
    if (sheet) {
        if (size <= sheet->room * sizeof(VALUE)) return place;
        sheet_whole(sheet);
    }
    if (size < LARGE * sizeof(VALUE)) return side_reallocate(place, size ? size : 1);
    held = place ? malloc_usable_size(place) : 0;
    if (size <= held) return place;
    if (!(made = pages(size))) return NULL;
    memcpy(made, place, held);
    side_release(place);
    return made;
}
