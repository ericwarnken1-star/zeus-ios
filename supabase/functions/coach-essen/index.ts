// DigiFit Essensplan: Wochenplan und einzelne Tauschvorschläge über die Claude-API.
// Eigene Funktion, damit der laufende Coach unberührt bleibt. Zählt auf dasselbe Tageslimit (coach_take).
// Gespeichert wird hier nichts, die Vorlieben kommen mit jeder Anfrage aus der App.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import Anthropic from "npm:@anthropic-ai/sdk";
import { clamp, dayNames, describe, fixSchema, MEALS, order, planPrompt, type PlanMeal, planSchema, problems, readPrefs, resolve, slotKey, swapPrompt, swapSchema, SYSTEM, target, words } from "./logic.ts";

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
  if (!apiKey) return json({ error: "Der Essensplan ist auf dem Server noch nicht eingerichtet." }, 503);

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: auth, error: authErr } = await admin.auth.getUser(token);
  if (authErr || !auth?.user) return json({ error: "Bitte in der App anmelden." }, 401);
  const uid = auth.user.id;

  // deno-lint-ignore no-explicit-any
  let body: any;
  try { body = await req.json(); } catch { return json({ error: "Ungültige Anfrage" }, 400); }
  if (body?.mode !== "plan" && body?.mode !== "swap") return json({ error: "Ungültige Anfrage" }, 400);
  if (body.mode === "swap" && !MEALS.includes(body.meal)) return json({ error: "Ungültige Anfrage" }, 400);

  const prefs = readPrefs(body.prefs);
  const kcal = clamp(body.kcal, 1200, 4500, 2200), protein = clamp(body.protein, 30, 300, 90);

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
      // Ohne Nachdenken: Sonst rechnet das Modell so lange an den Kalorien, bis Zeit und max_tokens aufgebraucht sind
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
      const day = clamp(body.day, 0, 6, 0), want = clamp(body.target, 50, 2500, target(prefs, kcal, body.meal));
      const base = swapPrompt(prefs, kcal, protein, body.meal, want, words(body.have, 40), words(body.pantry, 80));
      const one = async (p: string) => { const r = await ask(p, swapSchema, 6000); return resolve(r.meal, r.foods, day, body.meal, prefs.people, want); };
      let m = await one(base);
      const bad = m ? problems(m, prefs) : [];
      if (!m || bad.length) m = await one(`${base}\n\nDein erster Vorschlag „${m?.title ?? ""}“ ging nicht${bad.length ? `, weil er das enthält: ${bad.join(", ")}` : ""}. Nimm ein anderes Gericht ganz ohne das.`);
      if (!m || problems(m, prefs).length) { await giveBack(); return json({ error: "Dafür habe ich gerade nichts Passendes gefunden. Bitte noch einmal versuchen." }, 502); }
      return json({ meal: m });
    }

    const days = dayNames(body.start, 7);
    const r = await ask(planPrompt(prefs, kcal, protein, days, words(body.avoid, 40)), planSchema(days, prefs.meals), 24000);
    const slots = days.flatMap((_, day) => prefs.meals.map((meal) => ({ day, meal, want: target(prefs, kcal, meal) })));
    const meals: PlanMeal[] = [];
    // Sicherheitsnetz: Was fehlt oder gegen Allergien, Ernährungsweise oder „mag nicht“ verstößt, wird ersetzt
    const why = new Map<string, string>();
    const twice: PlanMeal[] = []; // doppelte Hauptgerichte: nur als Notnagel, falls kein Ersatz kommt
    const add = (m: PlanMeal | null) => {
      if (!m) return;
      const bad = problems(m, prefs), key = `${m.day}.${m.meal}`;
      if (bad.length) why.set(key, ` („${m.title}“ ging nicht: ${bad.join(", ")})`);
      else if (!prefs.repeat && (m.meal === "lunch" || m.meal === "dinner") && meals.some((x) => x.title === m.title)) { twice.push(m); why.set(key, ` („${m.title}“ gibt es schon)`); }
      else meals.push(m);
    };
    for (const s of slots) add(resolve(r.days?.[days[s.day]]?.[s.meal], r.foods, s.day, s.meal, prefs.people, s.want));
    // Der Server bricht nach 150 Sekunden ab. Wird es knapp, lieber den Plan mit Lücken schicken als keinen.
    for (let i = 0; i < 2 && Date.now() - began < 90_000; i++) {
      const open = slots.filter((s) => !meals.some((m) => m.day === s.day && m.meal === s.meal));
      if (!open.length) break;
      console.log(`Essensplan: ${open.length} von ${slots.length} Plätzen neu, davon ${open.filter((s) => why.has(`${s.day}.${s.meal}`)).length} abgelehnt`);
      try {
        const fix = await ask(`Schlag für genau diese Plätze je eine neue Mahlzeit vor und halte alle Vorgaben ein:\n${open.map((s) => `${slotKey(days[s.day], s.meal)}: etwa ${s.want} kcal${why.get(`${s.day}.${s.meal}`) ?? ""}`).join("\n")}\nSchon im Plan, nicht wiederholen: ${meals.map((m) => m.title).join("; ")}\n\n${describe(prefs, kcal, protein)}`, fixSchema(open.map((s) => slotKey(days[s.day], s.meal))), 16000);
        for (const s of open) add(resolve(fix.meals?.[slotKey(days[s.day], s.meal)], fix.foods, s.day, s.meal, prefs.people, s.want));
      } catch (e) { console.error("Essensplan: Ersatz fehlgeschlagen", String(e)); break; }
    }
    for (const m of twice) if (!meals.some((x) => x.day === m.day && x.meal === m.meal)) meals.push(m);
    if (meals.length < prefs.meals.length * 4) { await giveBack(); return json({ error: "Der Plan ist nicht vollständig geworden. Bitte noch einmal versuchen." }, 502); }
    return json({ note: String(r.note ?? "").slice(0, 300), meals: order(meals) });
  } catch (e) {
    if (e instanceof Refused) return json({ error: "Dazu kann die KI leider nichts vorschlagen. Bitte ändere deine Angaben." }, 422);
    const status = e instanceof Anthropic.APIError ? e.status : undefined;
    console.error("Claude-Fehler (Essensplan)", status, String(e), "Tokens", outp);
    await giveBack();
    return json({ error: status === 429 ? "Die KI ist gerade ausgelastet. Bitte gleich nochmal."
      : status === 400 && String(e).includes("credit") ? "Das API-Guthaben ist aufgebraucht."
      : "Der Essensplan ist gerade nicht erreichbar. Bitte gleich nochmal." }, 502);
  } finally {
    await admin.rpc("coach_tokens", { u: uid, inp, outp });
  }
});
