. "$S/env.sh"; export W; L=$S/link
C=$W/cache/cruby/149c31e378308005379fb8ccaf649426ebb7a5e1
for p in "$C v410" "$L/src/ruby-4.0.10 v4010"; do set -- $p; nice -n 10 $L/observe.sh $1 $L/$2/seen > $L/$2/seen.log 2>&1; echo "$2 exit $?"; done
