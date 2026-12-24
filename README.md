# DigiFit – iPhone-Fitness-App (für die Stahlgear Zeus 2.0 und andere Geräte)

Native iPhone-App (SwiftUI) im Cyberpunk/HUD-Look der Web-Vorlage. Sie verbindet sich per Bluetooth mit der Uhr
und schreibt die Werte in **Apple Health**.

## Was die App kann

| Bereich | Funktion | Geht nach Apple Health |
|---|---|---|
| Live | Puls (3D-Herz schlägt im Takt), SpO₂, Atmung, Blutdruck*, Stress | Atemfrequenz, Blutdruck (max. alle 5 min ein Wert) |
| Tag | Schritte, Distanz, Kalorien, Akku, Ruhepuls | Ruhepuls |
| Verlauf | Schritte, Puls, SpO₂, Stress, **Schlafphasen** der letzten Tage | Schritte, Distanz, Kalorien, Puls, SpO₂, Schlaf (Tief / Kern / REM / Wach) |
| Wecker | bis zu 8 Wecker lesen, ändern, an die Uhr senden | – |
| Erinnerungen | Bewegung, Trinken, automatische Pulsmessung | – |
| Uhr | Uhr finden, Zeit stellen, Anheben-Aktivierung, Nicht stören, „Handy finden“ von der Uhr aus | – |
| Mitteilungen | hoher Puls, auffälliger Ruhepuls, Akku schwach, Schlafbericht, Schrittziel, Uhr getrennt, Health aktualisiert (erscheinen über iOS auch auf der Uhr) | – |
| Training | Joggen, Gehen, Rad, Gym, HIIT mit Pulszonen, Dauer, Kalorien | Workout mit Pulsverlauf, Kalorien, Distanz |
| Statistik | Woche/Monat: Schritte, Schlafphasen, Puls (Min/Ø/Max), Ruhepuls | – |
| Blutdruck-Tagebuch | Foto vom Messgerät, Erkennung auf dem iPhone, Kontrolle vor dem Speichern, Übersicht mit Ø und Verlauf, CSV zum Teilen. Keine Bewertung der Werte (kein Medizinprodukt). Bleibt auf dem iPhone, nicht in Sync oder Sicherung | Blutdruck, Puls (abschaltbar) |
| Sonst | 8 Herz-Stile, CSV-Export, System-Log zum Teilen, Demo-Modus | – |

\* Blutdruck und Stress nur, wenn die Uhr sie im Live-Strom mitschickt.

**Kopplung:** Live-Puls, SpO₂, Atmung und Akku laufen *ohne* Kopplung. Für Verlauf, Schlaf, Wecker und Einstellungen
zeigt die App den Knopf **MIT UHR KOPPELN**. Erst dann fragt die Uhr nach einer Bestätigung. Danach kann es sein, dass
die FitCloudPro-App die Uhr neu koppeln muss.

**Doppelte Werte:** Jede Probe hat in Health eine feste ID. Wiederholtes Exportieren ersetzt Werte, statt sie doppelt zu zählen.

## Aufbau

```
project.yml                     Projektbeschreibung für XcodeGen (daraus entsteht das Xcode-Projekt)
.github/workflows/build-ipa.yml baut die .ipa auf einem Mac in der GitHub-Cloud
ZeusHUD/BLE/                    Bluetooth + FitCloudPro-Protokoll (Gadgetbridge-kompatibel)
ZeusHUD/Health/                 Apple-Health-Export
ZeusHUD/Model/                  Datenmodelle, Speicherung
ZeusHUD/UI/                     Oberfläche, 3D-Herz (SceneKit), HUD-Ringe
ZeusHUD/Resources/              App-Icon, Schriften (Orbitron, Rajdhani, JetBrains Mono, alle OFL)
```

## Bauen ohne Mac (GitHub Actions)

Siehe `ANLEITUNG.md`.

## Build für TestFlight
- GitHub Actions: `.github/workflows/testflight.yml` (bei jedem Push auf main).
- Ausweich-Weg Codemagic: `codemagic.yaml`, Variablengruppe `asc` (ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, APPLE_TEAM_ID). Startet ebenfalls bei jedem Push auf main.

Die Ziffernerkennung des Blutdruck-Tagebuchs (`ZeusHUD/Fitness/BPReader.swift`, Gewichte `ZeusHUD/Resources/Models/bp-reader.bin`) wurde unter anderem mit Bildern aus
[blood_pressure_monitors](https://universe.roboflow.com/lixiaoqing/blood_pressure_monitors) von lixiaoqing (Roboflow Universe, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)) trainiert, Ziffern neu beschriftet. Die Bilder selbst sind nicht enthalten. Android nutzt dieselbe Datei.
