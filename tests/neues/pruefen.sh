#!/bin/bash
# Regeln für Allergie-Warnung, Kalorienziel und „Was tut mir gut?“ ohne iPhone prüfen. testfaelle.json ist in allen Apps gleich.
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -swift-version 5 ZeusHUD/Fitness/{Allergy,KcalCheck,Good}.swift tests/neues/main.swift -o "$T/pruefen"
"$T/pruefen" tests/neues/testfaelle.json
