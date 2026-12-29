CORE_GAPS_CORRECTIONS = {
  hash: {
    "mrb_hash_aset(mrb_state *mrb, mrb_value self)\n{\n" => "mrb_hash_aset(mrb_state *mrb, mrb_value self)\n{\n  core_gaps_keywords_to_argument(mrb);\n",
    'if (mrb_string_p(key) && !mrb_frozen_p(mrb_str_ptr(key)) && !h_identity_p(h)) {' => 'if (mrb_string_p(key) && !mrb_frozen_p(mrb_str_ptr(key)) && !h_identity_p(h) && mrb_obj_class(mrb, key) == mrb->string_class) {',
    "  hash_modify(mrb, hash1);\n  mrb_ensure_hash_type(mrb, hash2);\n  h1 = mrb_hash_ptr(hash1);" => "  if (mrb_nil_p(hash2)) return;\n  hash2 = core_gaps_to_hash(mrb, hash2);\n  hash_modify(mrb, hash1);\n  mrb_ensure_hash_type(mrb, hash2);\n  h1 = mrb_hash_ptr(hash1);"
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
  array: {
    "mrb_ary_push_m(mrb_state *mrb, mrb_value self)\n{\n" => "mrb_ary_push_m(mrb_state *mrb, mrb_value self)\n{\n  core_gaps_keywords_to_argument(mrb);\n",
    "mrb_ary_unshift_m(mrb_state *mrb, mrb_value self)\n{\n" => "mrb_ary_unshift_m(mrb_state *mrb, mrb_value self)\n{\n  core_gaps_keywords_to_argument(mrb);\n",
    '"comparison of %T with %T failed", a, b);' => '"comparison of %T with %v failed: comparator returned nil", a, core_gaps_shown(mrb, b));',
    'mrb_raise(mrb, E_ARGUMENT_ERROR, "comparison failed");' => 'mrb_raisef(mrb, E_ARGUMENT_ERROR, "comparison of %T with %v failed: comparator returned nil", a_val, core_gaps_shown(mrb, b_val));'
  },
  eval: {
    'const char *expr, mrb_int exprlen, const char *file)' => 'const char *expr, mrb_int exprlen, const char *file, mrb_int line)',
    '  d.cxt->upper = proc;' => "  d.cxt->upper = proc;\n  d.cxt->lineno = (uint16_t)line;",
    'binding_eval_prepare(mrb, binding, s, len, file);' => 'binding_eval_prepare(mrb, binding, s, len, file, line);',
    'struct mrb_parser_state *p, const char *file)' => 'struct mrb_parser_state *p, const char *file, int line)',
    'binding_eval_error_check(mrb, p->pstate, p->file);' => 'binding_eval_error_check(mrb, p->pstate, p->file, p->cxt->lineno > 0 ? p->cxt->lineno - 1 : 0);',
    "      mrb_raise(mrb, E_SYNTAX_ERROR, \"compile error\");\n    }\n    if (file) {\n      str = mrb_format(mrb, \"file %s line %d: %s\",\n                       file,\n                       p->error_buffer[0].lineno,\n                       p->error_buffer[0].message);\n    }\n    else {\n      str = mrb_format(mrb, \"line %d: %s\",\n                       p->error_buffer[0].lineno,\n                       p->error_buffer[0].message);\n    }\n" => "      mrb_raise(mrb, E_SYNTAX_ERROR, \"compile error\");\n    }\n    str = mrb_format(mrb, \"%s:%d: %s\", file ? file : \"(eval)\", (int)p->error_buffer[0].lineno + (int)line - 1, p->error_buffer[0].message);\n",
    "    mrb_value str;\n\n    if (file) {\n      str = mrb_format(mrb, \"file %s line %d: %s\",\n                       file,\n                       p->error_buffer[0].lineno,\n                       p->error_buffer[0].message);\n    }\n    else {\n      str = mrb_format(mrb, \"line %d: %s\",\n                       p->error_buffer[0].lineno,\n                       p->error_buffer[0].message);\n    }\n" => "    mrb_value str;\n\n    str = mrb_format(mrb, \"%s:%d: %s\", file ? file : \"(eval)\", (int)p->error_buffer[0].lineno + line, p->error_buffer[0].message);\n"
  },
  numeric: {
    '"comparison of %t with %t failed", v1, v2);' => '"comparison of %T with %v failed: coercion was not possible", v1, core_gaps_shown(mrb, v2));',
    "static mrb_noreturn void\nmrb_int_noconv(" => "#define mrb_as_float(mrb, value) core_gaps_operand(mrb, value, *__func__ == 'f' ? \"Float\" : \"Integer\")\n\nstatic mrb_noreturn void\nmrb_int_noconv(",
    '"can\'t convert %Y into Integer", y);' => '"%v can\'t be coerced into Integer", core_gaps_shown(mrb, y));',
    'pow(mrb_as_float(mrb, x), mrb_as_float(mrb, y))' => 'pow(mrb_as_float(mrb, x), core_gaps_operand(mrb, y, mrb_float_p(x) ? "Float" : "Integer"))',
    "  mrb_value v;\n\n  if (mrb_fixnum_p(obj1) || mrb_float_p(obj1)) {" => "  mrb_value v;\n\n  if (core_gaps_numeric_p(obj1) && !core_gaps_numeric_p(obj2)) return core_gaps_cmp(mrb, obj1, obj2);\n  if (mrb_fixnum_p(obj1) || mrb_float_p(obj1)) {"
  },
  object: {
    "    return mrb_str_equal(mrb, obj1, obj2);\n  }\n  struct RClass *c" => "    return core_gaps_str_equal_p(mrb, obj1, obj2);\n  }\n  struct RClass *c"
  },
  error: {
    '  mrb_value exc = error_va(mrb, c, fmt, ap);' => '  mrb_value exc = error_va(mrb, c, core_gaps_wording(fmt), ap);',
    '"can\'t modify frozen %T", v));' => 'mrb_string_p(v) || mrb_array_p(v) || mrb_hash_p(v) || mrb_type(v) == MRB_TT_CLASS || mrb_type(v) == MRB_TT_MODULE ? "can\'t modify frozen %T: %!v" : "can\'t modify frozen %T", v, v));'
  },
  string: {
    "  return (memcmp(RSTRING_PTR(str1), RSTRING_PTR(str2), (size_t)len) == 0);\n}" => "  if (memcmp(RSTRING_PTR(str1), RSTRING_PTR(str2), (size_t)len) != 0) return FALSE;\n  return core_gaps_same_encoding_p(mrb, mrb_str_ptr(str1), mrb_str_ptr(str2));\n}",
    '  mrb_value result = mrb_str_new_lit(mrb, "\"");' => "  mrb_value result = mrb_str_new_lit(mrb, \"\\\"\");\n  mrb_bool unicode = inspect && !RSTR_BINARY_P(mrb_str_ptr(str));",
    "    else {\n      buf[1] = 'x';\n      buf[3] = escape_hexmap" => "    else if (unicode && c < 0x80) {\n      mrb_str_cat_str(mrb, result, mrb_format(mrb, \"\\\\\\\\u00%c%c\", escape_hexmap[c / 16], escape_hexmap[c % 16]));\n    }\n    else {\n      buf[1] = 'x';\n      buf[3] = escape_hexmap",
    "    if (badcheck && *p == '\\0') {\n      mrb_raise(mrb, E_ARGUMENT_ERROR, \"string contains null byte\");\n    }" => "    if (badcheck && *p == '\\0') goto bad;",
    "  RSTR_ENC_CR_COPY_FOR_SUBSTR(s, orig);\n  return mrb_obj_value(s);" => "  RSTR_ENC_CR_COPY_FOR_SUBSTR(s, orig);\n  CORE_GAPS_COPY_ENCODING_NAME(s, orig);\n  return mrb_obj_value(s);",
    "  if (shared) str_decref(mrb, shared);\n  mrb_free(mrb, buf);\n\n  return mrb_obj_value(s1);" => "  if (shared) str_decref(mrb, shared);\n  mrb_free(mrb, buf);\n  CORE_GAPS_COPY_ENCODING_NAME(s1, s2);\n\n  return mrb_obj_value(s1);",
    "  t = str_new(mrb, 0, slen + s2len);\n  char *pt = RSTR_PTR(t);" => "  if (CORE_GAPS_ENCODING_NAMED(s, s2)) return core_gaps_join(mrb, str_new(mrb, 0, 0), s, s2);\n  t = str_new(mrb, 0, slen + s2len);\n  char *pt = RSTR_PTR(t);",
    "  if (s == s2) {\n    mrb_str_modify(mrb, s);\n  }\n  /* Appended" => "  if (CORE_GAPS_ENCODING_NAMED(s, s2)) return core_gaps_join(mrb, s, s, s2);\n  if (s == s2) {\n    mrb_str_modify(mrb, s);\n  }\n  /* Appended",
    'return mrb_bool_value(mrb_str_equal(mrb, str1, str2));' => 'return mrb_bool_value(core_gaps_str_equal_p(mrb, str1, str2));'
  },
  class: {
    "mrb_const_missing(mrb_state *mrb, mrb_value mod, mrb_sym sym)\n{\n" => "mrb_const_missing(mrb_state *mrb, mrb_value mod, mrb_sym sym)\n{\n  /* defined?(RubyVM) is nil, and code that names it without asking gets CRubyVM of picoruby-cruby-core */\n  if (sym == mrb_intern_lit(mrb, \"RubyVM\") && mrb_const_defined(mrb, mrb_obj_value(mrb->object_class), mrb_intern_lit(mrb, \"CRubyVM\"))) return mrb_const_get(mrb, mrb_obj_value(mrb->object_class), mrb_intern_lit(mrb, \"CRubyVM\"));\n",
    "          ci->stack[1] = mrb_ary_new_from_values(mrb, argc+1, &ci->stack[1]);\n          argc = ci->n = 15;\n        }" => "          mrb_value block = ci->stack[mrb_ci_bidx(ci)];\n          ci->stack[1] = mrb_ary_new_from_values(mrb, argc+1, &ci->stack[1]);\n          argc = ci->n = 15;\n          ci->stack[mrb_ci_bidx(ci)] = block;\n        }",
    "  mrb_method_t m = mrb_method_search_vm(mrb, &owner, b);\n  if (MRB_METHOD_UNDEF_P(m)) {\n    mrb_name_error(mrb, b, \"undefined method '%n' for class %C\", b, c);" => "  mrb_method_t m = mrb_method_search_vm(mrb, &owner, b);\n  if (MRB_METHOD_UNDEF_P(m) && c->tt == MRB_TT_MODULE) {\n    owner = mrb->object_class;\n    m = mrb_method_search_vm(mrb, &owner, b);\n  }\n  if (MRB_METHOD_UNDEF_P(m)) {\n    mrb_name_error(mrb, b, \"undefined method '%n' for class %C\", b, c);",
    "static mrb_int\nget_args_fast(" => <<~'C'.chomp,
      static const mrb_value *pickarg;
      #define CONVERTED(mrb, value, type) do { \
        if (!core_gaps_argument_p(value, type)) { \
          mrb_int at = (mrb_int)(&(value) - argv); \
          argv = core_gaps_convert_argument(mrb, argv, at, type); \
          pickarg = argv + at; \
        } \
      } while (0)
      #define mrb_ensure_string_type(mrb, value) CONVERTED(mrb, value, MRB_TT_STRING)
      #define mrb_ensure_array_type(mrb, value) CONVERTED(mrb, value, MRB_TT_ARRAY)
      #define mrb_ensure_hash_type(mrb, value) CONVERTED(mrb, value, MRB_TT_HASH)

      static mrb_int
      get_args_fast(
    C
    '      *ip = mrb_as_int(mrb, argv[i++]);' => "      CONVERTED(mrb, argv[i], MRB_TT_INTEGER);\n      *ip = mrb_as_int(mrb, argv[i++]);",
    '          *p = mrb_as_int(mrb, *pickarg);' => "          CONVERTED(mrb, *pickarg, MRB_TT_INTEGER);\n          *p = mrb_as_int(mrb, *pickarg);",
    "MRB_API mrb_int\nmrb_get_args(" => <<~'C'.chomp
      #undef mrb_ensure_string_type
      #undef mrb_ensure_array_type
      #undef mrb_ensure_hash_type

      MRB_API mrb_int
      mrb_get_args(
    C
  },
  codegen: {
    "  push();pop();\n  s->sp = sp_save;\n" => "  push();pop();\n  s->sp = sp_save;\n  if (cast->receiver && cast->message_loc.start > cast->base.location.start) {\n    pm_node_t message = {.location = {.start = cast->message_loc.start}};\n    s->lineno = node_lineno(s->c, (mrc_node *)&message);\n  }\n",
    '    if (!blk && n == 0 && nk == 0) {' => '    if (!blk && n == 0 && nk == 0 && cast->base.flags & PM_CALL_NODE_FLAGS_VARIABLE_CALL) {',
    "/* Leave an answer at cursp() as a frozen string, which is what CRuby" => <<~'C'.chomp,
      static mrc_bool
      text_size(mrc_node *tree, mrc_int *size)
      {
        if (nint(tree) == PM_STRING_NODE) {
          *size += (mrc_int)((pm_string_node_t *)tree)->unescaped.length;
          return *size <= UINT16_MAX;
        }
        if (nint(tree) != PM_INTERPOLATED_STRING_NODE) return FALSE;
        pm_interpolated_string_node_t *joined = (pm_interpolated_string_node_t *)tree;
        for (size_t i = 0; i < joined->parts.size; i++) {
          if (!text_size((mrc_node *)joined->parts.nodes[i], size)) return FALSE;
        }
        return TRUE;
      }

      static char *
      copy_text(mrc_node *tree, char *to)
      {
        if (nint(tree) == PM_STRING_NODE) {
          pm_string_node_t *text = (pm_string_node_t *)tree;
          if (text->unescaped.length) memcpy(to, text->unescaped.source, text->unescaped.length);
          return to + text->unescaped.length;
        }
        pm_interpolated_string_node_t *joined = (pm_interpolated_string_node_t *)tree;
        for (size_t i = 0; i < joined->parts.size; i++) to = copy_text((mrc_node *)joined->parts.nodes[i], to);
        return to;
      }

      static mrc_bool
      gen_frozen_text(mrc_codegen_scope *s, mrc_node *tree)
      {
        mrc_int size = 0;
        if (!(tree->flags & PM_INTERPOLATED_STRING_NODE_FLAGS_FROZEN) || !text_size(tree, &size)) return FALSE;
        char *text = (char *)mrc_malloc(s->c, size + 1);
        copy_text(tree, text);
        genop_2(s, OP_LOADL, cursp(), new_lit_str(s, text, size));
        mrc_free(s->c, text);
        push();
        return TRUE;
      }

      static void
      gen_part(mrc_codegen_scope *s, mrc_node *tree)
      {
        if (nint(tree) == PM_STRING_NODE) {
          pm_string_node_t *text = (pm_string_node_t *)tree;
          genop_2(s, OP_STRING, cursp(), new_lit_str(s, (char *)text->unescaped.source, text->unescaped.length));
          push();
        }
        else {
          codegen(s, tree, VAL);
        }
      }

      /* Leave an answer at cursp() as a frozen string, which is what CRuby
    C
    "      if (val) {\n        CAST(string);\n        char *p = (char *)cast->unescaped.source;\n        mrc_int len = cast->unescaped.length;\n        int off = new_lit_str(s, p, len);\n\n        genop_2(s, OP_STRING, cursp(), off);" => "      if (val) {\n        CAST(string);\n        char *p = (char *)cast->unescaped.source;\n        mrc_int len = cast->unescaped.length;\n        int off = new_lit_str(s, p, len);\n\n        genop_2(s, cast->base.flags & PM_STRING_FLAGS_FROZEN ? OP_LOADL : OP_STRING, cursp(), off);",
    "        mrc_int len = cast->filepath.length;\n        int off = new_lit_str(s, p, len);\n        genop_2(s, OP_STRING, cursp(), off);" => "        mrc_int len = cast->filepath.length;\n        int off = new_lit_str(s, p, len);\n        genop_2(s, cast->base.flags & PM_STRING_FLAGS_FROZEN ? OP_LOADL : OP_STRING, cursp(), off);",
    "      mrc_bool str_begin = FALSE;\n      if (val) {\n" => "      mrc_bool str_begin = FALSE;\n      if (val && nt == PM_INTERPOLATED_STRING_NODE && gen_frozen_text(s, tree)) break;\n      if (val) {\n",
    "          codegen(s, cast->parts.nodes[i], VAL);\n          pop();\n          if (str_begin || 0 < i) {" => "          gen_part(s, cast->parts.nodes[i]);\n          pop();\n          if (str_begin || 0 < i) {",
    "          codegen(s, nodes[i], VAL);\n          pop();\n          if (str_begin || 0 < i) {" => "          gen_part(s, nodes[i]);\n          pop();\n          if (str_begin || 0 < i) {",
    "        codegen(s, (mrc_node *)cast->parts.nodes[i], VAL);\n        pop();\n        if (str_begin || 0 < i) {" => "        gen_part(s, (mrc_node *)cast->parts.nodes[i]);\n        pop();\n        if (str_begin || 0 < i) {",
    "/* The first `upto` of the arguments, which is all of them for gen_values()\n" => <<~'C',
      static mrc_bool
      only_splats(mrc_node *tree)
      {
        pm_keyword_hash_node_t *hash = (pm_keyword_hash_node_t *)tree;
        for (size_t i = 0; i < hash->elements.size; i++) {
          if (nint(hash->elements.nodes[i]) != PM_ASSOC_SPLAT_NODE) return FALSE;
        }
        return TRUE;
      }

      /* The first `upto` of the arguments, which is all of them for gen_values()
    C
    'if (limit == 0) limit = GEN_LIT_ARY_MAX;' => "int literal = limit == 0;\n  if (literal) limit = GEN_LIT_ARY_MAX;",
    'if (nint(t) == PM_KEYWORD_HASH_NODE) break;' => 'if (nint(t) == PM_KEYWORD_HASH_NODE && !literal) break;',
    "    int is_forwarding = nint(t) == PM_FORWARDING_ARGUMENTS_NODE;\n\n    if (is_splat || is_forwarding || cursp() >= slimit) {" => "    int is_forwarding = nint(t) == PM_FORWARDING_ARGUMENTS_NODE;\n    int is_splat_hash = nint(t) == PM_KEYWORD_HASH_NODE && only_splats(t);\n\n    if (is_splat || is_forwarding || is_splat_hash || cursp() >= slimit) {",
    "        if (n == 0) {\n          genop_1(s, OP_LOADNIL, cursp());\n        }\n        else {\n          genop_2(s, OP_ARRAY, cursp(), n);" => "        if (n == 0 && !is_splat_hash) {\n          genop_1(s, OP_LOADNIL, cursp());\n        }\n        else {\n          genop_2(s, OP_ARRAY, cursp(), n);",
    "    else if (is_forwarding) {\n      /* ARYCAT rest args (*) into the flushed array */" => <<~'C'.chomp,
          else if (is_splat_hash) {
            codegen(s, t, val);
            gen_move(s, cursp(), cursp()-1, 1);
            push(); push(); pop(); pop();
            genop_3(s, OP_SEND, cursp(), new_sym(s, pm_constant_pool_insert_constant(&s->c->p->metadata_arena, &s->c->p->constant_pool, (const uint8_t *)"empty?", 6)), 0);
            int32_t skip = genjmp2_0(s, OP_JMPIF, cursp(), val);
            pop(); pop();
            genop_2(s, OP_ARYPUSH, cursp(), 1);
            push();
            dispatch(s, skip);
          }
          else if (is_forwarding) {
            /* ARYCAT rest args (*) into the flushed array */
    C
    "exceptions.size == 0) {\n    genop_2(s, OP_GETCONST, cursp(), new_sym(s, MRC_SYM_1(StandardError)));" => "exceptions.size == 0) {\n    genop_1(s, OP_OCLASS, cursp());\n    genop_2(s, OP_GETMCNST, cursp(), new_sym(s, MRC_SYM_1(StandardError)));",
    "is StandardError */\n      genop_2(s, OP_GETCONST, cursp(), new_sym(s, MRC_SYM_1(StandardError)));" => "is StandardError */\n      genop_1(s, OP_OCLASS, cursp());\n      genop_2(s, OP_GETMCNST, cursp(), new_sym(s, MRC_SYM_1(StandardError)));",
    'if (ma > 0x1f || oa > 0x1f || pa > 0x1f || ka > 0x1f) {' => 'if (ma > 0x1f || oa > 0x1f || pa > 0x1f) {',
    '      | MRC_ARGS_KEY(ka, kd)' => '      | MRC_ARGS_KEY(ka > 0x1f ? 0x1f : ka, kd)',
    "  if (ka > 0 && mscope_lvar_name(s, m, kw_reg) == 0) return FALSE;\n" => "  if (ka == 0x1f) codegen_error(s, \"super without arguments in a method of more than 30 keywords\");\n  if (ka > 0 && mscope_lvar_name(s, m, kw_reg) == 0) return FALSE;\n",
    "    case PM_POST_EXECUTION_NODE:\n    {" => <<~C.chomp
          case PM_PRE_EXECUTION_NODE:
          {
            CAST(pre_execution);
            codegen(s, (mrc_node *)cast->statements, val);
            break;
          }
          case PM_ALIAS_GLOBAL_VARIABLE_NODE:
          {
            CAST(alias_global_variable);
            push();
            genop_2(s, OP_LOADSYM, cursp(), new_sym(s, ((pm_global_variable_read_node_t *)cast->new_name)->name));
            push();
            genop_2(s, OP_LOADSYM, cursp(), new_sym(s, ((pm_global_variable_read_node_t *)cast->old_name)->name));
            push();
            push();
            pop_n(4);
            genop_3(s, OP_SSEND, cursp(), new_sym(s, pm_constant_pool_insert_constant(&s->c->p->metadata_arena, &s->c->p->constant_pool, (const uint8_t *)"__alias_global_variable", 23)), 2);
            if (val) push();
            break;
          }
          case PM_POST_EXECUTION_NODE:
          {
    C
  },
  vm: {
    "  mrb_int m1 = MRB_ASPEC_REQ(a);\n\n  /* no other args */\n" => "  mrb_int m1 = MRB_ASPEC_REQ(a);\n\n  if (ci->kw && argc < 15 && mrb_hash_p(regs[argc+1]) && mrb_hash_empty_p(mrb, regs[argc+1]) && !MRB_ASPEC_KEY(a) && !MRB_ASPEC_KDICT(a)) {\n    regs[argc+1] = regs[argc+2];\n    ci->kw = 0;\n  }\n  /* no other args */\n",
    '"%s method \'%n\' called for %T", (priv ? "private" : "protected"), mid, recv);' => '"%s method \'%n\' called for %v", (priv ? "private" : "protected"), mid, core_gaps_described(mrb, recv));',
    '        RAISE_FORMAT(mrb, E_ARGUMENT_ERROR, "missing keyword: %v", k);' => "        mrb_value text = core_gaps_missing_keywords(mrb, irep, irep->syms[b]);\n        ci = mrb->c->ci;\n        RAISE_FORMAT(mrb, E_ARGUMENT_ERROR, \"%v\", text);",
    "        mrb_value key1 = mrb_hash_first_key(mrb, kdict);\n        RAISE_FORMAT(mrb, E_ARGUMENT_ERROR, \"unknown keyword: %v\", key1);" => "        mrb_value text = core_gaps_unknown_keywords(mrb, kdict);\n        ci = mrb->c->ci;\n        RAISE_FORMAT(mrb, E_ARGUMENT_ERROR, \"%v\", text);",
    "    mrb_str_cat_lit(mrb, str, \")\");\n  }\n  mrb_value exc = mrb_exc_new_str(mrb, E_ARGUMENT_ERROR, str);" => "    mrb_str_cat_lit(mrb, str, \")\");\n  }\n  str = core_gaps_with_required_keywords(mrb, str);\n  mrb_value exc = mrb_exc_new_str(mrb, E_ARGUMENT_ERROR, str);",
    "        /* should not happen (tt:string) */\n        regs[a] = mrb_nil_value();\n" => "        {\n          mrb_value text = core_gaps_frozen_text(mrb, &irep->pool[b]);\n          regs[a] = text;\n          mrb_gc_arena_restore(mrb, ai);\n        }\n",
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
    "    vis_err:;\n      if (n == 15) {" => "    vis_err:;\n      if (core_gaps_missing_p(mrb, self)) goto missing;\n      if (n == 15) {"
  },
  re_compile: {
    '#include "re_internal.h"' => <<~C.chomp,
      #include "re_internal.h"
      enum { RE_CAPTURES_OF_A_PATTERN = RE_MAX_CAPTURES };
      #undef RE_MAX_CAPTURES
      #define RE_MAX_CAPTURES 32
    C
    'if (c->num_captures >= RE_MAX_CAPTURES) {' => 'if (c->num_captures >= RE_CAPTURES_OF_A_PATTERN) {',
    "stays one a group field can hold. */\n      if (n > RE_MAX_CAPTURES) n = RE_MAX_CAPTURES;" => "stays one a group field can hold. */\n      if (n > RE_CAPTURES_OF_A_PATTERN) n = RE_CAPTURES_OF_A_PATTERN;",
    "        }\n        if (n > RE_MAX_CAPTURES) n = RE_MAX_CAPTURES;" => "        }\n        if (n > RE_CAPTURES_OF_A_PATTERN) n = RE_CAPTURES_OF_A_PATTERN;",
    'if (set) *set |= (uint32_t)1 << g;' => <<~C.chomp,
      if (set && g >= RE_MAX_CAPTURES) compile_error(c, "too many capture groups are specified");
              if (set) *set |= (uint32_t)1 << g;
    C
    '"other\0control\0format\0privateuse\0surrogate\0unassigned\0";' => <<~'C'.chomp,
      "other\0control\0format\0privateuse\0surrogate\0unassigned\0"
        "idstart\0xidstart\0idcontinue\0xidcontinue\0";
    C
    'static const uint32_t prop_gc_long_masks[40] = {' => 'static const uint32_t prop_gc_long_masks[44] = {',
    '(uint32_t)1 << 28, (uint32_t)1 << 29, /* C, Cc..Cn */' => <<~C.chomp,
      (uint32_t)1 << 28, (uint32_t)1 << 29, /* C, Cc..Cn */
        0x0000021Fu, 0x0000021Fu, 0x00000B7Fu, 0x00000B7Fu,
    C
    "  norm[n] = '\\0';\n  int posix_idx = posix_class_find(norm, n);" => <<~'C'.chomp,
        norm[n] = '\0';
        static const char *const unicode_names[][2] = { { "alphabetic", "alpha" }, { "uppercase", "upper" }, { "lowercase", "lower" }, { "whitespace", "space" } };
        for (size_t i = 0; i < sizeof(unicode_names) / sizeof(unicode_names[0]); i++) {
          if (strcmp(norm, unicode_names[i][0]) == 0) n = strlen(strcpy(norm, unicode_names[i][1]));
        }
        int posix_idx = posix_class_find(norm, n);
    C
    'if (c.has_call) resolve_calls(&c);' => <<~C.chomp
      if (c.has_call && c.num_captures > RE_MAX_CAPTURES) compile_error(&c, "too many capture groups are specified");
        if (c.has_call) resolve_calls(&c);
    C
  },
  re_internal: {
    '#define RE_MAX_CAPTURES 32' => '#define RE_MAX_CAPTURES 255'
  }
}
