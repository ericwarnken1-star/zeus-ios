# Anleitung: ZEUS HUD aufs iPhone bringen (nur mit Windows-PC)

Du brauchst: Windows-PC, iPhone + Kabel, eine Apple-ID, ca. 30 Minuten.
Kosten: keine. Mit einer kostenlosen Apple-ID läuft die App **7 Tage**, dann einfach neu installieren (Schritt 5).

## 1. GitHub-Konto anlegen (einmalig)

1. Auf https://github.com/signup gehen, E-Mail, Passwort und Benutzernamen eingeben, E-Mail bestätigen.
2. Den kostenlosen Plan wählen. GitHub baut die App später auf einem Mac in der Cloud.

## 2. Neues Repository anlegen

1. Oben rechts auf **+** → **New repository**.
2. Name: `zeus-ios`. Sichtbarkeit: **Private** ist okay (kostenlos sind 2.000 Build-Minuten im Monat, ein Build dauert ca. 5–10 min; Mac-Minuten zählen 10-fach, das reicht für etwa 10–20 Builds im Monat). Mit **Public** sind die Builds unbegrenzt kostenlos.
3. Haken bei „Add a README“ **nicht** setzen. **Create repository** klicken.

## 3. Dateien hochladen

1. Die Datei `zeus-ios.zip` auf deinem Desktop entpacken (Rechtsklick → Alle extrahieren).
2. Im neuen Repository auf **uploading an existing file** klicken.
3. Den **Inhalt** des entpackten Ordners `zeus-ios` (nicht den Ordner selbst) ins Browserfenster ziehen,
   also `project.yml`, `README.md`, `ANLEITUNG.md`, `.gitignore`, die Ordner `ZeusHUD` und `.github`.
   Tipp: Im Explorer unter **Ansicht → Ausgeblendete Elemente** einschalten, damit du `.github` siehst.
4. Unten **Commit changes** klicken.
5. Prüfen: Im Repository muss es den Ordner `.github/workflows/build-ipa.yml` geben.
   Fehlt er: **Add file → Create new file**, als Namen `.github/workflows/build-ipa.yml` eintippen,
   den Inhalt der Datei aus dem entpackten Ordner (mit Editor öffnen) hineinkopieren, **Commit changes**.

## 4. App bauen lassen und herunterladen

1. Im Repository oben auf **Actions** klicken. Falls gefragt: **I understand my workflows, go ahead and enable them**.
2. Links **iPhone-App bauen (.ipa)** → rechts **Run workflow** → **Run workflow**. (Nach dem Hochladen startet er meist schon von selbst.)
3. Nach 5–10 Minuten wird der Lauf grün ✓. Draufklicken, unten unter **Artifacts** liegt **ZeusHUD-ipa**. Herunterladen und entpacken: darin ist `ZeusHUD.ipa`.
4. Wird der Lauf rot ✗: Draufklicken, unter Artifacts `build-log` herunterladen und mir schicken (oder einen Screenshot der roten Fehlerzeilen). Ich korrigiere den Code.

## 5. Mit Sideloadly aufs iPhone

1. **iTunes für Windows** von apple.com installieren (nicht aus dem Microsoft Store), damit Windows das iPhone erkennt.
2. **Sideloadly** von https://sideloadly.io herunterladen und installieren.
3. iPhone per Kabel anschließen, entsperren, „Diesem Computer vertrauen“ bestätigen.
4. In Sideloadly: `ZeusHUD.ipa` ins Fenster ziehen, deine Apple-ID eintragen, **Start**. Passwort und ggf. Bestätigungscode eingeben.
5. Auf dem iPhone: **Einstellungen → Allgemein → VPN und Geräteverwaltung** → deine Apple-ID → **Vertrauen**.
6. Ab iOS 16: **Einstellungen → Datenschutz & Sicherheit → Entwicklermodus** einschalten, iPhone neu starten, bestätigen.

## 6. Erster Start

1. App öffnen, Bluetooth erlauben.
2. **VERBINDEN** → „Zeus 2.0“ antippen. Nach ca. 12 Sekunden kommen Puls und SpO₂.
3. Für Schlaf und Verlauf: **MIT UHR KOPPELN** und auf der Uhr bestätigen. Achtung: Danach muss die FitCloudPro-App die Uhr eventuell neu koppeln. Wenn du FitCloudPro weiter nutzen willst, lass das weg.
4. **VERLAUF HOLEN**. Beim ersten Mal fragt Apple Health nach Erlaubnis: **Alle aktivieren** → **Erlauben**.
5. In der Health-App unter **Schlaf**, **Herz**, **Aktivität** und **Atmung** siehst du die Werte. Quelle: „ZEUS HUD“.

Die App merkt sich die Uhr und verbindet sich beim nächsten Start (auch im Hintergrund) von selbst wieder.

## Mitteilungen

- **Mitteilungen der App** (hoher Puls, Akku schwach, Schlafbericht, Schrittziel, Uhr getrennt, Health aktualisiert) stellst du in der App unter **MITTEILUNGEN** ein. Beim ersten Start „Mitteilungen erlauben“ antippen. Mit **TEST-MITTEILUNG** prüfst du, ob alles ankommt.
- **iPhone-Mitteilungen auf der Uhr** (WhatsApp, Anrufe, SMS und auch die Meldungen dieser App) schickt iOS selbst an die Uhr. Dafür muss die Uhr einmal mit dem iPhone gekoppelt sein: Wenn beim Verbinden eine Bluetooth-Kopplungsanfrage von iOS kommt, **Koppeln** antippen und danach **Mitteilungen teilen** erlauben (iPhone: Einstellungen → Bluetooth → Zeus 2.0 → ⓘ). Welche Apps die Uhr anzeigt, stellst du in der FitCloudPro-App ein.

## Wenn etwas nicht geht

- **Sideloadly meldet ein Problem mit HealthKit:** In Sideloadly unter *Advanced Options* „Signing mode: Apple ID Sideload“ lassen und es erneut versuchen. Schick mir sonst die Fehlermeldung.
- **Keine Werte:** Uhr richtig am Handgelenk? In der App unten **SYSTEM-LOG** öffnen → **LOG TEILEN** und mir schicken.
- **Nach 7 Tagen startet die App nicht mehr:** Schritt 5 wiederholen (Daten in der App und in Health bleiben erhalten).
