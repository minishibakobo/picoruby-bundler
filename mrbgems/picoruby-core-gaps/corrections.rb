CORE_GAPS_CORRECTIONS = {
  hash: {
    "  hash_modify(mrb, hash1);\n  mrb_ensure_hash_type(mrb, hash2);\n  h1 = mrb_hash_ptr(hash1);" => "  if (mrb_nil_p(hash2)) return;\n  hash2 = core_gaps_to_hash(mrb, hash2);\n  hash_modify(mrb, hash1);\n  mrb_ensure_hash_type(mrb, hash2);\n  h1 = mrb_hash_ptr(hash1);"
  },
  class: {
    '  dc->super = sc->super;' => '  if (!(sc->flags & MRB_FL_CLASS_IS_PREPENDED)) dc->super = sc->super;'
  },
  variable: {
    "static iv_tbl*\ngiv_store(" => "static int procs_with_ivars;\n\nstatic iv_tbl*\ngiv_store(",
    '  if (key->tt == MRB_TT_PROC) mrb->gc.giv_proc = TRUE;' => <<~C.chomp,
        if (key->tt == MRB_TT_PROC) {
          mrb->gc.giv_proc = TRUE;
          procs_with_ivars++;
        }
    C
    '  if (obj->tt != MRB_TT_PROC) obj->flags &= ~MRB_FL_HAS_GIV;' => "  if (obj->tt != MRB_TT_PROC) obj->flags &= ~MRB_FL_HAS_GIV;\n  else if (--procs_with_ivars == 0) mrb->gc.giv_proc = FALSE;"
  },
  numeric: {
    "  mrb_value v;\n\n  if (mrb_fixnum_p(obj1) || mrb_float_p(obj1)) {" => "  mrb_value v;\n\n  if (core_gaps_numeric_p(obj1) && !core_gaps_numeric_p(obj2)) return core_gaps_cmp(mrb, obj1, obj2);\n  if (mrb_fixnum_p(obj1) || mrb_float_p(obj1)) {"
  },
  object: {
    "    return mrb_str_equal(mrb, obj1, obj2);\n  }\n  struct RClass *c" => "    return core_gaps_str_equal_p(mrb, obj1, obj2);\n  }\n  struct RClass *c"
  },
  string: {
    'return mrb_bool_value(mrb_str_equal(mrb, str1, str2));' => 'return mrb_bool_value(core_gaps_str_equal_p(mrb, str1, str2));'
  },
  task_hal: {
    '  usleep(MRB_TICK_UNIT * 1000);' => "  if (core_gaps_idle_wait) core_gaps_idle_wait(mrb, MRB_TICK_UNIT);\n  else usleep(MRB_TICK_UNIT * 1000);"
  },
  codegen: {
    'if (limit == 0) limit = GEN_LIT_ARY_MAX;' => "int literal = limit == 0;\n  if (literal) limit = GEN_LIT_ARY_MAX;",
    'if (nint(t) == PM_KEYWORD_HASH_NODE) break;' => 'if (nint(t) == PM_KEYWORD_HASH_NODE && !literal) break;',
    'MRC_SYM_2(nil_p)' => 'MRC_SYM_2(errinfo)'
  },
  vm: {
    "    for (const mrb_callinfo *ci = c->ci; ci > c->cibase; ci--) {\n      if (ci->cci > 0) return TRUE;\n    }" => <<~C.chomp,
          static ptrdiff_t boundary;
          ptrdiff_t top = c->ci - c->cibase;
          if (boundary > 0 && boundary <= top && c->cibase[boundary].cci > 0) return TRUE;
          for (ptrdiff_t i = 1; i <= top; i++) {
            if (c->cibase[i].cci > 0) {
              boundary = i;
              return TRUE;
            }
          }
    C
    "    kdict = regs[mrb_ci_kidx(ci)];\n  }\n  if (!kd) {" => <<~C.chomp,
          kdict = regs[mrb_ci_kidx(ci)];
        }
        else if (kd && argc == CALL_MAXARGS) {
          kdict = core_gaps_passed_keywords(mrb, &regs[1]);
        }
        if (!kd) {
    C
    'mrb_hash_p(kdict) && mrb_hash_size(mrb, kdict) > 0) {' => <<~C.chomp,
      mrb_hash_p(kdict) && mrb_hash_size(mrb, kdict) > 0) {
            if (irep->flags & IREP_MARKS_KEYWORDS) mrb_hash_ptr(kdict)->flags |= HASH_IS_KEYWORDS;
    C
    'else if (len > 1 && argc == 1 && mrb_array_p(argv[0])) {' => <<~C.chomp,
      else if (len > 1 && argc == 1 && !mrb_array_p(argv[0]) && !mrb_immediate_p(argv[0])) {
          mrb_value array = core_gaps_to_ary(mrb, argv[0]);
          argv = ci->n == CALL_MAXARGS ? RARRAY_PTR(regs[1]) : regs+1;
          if (mrb_array_p(array)) {
            mrb_gc_protect(mrb, array);
            argc = (int)RARRAY_LEN(array);
            argv = RARRAY_PTR(array);
          }
        }
        else if (len > 1 && argc == 1 && mrb_array_p(argv[0])) {
    C
    "      mrb_value v = regs[b];\n\n      if (!mrb_array_p(v)) {" => "      mrb_value v = core_gaps_to_ary(mrb, regs[b]);\n\n      if (!mrb_array_p(v)) {",
    "      mrb_value v = regs[a];\n      int pre  = b;" => "      mrb_value v = core_gaps_to_ary(mrb, regs[a]);\n      int pre  = b;",
    'regs[b] = mrb_bool_value(!mrb_break_p(exc) && mrb_obj_is_kind_of(mrb, exc, ec));' => <<~C.chomp,
      mrb_bool rescued = !mrb_break_p(exc) && core_gaps_rescue_p(mrb, exc, ec);
            regs[b] = mrb_bool_value(rescued);
    C
    "vis_err:;\n              mrb_value args" => <<~C.chomp,
      vis_err:;
                    if (core_gaps_missing_p(mrb, recv)) {
                      m = prepare_missing(mrb, ci, recv, mid, FALSE);
                      goto visible;
                    }
                    mrb_value args
    C
    "      ci->cci = CINFO_NONE;\n\n      if (MRB_METHOD_PROC_P(m)) {\n        const struct RProc *p = MRB_METHOD_PROC(m);\n        /* handle alias */" => "    visible:\n      ci->cci = CINFO_NONE;\n\n      if (MRB_METHOD_PROC_P(m)) {\n        const struct RProc *p = MRB_METHOD_PROC(m);\n        /* handle alias */",
    "  if (MRB_METHOD_UNDEF_P(m)) {\n    /* call `method_missing` in this frame" => "  if (MRB_METHOD_UNDEF_P(m)) {\n  missing:\n    /* call `method_missing` in this frame",
    "    vis_err:;\n      if (n == 15) {" => "    vis_err:;\n      if (core_gaps_missing_p(mrb, self)) goto missing;\n      if (n == 15) {",
    "  p->flags |= MRB_PROC_STRICT;\n  MRB_METHOD_FROM_PROC(m, p);\n  MRB_METHOD_SET_VISIBILITY(m, vis);" => "  if (vis == MRB_METHOD_VDEFAULT_FL && tc == mrb->object_class && core_gaps_script_top_p(mrb)) vis = MRB_METHOD_PRIVATE_FL;\n  p->flags |= MRB_PROC_STRICT;\n  MRB_METHOD_FROM_PROC(m, p);\n  MRB_METHOD_SET_VISIBILITY(m, vis);"
  }
}
