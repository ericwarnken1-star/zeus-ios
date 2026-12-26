#!/bin/bash
# Echter erster Start im Simulator, nach scripts/design-bilder.sh (die App ist dann schon installiert)
set -e
UDID=$(xcrun simctl list devices booted | grep -oE "[0-9A-F-]{36}" | head -1)
xcrun simctl terminate "$UDID" de.zeushud.app 2>/dev/null || true
APP=$(find build/Build/Products -name "ZeusHUD.app" -maxdepth 3 | head -1)
xcrun simctl uninstall "$UDID" de.zeushud.app; xcrun simctl install "$UDID" "$APP"
xcrun simctl launch "$UDID" de.zeushud.app -start.test alles -zeus.noprompt YES -AppleLanguages "(de)" -AppleLocale de_DE
sleep 9;  xcrun simctl io "$UDID" screenshot shots/echt-start.png
sleep 12; xcrun simctl io "$UDID" screenshot shots/echt-uhr.png
OUT="$(xcrun simctl get_app_container "$UDID" de.zeushud.app data)/Documents"
for i in $(seq 1 20); do [ -s "$OUT/start-test.json" ] && break; sleep 2; done
cat "$OUT/start-test.json"; echo
ls "$OUT"
python3 - "$OUT" <<'PY'
import json, sys
o = json.load(open(sys.argv[1] + "/start-test.json"))
soll = {"einfuehrung": True, "alter": 60, "gewicht": 71, "kg": 70.5, "kcal": 1650, "fertig": True, "seite": ["uhr"], "anleitung": "uhr", "gesucht": True, "weg": True, "zurueck": 1, "leisteWeg": True}
falsch = {k: o.get(k) for k in soll if o.get(k) != soll[k]}
b = json.load(open(sys.argv[1] + "/body.json"))
assert b == {"cm": 165, "male": False, "activity": 1, "aim": -1, "asked": True}, b
print("FALSCH", falsch) if falsch else print("Erster Start: alles richtig")
sys.exit(1 if falsch else 0)
PY
