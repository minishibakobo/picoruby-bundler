#include <ruby.h>
#include <ruby/memory_view.h>

static ID
entry_name(void)
{
  return rb_intern("__memory_view_entry__");
}

bool
(rb_memory_view_register)(VALUE klass, const rb_memory_view_entry_t *entry)
{
  Check_Type(klass, T_CLASS);
  if (!NIL_P(rb_attr_get(klass, entry_name()))) return false;
  rb_ivar_set(klass, entry_name(), rb_ull2inum((unsigned long long)(uintptr_t)entry));
  return true;
}

