. "$S/env.sh"; export L=$S/link; export PATH="$PATH:/usr/sbin"
for v in v410 v4010; do nice -n 10 bash $L/see/try.sh $L/$v/seen/ruby $L/see $L/$v/rest_fn.tsv $L/$v/rest.out 900; echo "$v exit $? $(wc -l < $L/$v/rest.out)"; done
