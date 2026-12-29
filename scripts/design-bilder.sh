#!/bin/bash
# Baut die App für den Simulator und macht Bildschirmfotos der wichtigsten Seiten mit Beispieldaten.
# Kleine Fassungen stehen als Text im Protokoll. Ohne Schlüssel, ohne Upload. Aufruf auf einem Mac im Repo.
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
  xcrun simctl privacy "$UDID" grant location de.zeushud.app || true   # sonst verdeckt die Frage nach dem Standort alle folgenden Bilder
}
shot() {
  xcrun simctl terminate "$UDID" de.zeushud.app 2>/dev/null || true
  xcrun simctl launch "$UDID" de.zeushud.app -screenshots YES -AppleLanguages "(de)" -AppleLocale de_DE $2 >/dev/null || true
  case "$2" in *lab.photo*.jpg*) sleep 150;; esac   # die Texterkennung braucht im Simulator lange
  # Auf langsamen Macs ist das Bild anfangs noch schwarz (kleine Datei): dann warten und neu aufnehmen
  for i in 1 2 3 4; do
    sleep 9
    xcrun simctl io "$UDID" screenshot "$SHOTS/$1.png" 2>/dev/null
    [ "$(stat -f %z "$SHOTS/$1.png")" -gt 250000 ] && break
    echo "$1: nach $((i * 9)) s noch leer"
  done
  pgrep -f "ZeusHUD.app/ZeusHUD" >/dev/null || echo "$1: App läuft nicht mehr"
  [ "$1" = warm ] && return
  # Gleich ins Protokoll, damit die Bilder da sind, auch wenn der Lauf am Zeitlimit abbricht
  sips -Z 1100 -s format jpeg -s formatOptions 70 "$SHOTS/$1.png" --out "$SHOTS/$1.jpg" >/dev/null
  echo "@@$1"; base64 -i "$SHOTS/$1.jpg" | fold -w 1000; echo; echo "@@ende"
}
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 || true
build .
# Der erste Start im frischen Simulator dauert lange, dieses Bild zählt nicht
shot warm "-zeus.tab 0 -zeus.design glas"; sleep 15; rm "$SHOTS/warm.png"
if [ -n "$BILDER" ]; then   # eigene Liste aus einer Datei, @ steht für den Ordner des Repos
  while read -r name args; do [ -n "$name" ] && shot "$name" "$args" </dev/null; done < <(sed "s|@|$PWD|g" "$BILDER")
else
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
fi
if [ -n "$KLEIN" ]; then   # eigene Liste für ein kleines iPhone (375 x 667 Punkte), zeigt, ob alles auf den Bildschirm passt
  GROSS="$UDID"
  if UDID=$(xcrun simctl create klein "iPhone SE (3rd generation)"); then
    xcrun simctl shutdown "$GROSS" || true
    xcrun simctl boot "$UDID" && xcrun simctl bootstatus "$UDID" -b
    xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 || true
    xcrun simctl install "$UDID" "$(find build/Build/Products -name "ZeusHUD.app" -maxdepth 3 | head -1)"
    xcrun simctl privacy "$UDID" grant location de.zeushud.app || true
    shot warm "-zeus.tab 0 -zeus.design glas"; sleep 15; rm "$SHOTS/warm.png"
    while read -r name args; do [ -n "$name" ] && shot "$name" "$args" </dev/null; done < "$KLEIN"
    xcrun simctl shutdown "$UDID" || true
    xcrun simctl delete "$UDID" || true
  else echo "Kein kleines iPhone da"; fi
  UDID="$GROSS"; xcrun simctl boot "$UDID" || true; xcrun simctl bootstatus "$UDID" -b
fi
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
