"""App Store Connect vorbereiten: Bundle-ID mit HealthKit anlegen und prüfen, ob die App existiert.
Liest ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 aus der Umgebung."""
import json, os, sys, time, urllib.request, urllib.error
import jwt  # pyjwt

BUNDLE = os.environ.get("BUNDLE_ID", "de.zeushud.app")
key = os.environ["ASC_KEY_P8"].strip()
if "BEGIN PRIVATE KEY" not in key:
    print("::error::ASC_KEY_P8 sieht nicht wie der Inhalt der .p8-Datei aus (es fehlt -----BEGIN PRIVATE KEY-----).")
    sys.exit(1)
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"].strip(), "iat": int(time.time()), "exp": int(time.time()) + 1100,
                    "aud": "appstoreconnect-v1"}, key, algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"].strip(), "typ": "JWT"})

def api(path, method="GET", body=None):
    req = urllib.request.Request("https://api.appstoreconnect.apple.com" + path, method=method,
                                 data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            return r.status, json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")

st, r = api("/v1/bundleIds?filter[identifier]=" + BUNDLE + "&limit=200")
if st == 401:
    print("::error::App Store Connect lehnt den API-Schlüssel ab. Bitte ASC_KEY_ID, ASC_ISSUER_ID und ASC_KEY_P8 prüfen.")
    sys.exit(1)
match = [b for b in r.get("data", []) if b["attributes"]["identifier"] == BUNDLE]
if match:
    bid = match[0]["id"]
    print("Bundle-ID vorhanden:", BUNDLE)
else:
    st, r = api("/v1/bundleIds", "POST", {"data": {"type": "bundleIds", "attributes": {"identifier": BUNDLE, "name": "DigiFit", "platform": "IOS"}}})
    if st >= 300:
        print("::error::Bundle-ID konnte nicht angelegt werden:", json.dumps(r)[:600])
        sys.exit(1)
    bid = r["data"]["id"]
    print("Bundle-ID angelegt:", BUNDLE)

st, r = api("/v1/bundleIdCapabilities", "POST", {"data": {"type": "bundleIdCapabilities", "attributes": {"capabilityType": "HEALTHKIT"},
                                                          "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bid}}}}})
print("HealthKit:", "eingeschaltet" if st < 300 else ("schon an" if st == 409 else json.dumps(r)[:300]))

st, r = api("/v1/apps?filter[bundleId]=" + BUNDLE)
apps = [a for a in r.get("data", []) if a["attributes"]["bundleId"] == BUNDLE]
if not apps:
    print("::error::Die App ist in App Store Connect noch nicht angelegt. Bitte unter appstoreconnect.apple.com › Apps › + › Neue App anlegen: "
          "Plattform iOS, Name DigiFit (oder ein freier Name), Sprache Deutsch, Bundle-ID " + BUNDLE + ", SKU digifit. Danach diesen Lauf neu starten.")
    sys.exit(1)
print("App gefunden:", apps[0]["attributes"]["name"])
