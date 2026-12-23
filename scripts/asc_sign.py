"""Signierung ohne Xcode-Cloud-Signing: Vertriebszertifikat und App-Store-Profile über die App Store Connect API.

Der private Schlüssel des Zertifikats wird bei jedem Lauf gleich aus dem API-Schlüssel (ASC_KEY_P8) abgeleitet.
So reicht ein einziges Zertifikat für alle Builds, und es muss kein weiteres Geheimnis gespeichert werden.

Schreibt:  $SIGN_DIR/dist.p12 (Passwort in $SIGN_DIR/p12pass), Profile nach ~/Library/MobileDevice/Provisioning Profiles,
           $SIGN_DIR/profiles.json  {bundle-id: profilname}
"""
import base64, hashlib, hmac, json, os, sys, time, urllib.parse, urllib.request, urllib.error
import jwt
from cryptography import x509
from cryptography.x509.oid import NameOID
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.primitives.serialization import pkcs12

KID = os.environ["ASC_KEY_ID"].strip()
ISS = os.environ["ASC_ISSUER_ID"].strip()
KEY_PATH = os.environ["KEY_PATH"]
SIGN_DIR = os.environ.get("SIGN_DIR", os.path.join(os.environ.get("RUNNER_TEMP", "/tmp"), "sign"))
BUNDLES = os.environ.get("SIGN_BUNDLES", "de.zeushud.app,de.zeushud.app.widgets").split(",")
os.makedirs(SIGN_DIR, exist_ok=True)
p8 = open(KEY_PATH).read()

token = jwt.encode({"iss": ISS, "iat": int(time.time()), "exp": int(time.time()) + 1100, "aud": "appstoreconnect-v1"},
                   p8, algorithm="ES256", headers={"kid": KID, "typ": "JWT"})


def api(path, method="GET", body=None):
    req = urllib.request.Request("https://api.appstoreconnect.apple.com" + path, method=method,
                                 data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return r.status, json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            return e.code, json.loads(raw) if raw else {}
        except Exception:
            return e.code, {"raw": raw[:300].decode(errors="replace")}


def fail(msg, r=None):
    print("::error::" + msg, json.dumps(r)[:800] if r is not None else "")
    sys.exit(1)


# --- RSA-Schlüssel deterministisch aus dem API-Schlüssel ableiten ---------------------------------------------
class DRBG:
    def __init__(self, seed):
        self.key, self.n = seed, 0

    def bytes(self, k):
        out = b""
        while len(out) < k:
            self.n += 1
            out += hmac.new(self.key, self.n.to_bytes(8, "big"), hashlib.sha512).digest()
        return out[:k]

    def int(self, bits):
        return int.from_bytes(self.bytes((bits + 7) // 8), "big") >> ((8 - bits % 8) % 8)


SMALL = [p for p in range(3, 2000, 2) if all(p % q for q in range(3, int(p ** 0.5) + 1, 2))]


def is_prime(n, rng):
    if n < 2:
        return False
    for p in SMALL:
        if n % p == 0:
            return n == p
    d, s = n - 1, 0
    while d % 2 == 0:
        d //= 2
        s += 1
    for _ in range(40):
        a = 2 + rng.int(n.bit_length()) % (n - 3)
        x = pow(a, d, n)
        if x in (1, n - 1):
            continue
        for _ in range(s - 1):
            x = pow(x, 2, n)
            if x == n - 1:
                break
        else:
            return False
    return True


def prime(rng, bits, e):
    while True:
        c = rng.int(bits) | (3 << (bits - 2)) | 1
        if (c - 1) % e and is_prime(c, rng):
            return c


def derive_key():
    seed = hashlib.sha512(b"digifit-distribution-v1\0" + "".join(p8.split()).encode()).digest()
    rng, e = DRBG(seed), 65537
    p = prime(rng, 1024, e)
    q = prime(rng, 1024, e)
    while q == p:
        q = prime(rng, 1024, e)
    if p < q:
        p, q = q, p
    phi = (p - 1) * (q - 1)
    d = pow(e, -1, phi)
    nums = rsa.RSAPrivateNumbers(p, q, d, d % (p - 1), d % (q - 1), pow(q, -1, p), rsa.RSAPublicNumbers(e, p * q))
    return nums.private_key()


key = derive_key()
mod = key.public_key().public_numbers().n
print("Signierschlüssel abgeleitet (Fingerabdruck):", hashlib.sha256(str(mod).encode()).hexdigest()[:12])

# --- Zertifikat finden oder anlegen --------------------------------------------------------------------------
cert_id, cert_der = None, None
st, r = api("/v1/certificates?filter[certificateType]=DISTRIBUTION,IOS_DISTRIBUTION&limit=200")
if st >= 300:
    fail("Zertifikate konnten nicht gelesen werden:", r)
for c in r.get("data", []):
    der = base64.b64decode(c["attributes"].get("certificateContent") or "")
    try:
        if x509.load_der_x509_certificate(der).public_key().public_numbers().n == mod:
            cert_id, cert_der = c["id"], der
            break
    except Exception:
        pass
if cert_id:
    print("Vertriebszertifikat vorhanden:", cert_id)
else:
    csr = (x509.CertificateSigningRequestBuilder()
           .subject_name(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "DigiFit Distribution"),
                                    x509.NameAttribute(NameOID.EMAIL_ADDRESS, "info@immocal.org")]))
           .sign(key, hashes.SHA256()))
    pem = csr.public_bytes(serialization.Encoding.PEM).decode()
    st, r = api("/v1/certificates", "POST", {"data": {"type": "certificates", "attributes": {
        "certificateType": "DISTRIBUTION", "csrContent": pem}}})
    if st >= 300:
        fail("Vertriebszertifikat konnte nicht angelegt werden (evtl. Höchstzahl erreicht):", r)
    cert_id = r["data"]["id"]
    cert_der = base64.b64decode(r["data"]["attributes"]["certificateContent"])
    print("Vertriebszertifikat angelegt:", cert_id)
cert = x509.load_der_x509_certificate(cert_der)
common_name = cert.subject.get_attributes_for_oid(NameOID.COMMON_NAME)[0].value
print("Zertifikat:", common_name, "gültig bis", cert.not_valid_after_utc.date() if hasattr(cert, "not_valid_after_utc") else cert.not_valid_after.date())

# --- p12 für den Schlüsselbund (altes Format, das macOS sicher lesen kann) ------------------------------------
pw = base64.urlsafe_b64encode(os.urandom(18)).decode()
try:
    enc = (serialization.PrivateFormat.PKCS12.encryption_builder().kdf_rounds(50000)
           .key_cert_algorithm(pkcs12.PBES.PBESv1SHA1And3KeyTripleDESCBC).hmac_hash(hashes.SHA1()).build(pw.encode()))
except Exception:
    enc = serialization.BestAvailableEncryption(pw.encode())
open(os.path.join(SIGN_DIR, "dist.p12"), "wb").write(pkcs12.serialize_key_and_certificates(b"DigiFit Distribution", key, cert, None, enc))
open(os.path.join(SIGN_DIR, "p12pass"), "w").write(pw)
open(os.path.join(SIGN_DIR, "identity"), "w").write(common_name)

# --- Profile neu anlegen --------------------------------------------------------------------------------------
pdir = os.path.expanduser("~/Library/MobileDevice/Provisioning Profiles")
os.makedirs(pdir, exist_ok=True)
names = {}
for b in BUNDLES:
    b = b.strip()
    st, r = api("/v1/bundleIds?filter[identifier]=" + b + "&limit=200")
    m = [x for x in r.get("data", []) if x["attributes"]["identifier"] == b]
    if not m:
        fail("Bundle-ID fehlt bei Apple: " + b)
    bid = m[0]["id"]
    name = "DigiFit Store " + b
    st, r = api("/v1/profiles?filter[name]=" + urllib.parse.quote(name) + "&limit=200")
    for p in r.get("data", []):
        if p["attributes"]["name"] == name:
            api("/v1/profiles/" + p["id"], "DELETE")
    st, r = api("/v1/profiles", "POST", {"data": {"type": "profiles",
                                                  "attributes": {"name": name, "profileType": "IOS_APP_STORE"},
                                                  "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bid}},
                                                                    "certificates": {"data": [{"type": "certificates", "id": cert_id}]}}}})
    if st >= 300:
        fail("Profil für " + b + " konnte nicht angelegt werden:", r)
    a = r["data"]["attributes"]
    open(os.path.join(pdir, a["uuid"] + ".mobileprovision"), "wb").write(base64.b64decode(a["profileContent"]))
    names[b] = name
    print("Profil angelegt:", name)
json.dump(names, open(os.path.join(SIGN_DIR, "profiles.json"), "w"))
