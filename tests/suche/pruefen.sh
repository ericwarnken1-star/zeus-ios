#!/bin/bash
# Suche ohne iPhone prüfen (dieselben Fälle wie auf Android, FinderTest.kt, und im Web)
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -swift-version 5 ZeusHUD/App/Finder.swift tests/suche/main.swift -o "$T/pruefen"
"$T/pruefen" tests/suche/faelle.json
