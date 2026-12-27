#!/bin/bash
# Umzug im Simulator: sichern, verändern, zurückholen, neu starten. Läuft nach tests/start/simulator.sh (die App ist dann schon installiert).
set -e
UDID=$(xcrun simctl list devices booted | grep -oE "[0-9A-F-]{36}" | head -1)
OUT="$(xcrun simctl get_app_container "$UDID" de.zeushud.app data)"
start() { xcrun simctl launch "$UDID" de.zeushud.app -zeus.noprompt YES -AppleLanguages "(de)" -AppleLocale de_DE "$@"; }
xcrun simctl terminate "$UDID" de.zeushud.app 2>/dev/null || true
rm -f "$OUT/Documents/start-test.json"
start -start.test umzug
for i in $(seq 1 40); do [ -s "$OUT/Documents/start-test.json" ] && break; sleep 2; done
cat "$OUT/Documents/start-test.json"; echo
sleep 4; xcrun simctl io "$UDID" screenshot shots/umzug-fertig.png
xcrun simctl terminate "$UDID" de.zeushud.app
start; sleep 12; xcrun simctl io "$UDID" screenshot shots/umzug-danach.png
xcrun simctl terminate "$UDID" de.zeushud.app
python3 - "$OUT" <<'PY'
import json, pathlib, plistlib, sys, time
root = pathlib.Path(sys.argv[1]); docs = root / "Documents"
o = json.loads((docs / "start-test.json").read_text())
soll = {"geheim": True, "falsch": "Das Passwort stimmt nicht, oder die Datei ist beschädigt.", "da": True, "rueckgaengig": True, "wiederDa": True}
falsch = {k: o.get(k) for k in soll if o.get(k) != soll[k]} | ({"fehler": o["fehler"]} if "fehler" in o else {})
for _ in range(15):   # iOS schreibt die Einstellungen etwas verzögert auf die Platte
    p = plistlib.loads((root / "Library/Preferences/de.zeushud.app.plist").read_bytes())
    if p.get("zeus.design") == "cyber" and "transfer.prefs" not in p: break
    time.sleep(2)
danach = {"Datei": json.loads((docs / "umzug-eins.json").read_text()) == ["Übung", 1], "Design": p.get("zeus.design") == "cyber", "Neues weg": "zeus.n.neu" not in p,
          "Merker weg": not {"transfer.prefs", "transfer.welcome"} & p.keys(), "Einführung zu": p.get("zeus.onboarded") in (True, 1)}
falsch |= {k: v for k, v in danach.items() if not v}
print("FALSCH", falsch) if falsch else print("Umzug: alles richtig")
sys.exit(1 if falsch else 0)
PY
