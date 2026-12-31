#define LEAF 4096
#define SLOTS ((long)(LEAF / sizeof(VALUE)))
#define LARGE (SLOTS * 2)
#define FEW 4
#define IDLE 8

struct sheet {
    struct sheet *next;
    VALUE *place, *sent;
    word *seen, object;
    long room, count, length, used, dirty, turn;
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
    memcpy(sheet->sent + first, sheet->place + first, LEAF);
    if (first < count) memcpy(sheet->seen + first, words + first, (first + SLOTS < count ? SLOTS : count - first) * sizeof(word));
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
    sheet->count = sheet->length = count;
    sheet->turn = forward_count;
    sheet->sent = malloc(leaves * LEAF);
    sheet->seen = malloc(leaves * LEAF);
    sheet->state = malloc(leaves);
    memset(sheet->state, kept ? SEEN : SHUT, leaves);
    sheet->turned = malloc(leaves * sizeof(long));
    if (kept) {
        const word *words;
        long held;
        side_list(object, &words, &held);
        memcpy(sheet->seen, words, (held < count ? held : count) * sizeof(word));
        memcpy(sheet->sent, place, count * sizeof(VALUE));
        for (i = 0; i < leaves; i++) sheet->turned[sheet->used++] = i;
    }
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
    free(sheet->sent);
    free(sheet->seen);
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
    sheet->used = sheet->dirty = 0;
    sheet->count = sheet->length = count;
}

static void
sheet_turn(struct sheet *sheet, long count)
{
    const word *words;
    long i, used = 0, dirty = 0, length, first, last;
    int same = count == sheet->length;
    if (sheet->used > FEW) {
        sheet_shut(sheet, count);
        return;
    }
    side_list(sheet->object, &words, &length);
    if (length > count) length = count;
    if (length > sheet->length) length = sheet->length;
    for (i = 0; i < sheet->used; i++) {
        long leaf = sheet->turned[i];
        first = leaf * SLOTS;
        last = first + SLOTS <= length ? first + SLOTS : same ? length : -1;
        if (last > first && !memcmp(sheet->seen + first, words + first, (last - first) * sizeof(word))) {
            if (sheet->state[leaf] >= DIRTY) dirty++;
            sheet->turned[used++] = leaf;
            continue;
        }
        sheet_guard(sheet, leaf, 1, PROT_NONE);
        sheet->state[leaf] = SHUT;
    }
    sheet->used = used;
    sheet->dirty = dirty;
    sheet->count = sheet->length = count;
}

static void
sheet_send(struct sheet *sheet, long count)
{
    long i, n, first, last, low, high, old = sheet->length;
    if (count != old) side_list_length(sheet->object, count);
    sheet->length = count;
    for (i = 0; i < sheet->used; i++) {
        long leaf = sheet->turned[i];
        if (sheet->state[leaf] < DIRTY) continue;
        first = leaf * SLOTS;
        last = first + SLOTS < count ? first + SLOTS : count;
        low = last;
        high = first;
        for (n = first; n < last; n++) {
            VALUE v = sheet->place[n];
            if (n < old && v == sheet->sent[n] && !inside(v) && forward_count == sheet->turn) continue;
            sheet->sent[n] = v;
            sheet->seen[n] = outward(v);
            if (n < low) low = n;
            high = n + 1;
        }
        if (high > low) {
            side_list_put(sheet->object, low, sheet->seen + low, high - low);
            sheet->state[leaf] = DIRTY;
        }
        else sheet->state[leaf]++;
        if (sheet->used <= FEW && sheet->state[leaf] < DIRTY + IDLE) continue;
        sheet_guard(sheet, leaf, 1, PROT_READ);
        sheet->state[leaf] = SEEN;
        sheet->dirty--;
    }
    sheet->count = count;
    sheet->turn = forward_count;
}

static void *
pages(size_t size)
{
    return size < LARGE * sizeof(VALUE) ? side_allocate(size ? size : 1) : aligned_alloc(LEAF, (size + LEAF - 1) / LEAF * LEAF);
}

static struct sheet *
sheet_spare(word object, long count)
{
    struct sheet **place, **chosen = NULL, *sheet;
    for (place = &spares; (sheet = *place); place = &sheet->next) {
        if (sheet->room <= count || sheet->room / 4 > count) continue;
        if (!chosen || sheet->object == object) chosen = place;
        if (sheet->object == object) break;
    }
    if (chosen) {
        sheet = *chosen;
        *chosen = sheet->next;
        spare_count--;
        if (sheet->object == object) sheet_turn(sheet, count);
        else sheet_shut(sheet, count);
        sheet->object = object;
        sheet->turn = forward_count;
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
        if (sheet->dirty) sheet_shut(sheet, 0);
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
