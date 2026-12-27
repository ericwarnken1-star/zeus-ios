#!/bin/bash
# Verbindung zur Uhr ohne iPhone prüfen: Nachrichten zusammensetzen, Überwachung, Protokoll
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
{ echo 'struct CBUUID: Hashable { init(string: String) {} }'; sed '/^import CoreBluetooth/d' ZeusHUD/BLE/FitCloudProtocol.swift; } > "$T/FC.swift"
swiftc -swift-version 5 "$T/FC.swift" ZeusHUD/Model/Models.swift ZeusHUD/BLE/LinkGuard.swift tests/verbindung/main.swift -o "$T/pruefen"
"$T/pruefen"
