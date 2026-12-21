# ZEUS HUD – Ideen aus dem Markt (Stand 21.12.2026)

Vergleich mit Whoop, Oura, Apple Fitness / Apple Watch, Garmin Connect, Strava, Fitbod, Freeletics, MyFitnessPal und Yazio.
Bedingung für jede Idee: **ohne Mac** (Build läuft über GitHub Actions) und **ohne kostenpflichtigen Server**,
also alles auf dem iPhone, mit Apple Health, kostenlosen Apple-Frameworks (Vision, Core ML, MapKit, WidgetKit, ActivityKit)
oder kostenlosen offenen Daten (z. B. Open Food Facts).

**Schon vorhanden oder gerade im Bau (nicht wiederholt):** Live-Puls/SpO₂, Apple Health lesen/schreiben, Schlafphasen,
Training mit Pulszonen, Statistik, Ruhepuls-Warnung, Mitteilungen, Zusammenfassungen, Mini-Workouts,
Geräte-Erkennung per Foto, Ernährung mit Barcode, Wasser, Gewicht.

---

## Priorität 1 – größter Nutzen, wenig Aufwand

| # | Funktion | Vorbild | Wie ohne Server | Aufwand |
|---|---|---|---|---|
| 1 | **Tagesform-Wert („Bereitschaft“ 0–100)** aus Ruhepuls, HRV (falls Health sie hat), Schlafdauer/-qualität und Belastung der letzten Tage, mit einem Satz Empfehlung („heute locker“ / „heute Gas geben“) | Whoop Recovery, Oura Readiness, Garmin Body Battery, Apple Watch Readiness (neu), Wahoo My Readiness | Formel lokal: Abweichung vom eigenen 30-Tage-Mittel. Daten liegen schon vor | klein |
| 2 | **Belastung pro Tag („Strain“)** aus Minuten in Pulszonen (TRIMP), Ziel-Belastung passend zur Tagesform | Whoop Strain, Garmin Trainingsbelastung | Zonen-Minuten gibt es schon, nur Summe gewichten | klein |
| 3 | **Home-Screen- und Sperrbildschirm-Widgets** (Tagesform, Puls, Schritte, Wasser, Kalorien) | Oura, Garmin, Yazio | WidgetKit, Daten per App Group | klein–mittel |
| 4 | **Serien & Abzeichen** (Tage in Folge Schrittziel, Wasserziel, Training; Monats-Herausforderungen) | Apple Fitness Ringe/Awards, Strava Badges, Yazio | Rein lokal gespeichert | klein |
| 5 | **Schlaf-Score + Schlafenszeit-Empfehlung** (Schlafschuld, Regelmäßigkeit, „heute um 22:45 ins Bett“) | Oura, Whoop Sleep Planner | Schlafdaten schon da, lokale Berechnung + Mitteilung | klein |
| 6 | **Wochenbericht** jeden Sonntag als Mitteilung und Karte: Trend Ruhepuls, Schlaf, Training, Gewicht, Kalorien gegenüber Vorwoche | Oura Weekly, Garmin, Whoop Weekly | Lokale Mitteilung, Zusammenfassungen gibt es schon | klein |

## Priorität 2 – starke Funktionen, mittlerer Aufwand

| # | Funktion | Vorbild | Wie ohne Server | Aufwand |
|---|---|---|---|---|
| 7 | **Krafttraining-Logbuch** mit Sätzen/Wiederholungen/Gewicht, automatischer Steigerung („nächstes Mal +2,5 kg“), Muskel-Erholungs-Karte | Fitbod, Strava (seit 2026 auch Kraft), Hevy | Lokale Übungsliste (JSON in der App), Regel für Progression | mittel |
| 8 | **GPS-Lauf/Rad mit Karte**, Tempo, Splits, Puls von der Uhr, Strecke nach Health als Workout-Route | Strava, Garmin | Core Location + MapKit, HKWorkoutRouteBuilder | mittel |
| 9 | **Live-Aktivität / Dynamic Island** beim Training: Puls, Zone, Zeit auf dem Sperrbildschirm | Strava, Apple Fitness | ActivityKit, lokal aktualisiert | mittel |
| 10 | **Trainingspläne** (z. B. „5 km in 8 Wochen“, „Couch to Fit“, Freeletics-ähnliche Körpergewicht-Pläne), passen sich der Tagesform an | Freeletics Coach, Garmin Coach, Runna | Pläne als Datei in der App, Anpassung per Regel | mittel |
| 11 | **Fasten-Timer** (16:8 usw.) mit Mitteilungen, verknüpft mit Ernährungs-Tracker | Yazio, Zero | Lokaler Timer + Mitteilungen | klein |
| 12 | **Makro-Ziele & Rezepte/Lieblingsmahlzeiten** (Protein-Ziel aus Gewicht, Mahlzeit mit einem Tipp wiederholen) | MyFitnessPal, Yazio | Lokal, Nährwerte weiter aus Open Food Facts | klein–mittel |
| 13 | **Essen per Foto schätzen** (Gericht erkennen, Portion wählen) | MyFitnessPal Meal Scan, Yazio | Vision/Core ML-Modell im App-Bundle (z. B. Food-101), kein Server | mittel–groß |

## Priorität 3 – nett zu haben

| # | Funktion | Vorbild | Wie ohne Server | Aufwand |
|---|---|---|---|---|
| 14 | **Atem-/Entspannungsübung** mit Puls-Feedback von der Uhr (Puls sinkt sichtbar) | Apple Achtsamkeit, Whoop, Garmin Stress | Lokal, Achtsamkeitsminuten nach Health | klein |
| 15 | **Zyklus-Berücksichtigung** in Tagesform (falls Daten in Health) | Oura, Whoop | HealthKit lesen | klein |
| 16 | **Körpertemperatur-/Krankheits-Frühwarnung**: Ruhepuls + Atmung + HRV gleichzeitig über Normal → „Du wirst evtl. krank“ | Oura Symptom Radar, Whoop | Lokale Regel | klein |
| 17 | **Bestzeiten & persönliche Rekorde** (schnellster km, meiste Schritte, tiefster Ruhepuls) | Strava, Garmin | Lokal | klein |
| 18 | **Siri-Kurzbefehle / App Intents** („Hey Siri, 300 ml Wasser“, „Starte Training“) | Apple, Yazio | App Intents Framework | klein |
| 19 | **Teilen-Karten** (schönes Bild vom Training/Wochenbericht im HUD-Look zum Posten) | Strava, Whoop | SwiftUI ImageRenderer + Teilen-Menü | klein |
| 20 | **Fitness-Alter / VO₂max-Schätzung** aus Ruhepuls und Training | Garmin, Polar, Apple | Formel (z. B. Uth-Sørensen), VO₂max aus Health lesen falls vorhanden | klein |

---

## Bewusst weggelassen (bräuchten Server oder Geld)

- Freunde, Ranglisten, Clubs, Segmente (Strava) – braucht einen gemeinsamen Server.
- KI-Coach im Chat (Whoop Coach, Oura Advisor) – braucht ein bezahltes Sprachmodell. Eine regelbasierte Variante steckt in Idee 1, 5 und 6.
- Video-Kurse mit Trainern (Apple Fitness+) – Inhalte und Hosting kosten.
- Arzt-/Klinik-Anbindung, Blutwerte (Whoop Advanced Labs) – Dienstleister nötig.
- Cloud-Backup über eigenen Server. Alternative ohne Kosten: iCloud über CloudKit privat (kostenlos für den Nutzer), oder Export-Datei.

## Empfohlene Reihenfolge

1 → 2 → 5 → 3 → 4 → 6 (zusammen ein „Recovery-Paket“ wie Whoop/Oura, fast nur Rechnen auf vorhandenen Daten),
danach 7 und 9 für das Training, dann 8 und 10.

## Quellen

- [WHOOP – 2026 What's new](https://www.whoop.com/us/en/thelocker/2026-whats-new/)
- [WHOOP 2027 Features (the5krunner)](https://the5krunner.com/2026/12/01/whoop-2027-features/)
- [Apple Watch Readiness-Funktion (BGR)](https://www.bgr.com/2255461/apple-watch-whoop-readiness-score/)
- [Oura vs WHOOP 2026 (sensai.fit)](https://www.sensai.fit/blog/oura-vs-whoop-2026)
- [Wahoo My Readiness (bike-magazin)](https://www.bike-magazin.de/en/training/fitness/new-training-management-system-wahoo-launches-my-readiness-here-s-what-it-s-all-about/)
- [Strava: Krafttraining mit Sätzen/Wiederholungen (9to5mac)](https://9to5mac.com/2026/05/21/strava-adds-dedicated-strength-training-support-for-sets-reps-weight-and-muscle-groups/)
- [Beste Fitness-Apps 2026 (Android Central)](https://www.androidcentral.com/apps-software/best-health-fitness-diet-apps-for-hitting-your-resolutions-and-getting-healthier)
