"""App Store Connect vorbereiten: Bundle-ID mit HealthKit anlegen und prüfen, ob die App existiert.
Liest ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 aus der Umgebung."""
import json, os, sys, time, urllib.request, urllib.error
import jwt  # pyjwt

BUNDLE = os.environ.get("BUNDLE_ID", "de.zeushud.app")
import base64, re

def normalize(raw):
    """Nimmt den .p8-Inhalt auch ohne Kopfzeilen, in einer Zeile oder mit \\n statt Zeilenumbrüchen an."""
    k = raw.strip().strip('"').strip("'").replace("\\n", "\n").replace("\r", "")
    body = re.sub(r"-----(BEGIN|END) [A-Z ]*-----", "", k)
    body = re.sub(r"\s+", "", body)
    if not re.fullmatch(r"[A-Za-z0-9+/=]{100,}", body):
        return None
    try:
        base64.b64decode(body, validate=True)
    except Exception:
        return None
    lines = "\n".join(body[i:i + 64] for i in range(0, len(body), 64))
    return "-----BEGIN PRIVATE KEY-----\n" + lines + "\n-----END PRIVATE KEY-----\n"

raw = os.environ["ASC_KEY_P8"]
key = normalize(raw)
if key is None:
    hint = "Dateiname statt Inhalt?" if raw.strip().lower().endswith(".p8") else f"{len(raw.strip())} Zeichen, kein gültiger Schlüssel"
    print(f"::error::ASC_KEY_P8 ist nicht der Inhalt der .p8-Datei ({hint}). Bitte die Datei mit dem Editor öffnen und alles kopieren.")
    sys.exit(1)
# Bereinigten Schlüssel für xcodebuild ablegen
kd = os.path.join(os.environ.get("RUNNER_TEMP", "/tmp"), "keys")
os.makedirs(kd, exist_ok=True)
kp = os.path.join(kd, "AuthKey_" + os.environ["ASC_KEY_ID"].strip() + ".p8")
open(kp, "w").write(key)
if os.environ.get("GITHUB_ENV"):
    # Bereinigte Werte (ohne Leerzeichen/Zeilenumbrüche aus dem Einfügen) für xcodebuild weitergeben
    with open(os.environ["GITHUB_ENV"], "a") as ge:
        ge.write("KEY_PATH=" + kp + "\n")
        ge.write("ASC_KEY_ID=" + os.environ["ASC_KEY_ID"].strip() + "\n")
        ge.write("ASC_ISSUER_ID=" + os.environ["ASC_ISSUER_ID"].strip() + "\n")
        if os.environ.get("TEAM_ID"):
            ge.write("TEAM_ID=" + os.environ["TEAM_ID"].strip() + "\n")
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
if os.environ.get("ASC_DIAG"):
    print("Apple-Antwort:", st)
if st == 401 or os.environ.get("ASC_DIAG"):
    print("Antwort von Apple:", json.dumps(r.get("errors", r))[:400])
    # Nur öffentliche Angaben ausgeben, damit sich falsch eingefügte Werte finden lassen
    kid = os.environ["ASC_KEY_ID"].strip(); iss = os.environ["ASC_ISSUER_ID"].strip()
    import hashlib
    print("Prüfsummen (Key-ID / Issuer-ID):", hashlib.sha256(kid.encode()).hexdigest()[:10], "/", hashlib.sha256(iss.encode()).hexdigest()[:10])
    print("Key-ID:", kid, "(", len(kid), "Zeichen )", "| Issuer-ID:", iss, "(", len(iss), "Zeichen, UUID-Form:",
          bool(re.fullmatch(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}", iss)), ")")
    try:
        from cryptography.hazmat.primitives import serialization, hashes
        pub = serialization.load_pem_private_key(key.encode(), None).public_key().public_bytes(
            serialization.Encoding.DER, serialization.PublicFormat.SubjectPublicKeyInfo)
        h = hashes.Hash(hashes.SHA256()); h.update(pub)
        print("Öffentlicher Schlüssel (SHA-256, Anfang):", h.finalize().hex()[:16])
    except Exception as e:
        print("Schlüssel lässt sich nicht lesen:", type(e).__name__)
    if st == 401:
        print("::error::App Store Connect lehnt den API-Schlüssel ab. Bitte ASC_KEY_ID, ASC_ISSUER_ID und ASC_KEY_P8 prüfen.")
    sys.exit(1 if st == 401 else 0)
match = [b for b in r.get("data", []) if b["attributes"]["identifier"] == BUNDLE]
if match:
    bid = match[0]["id"]
    seed = match[0]["attributes"].get("seedId") or ""
    team = os.environ.get("TEAM_ID", "").strip()
    print("Team-ID laut Apple:", seed, "| eingetragen:", (team[:2] + "…" + team[-2:]) if team else "(leer)",
          "| passt" if team == seed else "| PASST NICHT, nehme die Team-ID von Apple")
    if seed and team != seed and os.environ.get("GITHUB_ENV"):
        with open(os.environ["GITHUB_ENV"], "a") as ge:
            ge.write("TEAM_ID=" + seed + "\n")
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
    # App mit falscher Bundle-ID angelegt (z. B. die des Widgets)? Vor dem ersten Build lässt sie sich noch umstellen.
    st2, r2 = api("/v1/apps?limit=50")
    near = [a for a in r2.get("data", []) if a["attributes"]["bundleId"].startswith(BUNDLE + ".")]
    for a in near:
        print("App mit anderer Bundle-ID gefunden:", a["attributes"]["name"], "| endet auf .widgets:", a["attributes"]["bundleId"].endswith(".widgets"))
        st3, r3 = api("/v1/apps/" + a["id"], "PATCH", {"data": {"type": "apps", "id": a["id"], "attributes": {"bundleId": BUNDLE}}})
        if st3 < 300:
            print("Bundle-ID der App auf", BUNDLE, "umgestellt")
            apps = [a]
            break
        print("Umstellen nicht möglich:", st3, json.dumps(r3)[:400])
if not apps:
    found = [(a["attributes"]["name"], a["attributes"]["bundleId"]) for a in r2.get("data", [])]
    print(f"Apps in App Store Connect (Status {st}/{st2}):", found if found else "keine")
    print("::error::Die App ist in App Store Connect noch nicht angelegt. Bitte unter appstoreconnect.apple.com › Apps › + › Neue App anlegen: "
          "Plattform iOS, Name DigiFit (oder ein freier Name), Sprache Deutsch, Bundle-ID " + BUNDLE + ", SKU digifit. Danach diesen Lauf neu starten.")
    sys.exit(1)
print("App gefunden:", apps[0]["attributes"]["name"])
