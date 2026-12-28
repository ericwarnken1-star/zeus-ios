// DigiFit Rezept per Link, nur für die Web-App: Ein Browser darf fremde Seiten nicht lesen, deshalb fragt hier der Server an.
// Android und iPhone rufen die Seite selbst auf. Anfrage: POST {"url":"https://…"}, nur angemeldet. Antwort: {"blocks":[JSON-LD mit dem Rezept]}
// Gespeichert und mitgeschrieben wird nichts, auch nicht der Link.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { recipeBlocks, Refused } from "./logic.ts";

const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type" };
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const PER_HOUR = 40;
const used = new Map<string, { from: number; n: number }>();
function take(uid: string): boolean {
  const now = Date.now(), x = used.get(uid);
  if (used.size > 5000) used.clear();
  if (!x || now - x.from > 3_600_000) { used.set(uid, { from: now, n: 1 }); return true; }
  return ++x.n <= PER_HOUR;
}

async function resolve(host: string): Promise<string[]> {
  const ask = async (type: "A" | "AAAA") => { try { return await Deno.resolveDns(host, type); } catch { return []; } };
  return (await Promise.all([ask("A"), ask("AAAA")])).flat();
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Nur POST" }, 405);
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: auth, error } = await admin.auth.getUser(token);
  if (error || !auth?.user) return json({ error: "Bitte in der App anmelden." }, 401);
  if (!take(auth.user.id)) return json({ error: "Das waren viele Rezepte auf einmal. Versuch es in einer Stunde noch einmal." }, 429);
  let body: { url?: unknown };
  try { body = await req.json(); } catch { return json({ error: "Ungültige Anfrage" }, 400); }
  try {
    return json({ blocks: await recipeBlocks(body?.url, fetch, resolve) });
  } catch (e) {
    return json({ error: e instanceof Refused ? e.message : "Die Seite ist gerade nicht erreichbar." }, e instanceof Refused ? 422 : 502);
  }
});
