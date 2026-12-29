#include <ruby.h>
#include <ruby/debug.h>

struct rb_debug_inspector_struct {
  VALUE locations;
  VALUE bindings;
};

struct rb_trace_arg_struct {
  VALUE exception;
};

typedef struct {
  rb_event_flag_t events;
  void (*function)(VALUE, void *);
  void *data;
  bool enabled;
} trace_point_t;

static const rb_data_type_t trace_point_type = { "trace point", { NULL, RUBY_DEFAULT_FREE } };
static struct rb_trace_arg_struct *current;

static VALUE
helper(const char *name, int argc, const VALUE *argv)
{
  return rb_funcallv(rb_const_get(rb_cObject, rb_intern("CRubyApi")), rb_intern(name), argc, argv);
}

/* Frames */
VALUE
(rb_debug_inspector_open)(rb_debug_inspector_func_t function, void *data)
{
  VALUE frames = helper("frames", 0, NULL);
  rb_debug_inspector_t inspector = { rb_ary_entry(frames, 0), rb_ary_entry(frames, 1) };
  VALUE result = function(&inspector, data);
  RB_GC_GUARD(frames);
  return result;
}

VALUE (rb_debug_inspector_backtrace_locations)(const rb_debug_inspector_t *inspector) { return inspector->locations; }

VALUE
(rb_debug_inspector_frame_binding_get)(const rb_debug_inspector_t *inspector, rb_len_t index)
{
  if (index < 0 || index >= RARRAY_LEN(inspector->bindings)) rb_raise(rb_eArgError, "no such frame");
  return rb_ary_entry(inspector->bindings, index);
}

VALUE
(rb_debug_inspector_frame_self_get)(const rb_debug_inspector_t *inspector, rb_len_t index)
{
  VALUE binding = rb_debug_inspector_frame_binding_get(inspector, index);
  return NIL_P(binding) ? Qnil : rb_funcall(binding, rb_intern("receiver"), 0);
}

/* Events. A trace point of PicoRuby sees the exceptions that raise raises. */
VALUE
(rb_tracepoint_new)(VALUE thread, rb_event_flag_t events, void (*function)(VALUE, void *), void *data)
{
  if (events != RUBY_EVENT_RAISE) rb_raise(rb_eNotImpError, "PicoRuby has trace points for RUBY_EVENT_RAISE only");
  trace_point_t *point;
  VALUE object = TypedData_Make_Struct(rb_cObject, trace_point_t, &trace_point_type, point);
  *point = (trace_point_t){ events, function, data, false };
  return object;
}

static trace_point_t *
trace_point(VALUE object)
{
  return rb_check_typeddata(object, &trace_point_type);
}

static VALUE
raised(RB_BLOCK_CALL_FUNC_ARGLIST(exception, object))
{
  struct rb_trace_arg_struct argument = { exception }, *outer = current;
  trace_point_t *point = trace_point(object);
  current = &argument;
  point->function(object, point->data);
  current = outer;
  return Qnil;
}

VALUE
(rb_tracepoint_enable)(VALUE object)
{
  trace_point_t *point = trace_point(object);
  if (!point->enabled) rb_block_call(rb_const_get(rb_cObject, rb_intern("CRubyApi")), rb_intern("on_raise"), 1, &object, raised, object);
  point->enabled = true;
  return Qundef;
}

VALUE
(rb_tracepoint_disable)(VALUE object)
{
  helper("off_raise", 1, &object);
  trace_point(object)->enabled = false;
  return Qundef;
}

VALUE (rb_tracepoint_enabled_p)(VALUE object) { return trace_point(object)->enabled ? Qtrue : Qfalse; }

rb_trace_arg_t *
(rb_tracearg_from_tracepoint)(VALUE object)
{
  if (!current) rb_raise(rb_eRuntimeError, "access from outside");
  return current;
}

rb_event_flag_t (rb_tracearg_event_flag)(rb_trace_arg_t *argument) { return RUBY_EVENT_RAISE; }
VALUE (rb_tracearg_event)(rb_trace_arg_t *argument) { return ID2SYM(rb_intern("raise")); }
VALUE (rb_tracearg_raised_exception)(rb_trace_arg_t *argument) { return argument->exception; }
