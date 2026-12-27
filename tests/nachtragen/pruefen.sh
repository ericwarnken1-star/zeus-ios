#!/bin/bash
# Regeln von „Training nachtragen“ ohne iPhone prüfen (dieselben Zahlen wie auf Android, EinstellungenTest.kt, und im Web)
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -swift-version 5 ZeusHUD/Fitness/LateWorkout.swift ZeusHUD/Fitness/Body.swift tests/nachtragen/main.swift -o "$T/pruefen"
"$T/pruefen"
