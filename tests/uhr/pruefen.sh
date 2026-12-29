#!/bin/bash
# Zifferblätter und Smart-Wecker ohne iPhone nachrechnen (dieselben Testfälle wie auf Android)
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -swift-version 5 ZeusHUD/BLE/WatchFaces.swift ZeusHUD/BLE/NightLock.swift ZeusHUD/Fitness/SmartWake.swift ZeusHUD/Fitness/Race.swift ZeusHUD/Fitness/ExerciseData.swift ZeusHUD/Fitness/ExerciseLibrary.swift ZeusHUD/Fitness/TrainingRules.swift ZeusHUD/Model/Models.swift tests/uhr/main.swift -o "$T/pruefen"
"$T/pruefen" tests/uhr
