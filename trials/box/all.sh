. "$S/env.sh"; B=$S/box; export LC_ALL=C.UTF-8
: > $B/all.tsv
for g in $(ls $W/quick/published/gems); do
  for e in $(cd $W/quick/published/gems/$g && find ext -name extconf.rb 2>/dev/null); do
    d=$B/ext/$g/$(dirname $e); [ -d $B/ext/$g ] || cp -a $W/quick/published/gems/$g $B/ext/; cd $d
    timeout 60 $W/cruby/bin/ruby extconf.rb > $B/x.log 2>&1 </dev/null || { echo -e "$g\t$e\textconf fails" >> $B/all.tsv; continue; }
    n=$(grep -E "^TARGET_NAME" Makefile | cut -d= -f2 | tr -d ' '); [ -n "$n" ] || { echo -e "$g\t$e\tno extension asked" >> $B/all.tsv; continue; }
    timeout 100 bash $B/record.sh $n $d > $B/x.log 2>&1 </dev/null; s=$?
    echo -e "$g\t$n\texit $s\t$(grep -E 'error|refus|unknown|not |spinel cext' $B/x.log | grep -v warning | head -3 | tr '\n' ' ' | sed "s#$S/##g" | cut -c1-300)" >> $B/all.tsv
  done
done; echo done >> $B/all.tsv
