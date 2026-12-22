// DigiFit Wetter: Vorhersage von MET Norway (api.met.no, CC BY 4.0) mit Hinweisen je Sportart.
// Die App schickt nur gerundete Koordinaten (2 Nachkommastellen, etwa 1 km). Die Funktion speichert sie nicht.
// Anfrage: POST /functions/v1/weather {"lat":52.52,"lon":13.40,"profile":"rad"} ohne Anmelde-Token (GET mit Parametern geht auch noch)
// profile: laufen (Standard) | rad | paddeln | wind | winter

const UA = "DigiFit/1.0 https://ericwarnken1-star.github.io/zeus-ios/";
const MET = "https://api.met.no/weatherapi/locationforecast/2.0/complete";

type Hour = {
  t: string; temp: number; feels: number; wind: number; gust: number | null; dir: number | null;
  rh: number | null; precip: number; prob: number | null; symbol: string; uv: number | null;
};
type Cached = { expires: number; lastModified: string | null; hours: Hour[]; updated: string };
const cache = new Map<string, Cached>();

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}

/** Gefühlte Temperatur (Steadman, mit Wind und Luftfeuchte) */
function feelsLike(t: number, windKmh: number, rh: number | null): number {
  const ms = windKmh / 3.6;
  const e = ((rh ?? 70) / 100) * 6.105 * Math.exp((17.27 * t) / (237.7 + t));
  return Math.round((t + 0.33 * e - 0.70 * ms - 4.0) * 10) / 10;
}

async function forecast(lat: number, lon: number): Promise<Cached> {
  const key = `${lat},${lon}`;
  const hit = cache.get(key);
  if (hit && hit.expires > Date.now()) return hit;
  const headers: Record<string, string> = { "User-Agent": UA };
  if (hit?.lastModified) headers["If-Modified-Since"] = hit.lastModified;
  const r = await fetch(`${MET}?lat=${lat}&lon=${lon}`, { headers });
  const expires = Date.parse(r.headers.get("Expires") ?? "") || Date.now() + 30 * 60_000;
  if (r.status === 304 && hit) {
    hit.expires = expires;
    return hit;
  }
  if (!r.ok) throw new Error(`MET ${r.status}`);
  const d = await r.json();
  const series = (d?.properties?.timeseries ?? []) as any[];
  const now = Date.now() - 60 * 60_000;
  const hours: Hour[] = series
    .filter((s) => Date.parse(s.time) >= now)
    .slice(0, 13)
    .map((s) => {
      const i = s.data.instant.details;
      const n1 = s.data.next_1_hours ?? s.data.next_6_hours;
      const wind = Math.round((i.wind_speed ?? 0) * 3.6);
      const gust = i.wind_speed_of_gust != null ? Math.round(i.wind_speed_of_gust * 3.6) : null;
      return {
        t: s.time,
        temp: Math.round(i.air_temperature * 10) / 10,
        feels: feelsLike(i.air_temperature, wind, i.relative_humidity ?? null),
        wind, gust,
        dir: i.wind_from_direction != null ? Math.round(i.wind_from_direction) : null,
        rh: i.relative_humidity != null ? Math.round(i.relative_humidity) : null,
        precip: n1?.details?.precipitation_amount ?? 0,
        prob: n1?.details?.probability_of_precipitation ?? null,
        symbol: n1?.summary?.symbol_code ?? "",
        uv: i.ultraviolet_index_clear_sky ?? null,
      };
    });
  const c: Cached = { expires, lastModified: r.headers.get("Last-Modified"), hours, updated: d?.properties?.meta?.updated_at ?? new Date().toISOString() };
  cache.set(key, c);
  if (cache.size > 2000) cache.delete(cache.keys().next().value!);
  return c;
}

// ---------- Regeln je Sportart (gleich für iOS und Android, siehe WETTER.md) ----------

type Profile = "laufen" | "rad" | "paddeln" | "wind" | "winter";
type Hint = { level: "hinweis" | "warnung"; text: string };

const ideal: Record<Profile, [number, number]> = {
  laufen: [8, 16], rad: [15, 24], paddeln: [18, 26], wind: [16, 26], winter: [-8, 2],
};

const dirs = ["Nord", "Nordost", "Ost", "Südost", "Süd", "Südwest", "West", "Nordwest"];
const dirName = (deg: number | null) => (deg == null ? "" : dirs[Math.round(deg / 45) % 8]);

function hints(h: Hour, p: Profile): Hint[] {
  const out: Hint[] = [];
  const w = (text: string) => out.push({ level: "warnung", text });
  const i = (text: string) => out.push({ level: "hinweis", text });
  const gust = h.gust ?? h.wind;

  if (h.symbol.includes("thunder")) w("Gewitter möglich: bitte nicht draußen trainieren, schon gar nicht auf dem Wasser.");
  if (h.feels >= 32) w(`Große Hitze (gefühlt ${Math.round(h.feels)} °C): früh oder spät trainieren, langsamer, viel trinken.`);
  else if (h.feels >= 27) i(`Warm (gefühlt ${Math.round(h.feels)} °C): Wasser mitnehmen und Tempo anpassen.`);
  if (p !== "winter") {
    if (h.feels <= -15) w(`Sehr kalt (gefühlt ${Math.round(h.feels)} °C): Haut schützen, Einheit kurz halten.`);
    else if (h.feels <= 0) i(`Kalt (gefühlt ${Math.round(h.feels)} °C): Schichten tragen, Mütze und Handschuhe.`);
  } else {
    if (h.feels <= -20) w(`Sehr kalt (gefühlt ${Math.round(h.feels)} °C): Erfrierungsgefahr an Gesicht und Fingern.`);
    if (h.precip > 0 && h.temp > 1) i("Regen statt Schnee: nasse Pisten und Loipen.");
  }
  if (h.precip >= 4) w(`Starker Regen (${h.precip} mm in der nächsten Stunde).`);
  else if (h.precip >= 0.5 || (h.prob ?? 0) >= 60) i(`Regen in der nächsten Stunde${h.prob != null ? ` (${Math.round(h.prob)} %)` : ""}.`);
  if (h.symbol.includes("fog")) {
    if (p === "paddeln" || p === "wind") w("Nebel: schlechte Sicht auf dem Wasser, Orientierung schwierig.");
    else i("Nebel: Licht an und gut sichtbare Kleidung.");
  }
  if ((h.uv ?? 0) >= 6) i(`Hoher UV-Index (${Math.round(h.uv!)}): Sonnencreme und Kappe.`);

  const from = dirName(h.dir);
  switch (p) {
    case "laufen":
      if (gust >= 60) w(`Sturmböen bis ${gust} km/h: Äste und Schilder, lieber drinnen.`);
      else if (h.wind >= 30) i(`Kräftiger Wind (${h.wind} km/h aus ${from}): gegen den Wind starten, mit Rückenwind heim.`);
      break;
    case "rad":
      if (h.wind >= 35 || gust >= 50) w(`Starker Wind (${h.wind} km/h, Böen ${gust} km/h): Seitenwind auf Brücken und freiem Feld.`);
      else if (h.wind >= 20) i(`Wind ${h.wind} km/h aus ${from}: zuerst gegen den Wind fahren, dann mit Rückenwind zurück.`);
      if (h.temp <= 3 && (h.precip > 0 || (h.rh ?? 0) >= 90)) w("Glätte möglich: Kurven und Brücken vorsichtig.");
      else if (h.temp <= 3) i("Unter 3 °C: Brücken und schattige Stellen können glatt sein.");
      else if (h.precip >= 0.5) i("Nasse Straße: längerer Bremsweg, Licht an.");
      break;
    case "paddeln":
      if (h.wind >= 25 || gust >= 35) w(`Zu viel Wind zum Paddeln (${h.wind} km/h, Böen ${gust} km/h): Wellen und Abdrift.`);
      else if (h.wind >= 15) i(`Wind ${h.wind} km/h aus ${from}: Ufernah bleiben, gegen den Wind losfahren.`);
      if (h.temp < 15) i("Kühl: Wasser ist kalt, Schwimmweste und passende Kleidung.");
      break;
    case "wind":
      if (h.wind >= 45 || gust >= 55) w(`Sturm (${h.wind} km/h, Böen ${gust} km/h): nur für sehr Erfahrene, lieber an Land bleiben.`);
      else if (h.wind < 8) i(`Wenig Wind (${h.wind} km/h).`);
      else if (gust - h.wind >= 20) i(`Böig (Böen ${gust} km/h): Segelfläche anpassen.`);
      break;
    case "winter":
      if (h.wind >= 30) i(`Wind ${h.wind} km/h: auf Graten und Liften deutlich kälter.`);
      break;
  }
  return out;
}

function penalty(h: Hour, p: Profile): number {
  const hs = hints(h, p);
  const [lo, hi] = ideal[p];
  const off = h.feels < lo ? lo - h.feels : h.feels > hi ? h.feels - hi : 0;
  return hs.filter((x) => x.level === "warnung").length * 100 + hs.length * 10 + off;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  // Nur für die DigiFit-Apps (öffentlicher Schlüssel im Header), damit der Dienst kein offener Wetter-Proxy ist
  const key = req.headers.get("apikey") ?? "";
  if (!key.startsWith("sb_publishable_") && !key.startsWith("eyJ")) return json({ error: "Kein App-Schlüssel" }, 401);
  // Bevorzugt POST mit den Werten im Inhalt (dann stehen sie nicht in Protokollen der Adresse). GET bleibt für ältere Versionen.
  const u = new URL(req.url);
  let q: Record<string, unknown> = Object.fromEntries(u.searchParams);
  if (req.method === "POST") { try { q = { ...q, ...(await req.json()) }; } catch { /* leer */ } }
  const lat = Math.round(Number(q.lat) * 100) / 100;
  const lon = Math.round(Number(q.lon) * 100) / 100;
  const p = (["laufen", "rad", "paddeln", "wind", "winter"].includes(String(q.profile ?? ""))
    ? String(q.profile) : "laufen") as Profile;
  if (!Number.isFinite(lat) || !Number.isFinite(lon) || Math.abs(lat) > 90 || Math.abs(lon) > 180) {
    return json({ error: "lat und lon fehlen" }, 400);
  }
  try {
    const f = await forecast(lat, lon);
    if (!f.hours.length) return json({ error: "Keine Vorhersage" }, 502);
    const now = f.hours[0];
    const nowHints = hints(now, p);
    const verdict = nowHints.some((x) => x.level === "warnung") ? "lieber_nicht" : nowHints.length ? "geht" : "gut";
    let best = 0;
    f.hours.forEach((h, i) => { if (penalty(h, p) < penalty(f.hours[best], p) - 5) best = i; });
    return json({
      source: "MET Norway",
      attribution: "Wetterdaten: MET Norway (CC BY 4.0)",
      license_url: "https://creativecommons.org/licenses/by/4.0/",
      updated: f.updated,
      profile: p,
      verdict,
      hints: nowHints,
      best_hour: best > 0 ? f.hours[best].t : null,
      hours: f.hours,
    });
  } catch (e) {
    return json({ error: "Wetter gerade nicht erreichbar", detail: String(e) }, 502);
  }
});
