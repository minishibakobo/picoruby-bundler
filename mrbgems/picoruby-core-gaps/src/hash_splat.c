#define mrb_hash_merge hash_merge_hash
#include "hash.c"
#undef mrb_hash_merge

MRB_API void
mrb_hash_merge(mrb_state *mrb, mrb_value hash1, mrb_value hash2)
{
  if (mrb_nil_p(hash2)) return;
  if (!mrb_hash_p(hash2) && mrb_respond_to(mrb, hash2, MRB_SYM(to_hash))) {
    hash2 = mrb_funcall_argv(mrb, hash2, MRB_SYM(to_hash), 0, NULL);
  }
  hash_merge_hash(mrb, hash1, hash2);
}
