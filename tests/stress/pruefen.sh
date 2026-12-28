#!/bin/bash
# Regel für die Stress-Kachel ohne iPhone prüfen (CoreBluetooth wird für Linux ersetzt)
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
{ echo 'struct CBUUID: Hashable { init(string: String) {} }'; sed '/^import CoreBluetooth/d' ZeusHUD/BLE/FitCloudProtocol.swift; } > "$T/FC.swift"
swiftc "$T/FC.swift" ZeusHUD/Model/Models.swift ZeusHUD/BLE/AlarmSync.swift ZeusHUD/BLE/WatchFeatures.swift tests/stress/main.swift -o "$T/pruefen"
"$T/pruefen"
