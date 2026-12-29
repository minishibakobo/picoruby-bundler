#include <ruby.h>
#include <ruby/memory_view.h>

/* The class keeps the address of the entry that its extension registered. */
static ID
entry_name(void)
{
  return rb_intern("__memory_view_entry__");
}

static const rb_memory_view_entry_t *
entry_of(VALUE object)
{
  for (VALUE klass = rb_obj_class(object); !NIL_P(klass) && klass != rb_cObject; klass = rb_class_superclass(klass)) {
    VALUE address = rb_attr_get(klass, entry_name());
    if (!NIL_P(address)) return (const rb_memory_view_entry_t *)(uintptr_t)rb_num2ull(address);
  }
  return NULL;
}

bool
(rb_memory_view_register)(VALUE klass, const rb_memory_view_entry_t *entry)
{
  Check_Type(klass, T_CLASS);
  if (!NIL_P(rb_attr_get(klass, entry_name()))) return false;
  rb_ivar_set(klass, entry_name(), rb_ull2inum((unsigned long long)(uintptr_t)entry));
  return true;
}

bool
(rb_memory_view_available_p)(VALUE object)
{
  const rb_memory_view_entry_t *entry = entry_of(object);
  return entry && entry->available_p_func(object);
}

bool
(rb_memory_view_get)(VALUE object, rb_memory_view_t *view, int flags)
{
  const rb_memory_view_entry_t *entry = entry_of(object);
  if (!entry || !entry->available_p_func(object) || !entry->get_func(object, view, flags)) return false;
  view->_memory_view_entry = entry;
  rb_gc_register_address(&view->obj);
  return true;
}

bool
(rb_memory_view_release)(rb_memory_view_t *view)
{
  const rb_memory_view_entry_t *entry = view->_memory_view_entry;
  if (!entry || (entry->release_func && !entry->release_func(view->obj, view))) return false;
  rb_gc_unregister_address(&view->obj);
  view->obj = Qnil;
  xfree((void *)view->item_desc.components);
  view->item_desc.components = NULL;
  return true;
}

bool
(rb_memory_view_init_as_byte_array)(rb_memory_view_t *view, VALUE object, void *data, const ssize_t length, const bool readonly)
{
  *view = (rb_memory_view_t){ .obj = object, .data = data, .byte_size = length, .readonly = readonly, .item_size = 1, .ndim = 1 };
  return true;
}
