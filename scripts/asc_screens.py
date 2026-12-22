"""Bildschirmfotos zu App Store Connect hochladen (iPhone 6,9 Zoll, de-DE) und
das Prüf-Bildschirmfoto für beide Abos setzen. Ersetzt vorhandene Fotos im Satz.
Argumente: Ordner mit PNGs (Reihenfolge nach Dateiname), Datei für das Abo-Prüffoto."""
import hashlib, json, os, sys, time, urllib.request, urllib.error
import jwt

BUNDLE = "de.zeushud.app"
key = open(os.environ.get("KEY_PATH") or os.path.join(os.environ.get("RUNNER_TEMP", "/tmp"), "keys", "AuthKey_" + os.environ["ASC_KEY_ID"].strip() + ".p8")).read()
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"].strip(), "iat": int(time.time()), "exp": int(time.time()) + 1100,
                    "aud": "appstoreconnect-v1"}, key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"].strip(), "typ": "JWT"})

def api(path, method="GET", body=None):
    url = path if path.startswith("http") else "https://api.appstoreconnect.apple.com" + path
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            t = r.read()
            return r.status, (json.loads(t) if t else {})
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")

def upload(kind, attrs_rel, path):
    data = open(path, "rb").read()
    st, r = api(f"/v1/{kind}", "POST", {"data": {"type": kind, "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)},
                                                  "relationships": attrs_rel}})
    if st >= 300:
        print("::error::Anlegen fehlgeschlagen", path, json.dumps(r)[:400]); return False
    obj = r["data"]
    for op in obj["attributes"]["uploadOperations"]:
        chunk = data[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], method=op["method"], data=chunk,
                                     headers={h["name"]: h["value"] for h in op["requestHeaders"]})
        urllib.request.urlopen(req).read()
    st, r = api(f"/v1/{kind}/{obj['id']}", "PATCH", {"data": {"type": kind, "id": obj["id"],
               "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    print("hochgeladen" if st < 300 else "::error::Bestätigen fehlgeschlagen", os.path.basename(path), "" if st < 300 else json.dumps(r)[:300])
    return st < 300

folder, review = sys.argv[1], sys.argv[2]
st, r = api(f"/v1/apps?filter[bundleId]={BUNDLE}")
app = r["data"][0]["id"]
st, r = api(f"/v1/apps/{app}/appStoreVersions?filter[platform]=IOS&filter[appStoreState]=PREPARE_FOR_SUBMISSION,DEVELOPER_REJECTED,REJECTED,METADATA_REJECTED")
ver = r["data"][0]["id"]
st, r = api(f"/v1/appStoreVersions/{ver}/appStoreVersionLocalizations")
locs = [l for l in r["data"] if l["attributes"]["locale"] == "de-DE"]
loc = locs[0]["id"]
st, r = api(f"/v1/appStoreVersionLocalizations/{loc}/appScreenshotSets")
sets = [s for s in r["data"] if s["attributes"]["screenshotDisplayType"] == "APP_IPHONE_67"]
if sets:
    sid = sets[0]["id"]
    st, r = api(f"/v1/appScreenshotSets/{sid}/appScreenshots")
    for s in r.get("data", []):
        api(f"/v1/appScreenshots/{s['id']}", "DELETE")
else:
    st, r = api("/v1/appScreenshotSets", "POST", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": "APP_IPHONE_67"},
                 "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc}}}}})
    sid = r["data"]["id"]
for f in sorted(os.listdir(folder))[:10]:
    if f.endswith(".png"):
        upload("appScreenshots", {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": sid}}}, os.path.join(folder, f))

# Abo-Prüffoto (nur wenn eins angegeben ist)
if not review:
    sys.exit(0)
st, r = api(f"/v1/apps/{app}/subscriptionGroups?include=subscriptions")
for s in r.get("included", []):
    if s["type"] != "subscriptions":
        continue
    st2, old = api(f"/v1/subscriptions/{s['id']}/appStoreReviewScreenshot")
    if st2 < 300 and old.get("data"):
        api(f"/v1/subscriptionAppStoreReviewScreenshots/{old['data']['id']}", "DELETE")
    upload("subscriptionAppStoreReviewScreenshots", {"subscription": {"data": {"type": "subscriptions", "id": s["id"]}}}, review)
