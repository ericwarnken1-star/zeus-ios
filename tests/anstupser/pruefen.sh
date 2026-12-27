#!/bin/bash
# Fluselos Anstupser ohne iPhone prüfen (dieselben Testfälle wie auf Android und im Web)
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -swift-version 5 ZeusHUD/Fitness/Nudge.swift tests/anstupser/main.swift -o "$T/pruefen"
"$T/pruefen" tests/anstupser/testfaelle.json
