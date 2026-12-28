#!/bin/bash
# Regeln für Strava ohne iPhone nachrechnen (dieselben Testfälle wie auf Android und im Web)
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -swift-version 5 ZeusHUD/Fitness/StravaRules.swift tests/strava/main.swift -o "$T/pruefen"
"$T/pruefen" tests/strava/testfaelle.json
