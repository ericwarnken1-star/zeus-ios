#!/bin/bash
# Archiv bauen, signieren und zu TestFlight hochladen. Für GitHub und Codemagic gleich.
# Vorher läuft scripts/asc_prepare.py. Braucht ASC_KEY_ID, ASC_ISSUER_ID, KEY_PATH, TEAM_ID, BUILD_NO, ZWEIG und TMP_DIR.
set -eo pipefail
KID=$(printf '%s' "$ASC_KEY_ID" | tr -d '[:space:]'); ISS=$(printf '%s' "$ASC_ISSUER_ID" | tr -d '[:space:]'); TEAM=$(printf '%s' "$TEAM_ID" | tr -d '[:space:]')
export ASC_KEY_ID="$KID" ASC_ISSUER_ID="$ISS" KEY_PATH SIGN_DIR="$TMP_DIR/sign"
echo "Team: $TEAM, Build $BUILD_NO, Zweig $ZWEIG"

echo "== Archiv bauen"
xcodebuild archive -project ZeusHUD.xcodeproj -scheme ZeusHUD -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/DigiFit.xcarchive \
  CURRENT_PROJECT_VERSION="$BUILD_NO" DEVELOPMENT_TEAM="$TEAM" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" > archive.log 2>&1 || true
grep -E "error:|ARCHIVE (SUCCEEDED|FAILED)" archive.log | sort -u || true
grep -q "ARCHIVE SUCCEEDED" archive.log
# Berechtigungen (HealthKit) mitgeben, beim Export wird richtig signiert
APP=build/DigiFit.xcarchive/Products/Applications/ZeusHUD.app
for X in "$APP"/PlugIns/*.appex; do if [ -d "$X" ]; then codesign --force --sign - --entitlements ZeusWidgets/ZeusWidgets.entitlements --timestamp=none "$X"; fi; done
codesign --force --sign - --entitlements ZeusHUD/ZeusHUD.entitlements --timestamp=none "$APP"

echo "== Signieren"
# Zertifikat und Profile über die App Store Connect API (Xcodes Cloud-Signierung lehnt den Schlüssel ab)
python3 scripts/asc_sign.py
KC="$SIGN_DIR/build.keychain-db"; KCPW=$(openssl rand -hex 12)
security create-keychain -p "$KCPW" "$KC"
security set-keychain-settings -lut 7200 "$KC"
security unlock-keychain -p "$KCPW" "$KC"
security import "$SIGN_DIR/dist.p12" -k "$KC" -P "$(cat "$SIGN_DIR/p12pass")" -T /usr/bin/codesign -T /usr/bin/security
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KCPW" "$KC" >/dev/null
# shellcheck disable=SC2046
security list-keychains -d user -s "$KC" $(security list-keychains -d user | tr -d '"')
security find-identity -v -p codesigning "$KC" | tail -1   # ohne den Namen, das Protokoll auf GitHub ist öffentlich
IDENT=$(cat "$SIGN_DIR/identity")
PROFILES=$(python3 -c "import json,sys;print(''.join('<key>%s</key><string>%s</string>'%kv for kv in json.load(open(sys.argv[1])).items()))" "$SIGN_DIR/profiles.json")
# Was von testversion kommt, nimmt Apple nur für interne Tests an, es kann nicht in den App Store
if [ "$ZWEIG" = testversion ]; then NUR_INTERN="<true/>"; else NUR_INTERN="<false/>"; fi
cat > ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>export</string>
  <key>teamID</key><string>${TEAM}</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>${IDENT}</string>
  <key>provisioningProfiles</key><dict>${PROFILES}</dict>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>uploadSymbols</key><true/>
  <key>testFlightInternalTestingOnly</key>${NUR_INTERN}
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath build/DigiFit.xcarchive -exportOptionsPlist ExportOptions.plist -exportPath build/export \
  > export.log 2>&1 || { tail -60 export.log; exit 1; }
tail -5 export.log

echo "== Hochladen"
IPA=$(ls build/export/*.ipa | head -1); echo "IPA: $IPA"
mkdir -p ~/.appstoreconnect/private_keys && cp "$KEY_PATH" ~/.appstoreconnect/private_keys/
if xcrun altool --upload-app -f "$IPA" -t ios --apiKey "$KID" --apiIssuer "$ISS" --output-format json > upload.log 2>&1 \
   && ! grep -q '"product-errors"' upload.log; then
  tail -5 upload.log
else
  tail -30 upload.log
  command -v app-store-connect >/dev/null || exit 1
  echo "altool ging nicht, versuche Codemagic-Upload"
  APP_STORE_CONNECT_KEY_IDENTIFIER="$KID" APP_STORE_CONNECT_ISSUER_ID="$ISS" APP_STORE_CONNECT_PRIVATE_KEY="$(cat "$KEY_PATH")" \
    app-store-connect publish --path "$IPA"
fi
echo "Hochgeladen. Apple prüft den Build jetzt (meist 5–20 Minuten)."
if [ "$ZWEIG" = testversion ]; then python3 scripts/asc_tester.py || true; fi
