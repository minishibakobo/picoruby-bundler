#include <ruby.h>
#include <lean/lean.h>

extern lean_object *rule_start(lean_object *, lean_object *);
extern lean_object *initialize_Start(uint8_t);
extern void lean_initialize_runtime_module(void);

static lean_object *
given(VALUE text)
{
    StringValue(text);
    return lean_mk_string_from_bytes(RSTRING_PTR(text), RSTRING_LEN(text));
}

static VALUE
rule(VALUE self, VALUE prelude, VALUE tree)
{
    lean_object *made = rule_start(given(prelude), given(tree));
    VALUE text = rb_utf8_str_new(lean_string_cstr(made), lean_string_size(made) - 1);
    lean_dec(made);
    return text;
}

void
Init_rules(void)
{
    lean_object *result;
    lean_initialize_runtime_module();
    result = initialize_Start(1);
    if (!lean_io_result_is_ok(result)) rb_raise(rb_eRuntimeError, "the rules do not start");
    lean_dec_ref(result);
    lean_io_mark_end_initialization();
    rb_define_singleton_method(rb_define_module("Rules"), "rule_start", rule, 2);
}
