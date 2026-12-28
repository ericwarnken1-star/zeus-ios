#!/bin/bash
# Regeln fürs Konto prüfen (läuft auch unter Linux mit swiftc)
set -e; cd "$(dirname "$0")/../.."; T=$(mktemp -d)
swiftc ZeusHUD/Cloud/AccountRules.swift tests/konto/main.swift -o "$T/konto" && "$T/konto"
