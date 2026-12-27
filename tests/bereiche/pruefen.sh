#!/bin/bash
# Regeln für „Meine Bereiche“ und zusammengelegte Seiten ohne iPhone prüfen. testfaelle.json ist in allen Apps gleich.
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -swift-version 5 ZeusHUD/App/AreaRules.swift tests/bereiche/main.swift -o "$T/pruefen"
"$T/pruefen" tests/bereiche/testfaelle.json
