// DigiFit Regenradar: Kacheln aus dem DWD-Niederschlagsradar (Deutscher Wetterdienst, CC BY 4.0).
// Die App schickt nur die Kachel (z, x, y) per POST, ohne Anmelde-Token. DWD sieht nur die Server-Adresse.
// POST /functions/v1/radar  {"z":9,"x":272,"y":167}  → image/png (256 × 256), 204 = keine Radardaten dort

const WMS = "https://maps.dwd.de/geoserver/wms";
const LAYER = "dwd:Niederschlagsradar";
const R = 20037508.342789244;
const cache = new Map<string, { until: number; png: Uint8Array }>();

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};

function tileBox(z: number, x: number, y: number) {
  const size = (2 * R) / 2 ** z;
  const minx = -R + x * size, maxy = R - y * size;
  return [minx, maxy - size, minx + size, maxy];
}
const lon = (m: number) => (m / R) * 180;
const lat = (m: number) => (Math.atan(Math.exp((m / R) * Math.PI)) * 360) / Math.PI - 90;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const key = req.headers.get("apikey") ?? "";
  if (!key.startsWith("sb_publishable_") && !key.startsWith("eyJ")) return new Response("Kein App-Schlüssel", { status: 401, headers: cors });
  let z = NaN, x = NaN, y = NaN;
  try {
    if (req.method === "POST") ({ z, x, y } = await req.json());
    else { const u = new URL(req.url); z = +u.searchParams.get("z")!; x = +u.searchParams.get("x")!; y = +u.searchParams.get("y")!; }
  } catch { /* unten geprüft */ }
  if (![z, x, y].every(Number.isInteger) || z < 4 || z > 12 || x < 0 || y < 0 || x >= 2 ** z || y >= 2 ** z) {
    return new Response("z/x/y ungültig", { status: 400, headers: cors });
  }
  const [minx, miny, maxx, maxy] = tileBox(z, x, y);
  // Das DWD-Radar deckt nur Deutschland und die Ränder ab
  if (lon(maxx) < 1 || lon(minx) > 20 || lat(maxy) < 44 || lat(miny) > 58) return new Response(null, { status: 204, headers: cors });
  const k = `${z}/${x}/${y}`;
  const hit = cache.get(k);
  const headers = { ...cors, "Content-Type": "image/png", "Cache-Control": "public, max-age=300", "X-Attribution": "Radar: Deutscher Wetterdienst (CC BY 4.0)" };
  if (hit && hit.until > Date.now()) return new Response(hit.png, { headers });
  const url = `${WMS}?service=WMS&version=1.1.1&request=GetMap&layers=${LAYER}&styles=&srs=EPSG:3857` +
    `&bbox=${minx},${miny},${maxx},${maxy}&width=256&height=256&format=image/png&transparent=true`;
  const r = await fetch(url, { headers: { "User-Agent": "DigiFit/1.0 https://ericwarnken1-star.github.io/zeus-ios/" } });
  if (!r.ok || !(r.headers.get("Content-Type") ?? "").startsWith("image/png")) {
    return new Response("Radar gerade nicht erreichbar", { status: 502, headers: cors });
  }
  const png = new Uint8Array(await r.arrayBuffer());
  cache.set(k, { until: Date.now() + 4 * 60_000, png });
  if (cache.size > 3000) cache.delete(cache.keys().next().value!);
  return new Response(png, { headers });
});
