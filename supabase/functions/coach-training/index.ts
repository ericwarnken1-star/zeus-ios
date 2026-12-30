// DigiFit KI-Trainingsplan: Wochenplan für alle Bereiche und Methoden, dazu einzelne neue Einheiten.
// Eigene Funktion, damit der laufende Coach unberührt bleibt. Zählt auf dasselbe Tageslimit (coach_take).
// Gespeichert wird hier nichts, die Vorlieben kommen mit jeder Anfrage aus der App.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import Anthropic from "npm:@anthropic-ai/sdk";
import { arrange, clamp, line, patch, planPrompt, readPrefs, resolve, schema, type Session, short, swapPrefs, swapPrompt, SYSTEM, dayName, weekPrefs, words } from "./logic.ts";

const LIMIT_FREE = 3, LIMIT_PRO = 25, GLOBAL_PER_DAY = 2000; // wie in der Funktion coach

const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type" };
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const limitMsg = (l: number) => l >= LIMIT_PRO ? `Tageslimit erreicht (${l} Anfragen). Morgen geht es weiter.`
  : `Tageslimit erreicht (${l} Anfragen am Tag in der Free-Version). Mit DigiFit Pro sind es ${LIMIT_PRO}.`;

class Refused extends Error {}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Nur POST" }, 405);
  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return json({ error: "Der KI-Trainingsplan ist auf dem Server noch nicht eingerichtet." }, 503);

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: auth, error: authErr } = await admin.auth.getUser(token);
  if (authErr || !auth?.user) return json({ error: "Bitte in der App anmelden." }, 401);
  const uid = auth.user.id;

  // deno-lint-ignore no-explicit-any
  let body: any;
  try { body = await req.json(); } catch { return json({ error: "Ungültige Anfrage" }, 400); }
  if (body?.mode !== "plan" && body?.mode !== "swap") return json({ error: "Ungültige Anfrage" }, 400);

  const prefs = readPrefs(body.prefs);
  const context = typeof body.context === "string" ? body.context.slice(0, 1500) : "";

  const { data: plan } = await admin.rpc("plan_of", { u: uid });
  const limit = plan === "pro" ? LIMIT_PRO : LIMIT_FREE;
  const { data: ok, error: limitErr } = await admin.rpc("coach_take", { u: uid, per_user: limit, global_limit: GLOBAL_PER_DAY });
  if (limitErr) return json({ error: "Serverfehler beim Zählen" }, 500);
  if (!ok) return json({ error: limitMsg(limit), plan, limit }, 429);

  const client = new Anthropic({ apiKey, timeout: 120_000, maxRetries: 1 });
  let inp = 0, outp = 0;
  // deno-lint-ignore no-explicit-any
  const ask = async (prompt: string, schema: unknown, max: number): Promise<any> => {
    // Streaming, weil ein ganzer Wochenplan lang ist
    // deno-lint-ignore no-explicit-any
    const res: any = await client.messages.stream({
      model: "claude-haiku-5-5", max_tokens: max,
      // Ohne Nachdenken: Zeiten und Grenzen rechnet der Server, der Plan soll schnell da sein
      thinking: { type: "disabled" },
      output_config: { effort: "low", format: { type: "json_schema", schema } },
      system: SYSTEM, messages: [{ role: "user", content: prompt }],
    // deno-lint-ignore no-explicit-any
    } as any).finalMessage();
    inp += res.usage?.input_tokens ?? 0; outp += res.usage?.output_tokens ?? 0;
    if (res.stop_reason === "refusal") throw new Refused();
    if (res.stop_reason !== "end_turn") throw new Error("Antwort unvollständig: " + res.stop_reason);
    // deno-lint-ignore no-explicit-any
    return JSON.parse(res.content.filter((b: any) => b.type === "text").map((b: any) => b.text).join(""));
  };

  // Ein gescheiterter Versuch soll nicht vom Tageslimit abgehen. Die Grenze bei den Tokens hält Dauerversuche auf.
  const giveBack = async () => {
    const day = new Date().toLocaleDateString("sv-SE", { timeZone: "Europe/Berlin" });
    const { data } = await admin.from("coach_usage").select("calls, output_tokens").eq("user_id", uid).eq("day", day).maybeSingle();
    if (data && data.calls > 0 && data.output_tokens + outp < 100_000) await admin.from("coach_usage").update({ calls: data.calls - 1 }).eq("user_id", uid).eq("day", day);
  };

  const began = Date.now();
  try {
    if (body.mode === "swap") {
      const day = clamp(body.day, 0, 6, 0), old = words([body.old], 1)[0] ?? "", have = words(body.have, 7), p = swapPrefs(prefs, old, have);
      const r = await ask(swapPrompt(p, day, old, have), schema(p, [day]), 4000);
      const s = resolve(r.days?.[dayName(day)], day, p);
      if (!s) { await giveBack(); return json({ error: "Dafür habe ich gerade nichts Passendes gefunden. Bitte noch einmal versuchen." }, 502); }
      return json({ session: s });
    }

    // Woche A und B gleichzeitig holen. Fehlt B, läuft Woche A jede Woche.
    const week = async (ab: number) => {
      const p = weekPrefs(prefs, ab);
      const get = () => ask(planPrompt(p, context, words(body.last, 14)), schema(p, p.days), 12000);
      // Selten lässt die KI Tage ohne Übungen: dann einmal neu fragen und das Bessere nehmen
      // deno-lint-ignore no-explicit-any
      const empty = (x: any) => p.days.filter((d) => { const s = x.days?.[dayName(d)]; return !(s?.sport && s.sport !== "none") && !(s?.blocks ?? []).some((b: any) => b?.items?.length); }).length;
      let r = await get();
      if (empty(r)) { console.log("Trainingsplan: Tage ohne Übungen", empty(r)); const again = await get().catch(() => null); if (again && empty(again) < empty(r)) r = again; }
      const l = p.days.map((d) => resolve(r.days?.[dayName(d)], d, p)).filter((s): s is Session => !!s);
      const runs = () => l.filter((s) => s.sport).length, had = runs(); patch(l, p);
      // Hat der Server Einheiten in Ausdauer oder Kraft verwandelt, passt der Text der KI nicht mehr dazu
      const many = p.goals.length > 1, note = runs() === had ? line(r.note, 300) : many ? "Die Einheiten wechseln sich ab, damit jedes deiner Ziele drankommt." : "Viel Ausdauer, dazu etwas Kraft, damit dein Körper gut mitkommt.";
      if (many) console.log("Trainingsplan: Ziele", p.goals.length, "ohne eigene Einheit", p.lead.filter((g) => !p.days.some((d) => r.days?.[dayName(d)]?.goal === short(g))).length);
      return { note, sessions: l.length < p.days.length ? [] : arrange(l, `${p.note} ${note}`).map((s) => ({ ...s, ab })) };
    };
    const second = prefs.weeks > 1 ? week(1).catch((e) => { console.error("Trainingsplan: Woche B fehlt", String(e)); return null; }) : null;
    const a = await week(0), b = await second;
    if (!a.sessions.length) { await giveBack(); return json({ error: "Der Plan ist nicht vollständig geworden. Bitte noch einmal versuchen." }, 502); }
    const sessions = [...a.sessions, ...(b?.sessions ?? [])];
    console.log(`Trainingsplan: ${sessions.length} Einheiten in ${Date.now() - began} ms, Tokens ${inp}/${outp}`);
    // Der Hinweis stammt aus Woche A. Bei mehr Zielen als Tagen stehen in Woche B andere vorn.
    const turn = prefs.goals.length > prefs.days.length && b?.sessions.length ? " Woche B hat andere Schwerpunkte, so kommt jedes Ziel dran." : "";
    return json({ note: a.note + turn, sessions });
  } catch (e) {
    if (e instanceof Refused) return json({ error: "Dazu kann die KI leider nichts vorschlagen. Bitte ändere deine Angaben." }, 422);
    const status = e instanceof Anthropic.APIError ? e.status : undefined;
    console.error("Claude-Fehler (Trainingsplan)", status, String(e), "Tokens", outp);
    await giveBack();
    return json({ error: status === 429 ? "Die KI ist gerade ausgelastet. Bitte gleich nochmal."
      : status === 400 && String(e).includes("credit") ? "Das API-Guthaben ist aufgebraucht."
      : "Der KI-Trainingsplan ist gerade nicht erreichbar. Bitte gleich nochmal." }, 502);
  } finally {
    await admin.rpc("coach_tokens", { u: uid, inp, outp });
  }
});
