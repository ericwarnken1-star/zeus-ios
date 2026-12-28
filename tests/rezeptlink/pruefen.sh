#!/bin/bash
# Ballaststoffe, Zucker, Salz und Rezepte per Link ohne iPhone prüfen. testfaelle.json ist in allen Apps gleich.
set -e
cd "$(dirname "$0")/../.."
if command -v node >/dev/null; then node --experimental-strip-types --no-warnings tests/rezeptlink/server.mjs || node -e 'process.exit(+process.versions.node.split(".")[0] >= 22 ? 1 : 0)'; fi
T=$(mktemp -d)
for f in MealPlan Offers Pantry; do sed -e 's/^import SwiftUI$/import Foundation/' -e 's/#if targetEnvironment(simulator)/#if true/' ZeusHUD/Fitness/$f.swift > "$T/$f.swift"; done
swiftc -swift-version 5 "$T"/*.swift ZeusHUD/Fitness/{Recipes,Everyday,FoodSpeech,FamilyRules,Nutrients,RecipeLink}.swift tests/essensplan/ersatz.swift tests/rezeptlink/main.swift -o "$T/pruefen"
"$T/pruefen" tests/rezeptlink/testfaelle.json ZeusHUD/Resources/lebensmittel.json
