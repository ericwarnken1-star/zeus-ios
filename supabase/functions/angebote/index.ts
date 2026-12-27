// DigiFit Angebote: liest Supermarkt-Angebote von einem Prospekt-Foto ab (Claude-API).
// Zählt auf dasselbe Tageslimit wie der Coach (coach_take). Foto und Angebote werden hier nicht gespeichert.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import Anthropic from "npm:@anthropic-ai/sdk";
import { clean, prompt, schema, SYSTEM } from "./logic.ts";

const LIMIT_FREE = 3, LIMIT_PRO = 25, GLOBAL_PER_DAY = 2000; // wie in der Funktion coach

const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type" };
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const limitMsg = (l: number) => l >= LIMIT_PRO ? `Tageslimit erreicht (${l} Anfragen). Morgen geht es weiter.`
  : `Tageslimit erreicht (${l} Anfragen am Tag in der Free-Version). Mit DigiFit Pro sind es ${LIMIT_PRO}.`;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Nur POST" }, 405);
  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return json({ error: "Das Lesen von Prospekten ist auf dem Server noch nicht eingerichtet." }, 503);

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: auth, error: authErr } = await admin.auth.getUser(token);
  if (authErr || !auth?.user) return json({ error: "Bitte in der App anmelden." }, 401);
  const uid = auth.user.id;

  // deno-lint-ignore no-explicit-any
  let body: any;
  try { body = await req.json(); } catch { return json({ error: "Ungültige Anfrage" }, 400); }
  const image = typeof body?.image === "string" ? body.image : "";
  if (!image || image.length > 5_000_000 || !/^[A-Za-z0-9+/]+=*$/.test(image)) return json({ error: "Ungültiges Foto" }, 400);
  const chains = [...new Set((Array.isArray(body.chains) ? body.chains : []).filter((c: unknown) => typeof c === "string" && c.trim()).map((c: string) => c.trim().slice(0, 40)))].slice(0, 60) as string[];

  const { data: plan } = await admin.rpc("plan_of", { u: uid });
  const limit = plan === "pro" ? LIMIT_PRO : LIMIT_FREE;
  const { data: ok, error: limitErr } = await admin.rpc("coach_take", { u: uid, per_user: limit, global_limit: GLOBAL_PER_DAY });
  if (limitErr) return json({ error: "Serverfehler beim Zählen" }, 500);
  if (!ok) return json({ error: limitMsg(limit), plan, limit }, 429);

  const now = new Date(), tz = { timeZone: "Europe/Berlin" };
  const today = now.toLocaleDateString("sv-SE", tz), weekday = now.toLocaleDateString("de-DE", { ...tz, weekday: "long" });
  let inp = 0, outp = 0;
  // Ein gescheiterter Versuch soll nicht vom Tageslimit abgehen. Die Grenze bei den Tokens hält Dauerversuche auf.
  const giveBack = async () => {
    const { data } = await admin.from("coach_usage").select("calls, output_tokens").eq("user_id", uid).eq("day", today).maybeSingle();
    if (data && data.calls > 0 && data.output_tokens + outp < 100_000) await admin.from("coach_usage").update({ calls: data.calls - 1 }).eq("user_id", uid).eq("day", today);
  };
  try {
    const client = new Anthropic({ apiKey, timeout: 120_000, maxRetries: 1 });
    // deno-lint-ignore no-explicit-any
    const res: any = await client.messages.stream({
      model: "claude-haiku-5-5", max_tokens: 16000,
      thinking: { type: "disabled" },
      output_config: { effort: "low", format: { type: "json_schema", schema: schema(chains) } },
      system: SYSTEM,
      messages: [{ role: "user", content: [
        { type: "image", source: { type: "base64", media_type: "image/jpeg", data: image } },
        { type: "text", text: prompt(today, weekday) },
      ] }],
    // deno-lint-ignore no-explicit-any
    } as any).finalMessage();
    inp = res.usage?.input_tokens ?? 0; outp = res.usage?.output_tokens ?? 0;
    if (res.stop_reason !== "end_turn") throw new Error("Antwort unvollständig: " + res.stop_reason);
    // deno-lint-ignore no-explicit-any
    const flyer = clean(JSON.parse(res.content.filter((b: any) => b.type === "text").map((b: any) => b.text).join("")), chains, today);
    if (!flyer.offers.length) await giveBack();
    return json(flyer);
  } catch (e) {
    const status = e instanceof Anthropic.APIError ? e.status : undefined;
    console.error("Claude-Fehler (Angebote)", status, String(e), "Tokens", outp);
    await giveBack();
    return json({ error: status === 429 ? "Die KI ist gerade ausgelastet. Bitte gleich nochmal."
      : status === 400 && String(e).includes("credit") ? "Das API-Guthaben ist aufgebraucht."
      : "Der Prospekt ließ sich gerade nicht lesen. Bitte gleich nochmal." }, 502);
  } finally {
    await admin.rpc("coach_tokens", { u: uid, inp, outp });
  }
});
