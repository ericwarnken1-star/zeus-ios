#!/bin/bash
# Routen zeichnen und werten ohne iPhone nachrechnen (dieselben Testfälle wie auf Android und im Web)
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -O -swift-version 5 ZeusHUD/Fitness/RouteDraw.swift ZeusHUD/Fitness/RouteFind.swift tests/routen/main.swift -o "$T/pruefen"
"$T/pruefen" tests/routen/testfaelle.json tests/routen/fertige-routen.json
