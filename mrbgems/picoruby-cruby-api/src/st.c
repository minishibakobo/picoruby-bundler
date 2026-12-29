#include "cruby.h"

/* The tables of ruby/st.h: buckets in table->entries, and the entries in the order they were added, which st_foreach keeps. */
typedef struct entry {
  st_data_t key, record;
  st_index_t hash;
  struct entry *next, *before, *after;
} entry_t;

typedef struct {
  entry_t **buckets;
  size_t size;
  entry_t *first, *last;
} store_t;

static store_t *
store_of(const st_table *table)
{
  return (store_t *)table->entries;
}

static int
number_compare(st_data_t left, st_data_t right)
{
  return left != right;
}

static st_index_t
number_hash(st_data_t key)
{
  return (st_index_t)key;
}

static int
string_compare(st_data_t left, st_data_t right)
{
  return strcmp((const char *)left, (const char *)right);
}

static st_index_t
string_hash(st_data_t key)
{
  return st_hash((const void *)key, strlen((const char *)key), 0);
}

static int
case_compare(st_data_t left, st_data_t right)
{
  return st_locale_insensitive_strcasecmp((const char *)left, (const char *)right);
}

static st_index_t
case_hash(st_data_t key)
{
  st_index_t hash = 5381;
  for (const char *text = (const char *)key; *text; text++) hash = hash * 33 + (st_index_t)(unsigned char)(*text >= 'A' && *text <= 'Z' ? *text + 32 : *text);
  return hash;
}

static const struct st_hash_type numbers = { number_compare, number_hash };
static const struct st_hash_type strings = { string_compare, string_hash };
static const struct st_hash_type cases = { case_compare, case_hash };

st_index_t
st_hash(const void *bytes, size_t length, st_index_t start)
{
  st_index_t hash = start ^ (st_index_t)14695981039346656037ull;
  for (size_t i = 0; i < length; i++) hash = (hash ^ ((const unsigned char *)bytes)[i]) * (st_index_t)1099511628211ull;
  return hash;
}

int
st_numcmp(st_data_t left, st_data_t right)
{
  return number_compare(left, right);
}

st_index_t
st_numhash(st_data_t key)
{
  return number_hash(key);
}

st_table *
st_init_table_with_size(const struct st_hash_type *type, st_index_t size)
{
  st_table *table = ruby_xcalloc(1, sizeof(st_table));
  store_t *store = ruby_xcalloc(1, sizeof(store_t));
  store->size = size > 8 ? size : 8;
  store->buckets = ruby_xcalloc(store->size, sizeof(entry_t *));
  table->type = type;
  table->entries = (st_table_entry *)store;
  return table;
}

st_table *st_init_table(const struct st_hash_type *type) { return st_init_table_with_size(type, 0); }
st_table *st_init_numtable(void) { return st_init_table_with_size(&numbers, 0); }
st_table *st_init_numtable_with_size(st_index_t size) { return st_init_table_with_size(&numbers, size); }
st_table *st_init_strtable(void) { return st_init_table_with_size(&strings, 0); }
st_table *st_init_strtable_with_size(st_index_t size) { return st_init_table_with_size(&strings, size); }
st_table *st_init_strcasetable(void) { return st_init_table_with_size(&cases, 0); }
st_table *st_init_strcasetable_with_size(st_index_t size) { return st_init_table_with_size(&cases, size); }

static entry_t **
bucket_of(store_t *store, st_index_t hash)
{
  return &store->buckets[((uint64_t)hash * 0x9e3779b97f4a7c15u >> 32) % store->size];
}

static entry_t *
find(st_table *table, st_data_t key, st_index_t hash)
{
  entry_t *entry = *bucket_of(store_of(table), hash);
  while (entry && (entry->hash != hash || (entry->key != key && table->type->compare(entry->key, key) != 0))) entry = entry->next;
  return entry;
}

static void
grow(store_t *store)
{
  free(store->buckets);
  store->size *= 2;
  store->buckets = ruby_xcalloc(store->size, sizeof(entry_t *));
  for (entry_t *entry = store->first; entry; entry = entry->after) {
    entry_t **bucket = bucket_of(store, entry->hash);
    entry->next = *bucket;
    *bucket = entry;
  }
}

static void
add(st_table *table, st_data_t key, st_data_t value, st_index_t hash)
{
  store_t *store = store_of(table);
  entry_t *entry = ruby_xmalloc(sizeof(entry_t));
  if (table->num_entries >= store->size) grow(store);
  entry_t **bucket = bucket_of(store, hash);
  *entry = (entry_t){ key, value, hash, *bucket, store->last, NULL };
  *bucket = entry;
  if (store->last) store->last->after = entry;
  else store->first = entry;
  store->last = entry;
  table->num_entries++;
}

static void
discard(st_table *table, entry_t *entry)
{
  store_t *store = store_of(table);
  entry_t **slot = bucket_of(store, entry->hash);
  while (*slot != entry) slot = &(*slot)->next;
  *slot = entry->next;
  if (entry->before) entry->before->after = entry->after;
  else store->first = entry->after;
  if (entry->after) entry->after->before = entry->before;
  else store->last = entry->before;
  free(entry);
  table->num_entries--;
}

int
(st_insert)(st_table *table, st_data_t key, st_data_t value)
{
  st_index_t hash = table->type->hash(key);
  entry_t *entry = find(table, key, hash);
  if (!entry) {
    add(table, key, value, hash);
    return 0;
  }
  entry->record = value;
  return 1;
}

int
st_insert2(st_table *table, st_data_t key, st_data_t value, st_data_t (*function)(st_data_t))
{
  st_index_t hash = table->type->hash(key);
  entry_t *entry = find(table, key, hash);
  if (!entry) {
    add(table, function(key), value, hash);
    return 0;
  }
  entry->record = value;
  return 1;
}

void
st_add_direct(st_table *table, st_data_t key, st_data_t value)
{
  add(table, key, value, table->type->hash(key));
}

int
(st_lookup)(st_table *table, st_data_t key, st_data_t *value)
{
  entry_t *entry = find(table, key, table->type->hash(key));
  if (entry && value) *value = entry->record;
  return entry != NULL;
}

int
(st_is_member)(st_table *table, st_data_t key)
{
  return find(table, key, table->type->hash(key)) != NULL;
}

int
st_get_key(st_table *table, st_data_t key, st_data_t *result)
{
  entry_t *entry = find(table, key, table->type->hash(key));
  if (entry && result) *result = entry->key;
  return entry != NULL;
}

int
st_delete(st_table *table, st_data_t *key, st_data_t *value)
{
  entry_t *entry = find(table, *key, table->type->hash(*key));
  if (!entry) {
    if (value) *value = 0;
    return 0;
  }
  *key = entry->key;
  if (value) *value = entry->record;
  discard(table, entry);
  return 1;
}

int
st_shift(st_table *table, st_data_t *key, st_data_t *value)
{
  entry_t *entry = store_of(table)->first;
  if (!entry) return 0;
  *key = entry->key;
  if (value) *value = entry->record;
  discard(table, entry);
  return 1;
}

int
(st_update)(st_table *table, st_data_t key, st_update_callback_func *function, st_data_t argument)
{
  st_index_t hash = table->type->hash(key);
  entry_t *entry = find(table, key, hash);
  int existing = entry != NULL;
  st_data_t value = existing ? entry->record : 0;
  if (existing) key = entry->key;
  int result = function(&key, &value, argument, existing);
  if (result == ST_DELETE && existing) discard(table, entry);
  if (result != ST_CONTINUE) return existing;
  if (!existing) {
    add(table, key, value, hash);
    return existing;
  }
  entry->key = key;
  entry->record = value;
  return existing;
}

int
(st_foreach)(st_table *table, st_foreach_callback_func *function, st_data_t argument)
{
  for (entry_t *entry = store_of(table)->first, *after; entry; entry = after) {
    int result = function(entry->key, entry->record, argument);
    after = entry->after;
    if (result == ST_STOP) break;
    if (result == ST_DELETE) discard(table, entry);
  }
  return 0;
}

int
st_foreach_check(st_table *table, st_foreach_check_callback_func *function, st_data_t argument, st_data_t never)
{
  for (entry_t *entry = store_of(table)->first, *after; entry; entry = after) {
    int result = function(entry->key, entry->record, argument, 0);
    after = entry->after;
    if (result == ST_STOP) break;
    if (result == ST_DELETE) discard(table, entry);
  }
  return 0;
}

void
st_foreach_safe(st_table *table, st_foreach_callback_func *function, st_data_t argument)
{
  st_foreach(table, function, argument);
}

st_index_t
st_keys(st_table *table, st_data_t *keys, st_index_t size)
{
  st_index_t count = 0;
  for (entry_t *entry = store_of(table)->first; entry && count < size; entry = entry->after) keys[count++] = entry->key;
  return count;
}

st_index_t
st_values(st_table *table, st_data_t *values, st_index_t size)
{
  st_index_t count = 0;
  for (entry_t *entry = store_of(table)->first; entry && count < size; entry = entry->after) values[count++] = entry->record;
  return count;
}

void
st_clear(st_table *table)
{
  while (store_of(table)->first) discard(table, store_of(table)->first);
}

void
st_free_table(st_table *table)
{
  st_clear(table);
  free(store_of(table)->buckets);
  free(store_of(table));
  free(table);
}

st_table *
st_copy(st_table *table)
{
  st_table *copy = st_init_table_with_size(table->type, table->num_entries);
  for (entry_t *entry = store_of(table)->first; entry; entry = entry->after) add(copy, entry->key, entry->record, entry->hash);
  return copy;
}

size_t
st_memsize(const st_table *table)
{
  return sizeof(st_table) + sizeof(store_t) + store_of(table)->size * sizeof(entry_t *) + table->num_entries * sizeof(entry_t);
}

int
st_locale_insensitive_strncasecmp(const char *left, const char *right, size_t length)
{
  for (size_t i = 0; i < length; i++) {
    int a = (unsigned char)left[i], b = (unsigned char)right[i];
    if (a >= 'A' && a <= 'Z') a += 32;
    if (b >= 'A' && b <= 'Z') b += 32;
    if (a != b || !a) return a < b ? -1 : a > b;
  }
  return 0;
}

int
st_locale_insensitive_strcasecmp(const char *left, const char *right)
{
  return st_locale_insensitive_strncasecmp(left, right, SIZE_MAX);
}
