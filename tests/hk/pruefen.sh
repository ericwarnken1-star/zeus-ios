#!/bin/bash
# Apple-Health-Export und Schlafenszeit ohne iPhone nachrechnen
set -e
D=$(cd "$(dirname "$0")" && pwd); T=$(mktemp -d)
{ echo 'import Foundation'; sed '/^import /d' ZeusHUD/Health/HealthExporter.swift; } > $T/HealthExporter.swift
swiftc -swift-version 5 $D/Stubs.swift $T/HealthExporter.swift ZeusHUD/Model/Models.swift $D/main.swift -o $T/hk && $T/hk
mkdir $T/b; awk '/func scheduleBedtime/{on=1} on{print} on&&/^    }$/{exit}' ZeusHUD/Model/Notifier.swift > $T/f.txt
sed -e "/^\/\/HIER/{r $T/f.txt
d}" $D/Bett.swift.in > $T/b/main.swift
swiftc -swift-version 5 $T/b/main.swift -o $T/bett
for z in UTC-9 UTC-5 UTC-1 UTC+4 UTC+9 UTC+12; do echo "Zeitzone $z"; TZ=$z $T/bett; done
