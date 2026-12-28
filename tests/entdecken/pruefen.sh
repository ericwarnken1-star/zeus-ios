#!/bin/bash
# Suche unter „Entdecken“ ohne iPhone laufen lassen (dieselben Beispiele wie auf Android, EntdeckenTest.kt)
set -e
cd "$(dirname "$0")/../.."
swiftc -parse ZeusHUD/Fitness/*.swift ZeusHUD/App/*.swift ZeusHUD/Cloud/*.swift
T=$(mktemp -d)
for f in MealPlan Offers Pantry Discover; do sed -e 's/^import SwiftUI$/import Foundation/' -e 's/#if targetEnvironment(simulator)/#if true/' ZeusHUD/Fitness/$f.swift > "$T/$f.swift"; done
swiftc -O -swift-version 5 "$T"/*.swift ZeusHUD/Fitness/{Recipes,Everyday,FoodSpeech,FamilyRules,Nutrients}.swift tests/essensplan/ersatz.swift tests/entdecken/main.swift -o "$T/pruefen"
cp ZeusHUD/Resources/maerkte.txt "$T"
"$T/pruefen" ZeusHUD/Resources
