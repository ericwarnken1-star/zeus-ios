#!/bin/bash
# „Essen ansagen“ ohne iPhone prüfen: Schreibweise, dann dieselben Sätze wie auf Android und im Web
set -e
cd "$(dirname "$0")/../.."
swiftc -parse ZeusHUD/Fitness/*.swift ZeusHUD/App/*.swift ZeusHUD/Cloud/*.swift
swiftc -O -swift-version 5 ZeusHUD/Fitness/{FoodSpeech,Nutrients}.swift tests/essen-sprache/main.swift -o /tmp/essen-sprache
/tmp/essen-sprache tests/essen-sprache ZeusHUD/Resources/lebensmittel.json
