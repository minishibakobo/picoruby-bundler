#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/data.h>
#include <mruby/string.h>
#include <mruby/variable.h>
#include <string.h>
#include <yaml.h>

typedef struct {
  yaml_parser_t parser;
  mrb_state *mrb;
  mrb_value source;
} psych_reader;

static void
reader_free(mrb_state *mrb, void *p)
{
  yaml_parser_delete(&((psych_reader *)p)->parser);
  mrb_free(mrb, p);
}

static const mrb_data_type reader_type = { "Psych/parser", reader_free };

static void
writer_free(mrb_state *mrb, void *p)
{
  yaml_emitter_delete((yaml_emitter_t *)p);
  mrb_free(mrb, p);
}

static const mrb_data_type writer_type = { "Psych/emitter", writer_free };

static mrb_value
text_or_nil(mrb_state *mrb, const yaml_char_t *s)
{
  return s ? mrb_str_new_cstr(mrb, (const char *)s) : mrb_nil_value();
}

static int
read_io(void *data, unsigned char *buffer, size_t size, size_t *read)
{
  psych_reader *r = (psych_reader *)data;
  mrb_value part = mrb_funcall(r->mrb, r->source, "read", 1, mrb_int_value(r->mrb, (mrb_int)size));
  *read = 0;
  if (mrb_string_p(part)) {
    size_t n = (size_t)RSTRING_LEN(part);
    if (n > size) return 0;
    memcpy(buffer, RSTRING_PTR(part), n);
    *read = n;
  }
  return 1;
}

static mrb_value
parser_open(mrb_state *mrb, mrb_value self)
{
  mrb_value source = mrb_get_arg1(mrb);
  psych_reader *r = (psych_reader *)DATA_PTR(self);
  if (r) {
    yaml_parser_delete(&r->parser);
  } else {
    r = (psych_reader *)mrb_calloc(mrb, 1, sizeof(psych_reader));
  }
  yaml_parser_initialize(&r->parser);
  mrb_data_init(self, r, &reader_type);
  r->mrb = mrb;
  if (mrb_string_p(source)) {
    source = mrb_str_new(mrb, RSTRING_PTR(source), RSTRING_LEN(source));
    yaml_parser_set_encoding(&r->parser, YAML_UTF8_ENCODING);
    yaml_parser_set_input_string(&r->parser, (const unsigned char *)RSTRING_PTR(source), (size_t)RSTRING_LEN(source));
  } else {
    yaml_parser_set_input(&r->parser, read_io, r);
  }
  r->source = source;
  mrb_iv_set(mrb, self, mrb_intern_lit(mrb, "@__source"), source);
  return self;
}

static mrb_value
flag(int on)
{
  return mrb_bool_value(on != 0);
}

static mrb_value
number(mrb_state *mrb, size_t n)
{
  return mrb_int_value(mrb, (mrb_int)n);
}

static mrb_value
parser_event(mrb_state *mrb, mrb_value self)
{
  psych_reader *r = (psych_reader *)mrb_data_get_ptr(mrb, self, &reader_type);
  yaml_parser_t *p = &r->parser;
  yaml_event_t event;
  mrb_value args[6];
  mrb_int n = 0;
  const char *name = "empty";

  if (p->error || !yaml_parser_parse(p, &event)) {
    if (p->error == YAML_MEMORY_ERROR) mrb_raise(mrb, mrb_exc_get_id(mrb, mrb_intern_lit(mrb, "NoMemoryError")), "libyaml");
    args[0] = number(mrb, p->context_mark.line + 1);
    args[1] = number(mrb, p->context_mark.column + 1);
    args[2] = number(mrb, p->problem_offset);
    args[3] = text_or_nil(mrb, (const yaml_char_t *)p->problem);
    args[4] = text_or_nil(mrb, (const yaml_char_t *)p->context);
    return mrb_assoc_new(mrb, mrb_symbol_value(mrb_intern_lit(mrb, "error")), mrb_ary_new_from_values(mrb, 5, args));
  }
  switch (event.type) {
  case YAML_STREAM_START_EVENT:
    name = "start_stream";
    args[n++] = mrb_fixnum_value(event.data.stream_start.encoding);
    break;
  case YAML_STREAM_END_EVENT:
    name = "end_stream";
    break;
  case YAML_DOCUMENT_START_EVENT: {
    yaml_version_directive_t *version = event.data.document_start.version_directive;
    yaml_tag_directive_t *tag = event.data.document_start.tag_directives.start;
    name = "start_document";
    args[0] = mrb_ary_new(mrb);
    if (version) {
      mrb_ary_push(mrb, args[0], mrb_fixnum_value(version->major));
      mrb_ary_push(mrb, args[0], mrb_fixnum_value(version->minor));
    }
    args[1] = mrb_ary_new(mrb);
    for (; tag && tag != event.data.document_start.tag_directives.end; tag++) {
      mrb_value handle = text_or_nil(mrb, tag->handle);
      mrb_ary_push(mrb, args[1], mrb_assoc_new(mrb, handle, text_or_nil(mrb, tag->prefix)));
    }
    args[2] = flag(event.data.document_start.implicit == 1);
    n = 3;
    break;
  }
  case YAML_DOCUMENT_END_EVENT:
    name = "end_document";
    args[n++] = flag(event.data.document_end.implicit == 1);
    break;
  case YAML_ALIAS_EVENT:
    name = "alias";
    args[n++] = text_or_nil(mrb, event.data.alias.anchor);
    break;
  case YAML_SCALAR_EVENT:
    name = "scalar";
    args[n++] = mrb_str_new(mrb, (const char *)event.data.scalar.value, (mrb_int)event.data.scalar.length);
    args[n++] = text_or_nil(mrb, event.data.scalar.anchor);
    args[n++] = text_or_nil(mrb, event.data.scalar.tag);
    args[n++] = flag(event.data.scalar.plain_implicit);
    args[n++] = flag(event.data.scalar.quoted_implicit);
    args[n++] = mrb_fixnum_value(event.data.scalar.style);
    break;
  case YAML_SEQUENCE_START_EVENT:
    name = "start_sequence";
    args[n++] = text_or_nil(mrb, event.data.sequence_start.anchor);
    args[n++] = text_or_nil(mrb, event.data.sequence_start.tag);
    args[n++] = flag(event.data.sequence_start.implicit);
    args[n++] = mrb_fixnum_value(event.data.sequence_start.style);
    break;
  case YAML_SEQUENCE_END_EVENT:
    name = "end_sequence";
    break;
  case YAML_MAPPING_START_EVENT:
    name = "start_mapping";
    args[n++] = text_or_nil(mrb, event.data.mapping_start.anchor);
    args[n++] = text_or_nil(mrb, event.data.mapping_start.tag);
    args[n++] = flag(event.data.mapping_start.implicit);
    args[n++] = mrb_fixnum_value(event.data.mapping_start.style);
    break;
  case YAML_MAPPING_END_EVENT:
    name = "end_mapping";
    break;
  case YAML_NO_EVENT:
    break;
  }
  mrb_value all[3], place[4];
  place[0] = number(mrb, event.start_mark.line);
  place[1] = number(mrb, event.start_mark.column);
  place[2] = number(mrb, event.end_mark.line);
  place[3] = number(mrb, event.end_mark.column);
  yaml_event_delete(&event);
  all[0] = mrb_symbol_value(mrb_intern_cstr(mrb, name));
  all[1] = mrb_ary_new_from_values(mrb, n, args);
  all[2] = mrb_ary_new_from_values(mrb, 4, place);
  return mrb_ary_new_from_values(mrb, 3, all);
}

static mrb_value
parser_mark(mrb_state *mrb, mrb_value self)
{
  psych_reader *r = (psych_reader *)DATA_PTR(self);
  mrb_value at[3];
  at[0] = number(mrb, r ? r->parser.mark.index : 0);
  at[1] = number(mrb, r ? r->parser.mark.line : 0);
  at[2] = number(mrb, r ? r->parser.mark.column : 0);
  return mrb_ary_new_from_values(mrb, 3, at);
}

typedef struct {
  yaml_emitter_t emitter;
  mrb_state *mrb;
  mrb_value io;
} psych_writer;

static int
write_out(void *data, unsigned char *buffer, size_t size)
{
  psych_writer *w = (psych_writer *)data;
  mrb_funcall(w->mrb, w->io, "write", 1, mrb_str_new(w->mrb, (const char *)buffer, (mrb_int)size));
  return 1;
}

static psych_writer *
writer(mrb_state *mrb, mrb_value self)
{
  return (psych_writer *)mrb_data_get_ptr(mrb, self, &writer_type);
}

static mrb_value
emitter_init(mrb_state *mrb, mrb_value self)
{
  mrb_value io, options = mrb_nil_value();
  mrb_get_args(mrb, "o|o", &io, &options);
  psych_writer *w = (psych_writer *)mrb_calloc(mrb, 1, sizeof(psych_writer));
  yaml_emitter_initialize(&w->emitter);
  yaml_emitter_set_unicode(&w->emitter, 1);
  yaml_emitter_set_indent(&w->emitter, 2);
  mrb_data_init(self, w, &writer_type);
  w->mrb = mrb;
  w->io = io;
  mrb_iv_set(mrb, self, mrb_intern_lit(mrb, "@__io"), io);
  if (!mrb_nil_p(options)) {
    yaml_emitter_set_width(&w->emitter, (int)mrb_as_int(mrb, mrb_funcall(mrb, options, "line_width", 0)));
    yaml_emitter_set_indent(&w->emitter, (int)mrb_as_int(mrb, mrb_funcall(mrb, options, "indentation", 0)));
    yaml_emitter_set_canonical(&w->emitter, mrb_true_p(mrb_funcall(mrb, options, "canonical", 0)));
  }
  yaml_emitter_set_output(&w->emitter, write_out, w);
  return self;
}

static mrb_value
emit(mrb_state *mrb, mrb_value self, yaml_event_t *event, int made)
{
  psych_writer *w = writer(mrb, self);
  if (!made) mrb_raise(mrb, E_RUNTIME_ERROR, "failed to initialize event");
  if (!yaml_emitter_emit(&w->emitter, event)) mrb_raise(mrb, E_RUNTIME_ERROR, w->emitter.problem);
  return self;
}

static yaml_char_t *
chars(mrb_state *mrb, mrb_value s)
{
  return mrb_nil_p(s) ? NULL : (yaml_char_t *)mrb_string_value_cstr(mrb, &s);
}

static mrb_value
emitter_start_stream(mrb_state *mrb, mrb_value self)
{
  mrb_int encoding;
  yaml_event_t event;
  mrb_get_args(mrb, "i", &encoding);
  return emit(mrb, self, &event, yaml_stream_start_event_initialize(&event, (yaml_encoding_t)encoding));
}

static mrb_value
emitter_end_stream(mrb_state *mrb, mrb_value self)
{
  yaml_event_t event;
  return emit(mrb, self, &event, yaml_stream_end_event_initialize(&event));
}

static mrb_value
emitter_start_document(mrb_state *mrb, mrb_value self)
{
  mrb_value version, tags, implicit;
  yaml_event_t event;
  yaml_version_directive_t number;
  mrb_get_args(mrb, "Aoo", &version, &tags, &implicit);
  mrb_int count = mrb_array_p(tags) ? RARRAY_LEN(tags) : 0;
  if (RARRAY_LEN(version) > 0) {
    number.major = (int)mrb_as_int(mrb, mrb_ary_ref(mrb, version, 0));
    number.minor = (int)mrb_as_int(mrb, mrb_ary_ref(mrb, version, 1));
  }
  mrb_value place = mrb_str_new_capa(mrb, (count + 1) * sizeof(yaml_tag_directive_t));
  yaml_tag_directive_t *all = (yaml_tag_directive_t *)RSTRING_PTR(place);
  for (mrb_int i = 0; i < count; i++) {
    mrb_value pair = mrb_ary_ref(mrb, tags, i);
    if (!mrb_array_p(pair)) mrb_raise(mrb, E_TYPE_ERROR, "wrong argument type (expected Array)");
    if (RARRAY_LEN(pair) < 2) mrb_raise(mrb, E_RUNTIME_ERROR, "tag tuple must be of length 2");
    all[i].handle = chars(mrb, mrb_ary_ref(mrb, pair, 0));
    all[i].prefix = chars(mrb, mrb_ary_ref(mrb, pair, 1));
  }
  return emit(mrb, self, &event, yaml_document_start_event_initialize(&event,
              RARRAY_LEN(version) > 0 ? &number : NULL, count ? all : NULL, count ? all + count : NULL,
              !mrb_false_p(implicit)));
}

static mrb_value
emitter_end_document(mrb_state *mrb, mrb_value self)
{
  yaml_event_t event;
  return emit(mrb, self, &event, yaml_document_end_event_initialize(&event, !mrb_false_p(mrb_get_arg1(mrb))));
}

static mrb_value
emitter_scalar(mrb_state *mrb, mrb_value self)
{
  mrb_value value, anchor, tag, plain, quoted;
  mrb_int style;
  yaml_event_t event;
  mrb_get_args(mrb, "Sooooi", &value, &anchor, &tag, &plain, &quoted, &style);
  return emit(mrb, self, &event, yaml_scalar_event_initialize(&event, chars(mrb, anchor), chars(mrb, tag),
              (yaml_char_t *)RSTRING_PTR(value), (int)RSTRING_LEN(value),
              !mrb_false_p(plain), !mrb_false_p(quoted), (yaml_scalar_style_t)style));
}

static mrb_value
emitter_start_sequence(mrb_state *mrb, mrb_value self)
{
  mrb_value anchor, tag, implicit;
  mrb_int style;
  yaml_event_t event;
  mrb_get_args(mrb, "oooi", &anchor, &tag, &implicit, &style);
  return emit(mrb, self, &event, yaml_sequence_start_event_initialize(&event, chars(mrb, anchor), chars(mrb, tag),
              !mrb_false_p(implicit), (yaml_sequence_style_t)style));
}

static mrb_value
emitter_end_sequence(mrb_state *mrb, mrb_value self)
{
  yaml_event_t event;
  return emit(mrb, self, &event, yaml_sequence_end_event_initialize(&event));
}

static mrb_value
emitter_start_mapping(mrb_state *mrb, mrb_value self)
{
  mrb_value anchor, tag, implicit;
  mrb_int style;
  yaml_event_t event;
  mrb_get_args(mrb, "oooi", &anchor, &tag, &implicit, &style);
  return emit(mrb, self, &event, yaml_mapping_start_event_initialize(&event, chars(mrb, anchor), chars(mrb, tag),
              !mrb_false_p(implicit), (yaml_mapping_style_t)style));
}

static mrb_value
emitter_end_mapping(mrb_state *mrb, mrb_value self)
{
  yaml_event_t event;
  return emit(mrb, self, &event, yaml_mapping_end_event_initialize(&event));
}

static mrb_value
emitter_alias(mrb_state *mrb, mrb_value self)
{
  yaml_event_t event;
  return emit(mrb, self, &event, yaml_alias_event_initialize(&event, chars(mrb, mrb_get_arg1(mrb))));
}

static mrb_value
emitter_canonical(mrb_state *mrb, mrb_value self)
{
  return flag(writer(mrb, self)->emitter.canonical);
}

static mrb_value
emitter_set_canonical(mrb_state *mrb, mrb_value self)
{
  mrb_value on = mrb_get_arg1(mrb);
  yaml_emitter_set_canonical(&writer(mrb, self)->emitter, mrb_true_p(on));
  return on;
}

static mrb_value
emitter_indentation(mrb_state *mrb, mrb_value self)
{
  return mrb_fixnum_value(writer(mrb, self)->emitter.best_indent);
}

static mrb_value
emitter_set_indentation(mrb_state *mrb, mrb_value self)
{
  mrb_value n = mrb_get_arg1(mrb);
  yaml_emitter_set_indent(&writer(mrb, self)->emitter, (int)mrb_as_int(mrb, n));
  return n;
}

static mrb_value
emitter_line_width(mrb_state *mrb, mrb_value self)
{
  return mrb_fixnum_value(writer(mrb, self)->emitter.best_width);
}

static mrb_value
emitter_set_line_width(mrb_state *mrb, mrb_value self)
{
  mrb_value n = mrb_get_arg1(mrb);
  yaml_emitter_set_width(&writer(mrb, self)->emitter, (int)mrb_as_int(mrb, n));
  return n;
}

static mrb_value
libyaml_version(mrb_state *mrb, mrb_value self)
{
  int major, minor, patch;
  mrb_value all[3];
  yaml_get_version(&major, &minor, &patch);
  all[0] = mrb_fixnum_value(major);
  all[1] = mrb_fixnum_value(minor);
  all[2] = mrb_fixnum_value(patch);
  return mrb_ary_new_from_values(mrb, 3, all);
}

static mrb_value
libfyaml_version(mrb_state *mrb, mrb_value self)
{
  return mrb_nil_value();
}

void
mrb_picoruby_psych_gem_init(mrb_state *mrb)
{
  struct RClass *psych = mrb_define_module(mrb, "Psych");
  mrb_define_class_method(mrb, psych, "libyaml_version", libyaml_version, MRB_ARGS_NONE());
  mrb_define_class_method(mrb, psych, "libfyaml_version", libfyaml_version, MRB_ARGS_NONE());
  mrb_define_const(mrb, psych, "BACKEND", mrb_str_new_lit_frozen(mrb, "libyaml"));

  struct RClass *parser = mrb_define_class_under(mrb, psych, "Parser", mrb->object_class);
  MRB_SET_INSTANCE_TT(parser, MRB_TT_CDATA);
  mrb_define_const(mrb, parser, "ANY", mrb_fixnum_value(YAML_ANY_ENCODING));
  mrb_define_const(mrb, parser, "UTF8", mrb_fixnum_value(YAML_UTF8_ENCODING));
  mrb_define_const(mrb, parser, "UTF16LE", mrb_fixnum_value(YAML_UTF16LE_ENCODING));
  mrb_define_const(mrb, parser, "UTF16BE", mrb_fixnum_value(YAML_UTF16BE_ENCODING));
  mrb_define_method(mrb, parser, "__open", parser_open, MRB_ARGS_REQ(1));
  mrb_define_method(mrb, parser, "__event", parser_event, MRB_ARGS_NONE());
  mrb_define_method(mrb, parser, "__mark", parser_mark, MRB_ARGS_NONE());

  struct RClass *handler = mrb_define_class_under(mrb, psych, "Handler", mrb->object_class);
  struct RClass *emitter = mrb_define_class_under(mrb, psych, "Emitter", handler);
  MRB_SET_INSTANCE_TT(emitter, MRB_TT_CDATA);
  mrb_define_method(mrb, emitter, "initialize", emitter_init, MRB_ARGS_ARG(1, 1));
  mrb_define_method(mrb, emitter, "start_stream", emitter_start_stream, MRB_ARGS_REQ(1));
  mrb_define_method(mrb, emitter, "end_stream", emitter_end_stream, MRB_ARGS_NONE());
  mrb_define_method(mrb, emitter, "start_document", emitter_start_document, MRB_ARGS_REQ(3));
  mrb_define_method(mrb, emitter, "end_document", emitter_end_document, MRB_ARGS_REQ(1));
  mrb_define_method(mrb, emitter, "scalar", emitter_scalar, MRB_ARGS_REQ(6));
  mrb_define_method(mrb, emitter, "start_sequence", emitter_start_sequence, MRB_ARGS_REQ(4));
  mrb_define_method(mrb, emitter, "end_sequence", emitter_end_sequence, MRB_ARGS_NONE());
  mrb_define_method(mrb, emitter, "start_mapping", emitter_start_mapping, MRB_ARGS_REQ(4));
  mrb_define_method(mrb, emitter, "end_mapping", emitter_end_mapping, MRB_ARGS_NONE());
  mrb_define_method(mrb, emitter, "alias", emitter_alias, MRB_ARGS_REQ(1));
  mrb_define_method(mrb, emitter, "canonical", emitter_canonical, MRB_ARGS_NONE());
  mrb_define_method(mrb, emitter, "canonical=", emitter_set_canonical, MRB_ARGS_REQ(1));
  mrb_define_method(mrb, emitter, "indentation", emitter_indentation, MRB_ARGS_NONE());
  mrb_define_method(mrb, emitter, "indentation=", emitter_set_indentation, MRB_ARGS_REQ(1));
  mrb_define_method(mrb, emitter, "line_width", emitter_line_width, MRB_ARGS_NONE());
  mrb_define_method(mrb, emitter, "line_width=", emitter_set_line_width, MRB_ARGS_REQ(1));

  struct RClass *visitors = mrb_define_module_under(mrb, psych, "Visitors");
  struct RClass *visitor = mrb_define_class_under(mrb, visitors, "Visitor", mrb->object_class);
  mrb_define_class_under(mrb, psych, "ClassLoader", mrb->object_class);
  mrb_define_class_under(mrb, visitors, "ToRuby", visitor);
  mrb_define_class_under(mrb, visitors, "YAMLTree", visitor);
}

void
mrb_picoruby_psych_gem_final(mrb_state *mrb)
{
  (void)mrb;
}
