#!/usr/bin/env python3
"""Baut die Beispieldateien für tests/umzug/main.swift nach der Beschreibung in TransferFile.swift (braucht das Paket cryptography)."""
import base64, datetime, hashlib, json, os, pathlib, plistlib, struct, unicodedata, zlib
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

def seal(text, pw, rounds=600_000):
    salt, iv = os.urandom(16), os.urandom(12)
    head = b"DIGIFIT\x01" + struct.pack(">I", rounds) + salt + iv
    key = hashlib.pbkdf2_hmac("sha256", unicodedata.normalize("NFC", pw.strip()).encode(), salt, rounds, 32)
    z = zlib.compressobj(6, zlib.DEFLATED, -15)
    return head + AESGCM(key).encrypt(iv, z.compress(text) + z.flush(), head)

here, pw = pathlib.Path(__file__).parent, "Grüße vom Handy 7"
day = datetime.datetime.fromtimestamp(1_790_000_000, datetime.timezone.utc).replace(tzinfo=None)
prefs = {"plist": base64.b64encode(plistlib.dumps({"zeus.age": 60, "xp.tag": day}, fmt=plistlib.FMT_BINARY)).decode()}
base = {"version": 1, "created": 1_798_329_600_000, "app": "1.0"}
(here / "iphone.digifit").write_bytes(seal(json.dumps(base | {"platform": "ios", "prefs": prefs, "files": {
    "mood.json": '["Übung"]', "meds.json": "[1,2]", "../boese.json": "[1]", "Boese.txt": "x"}}, ensure_ascii=False).encode(), pw))
(here / "android.digifit").write_bytes(seal(json.dumps(base | {"platform": "android", "prefs": {}, "files": {"mood.json": "[7]"}}).encode(), pw))
