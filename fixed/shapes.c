#include "ruby/ruby.h"
#include "ruby/st.h"

void empty_check(void) { RUBY_ASSERT(0); }

VALUE whole_truth(void) { return ((any_name(list_given)) ? Qtrue : Qfalse); }
VALUE whole_mark(void) { return ((RTEST(any_name(list_given))) ? Qtrue : Qfalse); }

void part_loaded(void)
{
    const any_code *any_held = any_look(any_place);
}

ID part_last(void)
{
    while (!(any_id = any_name(any_frame)) && (any_frame = rest_step, !any_end(any_context, any_frame)));
    return any_id;
}

void part_unset(void)
{
    any_var->any_data = 0;
    any_var->any_getter = any_get;
    any_var->any_setter = any_set;
}

VALUE whole_framed(void)
{
    rest_enter
    any_kept = (*any_body)(list_given);
    any_leave(any_context);
    return any_kept;
}

VALUE part_caught(void)
{
    VALUE any_kept = any_inner(list_given);
    if (any_state) any_jump(any_context, any_state);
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

int part_native(void)
{
    any_held = any_look(any_klass, any_id);
    return (any_held && (int)(((any_held)->any_flags & (list_mask)) >> (list_shift))) ? TRUE : FALSE;
}

bool whole_function(void) { return (any_def->any_kind == any_name && any_def->any_body.any_inner.any_place == any_given); }
VALUE whole_mark_bare(void) { return ((any_name(list_given)) ? Qtrue : Qfalse); }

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

VALUE whole_kept_marked(void)
{
    if (any_test(any_self, any_flag)) {
        return any_name(any_self);
    }
    return Qnil;
}

VALUE part_kept_bare(void)
{
    any_kept = any_name(any_self);
    if (any_test(any_self, any_flag)) {
        rest_more
    }
    return any_kept;
}

void part_flagged(void)
{
    FL_SET_RAW(any_kept, any_flag);
}

int whole_walked(void)
{
    if (any_split(any_self)) {
        return any_near(any_self, any_step, any_given);
    }
    else {
        return st_foreach(any_table(any_self), any_step, any_given);
    }
}

int whole_changed(void)
{
    if (any_split(any_self)) {
        int any_result = any_near(any_self, any_key, any_step, any_given);
        if (any_result == -1) {
            any_force(any_self);
        }
        else {
            return any_result;
        }
    }
    return st_update(any_table(any_self), any_key, any_step, any_given);
}

VALUE whole_alike(void)
{
    if (!any_near(any_one) && any_apart(any_one) && !any_near(any_two) && any_apart(any_two) && any_root(any_one) == any_root(any_two) && (((void)0), ((struct RArray *)(any_one))->as.heap.len) == (((void)0), ((struct RArray *)(any_two))->as.heap.len)) {
        return Qtrue;
    }
    return Qfalse;
}

void part_given(void)
{
    rb_yield(any_made(list_given));
}

VALUE whole_taken(void)
{
    st_data_t any_place = (st_data_t)any_key, any_kept;
    if (any_name(any_self, &any_place, &any_kept)) {
        return (VALUE)any_kept;
    }
    else {
        return Qundef;
    }
}

VALUE whole_parted(void)
{
    if (FL_TEST(any_self, any_flag)) {
        return any_name(any_self);
    }
    return Qnil;
}

void part_held(void)
{
    rb_ivar_foreach(any_own, list_given);
}

void part_removed(void)
{
    st_data_t any_key = any_id;
    if (!st_delete(any_table(any_fields), &any_key, (st_data_t *)&any_kept)) {
        any_kept = any_undef;
    }
}

VALUE like_removed(VALUE any_own, ID any_id, VALUE any_undef) { return any_undef; }

VALUE part_actual(void)
{
    VALUE any_kept = CLASS_OF(any_own);
    if (any_kept) {
        any_kept = any_real(any_kept);
    }
    return any_kept;
}

VALUE part_placed(void)
{
    const any_code *any_held = any_look(any_frame);
    VALUE any_path = any_real(any_held);
    if (RTEST(any_path)) return any_path;
}

void part_pinned(void)
{
    if (SPECIAL_CONST_P(any_own)) return;
    any_pin(any_own);
}

void part_frozen(void)
{
    any_change(any_own, RUBY_FL_FREEZE, 0);
}

VALUE whole_named(void)
{
    _Bool any_flag;
    return any_tell(any_own, &any_flag);
}

void part_hooked(void)
{
    any_var->any_data = (void *)any_place;
    rest_step
    any_var->any_marker = any_mark;
}

void part_reached(void)
{
    if (any_place) rb_gc_mark_maybe(*any_place);
}

VALUE part_forced(void)
{
    return any_yield(any_context, any_handler(any_context), 1, &any_args,
                     0, 0, NULL, FALSE, TRUE);
}

void part_shared(void)
{
    any_store(&RBASIC(any_own)->flags, RBASIC(any_own)->flags | FL_SHAREABLE, list_way);
}

void part_hidden(void)
{
    rb_obj_hide(any_kept);
}

void part_put(void)
{
    FL_SET_RAW(any_self, rest_flag);
}

VALUE part_again(void)
{
    any_kept = rb_obj_alloc(rb_obj_class(any_self));
}

VALUE part_fresh(void)
{
    struct any_kind *(any_object) = (struct any_kind *)any_fresh(list_context, (any_class), (any_type), sizeof(struct any_kind));
}

VALUE whole_started(void)
{
    VALUE any_kept = rb_obj_alloc(any_class);
    any_start(any_kept, list_given);
    return any_kept;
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

static void
part_lock(VALUE any_own)
{
    if (RB_FL_TEST(any_own, rest_flag)) { rb_raise(list_told); }
    RB_FL_SET(any_own, rest_flag);
}

static void
part_alloc(void)
{
    any_made = (*any_make)(any_klass);
}

VALUE like_sent(VALUE any_own, ID any_name, int any_count, const VALUE *any_list, rb_block_call_func_t any_body, int any_least, int any_most, VALUE any_kept) { return any_kept; }
VALUE like_counted(rb_block_call_func_t any_body, VALUE any_kept, int any_least, int any_most) { return any_kept; }
