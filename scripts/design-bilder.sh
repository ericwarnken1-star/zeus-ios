#!/bin/bash
# Baut die App für den Simulator und macht Bildschirmfotos der wichtigsten Seiten mit Beispieldaten.
# Kleine Fassungen stehen danach als Text im Protokoll. Ohne Schlüssel, ohne Upload. Aufruf auf einem Mac im Repo.
set -e
command -v xcodegen >/dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install xcodegen >/dev/null 2>&1
xcodegen generate
xcodebuild -version
UDID=$(xcrun simctl list devices available | grep -E "iPhone 1[5-9] Pro \(" | tail -1 | grep -oE "[0-9A-F-]{36}")
xcrun simctl list devices available | grep "$UDID"
xcodebuild -project ZeusHUD.xcodeproj -scheme ZeusHUD -configuration Release -destination "id=$UDID" \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build > build.log 2>&1 || true
grep -E "error:|BUILD (SUCCEEDED|FAILED)" build.log | sort -u
grep -q "BUILD SUCCEEDED" build.log
APP=$(find build/Build/Products -name "ZeusHUD.app" -maxdepth 3 | head -1)
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 || true
xcrun simctl install "$UDID" "$APP"
mkdir -p shots
shot() {
  xcrun simctl terminate "$UDID" de.zeushud.app 2>/dev/null || true
  xcrun simctl launch "$UDID" de.zeushud.app -screenshots YES -AppleLanguages "(de)" -AppleLocale de_DE $2 >/dev/null || true
  # Auf langsamen Macs ist das Bild anfangs noch schwarz (kleine Datei): dann warten und neu aufnehmen
  for i in 1 2 3 4; do
    sleep 9
    xcrun simctl io "$UDID" screenshot "shots/$1.png" 2>/dev/null
    [ "$(stat -f %z "shots/$1.png")" -gt 250000 ] && break
    echo "$1: nach $((i * 9)) s noch leer"
  done
  pgrep -f "ZeusHUD.app/ZeusHUD" >/dev/null || echo "$1: App läuft nicht mehr"
}
# Der erste Start im frischen Simulator dauert lange, dieses Bild zählt nicht
shot warm "-zeus.tab 0 -zeus.design glas"; sleep 15; rm shots/warm.png
while read -r name args; do [ -n "$name" ] && shot "$name" "$args" </dev/null; done <<'LISTE'
glas-start -zeus.tab 0 -zeus.design glas
glas-seite2 -zeus.tab 0 -home.page 1 -zeus.design glas
glas-seite2-unten -zeus.tab 0 -home.page 1 -zeus.design glas -scroll.y 900
glas-training -zeus.tab 1 -zeus.design glas
glas-training-unten -zeus.tab 1 -zeus.design glas -scroll.y 620
glas-essen -zeus.tab 2 -zeus.design glas
glas-essen-unten -zeus.tab 2 -zeus.design glas -scroll.y 700
glas-coach -zeus.tab 3 -zeus.design glas
glas-tag -screen progress -zeus.design glas
glas-tag-unten -screen progress -zeus.design glas -scroll.y 900
glas-statistik -screen stats -zeus.design glas
glas-statistik-unten -screen stats -zeus.design glas -scroll.y 640
glas-uhr -screen hud -zeus.design glas
glas-uhr-unten -screen hud -zeus.design glas -scroll.y 560
glas-gross -zeus.tab 0 -home.page 1 -zeus.design glas -zeus.bigText YES
hell-start -zeus.tab 0 -zeus.design hell
hell-seite2 -zeus.tab 0 -home.page 1 -zeus.design hell
hell-training -zeus.tab 1 -zeus.design hell
warm-start -zeus.tab 0 -zeus.design warm
warm-seite2 -zeus.tab 0 -home.page 1 -zeus.design warm
dunkel-tag -screen progress -zeus.design dunkel
cyber-seite2 -zeus.tab 0 -home.page 1 -zeus.design cyber
cyber-training -zeus.tab 1 -zeus.design cyber
LISTE
for f in shots/*.png; do
  n=$(basename "$f" .png)
  sips -Z 1300 -s format jpeg -s formatOptions 78 "$f" --out "$n.jpg" >/dev/null
  echo "@@$n"; base64 -i "$n.jpg" | fold -w 1000; echo
done
echo "@@ende"
