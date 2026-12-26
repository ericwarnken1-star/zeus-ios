#!/bin/bash
# Baut die App für den Simulator und macht Bildschirmfotos vom Essensplan mit Beispieldaten.
# Kleine Fassungen stehen danach als Text im Protokoll. Ohne Schlüssel, ohne Upload. Aufruf auf einem Mac im Repo.
# Mit einem älteren Stand als Angabe (z. B. origin/main) entstehen dieselben Seiten zum Vergleich auch davon (Vorsilbe „alt-“).
set -e
OLD="$1"
command -v xcodegen >/dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install xcodegen >/dev/null 2>&1
UDID=$(xcrun simctl list devices available | grep -E "iPhone 1[5-9] Pro \(" | tail -1 | grep -oE "[0-9A-F-]{36}")
xcodebuild -version
xcrun simctl list devices available | grep "$UDID"
mkdir -p shots
SHOTS="$PWD/shots"

build() {   # Ordner
  (cd "$1" && xcodegen generate >/dev/null && xcodebuild -project ZeusHUD.xcodeproj -scheme ZeusHUD -configuration Release -destination "id=$UDID" \
    -derivedDataPath build CODE_SIGNING_ALLOWED=NO build > build.log 2>&1) || true
  grep -E "error:|BUILD (SUCCEEDED|FAILED)" "$1/build.log" | sort -u
  grep -q "BUILD SUCCEEDED" "$1/build.log"
  xcrun simctl uninstall "$UDID" de.zeushud.app 2>/dev/null || true
  xcrun simctl install "$UDID" "$(find "$1/build/Build/Products" -name "ZeusHUD.app" -maxdepth 3 | head -1)"
}
shot() {
  xcrun simctl terminate "$UDID" de.zeushud.app 2>/dev/null || true
  xcrun simctl launch "$UDID" de.zeushud.app -screenshots YES -AppleLanguages "(de)" -AppleLocale de_DE $2 >/dev/null || true
  # Auf langsamen Macs ist das Bild anfangs noch schwarz (kleine Datei): dann warten und neu aufnehmen
  for i in 1 2 3 4; do
    sleep 9
    xcrun simctl io "$UDID" screenshot "$SHOTS/$1.png" 2>/dev/null
    [ "$(stat -f %z "$SHOTS/$1.png")" -gt 250000 ] && break
    echo "$1: nach $((i * 9)) s noch leer"
  done
  pgrep -f "ZeusHUD.app/ZeusHUD" >/dev/null || echo "$1: App läuft nicht mehr"
}
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 || true
build .
# Der erste Start im frischen Simulator dauert lange, dieses Bild zählt nicht
shot warm "-zeus.tab 0 -zeus.design glas"; sleep 15; rm "$SHOTS/warm.png"
while read -r name args; do [ -n "$name" ] && shot "$name" "$args" </dev/null; done <<'LISTE'
essen -zeus.tab 2 -zeus.design glas
plan -screen essensplan -zeus.design glas
vorlieben -screen vorlieben -zeus.design glas
vorlieben-unten -screen vorlieben -zeus.design glas -scroll.y 1500
einkauf -screen einkauf -zeus.design glas
rezepte -screen rezepte -zeus.design glas
rezepte-hell -screen rezepte -zeus.design hell
rezepte-cyber -screen rezepte -zeus.design cyber
plan-hell -screen essensplan -zeus.design hell
vorlieben-cyber -screen vorlieben -zeus.design cyber
LISTE
if [ -n "$OLD" ]; then
  git worktree add -f ../alt "$OLD" && build ../alt
  shot warm "-zeus.tab 0 -zeus.design glas"; rm "$SHOTS/warm.png"
  while read -r name args; do [ -n "$name" ] && shot "alt-$name" "$args" </dev/null; done <<'LISTE'
glas-start -zeus.tab 0 -zeus.design glas
glas-seite2 -zeus.tab 0 -home.page 1 -zeus.design glas
glas-training -zeus.tab 1 -zeus.design glas
glas-essen -zeus.tab 2 -zeus.design glas
glas-coach -zeus.tab 3 -zeus.design glas
glas-tag -screen progress -zeus.design glas
glas-statistik -screen stats -zeus.design glas
glas-uhr -screen hud -zeus.design glas
hell-seite2 -zeus.tab 0 -home.page 1 -zeus.design hell
LISTE
fi
for f in shots/*.png; do
  n=$(basename "$f" .png)
  sips -Z 1100 -s format jpeg -s formatOptions 70 "$f" --out "$n.jpg" >/dev/null
  echo "@@$n"; base64 -i "$n.jpg" | fold -w 1000; echo
done
echo "@@ende"
