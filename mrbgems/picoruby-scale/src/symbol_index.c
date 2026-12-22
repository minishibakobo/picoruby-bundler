#include <stdlib.h>
#include <string.h>
#include <mruby.h>
#include <mruby/internal.h>

static uint8_t symbol_index_lookup(mrb_state *mrb, const uint8_t *name, size_t len);

#define mrb_byte_hash(name, len) symbol_index_lookup(mrb, name, len)
#include "symbol.c"
#undef mrb_byte_hash

typedef struct {
  uint32_t hash;
  mrb_sym symbol;
} entry_t;

static struct {
  struct mrb_sym_hash_table *owner;
  entry_t *entries;
  size_t capacity;
  mrb_sym indexed;
} table;

static entry_t*
table_slot(mrb_state *mrb, uint32_t hash, const char *name, size_t len)
{
  size_t mask = table.capacity - 1;
  size_t i = hash & mask;
  while (table.entries[i].symbol) {
    if (table.entries[i].hash == hash && sym_check(mrb, name, len, table.entries[i].symbol)) break;
    i = (i + 1) & mask;
  }
  return &table.entries[i];
}

static void
table_grow(mrb_state *mrb, size_t capacity)
{
  entry_t *previous = table.entries;
  size_t count = table.capacity;
  entry_t *entries = (entry_t*)calloc(capacity, sizeof(entry_t));
  if (!entries) mrb_raise_nomemory(mrb);
  for (size_t j = 0; j < count; j++) {
    if (!previous[j].symbol) continue;
    size_t i = previous[j].hash & (capacity - 1);
    while (entries[i].symbol) i = (i + 1) & (capacity - 1);
    entries[i] = previous[j];
  }
  free(previous);
  table.entries = entries;
  table.capacity = capacity;
}

static void
table_catch_up(mrb_state *mrb)
{
  if (table.owner != mrb->symhash || table.indexed > mrb->symidx) {
    free(table.entries);
    memset(&table, 0, sizeof(table));
    table.owner = mrb->symhash;
  }
  while (table.indexed < mrb->symidx) {
    mrb_sym symbol = table.indexed + 1;
    if ((size_t)symbol * 2 >= table.capacity) table_grow(mrb, table.capacity ? table.capacity * 2 : 4096);
    mrb_int len;
    const char *name = mrb_sym_name_len(mrb, symbol + MRB_PRESYM_MAX, &len);
    if (name) {
      uint32_t hash = mrb_byte_hash((const uint8_t*)name, len);
      entry_t *slot = table_slot(mrb, hash, name, (size_t)len);
      slot->hash = hash;
      slot->symbol = symbol;
    }
    table.indexed = symbol;
  }
}

static uint8_t
symbol_index_lookup(mrb_state *mrb, const uint8_t *name, size_t len)
{
  uint32_t hash = mrb_byte_hash(name, (mrb_int)len);
  if (mrb->symhash) {
    table_catch_up(mrb);
    mrb->symhash->buckets[(uint8_t)hash] = table_slot(mrb, hash, (const char*)name, len)->symbol;
  }
  return (uint8_t)hash;
}

void
mrb_symbol_index_free(void)
{
  free(table.entries);
  memset(&table, 0, sizeof(table));
}
