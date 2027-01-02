#define LEAF 4096
#define SLOTS ((long)(LEAF / sizeof(VALUE)))
#define LARGE (SLOTS * 2)

#define RECENT 2

struct recent {
    long leaf, count;
    word words[SLOTS];
    VALUE values[SLOTS];
};

struct sheet {
    struct sheet *next;
    VALUE *place;
    word object;
    long room, count, used, dirty;
    long *turned;
    unsigned char *state;
    struct recent *recent;
    int turn, fresh;
};

enum { SHUT, SEEN, DIRTY };

static struct sheet *sheets, *spares;
static int spare_count;
static uintptr_t sheet_first = UINTPTR_MAX, sheet_last;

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

static struct recent *
sheet_recent(struct sheet *sheet, long leaf)
{
    int i;
    for (i = 0; i < RECENT; i++) if (sheet->recent[i].leaf == leaf) return &sheet->recent[i];
    return NULL;
}

static void
sheet_forget(struct sheet *sheet)
{
    int i;
    for (i = 0; i < RECENT; i++) sheet->recent[i].leaf = -1;
}

static long within(long leaf, long count) { return count < leaf * SLOTS ? 0 : count - leaf * SLOTS < SLOTS ? count - leaf * SLOTS : SLOTS; }

static void
sheet_cool(struct sheet *sheet, long leaf)
{
    if (sheet->state[leaf] != DIRTY) return;
    sheet_guard(sheet, leaf, 1, PROT_READ);
    sheet->state[leaf] = SEEN;
    sheet->dirty--;
}

static int grows(struct sheet *sheet, const struct recent *recent) { return recent->leaf >= 0 && sheet->state[recent->leaf] == DIRTY && recent->count < SLOTS; }

static void
sheet_note(struct sheet *sheet, long leaf, const word *words, long count)
{
    struct recent *recent = sheet_recent(sheet, leaf);
    int i;
    if (!recent) {
        for (i = 0; i < RECENT && grows(sheet, &sheet->recent[sheet->turn]); i++) sheet->turn = (sheet->turn + 1) % RECENT;
        recent = &sheet->recent[sheet->turn];
        sheet->turn = (sheet->turn + 1) % RECENT;
        if (recent->leaf >= 0 && sheet->state[recent->leaf] == DIRTY && recent->count == SLOTS && !memcmp(recent->values, sheet->place + recent->leaf * SLOTS, LEAF)) sheet_cool(sheet, recent->leaf);
    }
    recent->leaf = leaf;
    recent->count = count;
    memcpy(recent->words, words, count * sizeof(word));
    memcpy(recent->values, sheet->place + leaf * SLOTS, LEAF);
}

static void
sheet_fill(struct sheet *sheet, long leaf)
{
    const word *words;
    word given[SLOTS];
    long count, i, first = leaf * SLOTS;
    side_list(sheet->object, &words, &count);
    if (count > sheet->count) count = sheet->count;
    memcpy(given, words + first, within(leaf, count) * sizeof(word));
    sheet_guard(sheet, leaf, 1, PROT_READ | PROT_WRITE);
    for (i = 0; i < SLOTS; i++) sheet->place[first + i] = first + i < count ? list_in(sheet->object, first + i, &given[i]) : 0;
    sheet_note(sheet, leaf, given, within(leaf, count));
}

static int
sheet_fault(void *at)
{
    struct sheet *sheet = sheet_of(at);
    int held = errno;
    long leaf;
    if (!sheet) return 0;
    leaf = ((VALUE *)at - sheet->place) / SLOTS;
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
    return 1;
}

static struct sheet *
sheet_guards(VALUE *place, word object, long count, int kept)
{
    struct sheet *sheet;
    long leaves = (long)(malloc_usable_size(place) / LEAF), i;
    if ((uintptr_t)place % LEAF || leaves * SLOTS < count) return NULL;
    sheet = calloc(1, sizeof(*sheet));
    if (!sheet_last) side_faulted(sheet_fault);
    sheet->place = place;
    sheet->room = leaves * SLOTS;
    sheet->object = object;
    sheet->count = count;
    sheet->state = malloc(leaves);
    memset(sheet->state, kept ? SEEN : SHUT, leaves);
    sheet->turned = malloc(leaves * sizeof(long));
    sheet->recent = malloc(RECENT * sizeof(struct recent));
    sheet_forget(sheet);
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
    free(sheet->recent);
    free(sheet);
}

static int
sheet_same(struct sheet *sheet, long leaf, long count)
{
    struct recent *recent = sheet_recent(sheet, leaf);
    const word *words;
    long held;
    if (!recent || sheet->state[leaf] == SHUT || recent->count != within(leaf, count)) return 0;
    side_list(sheet->object, &words, &held);
    return !memcmp(recent->words, words + leaf * SLOTS, recent->count * sizeof(word));
}

static void
sheet_shut(struct sheet *sheet, long count)
{
    long i, kept = 0;
    sheet->dirty = 0;
    if (sheet->used > 16) {
        sheet_guard(sheet, 0, sheet->room / SLOTS, PROT_NONE);
        for (i = 0; i < sheet->used; i++) sheet->state[sheet->turned[i]] = SHUT;
    }
    else for (i = 0; i < sheet->used; i++) {
        long leaf = sheet->turned[i];
        if (sheet_same(sheet, leaf, count)) {
            sheet->turned[kept++] = leaf;
            sheet->dirty += sheet->state[leaf] == DIRTY;
            continue;
        }
        sheet_guard(sheet, leaf, 1, PROT_NONE);
        sheet->state[leaf] = SHUT;
    }
    sheet->used = kept;
    sheet->count = count;
}

static int
sheet_waits(struct sheet *sheet)
{
    struct recent *recent;
    long i;
    for (i = 0; i < sheet->used; i++) {
        long leaf = sheet->turned[i];
        if (sheet->state[leaf] == DIRTY && (!(recent = sheet_recent(sheet, leaf)) || memcmp(recent->values, sheet->place + leaf * SLOTS, recent->count * sizeof(VALUE)))) return 1;
    }
    return 0;
}

static void
sheet_send(struct sheet *sheet, long count)
{
    word words[SLOTS];
    long i, n, first, last;
    side_list_length(sheet->object, count);
    for (i = 0; i < RECENT; i++) {
        struct recent *recent = &sheet->recent[i];
        if (recent->leaf < 0) continue;
        last = within(recent->leaf, count);
        if (recent->count > last) recent->count = last;
        if (last) continue;
        sheet_cool(sheet, recent->leaf);
        recent->leaf = -1;
    }
    for (i = 0; sheet->dirty && i < sheet->used; i++) {
        long leaf = sheet->turned[i];
        struct recent *recent = sheet_recent(sheet, leaf);
        VALUE *place = sheet->place + leaf * SLOTS;
        if (sheet->state[leaf] != DIRTY) continue;
        first = 0;
        last = within(leaf, count);
        if (recent && !memcmp(recent->values, place, recent->count * sizeof(VALUE))) first = recent->count;
        else if (recent) while (first < last && first < recent->count && recent->values[first] == place[first]) first++;
        if (recent && last <= recent->count) while (last > first && recent->values[last - 1] == place[last - 1]) last--;
        for (n = first; n < last; n++) words[n] = outward(place[n]);
        if (last > first) side_list_put(sheet->object, leaf * SLOTS + first, words + first, last - first);
        if (recent) {
            recent->count = within(leaf, count);
            if (last > first) memcpy(recent->words + first, words + first, (last - first) * sizeof(word));
            memcpy(recent->values, place, LEAF);
            continue;
        }
        if (last) sheet_note(sheet, leaf, words, last);
        else sheet_cool(sheet, leaf);
    }
    sheet->count = count;
}

static void
sheet_rest(struct sheet *sheet)
{
    long i;
    if (sheet_waits(sheet)) sheet_send(sheet, sheet->count);
    for (i = 0; i < sheet->used; i++) sheet_cool(sheet, sheet->turned[i]);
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

static struct sheet *asides;

static void
sheet_aside(struct sheet *sheet)
{
    struct sheet **place;
    for (place = &sheets; *place != sheet; place = &(*place)->next) ;
    *place = sheet->next;
    sheet->next = asides;
    asides = sheet;
}

static void
sheet_back(const VALUE *values)
{
    struct sheet **place, *sheet;
    for (place = &asides; (sheet = *place) && sheet->place != values; place = &sheet->next) ;
    if (!sheet) return;
    *place = sheet->next;
    sheet->next = sheets;
    sheets = sheet;
}

static void
release(void *place)
{
    struct sheet *sheet, **slot;
    sheet_back(place);
    sheet = sheet_of(place);
    if (sheet && sheet->place == place && spare_count < 8) {
        sheet_forget(sheet);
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
