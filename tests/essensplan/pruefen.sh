#!/bin/bash
# Schreibweise aller geänderten Dateien prüfen, dann die Logik des Essensplans ohne iPhone laufen lassen
set -e
cd "$(dirname "$0")/../.."
swiftc -parse ZeusHUD/Fitness/*.swift ZeusHUD/App/*.swift ZeusHUD/Cloud/*.swift
T=$(mktemp -d)
for f in MealPlan Offers Pantry; do sed -e 's/^import SwiftUI$/import Foundation/' -e 's/#if targetEnvironment(simulator)/#if true/' ZeusHUD/Fitness/$f.swift > "$T/$f.swift"; done
swiftc -swift-version 5 "$T"/*.swift ZeusHUD/Fitness/{Recipes,Everyday,FoodSpeech,FamilyRules,Nutrients}.swift tests/essensplan/ersatz.swift tests/essensplan/main.swift -o "$T/pruefen"
"$T/pruefen"
