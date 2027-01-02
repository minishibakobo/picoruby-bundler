#!/bin/bash
# try.sh <ruby> <see directory> <functions> <out>
Z=$(nm "$1" | awk '$3=="rb_define_method"{print $1}')
SEE="$2" ZERO="$Z" unshare -mpnf sh -c 'mount --make-rprivate / ; mount -t proc proc /proc; mount -o remount,ro,bind / / 2>/dev/null; cd /; exec timeout -k 5 "$5" "$1" --disable-gems "$2/see.rb" "$3"' sh "$1" "$L/see" "$3" x "${5:-600}" > "$4" 2> "$4.err" </dev/null
