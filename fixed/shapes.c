#include "ruby/ruby.h"
#include "ruby/st.h"

void empty_check(void) { RUBY_ASSERT(0); }

void part_loaded(void)
{
    const any_code *any_held = any_look(any_place);
}

VALUE whole_framed(void)
{
    rest_enter
    any_kept = (*any_body)(list_given);
    any_leave(any_context);
    return any_kept;
}

void part_indexed(void)
{
    any_sort any_opt = {
        .any_type = any_given,
        .any_index = any_number,
    };
    any_enter(any_klass, any_id, any_constant, &any_opt, any_open);
}

void part_flagged(void)
{
    FL_SET_RAW(any_kept, any_flag);
}

void part_hidden(void)
{
    rb_obj_hide(any_kept);
}

void part_put(void)
{
    FL_SET_RAW(any_self, rest_flag);
}

VALUE part_fresh(void)
{
    struct any_kind *(any_object) = (struct any_kind *)any_fresh(list_context, (any_class), (any_type), sizeof(struct any_kind));
}

VALUE whole_copy(void)
{
    VALUE any_kept = any_make(list_given);
    return any_name(any_kept, any_from);
}

static void
part_alloc(void)
{
    any_made = (*any_make)(any_klass);
}

