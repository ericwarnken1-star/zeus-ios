#!/bin/bash
# Vergleicht die Typfehler (mit Attrappe) von zwei Ständen, damit nur neue Fehler übrig bleiben: vergleich.sh <Ordner alt> <Ordner neu>
eins() {
  O=/tmp/v-$2; rm -rf $O; mkdir -p $O
  for f in $(cd $1; find ZeusHUD Shared -name '*.swift'); do
    sed -E 's/^import (Foundation)$/import Foundation/; t; s/^(@preconcurrency )?import .*$/import Foundation/; s/#if targetEnvironment\(simulator\)/#if true/' "$1/$f" > "$O/$(basename "$f")"
  done
  cp tests/attrappe/*.swift $O/
  (cd $O; ls *.swift | grep -v Attrappe | xargs -P 4 -I{} bash -c 'swiftc -frontend -typecheck -swift-version 5 -module-name ZeusHUD -primary-file {} $(ls *.swift | grep -vx {}) 2>&1 | grep -E "^[A-Za-z+]+[.]swift:.*error:|fatal error|crash backtrace" | sort -u > /tmp/e-'$2'-{}.txt')
  cat /tmp/e-$2-*.txt | sort -u > /tmp/fehler-$2.txt; wc -l /tmp/fehler-$2.txt
}
eins $1 alt; eins $2 neu
echo "== neue Fehler"
# Zeilennummern weglassen, dann abziehen
python3 - <<'PY'
import re, collections
def r(p):
    c = collections.defaultdict(list)
    for z in open(p): c[re.sub(r':\d+:\d+:', ':', z.strip())].append(z.strip())
    return c
a, n = r('/tmp/fehler-alt.txt'), r('/tmp/fehler-neu.txt')
for k in n:
    if len(n[k]) > len(a.get(k, [])): print(len(a.get(k, [])), '->', len(n[k])); [print('   ', x[:230]) for x in n[k][:8]]
PY
echo "== Ende"
