#!/bin/bash
# Regeln für „Essen hinzufügen“ und die Einkaufsliste ohne iPhone prüfen. testfaelle.json ist in allen Apps gleich.
set -e
cd "$(dirname "$0")/../.."
swiftc -parse ZeusHUD/Fitness/*.swift ZeusHUD/App/*.swift ZeusHUD/Cloud/*.swift
T=$(mktemp -d)
for f in MealPlan Offers Pantry; do sed -e 's/^import SwiftUI$/import Foundation/' -e 's/#if targetEnvironment(simulator)/#if true/' ZeusHUD/Fitness/$f.swift > "$T/$f.swift"; done
swiftc -swift-version 5 "$T"/*.swift ZeusHUD/Fitness/{Recipes,Everyday,FoodSpeech,FamilyRules,Nutrients}.swift tests/essensplan/ersatz.swift tests/essen-einkauf/main.swift -o "$T/pruefen"
"$T/pruefen" tests/essen-einkauf/testfaelle.json ZeusHUD/Resources/lebensmittel.json
