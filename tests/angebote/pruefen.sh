#!/bin/bash
# Regeln für Angebote und Vorrat ohne iPhone laufen lassen (dieselben Beispiele wie auf Android, OffersTest.kt)
set -e
cd "$(dirname "$0")/../.."
swiftc -parse ZeusHUD/Fitness/*.swift ZeusHUD/App/*.swift ZeusHUD/Cloud/*.swift ZeusHUD/Model/*.swift
T=$(mktemp -d)
for f in MealPlan Offers Pantry; do sed -e 's/^import SwiftUI$/import Foundation/' -e 's/#if targetEnvironment(simulator)/#if true/' ZeusHUD/Fitness/$f.swift > "$T/$f.swift"; done
swiftc -O -swift-version 5 "$T"/*.swift ZeusHUD/Fitness/{Recipes,Everyday,FoodSpeech,FamilyRules,Nutrients}.swift tests/essensplan/ersatz.swift tests/angebote/main.swift -o "$T/pruefen"
"$T/pruefen" ZeusHUD/Resources/maerkte.txt
