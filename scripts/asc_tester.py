"""Testversion freischalten: trägt den Kontoinhaber als einzigen internen TestFlight-Tester ein.

Braucht nur einmal etwas zu tun. Danach bekommt die Gruppe jeden neuen Build von selbst.
Ändert nichts an der App-Store-Version und schreibt weder Namen noch Adressen ins Protokoll.
Liest ASC_KEY_ID, ASC_ISSUER_ID und KEY_PATH aus der Umgebung."""
import json, os, sys, time, urllib.parse, urllib.request, urllib.error

BUNDLE = os.environ.get("BUNDLE_ID", "de.zeushud.app")
GROUP = "Eigenes iPhone"


def connect():
    import jwt  # pyjwt
    token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"].strip(), "iat": int(time.time()), "exp": int(time.time()) + 1100, "aud": "appstoreconnect-v1"},
                       open(os.environ["KEY_PATH"]).read(), algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"].strip(), "typ": "JWT"})

    def api(path, body=None):
        req = urllib.request.Request("https://api.appstoreconnect.apple.com" + path, method="POST" if body else "GET", data=json.dumps(body).encode() if body else None,
                                     headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req) as r:
                return r.status, json.loads(r.read() or b"{}")
        except urllib.error.HTTPError as e:
            return e.code, json.loads(e.read() or b"{}")
    return api


def reason(r):
    return ", ".join(str(e.get("code")) for e in r.get("errors", [])) or "ohne Angabe"


def setup(api):
    """Gibt True zurück, wenn der Kontoinhaber die Builds bekommt."""
    st, r = api("/v1/apps?filter[bundleId]=" + BUNDLE)
    app = next((a["id"] for a in r.get("data", []) if a["attributes"]["bundleId"] == BUNDLE), None)
    if not app:
        print("App nicht gefunden:", st, reason(r))
        return False

    st, r = api(f"/v1/betaGroups?filter[app]={app}&filter[isInternalGroup]=true&limit=50")
    group = next((g["id"] for g in r.get("data", []) if g["attributes"].get("hasAccessToAllBuilds")), None)
    if group:
        print("Interne Testgruppe ist schon da")
    else:
        st, r = api("/v1/betaGroups", {"data": {"type": "betaGroups", "attributes": {"name": GROUP, "isInternalGroup": True, "hasAccessToAllBuilds": True},
                                                "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})
        if st >= 300:
            print("Testgruppe konnte nicht angelegt werden:", st, reason(r))
            return False
        group = r["data"]["id"]
        print("Interne Testgruppe angelegt:", GROUP)

    st, r = api("/v1/users?filter[roles]=ACCOUNT_HOLDER&limit=1")
    if not r.get("data"):
        print("Kontoinhaber nicht lesbar:", st, reason(r))
        return False
    u = r["data"][0]["attributes"]
    st, r = api("/v1/betaTesters", {"data": {"type": "betaTesters", "attributes": {"email": u["username"], "firstName": u.get("firstName"), "lastName": u.get("lastName")},
                                             "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": group}]}}}})
    if st == 409:   # gibt es schon, dann nur der Gruppe zuordnen
        st, r = api("/v1/betaTesters?limit=1&filter[email]=" + urllib.parse.quote(u["username"]))
        if r.get("data"):
            st, r = api(f"/v1/betaGroups/{group}/relationships/betaTesters", {"data": [{"type": "betaTesters", "id": r["data"][0]["id"]}]})
            if st == 409:   # ist schon drin
                st = 204
    ok = 200 <= st < 300
    print("Kontoinhaber ist als Tester eingetragen" if ok else f"Tester konnte nicht eingetragen werden: {st} {reason(r)}")
    return ok


if __name__ == "__main__":
    if not setup(connect()):
        print("Bitte in App Store Connect unter DigiFit, TestFlight, „Interne Tests“ von Hand eintragen.")
        sys.exit(1)
