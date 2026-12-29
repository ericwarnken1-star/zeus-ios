#!/bin/bash
# Regeln für kürzere Abläufe ohne iPhone nachrechnen (dieselben Testfälle wie auf Android und im Web)
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -O -swift-version 5 ZeusHUD/Fitness/Race.swift ZeusHUD/Fitness/ExerciseData.swift ZeusHUD/Fitness/ExerciseLibrary.swift ZeusHUD/Fitness/TrainingRules.swift ZeusHUD/Fitness/FlowRules.swift tests/ablaeufe/main.swift -o "$T/pruefen"
"$T/pruefen" tests/ablaeufe/testfaelle.json
