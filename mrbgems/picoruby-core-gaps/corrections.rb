CORE_GAPS_CORRECTIONS = {
  codegen: {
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
    'regs[b] = mrb_bool_value(!mrb_break_p(exc) && mrb_obj_is_kind_of(mrb, exc, ec));' => <<~C.chomp,
      mrb_bool rescued = !mrb_break_p(exc) && core_gaps_rescue_p(mrb, exc, ec);
            regs[b] = mrb_bool_value(rescued);
    C
  }
}
