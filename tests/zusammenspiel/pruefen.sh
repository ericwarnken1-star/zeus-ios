#!/bin/bash
# Regeln für Schlaf, Training und Essen ohne iPhone prüfen. testfaelle.json ist in allen Apps gleich.
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
# Kleine Typen aus Dateien, die nur auf dem iPhone bauen
{ echo "import Foundation"
  sed -n '/^struct MealPrefs/,/^}/p; /^struct Ingredient/p' ZeusHUD/Fitness/MealPlan.swift
  echo "enum MealPlans {"; sed -n '/nonisolated static func stem/,/^    }/p' ZeusHUD/Fitness/MealPlan.swift | sed 's/nonisolated //'; echo "}"
  echo "struct FoodEntry {"; sed -n '/^    enum Meal/,/^    }/p' ZeusHUD/Fitness/Nutrition.swift; echo "}"
  echo "struct PlanSession {"; sed -n '/^    enum Kind/,/^    }/p' ZeusHUD/Fitness/Plans.swift; echo "}"; } > "$T/Typen.swift"
swiftc -swift-version 5 ZeusHUD/Fitness/Tune.swift "$T/Typen.swift" tests/zusammenspiel/main.swift -o "$T/pruefen"
"$T/pruefen" tests/zusammenspiel/testfaelle.json ZeusHUD/Resources/nachtraining.json
