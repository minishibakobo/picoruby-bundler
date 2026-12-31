#ifndef SCRIPT_H
#define SCRIPT_H

#include <mruby.h>
#include <stddef.h>

struct script {
    char *text;
    size_t length;
    long moved;
};

MRB_API void script_turn(mrb_state *mrb, struct script *script);

#endif
