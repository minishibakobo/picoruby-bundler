#include "cruby.h"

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

static const struct st_hash_type numbers = { number_compare, number_hash };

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

st_table *st_init_numtable_with_size(st_index_t size) { return st_init_table_with_size(&numbers, size); }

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

