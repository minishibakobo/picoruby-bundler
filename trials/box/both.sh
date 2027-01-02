# both.sh <RubyGem> <first file> <script> : the same script on CRuby and on PicoRuby with the box
. "$S/env.sh"; B=$S/box; G=$W/cn/v/ruby/4.1.0/gems/$1/lib; export LC_ALL=C.UTF-8 WIRE=$B/wire CR=$W/cruby/bin/ruby
t() { local a=$(date +%s.%N); "$@"; echo "exit $?"; echo "$(echo "$(date +%s.%N)-$a"|bc)s" >&2; }
echo "load '$G/$2'; load '$3'" > $B/c.rb; echo "\$LOAD_PATH.unshift '$WIRE', '$G'; require 'hook'; load '$G/$2'; load '$3'" > $B/p.rb
t timeout 60 $CR -I$G $B/c.rb > $B/c.out 2> $B/c.err; t timeout 60 $S/ride/picoruby/build/host/bin/picoruby $B/p.rb > $B/p.out 2> $B/p.err
echo "CRuby $(tail -1 $B/c.err) PicoRuby $(tail -1 $B/p.err); lines $(wc -l < $B/c.out), differ $(diff $B/c.out $B/p.out | grep -c '^<')"; diff $B/c.out $B/p.out | head -${4:-20} | cut -c1-200; grep -v '^[0-9.]*s$' $B/p.err | tail -6 | sed "s#$S/##g" | cut -c1-250
