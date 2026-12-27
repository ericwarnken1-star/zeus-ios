#!/bin/bash
# „Jetzt geöffnet“ und Medikamenten-Vorrat ohne iPhone prüfen (dieselben Fälle wie auf Android und im Web)
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -swift-version 5 ZeusHUD/Fitness/OpenHours.swift ZeusHUD/Fitness/MedStock.swift ZeusHUD/Cloud/CoachLine.swift tests/gesundheit/main.swift -o "$T/pruefen"
TZ=Europe/Berlin "$T/pruefen" tests/gesundheit/testfaelle.json
