#!/bin/sh
set -eu
spinel=${SPINEL:-tmp/spinel/bin/spinel}
"$spinel" --version
ruby -v
"$spinel" native/deck.rb -o tmp/deck
printf '# 一枚\r\n+++\r\n追記\r\n---\r\n# 二枚' > tmp/crlf.md
for source in native/example.md tmp/crlf.md ../UZUME.md; do
  ruby native/deck.rb "$source" > tmp/cruby.out
  tmp/deck "$source" > tmp/spinel.out
  diff -u tmp/cruby.out tmp/spinel.out
  if [ "$source" = native/example.md ]; then
    diff -u native/expected.txt tmp/cruby.out
  fi
  echo "PASS $source"
done
ruby native/dynamic.rb > tmp/eval.expected
if "$spinel" native/dynamic.rb -o tmp/dynamic > tmp/eval.log 2>&1 &&
   tmp/dynamic >tmp/eval.actual 2>>tmp/eval.log && cmp -s tmp/eval.expected tmp/eval.actual; then
  echo "eval now works for this example"
elif grep -q 'unsupported eval' tmp/eval.log; then
  echo "eval differs from CRuby:"
  head -c 360 tmp/eval.log
else
  cat tmp/eval.log
  exit 1
fi
