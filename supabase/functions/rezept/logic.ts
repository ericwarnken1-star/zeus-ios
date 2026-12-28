// Liest von einer Rezeptseite nur die Rezeptdaten für Suchmaschinen (schema.org als JSON-LD). Alles andere der Seite bleibt hier.
export class Refused extends Error {}
type Fetch = (url: string, init: RequestInit) => Promise<Response>;
type Resolve = (host: string) => Promise<string[]>;

const MAX_BYTES = 3_000_000, MAX_BLOCK = 200_000, MAX_HOPS = 4, TIMEOUT = 10_000;
const UA = "DigiFit/1.0 (Rezept auf Wunsch eines Nutzers)";

/** Nur https, normaler Rechnername mit Endung, kein Anschluss und keine Anmeldedaten in der Adresse */
export function checkUrl(text: unknown): URL {
  let u: URL;
  try { u = new URL(String(text).slice(0, 2000)); } catch { throw new Refused("Das ist kein gültiger Link."); }
  const h = u.hostname.toLowerCase();
  if (u.protocol !== "https:" || u.port || u.username || u.password || !/^(?:[a-z0-9-]+\.)+[a-z][a-z0-9-]*[a-z0-9]$/.test(h) || /\.(?:local|localhost|internal|intranet|lan|home|corp|arpa|test|invalid|onion)$/.test(h)) {
    throw new Refused("Diese Adresse kann DigiFit nicht öffnen.");
  }
  u.hash = "";
  return u;
}

/** Adressen aus dem eigenen Netz, die ein Rechnername nicht erreichen darf */
export function isPrivate(ip: string): boolean {
  const v4 = /(\d+)\.(\d+)\.(\d+)\.(\d+)$/.exec(ip);
  if (v4 && (!ip.includes(":") || /^(?:0*:)*(?:ffff:)?(?:\d+\.){3}\d+$/i.test(ip) || /^64:ff9b:/i.test(ip))) {
    const [a, b] = [Number(v4[1]), Number(v4[2])];
    return a === 0 || a === 10 || a === 127 || a >= 224 || (a === 100 && b >= 64 && b < 128) || (a === 169 && b === 254) || (a === 172 && b >= 16 && b < 32) || (a === 192 && (b === 168 || b === 0)) || (a === 198 && (b === 18 || b === 19));
  }
  return !/^[23][0-9a-f]{3}:/i.test(ip); // öffentliche IPv6-Adressen beginnen mit 2 oder 3
}

async function readLimited(r: Response): Promise<string> {
  const reader = r.body?.getReader();
  if (!reader) return "";
  const parts: Uint8Array[] = [];
  let n = 0;
  while (n < MAX_BYTES) {
    const { done, value } = await reader.read();
    if (done) break;
    parts.push(value); n += value.length;
  }
  await reader.cancel().catch(() => {});
  const all = new Uint8Array(n);
  let at = 0;
  for (const p of parts) { all.set(p, at); at += p.length; }
  const charset = /charset=["']?([\w-]+)/i.exec(r.headers.get("content-type") ?? "")?.[1] ?? "utf-8";
  try { return new TextDecoder(charset).decode(all); } catch { return new TextDecoder().decode(all); }
}

/** Nur Blöcke, in denen ein Rezept steht */
export function blocks(html: string): string[] {
  const out: string[] = [], re = /<script\b[^>]*application\/ld\+json[^>]*>([\s\S]*?)<\/script\s*>/gi;
  for (let m: RegExpExecArray | null; (m = re.exec(html)) && out.length < 5;) {
    if (m[1].length <= MAX_BLOCK && /["'/]Recipe["']/.test(m[1])) out.push(m[1]);
  }
  return out;
}

export async function recipeBlocks(text: unknown, get: Fetch, resolve: Resolve): Promise<string[]> {
  let u = checkUrl(text);
  const signal = AbortSignal.timeout(TIMEOUT);
  for (let hop = 0; hop <= MAX_HOPS; hop++) {
    const ips = await resolve(u.hostname);
    if (!ips.length) throw new Refused("Diese Seite ist nicht erreichbar. Stimmt der Link?");
    if (ips.some(isPrivate)) throw new Refused("Diese Adresse kann DigiFit nicht öffnen.");
    const r = await get(u.href, { redirect: "manual", signal, headers: { "User-Agent": UA, Accept: "text/html,application/xhtml+xml", "Accept-Language": "de,en;q=0.5" } });
    if (r.status >= 300 && r.status < 400) {
      await r.body?.cancel();
      const to = r.headers.get("location");
      if (!to) break;
      u = checkUrl(new URL(to, u).href.replace(/^http:/, "https:"));
      continue;
    }
    if (!r.ok) { await r.body?.cancel(); throw new Refused(r.status === 404 ? "Diese Seite gibt es nicht." : "Die Seite lässt sich nicht automatisch lesen. Kopiere die Zutaten und füge sie ein."); }
    if (!/html/i.test(r.headers.get("content-type") ?? "")) { await r.body?.cancel(); return []; }
    return blocks(await readLimited(r));
  }
  throw new Refused("Die Seite leitet zu oft weiter.");
}
