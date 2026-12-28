#!/bin/bash
# „Heute steht an“ ohne iPhone prüfen (dieselben Fälle wie auf Android, TodayTest.kt, und im Web)
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -swift-version 5 ZeusHUD/Fitness/Today.swift tests/heute/main.swift -o "$T/pruefen"
"$T/pruefen" tests/heute/faelle.json
