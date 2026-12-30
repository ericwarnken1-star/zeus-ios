#!/bin/bash
# Übungs-Bibliothek und eigene Änderungen am Plan ohne iPhone nachrechnen (dieselben Testfälle wie auf Android und im Web)
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d); F=ZeusHUD/Fitness
swiftc -parse $F/*.swift ZeusHUD/App/*.swift
sed -e 's/^import SwiftUI$/import Foundation/' $F/Catalog.swift > "$T/Catalog.swift"
swiftc -O -swift-version 5 "$T/Catalog.swift" $F/{ExerciseData,ExerciseLibrary,ExerciseSearch,MiniRules,TrainRules,TrainEdit}.swift tests/uebungen/main.swift -o "$T/pruefen"
"$T/pruefen" tests/uebungen/testfaelle.json ZeusHUD/Resources/uebungen
