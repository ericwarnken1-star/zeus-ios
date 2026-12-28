#!/bin/bash
# Tickets lesen und Regeln für Anhänge ohne iPhone prüfen
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -swift-version 5 ZeusHUD/Cloud/SupportModel.swift tests/support/main.swift -o "$T/pruefen"
"$T/pruefen"
