#!/bin/bash
# Gemeinsame Einkaufsliste ohne iPhone prüfen. testfaelle.json ist in allen Apps gleich.
# Mit einer Adresse dahinter läuft auch der Weg mit Server: pruefen.sh http://127.0.0.1:54380
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
for f in MealPlan Offers Pantry FamilyList; do sed -e 's/^import SwiftUI$/import Foundation/' -e 's/#if targetEnvironment(simulator)/#if true/' ZeusHUD/Fitness/$f.swift > "$T/$f.swift"; done
swiftc -swift-version 5 "$T"/*.swift ZeusHUD/Fitness/{Recipes,Everyday,FoodSpeech,FamilyRules,Nutrients}.swift tests/familienliste/*.swift -o "$T/pruefen"
"$T/pruefen" tests/familienliste/testfaelle.json "$@"
