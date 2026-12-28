#!/bin/bash
# Typprüfung unter Linux: Attrappe statt Apple-Bibliotheken. Fehler außerhalb der Hauptdateien meldet der Compiler nicht.
O=/tmp/typen; rm -rf $O; mkdir -p $O
i=0
for f in $(find ZeusHUD Shared -name '*.swift'); do
  sed -E 's/^import (Foundation)$/import Foundation/; t; s/^(@preconcurrency )?import .*$/import Foundation/; s/#if targetEnvironment\(simulator\)/#if true/' "$f" > "$O/$(basename "$f")"
done
cp tests/attrappe/*.swift $O/
cd $O
for p in "$@"; do
  echo "=== $p"
  swiftc -frontend -typecheck -swift-version 5 -module-name ZeusHUD -primary-file "$p.swift" $(ls *.swift | grep -vx "$p.swift") 2>&1 | grep -E "^[A-Za-z+]+[.]swift:.*error:|^error|fatal error|crash backtrace" | sort -u | head -60
done
