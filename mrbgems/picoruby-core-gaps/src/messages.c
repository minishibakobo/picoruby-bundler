#include <stdbool.h>
#include <string.h>

#include <mruby.h>
#include <mruby/array.h>
#include <mruby/class.h>
#include <mruby/error.h>
#include <mruby/hash.h>
#include <mruby/internal.h>
#include <mruby/numeric.h>
#include <mruby/opcode.h>
#include <mruby/presym.h>
#include <mruby/proc.h>
#include <mruby/string.h>
#include <mruby/variable.h>
#include "../include/core_gaps.h"

enum { OPERANDS_Z, OPERANDS_B, OPERANDS_BB, OPERANDS_BBB, OPERANDS_BS, OPERANDS_BSS, OPERANDS_S, OPERANDS_W };

static const uint8_t operands[] = {
#define OPCODE(name, type) OPERANDS_##type,
#include <mruby/ops.h>
#undef OPCODE
};

static const uint8_t operand_sizes[] = {0, 1, 2, 3, 3, 5, 2, 3};

static const char *const wordings[][2] = {
  {"%Y cannot be converted to Integer", "no implicit conversion of %Y into Integer"},
  {"%Y cannot be converted to String", "no implicit conversion of %Y into String"},
  {"%Y cannot be converted to Array", "no implicit conversion of %Y into Array"},
  {"%Y cannot be converted to Hash", "no implicit conversion of %Y into Hash"},
  {"invalid string for number(%!l)", "invalid value for Integer(): %!l"},
  {"invalid string for float(%!s)", "invalid value for Float(): %!s"},
  {"illegal radix %i", "invalid radix %i"},
  {"missing keyword: %n", "missing keyword: %!n"},
  {"unknown keyword: %v", "unknown keyword: %!v"},
};

const char *
core_gaps_wording(const char *format, va_list arguments)
{
  for (size_t i = 0; i < sizeof(wordings) / sizeof(*wordings); i++) {
    if (strcmp(format, wordings[i][0]) != 0) continue;
    if (i > 0) return wordings[i][1];
    va_list first;
    va_copy(first, arguments);
    mrb_value object = va_arg(first, mrb_value);
    va_end(first);
    return mrb_nil_p(object) ? "no implicit conversion from nil to integer" : wordings[i][1];
  }
  return format;
}

mrb_value
core_gaps_shown(mrb_state *mrb, mrb_value object)
{
  if (mrb_immediate_p(object) || mrb_float_p(object) || mrb_integer_p(object)) return mrb_inspect(mrb, object);
  return mrb_str_new_cstr(mrb, mrb_obj_classname(mrb, object));
}

mrb_value
core_gaps_described(mrb_state *mrb, mrb_value object)
{
  return mrb_funcall_argv(mrb, mrb_obj_value(mrb_module_get(mrb, "CRubyCoreMessages")), mrb_intern_lit(mrb, "describe"), 1, &object);
}

mrb_float
core_gaps_operand(mrb_state *mrb, mrb_value operand, const char *receiver)
{
  if (!mrb_obj_is_kind_of(mrb, operand, mrb_class_get_id(mrb, MRB_SYM(Numeric)))) {
    mrb_raisef(mrb, E_TYPE_ERROR, "%v can't be coerced into %s", core_gaps_shown(mrb, operand), receiver);
  }
  return mrb_as_float(mrb, operand);
}

static mrb_value
required_keywords(mrb_state *mrb, const mrb_irep *irep)
{
  mrb_value required = mrb_ary_new(mrb);
  if (*irep->iseq != OP_ENTER) return required;
  mrb_int left = MRB_ASPEC_KEY(PEEK_W(irep->iseq + 1));
  mrb_sym optional = 0;
  const mrb_code *pc = irep->iseq, *end = irep->iseq + irep->ilen;
  while (left > 0 && pc < end) {
    mrb_code instruction = *pc++;
    bool wide_a = false, wide_b = false;
    if (instruction == OP_EXT1 || instruction == OP_EXT2 || instruction == OP_EXT3) {
      wide_a = instruction != OP_EXT2;
      wide_b = instruction != OP_EXT1;
      instruction = *pc++;
    }
    if (instruction >= sizeof(operands)) break;
    const mrb_code *second = pc + (wide_a ? 2 : 1);
    if (instruction == OP_KEY_P || instruction == OP_KARG) {
      mrb_sym name = irep->syms[wide_b ? PEEK_S(second) : *second];
      if (instruction == OP_KEY_P) {
        optional = name;
      }
      else {
        if (name != optional) mrb_ary_push(mrb, required, mrb_symbol_value(name));
        left--;
      }
    }
    uint8_t type = operands[instruction];
    pc += operand_sizes[type];
    if (wide_a && type != OPERANDS_Z && type != OPERANDS_S && type != OPERANDS_W) pc++;
    if (wide_b && (type == OPERANDS_BB || type == OPERANDS_BBB)) pc++;
  }
  return required;
}

static mrb_value
keyword_list(mrb_state *mrb, const char *text, mrb_value names)
{
  mrb_value message = mrb_format(mrb, "%s keyword%s: ", text, RARRAY_LEN(names) > 1 ? "s" : "");
  for (mrb_int i = 0; i < RARRAY_LEN(names); i++) {
    if (i > 0) mrb_str_cat_lit(mrb, message, ", ");
    mrb_str_cat_str(mrb, message, mrb_inspect(mrb, RARRAY_PTR(names)[i]));
  }
  return message;
}

mrb_value
core_gaps_missing_keywords(mrb_state *mrb, const mrb_irep *irep, mrb_sym first)
{
  mrb_value required = required_keywords(mrb, irep), missing = mrb_ary_new(mrb);
  mrb_value keywords = mrb->c->ci->stack[mrb_ci_bidx(mrb->c->ci) - 1];
  for (mrb_int i = 0; i < RARRAY_LEN(required); i++) {
    mrb_value name = RARRAY_PTR(required)[i];
    if (mrb_symbol(name) == first || (RARRAY_LEN(missing) > 0 && !(mrb_hash_p(keywords) && mrb_hash_key_p(mrb, keywords, name)))) mrb_ary_push(mrb, missing, name);
  }
  if (RARRAY_LEN(missing) == 0) mrb_ary_push(mrb, missing, mrb_symbol_value(first));
  return keyword_list(mrb, "missing", missing);
}

mrb_value
core_gaps_unknown_keywords(mrb_state *mrb, mrb_value keywords)
{
  return keyword_list(mrb, "unknown", mrb_hash_keys(mrb, keywords));
}

mrb_value
core_gaps_with_required_keywords(mrb_state *mrb, mrb_value text)
{
  const struct RProc *proc = mrb->c->ci->proc;
  if (!proc || MRB_PROC_CFUNC_P(proc) || MRB_PROC_ALIAS_P(proc)) return text;
  mrb_value required = required_keywords(mrb, proc->body.irep);
  mrb_int size = RARRAY_LEN(required);
  if (size == 0) return text;
  mrb_value message = mrb_format(mrb, "%l; required keyword%s: ", RSTRING_PTR(text), (size_t)RSTRING_LEN(text) - 1, size > 1 ? "s" : "");
  for (mrb_int i = 0; i < size; i++) mrb_str_cat_str(mrb, message, mrb_format(mrb, "%s%n", i > 0 ? ", " : "", mrb_symbol(RARRAY_PTR(required)[i])));
  mrb_str_cat_lit(mrb, message, ")");
  return message;
}

static mrb_func_t proc_parameters, method_parameters;

static mrb_value
with_required(mrb_state *mrb, mrb_value parameters, mrb_value object)
{
  if (!mrb_proc_p(object)) return parameters;
  const struct RProc *proc = mrb_proc_ptr(object);
  while (proc && MRB_PROC_ALIAS_P(proc)) proc = proc->upper;
  if (!proc || MRB_PROC_CFUNC_P(proc) || !proc->body.irep) return parameters;
  mrb_value required = required_keywords(mrb, proc->body.irep);
  if (RARRAY_LEN(required) == 0) return parameters;
  mrb_value sorted = mrb_ary_new(mrb), optional = mrb_ary_new(mrb);
  mrb_int size = RARRAY_LEN(parameters);
  for (mrb_int i = 0; i < size; i++) {
    mrb_value parameter = RARRAY_PTR(parameters)[i];
    mrb_sym type = mrb_symbol(mrb_ary_entry(parameter, 0));
    if (type == MRB_SYM(key)) {
      mrb_bool found = FALSE;
      for (mrb_int j = 0; j < RARRAY_LEN(required) && !found; j++) found = mrb_obj_eq(mrb, RARRAY_PTR(required)[j], mrb_ary_entry(parameter, 1));
      if (found) mrb_ary_set(mrb, parameter, 0, mrb_symbol_value(MRB_SYM(keyreq)));
      mrb_ary_push(mrb, found ? sorted : optional, parameter);
      continue;
    }
    mrb_ary_concat(mrb, sorted, optional);
    mrb_ary_clear(mrb, optional);
    mrb_ary_push(mrb, sorted, parameter);
  }
  mrb_ary_concat(mrb, sorted, optional);
  return sorted;
}

static mrb_value
parameters_of_proc(mrb_state *mrb, mrb_value self)
{
  return with_required(mrb, proc_parameters(mrb, self), self);
}

static mrb_value
parameters_of_method(mrb_state *mrb, mrb_value self)
{
  return with_required(mrb, method_parameters(mrb, self), mrb_iv_get(mrb, self, MRB_SYM(_proc)));
}

static mrb_value
variable_p(mrb_state *mrb, mrb_value self)
{
  mrb_sym name;
  mrb_get_args(mrb, "n", &name);
  const mrb_callinfo *ci = mrb->c->ci - 1;
  while (ci > mrb->c->cibase && ci->mid == MRB_SYM(method_missing)) ci--;
  if (!ci->proc || MRB_PROC_CFUNC_P(ci->proc) || !ci->pc) return mrb_false_value();
  const mrb_irep *irep = ci->proc->body.irep;
  const mrb_code *pc = ci->pc;
  ptrdiff_t passed = pc - irep->iseq;
  if (passed >= 3 && pc[-3] == OP_SSEND0 && pc[-1] < irep->slen && irep->syms[pc[-1]] == name) return mrb_true_value();
  if (passed >= 5 && (pc[-5] == OP_EXT2 || pc[-5] == OP_EXT1) && pc[-4] == OP_SSEND0) {
    uint32_t at = pc[-5] == OP_EXT2 ? PEEK_S(pc - 2) : pc[-1];
    return mrb_bool_value(at < irep->slen && irep->syms[at] == name);
  }
  return mrb_bool_value(passed >= 6 && pc[-6] == OP_EXT3 && pc[-5] == OP_SSEND0 && PEEK_S(pc - 2) < irep->slen && irep->syms[PEEK_S(pc - 2)] == name);
}

void
core_gaps_messages_init(mrb_state *mrb)
{
  proc_parameters = core_gaps_replace_function(mrb, mrb->proc_class, MRB_SYM(parameters), parameters_of_proc, MRB_ARGS_NONE());
  method_parameters = core_gaps_replace_function(mrb, mrb_class_get(mrb, "Method"), MRB_SYM(parameters), parameters_of_method, MRB_ARGS_NONE());
  core_gaps_replace_function(mrb, mrb_class_get(mrb, "UnboundMethod"), MRB_SYM(parameters), parameters_of_method, MRB_ARGS_NONE());
  mrb_define_module_function(mrb, mrb_module_get(mrb, "CRubyCoreMessages"), "variable?", variable_p, MRB_ARGS_REQ(1));
}
