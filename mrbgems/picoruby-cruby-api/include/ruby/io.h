#ifndef PICORUBY_CRUBY_API_RUBY_IO_H
#define PICORUBY_CRUBY_API_RUBY_IO_H

#include "../ruby.h"

typedef struct {
  int fd;
} rb_io_t;

#define GetOpenFile(io, file) ((file) = &(rb_io_t){ NUM2INT(rb_funcall(io, rb_intern("fileno"), 0)) })
FILE *rb_io_stdio_file(rb_io_t *file);

#endif
