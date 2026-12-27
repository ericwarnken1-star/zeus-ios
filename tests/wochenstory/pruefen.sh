#!/bin/bash
# Regeln, Bildaufbau und Datensammlung der Wochen-Story ohne iPhone laufen lassen
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
# Zwei kleine Typen stehen in Dateien, die nur auf dem iPhone bauen
{ echo "import Foundation"; sed -n '/^struct LoggedWorkout/,/^}/p' ZeusHUD/Model/Workout.swift; sed -n '/^struct LiftSet/,/^}/p' ZeusHUD/Fitness/Strength.swift; } > "$T/Typen.swift"
swiftc -swift-version 5 ZeusHUD/Fitness/WeekStory.swift ZeusHUD/Fitness/WeekStories.swift ZeusHUD/Model/Models.swift "$T/Typen.swift" tests/wochenstory/main.swift -o "$T/pruefen"
"$T/pruefen" tests/wochenstory/testfaelle.json
