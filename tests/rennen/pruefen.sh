#!/bin/bash
# Rennen gegen sich selbst ohne iPhone nachrechnen (dieselben Testfälle wie auf Android und im Web)
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -O -swift-version 5 ZeusHUD/Fitness/Race.swift tests/rennen/main.swift -o "$T/pruefen"
"$T/pruefen" tests/rennen/testfaelle.json
