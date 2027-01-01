#ifndef SEAM_H
#define SEAM_H
#include <stddef.h>
#include <stdint.h>

typedef unsigned long word;

enum kind {
    KIND_NIL, KIND_FALSE, KIND_TRUE, KIND_UNDEF, KIND_SMALL, KIND_NAME, KIND_REAL,
    KIND_TEXT, KIND_LIST, KIND_FLOAT, KIND_INTEGER, KIND_OTHER, KIND_FOREIGN
};

enum access { ACCESS_PUBLIC, ACCESS_PRIVATE, ACCESS_PROTECTED };

#define READING_MOST 127
#define READING_TEXT -1

struct bytes {
    char *place;
    long length;
    long room;
    int inside;
    int reading;
    long lent;
};

struct call {
    void *body;
    int arity;
    int block;
    word extra;
    long index;
    uint32_t name;
    word self;
    word home;
    word given;
    word outer;
    int keywords;
    int native;
    long argc;
    const word *argv;
    void *carried;
    size_t place;
    int changed;
};

enum scoped { SCOPED_LINE, SCOPED_MATCH };

#define STANDING 5

#include "crossing.h"
#endif
