. "$S/env.sh"; export L=$S/link; export PATH="$PATH:/usr/sbin"
for v in v410 v4010; do nice -n 10 bash $L/see/try.sh $L/$v/seen/ruby $L/see $L/$v/law2_fn.tsv $L/$v/law2.out 1500; echo "$v exit $? $(wc -l < $L/$v/law2.out)"; done
