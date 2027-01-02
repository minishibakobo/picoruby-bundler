#!/bin/bash
# observe.sh <source> <place> : an unchanged CRuby in which every function keeps its own body, so that it can be called from outside
set -e
mkdir -p "$2"; cd "$2"
"$1"/configure --disable-install-doc --with-baseruby="$W/cruby/bin/ruby" CC=gcc RUSTC=no CPPFLAGS=-DUSE_MN_THREADS=0 optflags="-O0 -fno-inline -fkeep-static-functions -fkeep-inline-functions" debugflags=-g0
make -j3 ruby rbconfig.rb
