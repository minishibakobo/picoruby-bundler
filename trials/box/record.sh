# record.sh <name> <ext directory> : the same steps for every extension: what its own extconf.rb chose, and Init_ of its name
. "$S/env.sh"; B=$S/box; n=$1; d=$2; cd $d
defs=$(grep -E "^(DEFS|CPPFLAGS|CFLAGS|INCFLAGS) " Makefile | grep -oE "(^| )-D[A-Za-z_][^ ]*" | sort -u); ls extconf.h 2>/dev/null
args="--cflag -I$d"; for x in $defs; do args="$args --cflag $x"; done
srcs=$(grep -E "^ORIG_SRCS" Makefile | cut -d= -f2)
files=""; for s in $srcs; do for p in $s missing/$s; do [ -f $d/$p ] && files="$files $d/$p" && break; done; done
mkdir -p $B/out; cd $B/spinel; timeout 100 $W/cruby/bin/ruby tools/cext-record.rb --name $n --init Init_$n --output $B/out/$n.json --declarations $B/out/$n.rb --object-archive $B/out/$n.a $args $files
