#include "ruby/ruby.h"
#include "ruby/st.h"

void empty_check(void) { RUBY_ASSERT(0); }

VALUE whole_truth(void) { return ((any_name(list_given)) ? Qtrue : Qfalse); }
VALUE whole_mark(void) { return ((RTEST(any_name(list_given))) ? Qtrue : Qfalse); }

VALUE part_required(void)
{
    int any_kept = any_inner(any_context, any_asked, list_given);
    if (any_kept > any_tag) {
        rest_jump
    }
    if (any_kept < 0) {
        rest_failure
    }
    return ((any_kept) ? Qtrue : Qfalse);
}

int part_native(void)
{
    any_held = any_look(any_klass, any_id);
    return (any_held && (int)(((any_held)->any_flags & (list_mask)) >> (list_shift))) ? TRUE : FALSE;
}

bool whole_function(void) { return (any_def->any_kind == any_name && any_def->any_body.any_inner.any_place == any_given); }

VALUE whole_count_int(void) { return INT2FIX(any_name(any_self)); }
VALUE whole_count_long(void) { return LONG2NUM(any_name(any_self)); }
VALUE whole_count_fix(void) { return LONG2FIX(any_name(any_self)); }
VALUE whole_count_size(void) { return SIZET2NUM(any_name(any_self)); }

VALUE part_out(void) { if (any_name(list_given)) { return (VALUE)any_kept; } }

VALUE part_absence(void)
{
    any_kept = any_name(list_given);
    if (!RB_UNDEF_P(any_kept)) {
        rest_more
        return any_kept;
    }
    else {
        if (rb_block_given_p()) {
            return rb_yield(any_key);
        }
        else {
            return Qnil;
        }
    }
}

int whole_each(void) { rb_yield(rb_assoc_new(any_key, any_value)); return ST_CONTINUE; }

int whole_away(void)
{
    if (RTEST(rb_yield_values(2, any_key, any_value))) {
        rest_more
        return ST_DELETE;
    }
    return ST_CONTINUE;
}

VALUE part_place(void)
{
    int any_place = any_find(any_self, any_word);
    if (any_place != -1) {
        return any_name(any_self, any_place);
    }
}

VALUE whole_copy(void)
{
    VALUE any_kept = any_make(list_given);
    return any_name(any_kept, any_from);
}

VALUE part_sought(void)
{
    VALUE any_kept = any_name(list_given);
    if (!RB_UNDEF_P(any_kept)) {
        return any_kept;
    }
    return any_miss(list_rest);
}
