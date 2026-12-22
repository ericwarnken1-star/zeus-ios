# Wetter für Outdoor-Sport (iOS und Android gleich)

## Quelle
- **MET Norway** (api.met.no, Locationforecast 2.0 „complete“). Offene Daten unter CC BY 4.0: auch für eine App mit bezahltem Pro erlaubt, Pflicht ist die Namensnennung.
  Nicht genommen: Open-Meteo (kostenlos nur nicht-kommerziell), Apple WeatherKit (nur für Apple sinnvoll, Android bräuchte eigene Schlüsselverwaltung).
- Die Apps rufen MET **nicht direkt** auf, sondern die eigene Edge Function `weather` (MET verlangt für Apps einen eigenen Proxy mit Kennung und Cache). Sie ist live (Supabase `lysvcbekyxsykoyhclse`, `verify_jwt` aus, verlangt nur den öffentlichen App-Schlüssel im Header `apikey`).
- Code: `zeus-ios/supabase/functions/weather/index.ts`.

## Aufruf
`GET https://lysvcbekyxsykoyhclse.supabase.co/functions/v1/weather?lat=52.52&lon=13.40&profile=rad`
Header: `apikey: sb_publishable_…` (bei angemeldeten Nutzern zusätzlich `Authorization: Bearer <jwt>`, schadet nicht).
- `lat`/`lon` in der App schon auf **2 Nachkommastellen runden** (etwa 1 km). Der Server rundet zur Sicherheit nochmal.
- `profile` je Sportart:
  | profile | Sportarten |
  |---|---|
  | `wind` | Segeln, Surfen, Kite-/Windsurfen (`sail`, `surf`, `kite`) |
  | `rad` | Gruppe „Rad“: Radfahren, Mountainbike, E-Bike, Handbike |
  | `paddeln` | übrige Gruppe „Wasser“: Kanu, Kajak, SUP, Rudern, Freiwasserschwimmen, Angeln, sonstiger Wassersport |
  | `winter` | Gruppe „Winter“: Ski, Langlauf, Snowboard, Eislaufen, Schneeschuh |
  | `laufen` | alles andere mit GPS (Laufen, Gehen, Wandern, Trail, Rollstuhl, Fußball, Golf) |
- Neu laden: höchstens alle 15 Minuten oder wenn die Sportart wechselt; nur wenn die Karte sichtbar ist (MET: nicht im Hintergrund abrufen).

## Antwort
```json
{ "source": "MET Norway", "attribution": "Wetterdaten: MET Norway (CC BY 4.0)",
  "license_url": "https://creativecommons.org/licenses/by/4.0/", "updated": "2026-12-22T08:18:17Z",
  "profile": "rad", "verdict": "gut" | "geht" | "lieber_nicht",
  "hints": [{ "level": "hinweis" | "warnung", "text": "…" }],
  "best_hour": "2026-12-22T17:00:00Z" | null,
  "hours": [{ "t": "…Z", "temp": 1.3, "feels": -2.1, "wind": 8, "gust": null, "dir": 124, "rh": 100,
              "precip": 0, "prob": null, "symbol": "fog", "uv": 0.2 }] }
```
`hours[0]` ist jetzt, danach bis zu 12 weitere Stunden. Wind in km/h, `dir` = Richtung, **aus der** der Wind kommt (Grad). `symbol` = MET-Symbolcode.
Die Regeln (Hinweise, Ampel, beste Stunde) rechnet **der Server**, die Apps zeigen sie nur an. So sind beide Apps automatisch gleich.

## Regeln (im Server umgesetzt)
Alle Sportarten: Gewitter → Warnung. Gefühlt ≥ 32 °C → Warnung, ≥ 27 °C → Hinweis. Nicht Winter: gefühlt ≤ −15 °C → Warnung, ≤ 0 °C → Hinweis. Regen ≥ 4 mm/h → Warnung, ≥ 0,5 mm/h oder ≥ 60 % → Hinweis. Nebel → Hinweis (Wasser: Warnung). UV ≥ 6 → Hinweis.
- laufen: Böen ≥ 60 km/h Warnung, Wind ≥ 30 Hinweis.
- rad: Wind ≥ 35 oder Böen ≥ 50 Warnung, Wind ≥ 20 Hinweis (gegen den Wind starten). ≤ 3 °C mit Niederschlag oder Luftfeuchte ≥ 90 % → Glätte-Warnung, sonst ≤ 3 °C Hinweis. Nasse Straße Hinweis.
- paddeln: Wind ≥ 25 oder Böen ≥ 35 Warnung, Wind ≥ 15 Hinweis, unter 15 °C Hinweis kaltes Wasser.
- wind: Wind ≥ 45 oder Böen ≥ 55 Warnung, Wind < 8 Hinweis „wenig Wind“, Böen 20 km/h über Mittelwind Hinweis.
- winter: gefühlt ≤ −20 °C Warnung, Regen über 1 °C Hinweis, Wind ≥ 30 Hinweis.
Ampel: eine Warnung → `lieber_nicht`, sonst Hinweise → `geht`, sonst `gut`.
Beste Stunde: Strafpunkte je Stunde (Warnung 100, Hinweis 10, Abstand der gefühlten Temperatur zum Wohlfühlbereich: laufen 8–16, rad 15–24, paddeln 18–26, wind 16–26, winter −8–2 °C). Nur wenn eine spätere Stunde mehr als 5 Punkte besser ist.

## Anzeige in der App
Karte vor dem Start eines Outdoor-Trainings (iOS: GPS-Training und Training mit GPS-Sportart): Symbol, Temperatur, gefühlt, Wind mit Pfeil und Böen, Regen, UV ab 3, Ampel mit Text („Gutes Wetter dafür“ / „Geht, mit Hinweisen“ / „Lieber nicht oder sehr vorsichtig“), Hinweise, „Besser um HH:MM Uhr“, Stundenleiste (12 h, beste Stunde markiert), darunter die Namensnennung aus `attribution` und der Satz zum Standort.
Kein Standort-Recht → Hinweis statt Wetter. Wetter ist in Free und Pro enthalten.

## Datenschutz
Der ungefähre Standort (auf etwa 1 km gerundet) geht an den eigenen Server (Supabase, EU) und von dort an **MET Norway** (Norwegisches Meteorologisches Institut, Oslo, EWR). MET sieht nur die IP des Servers, nicht die des Nutzers. Nichts wird gespeichert (nur kurz im Arbeitsspeicher der Funktion als Cache je gerundeter Position). Die Datenschutzerklärung muss das ergänzen (Empfänger MET Norway, Zweck Wettervorhersage, Rechtsgrundlage Vertrag/Nutzung der Funktion).
