#!/bin/bash
# Datei, Schuhe und Zeitprognose ohne iPhone nachrechnen (dieselben Testfälle wie auf Android und im Web)
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -O -swift-version 5 ZeusHUD/Fitness/Race.swift ZeusHUD/Fitness/ExerciseData.swift ZeusHUD/Fitness/ExerciseLibrary.swift ZeusHUD/Fitness/TrainingRules.swift ZeusHUD/Fitness/RunRules.swift tests/lauf/main.swift -o "$T/pruefen"
"$T/pruefen" tests/lauf/testfaelle.json
