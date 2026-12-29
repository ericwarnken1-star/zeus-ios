#!/bin/bash
# Regeln, Speicher und KI-Anfrage des Trainingsplans ohne iPhone laufen lassen
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -parse ZeusHUD/Fitness/*.swift ZeusHUD/App/*.swift ZeusHUD/Cloud/*.swift ZeusHUD/Model/*.swift
cp ZeusHUD/Fitness/{TrainRules,ExerciseData,ExerciseLibrary}.swift "$T/"
sed -e 's/^import SwiftUI$/import Foundation/' ZeusHUD/Fitness/TrainPlan.swift > "$T/TrainPlan.swift"
sed -e 's/^import .*/import Foundation/' -e 's/#if targetEnvironment(simulator)/#if true/' ZeusHUD/Fitness/TrainRun.swift > "$T/TrainRun.swift"
sed -e '/^#if targetEnvironment/d' -e '/^#endif/d' ZeusHUD/Fitness/TrainPlanDemo.swift > "$T/TrainPlanDemo.swift"
sed -e 's/^import SwiftUI$/import Foundation/' ZeusHUD/Fitness/Catalog.swift > "$T/Catalog.swift"
# Von den Plänen nur die Logik, ohne die Seiten
sed -e 's/^import SwiftUI$/import Foundation/' -e '/^\/\/\/ Karte im Training-Reiter/,$d' ZeusHUD/Fitness/Plans.swift > "$T/Plans.swift"
{ echo 'import Foundation'; echo 'struct TrainDay { let week: Int; let day: Int }'; echo 'extension Plans { static var aiTraining: TrainingPlan? { nil } }'; } > "$T/mehr.swift"
swiftc -swift-version 5 "$T"/*.swift tests/trainingsplan/ersatz.swift tests/trainingsplan/main.swift -o "$T/pruefen"
"$T/pruefen"
