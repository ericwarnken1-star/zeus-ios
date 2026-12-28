#!/bin/bash
# Regeln für Körpermaße ohne iPhone prüfen. testfaelle.json ist in allen Apps gleich.
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -swift-version 5 ZeusHUD/Fitness/Measures.swift tests/koerper/main.swift -o "$T/pruefen"
"$T/pruefen" tests/koerper/testfaelle.json
