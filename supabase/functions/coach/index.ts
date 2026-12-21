// DigiFit KI-Coach: ruft die Claude-API auf. Der API-Schlüssel liegt nur hier als Secret (ANTHROPIC_API_KEY).
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import Anthropic from "npm:@anthropic-ai/sdk";

const LIMIT_FREE = 3;          // Coach-Anfragen pro Tag ohne Abo
const LIMIT_PRO = 25;          // Coach-Anfragen pro Tag mit DigiFit Pro
const GLOBAL_PER_DAY = 2000;   // Schutz für das API-Guthaben (Haiku: ca. 1 $ pro Tag)

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const limitMsg = (limit: number) => limit >= LIMIT_PRO
  ? `Tageslimit erreicht (${limit} Anfragen). Morgen geht es weiter.`
  : `Tageslimit erreicht (${limit} Anfragen am Tag in der Free-Version). Mit DigiFit Pro sind es ${LIMIT_PRO}.`;

const SYSTEM = `Du bist der Coach in der Fitness-App DigiFit. Du sprichst Deutsch, duzt, bist motivierend, ehrlich und konkret.
Du bekommst eine Zusammenfassung der Daten des Nutzers (Uhr, Apple Health, Training, Ernährung, Gewicht, Tagesform).
Regeln:
- Stütze dich auf die Daten. Nenne Zahlen, wenn sie helfen. Erfinde keine Werte, die nicht in den Daten stehen.
- Pläne: klar gegliedert nach Tagen, mit Übungen aus Alltag, Körpergewicht, Studio oder Laufen, passend zur Tagesform und Erholung.
- Gesundheit: Du gibst Hinweise, keine Diagnosen. Bei auffälligen Werten (z. B. Ruhepuls dauerhaft über 100 oder unter 40, SpO₂ unter 92 %, Brustschmerz, Atemnot, Schwindel) rätst du klar zur ärztlichen Abklärung.
- Ernährung: alltagstauglich, keine extremen Diäten, keine Medikamente oder Nahrungsergänzung als Pflicht.
- Halte Antworten kurz (höchstens etwa 250 Wörter), außer der Nutzer will einen ausführlichen Plan. Einfaches Markdown (Überschriften, Listen) ist erlaubt.`;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Nur POST" }, 405);

  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return json({ error: "Der Coach ist noch nicht eingerichtet: Der Claude-Schlüssel fehlt auf dem Server." }, 503);

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: auth, error: authErr } = await admin.auth.getUser(token);
  if (authErr || !auth?.user) return json({ error: "Bitte in der App anmelden." }, 401);
  const uid = auth.user.id;
  const { data: plan } = await admin.rpc("plan_of", { u: uid });
  const limit = plan === "pro" ? LIMIT_PRO : LIMIT_FREE;

  // deno-lint-ignore no-explicit-any
  let body: any;
  try { body = await req.json(); } catch { return json({ error: "Ungültige Anfrage" }, 400); }

  if (body.mode === "equipment") return await equipment(body, uid, admin, apiKey, limit);
  if (body.mode === "meal" || body.mode === "weekplan") return await structured(body, uid, admin, apiKey, limit);

  const msgs = (body.messages ?? [])
    .filter((m: { role: string; content: string }) => (m.role === "user" || m.role === "assistant") && typeof m.content === "string" && m.content.trim())
    .slice(-12)
    .map((m: { role: string; content: string }) => ({ role: m.role as "user" | "assistant", content: m.content.slice(0, 2000) }));
  if (!msgs.length || msgs[msgs.length - 1].role !== "user") return json({ error: "Keine Frage gefunden" }, 400);
  while (msgs.length && msgs[0].role !== "user") msgs.shift();

  const { data: ok, error: limitErr } = await admin.rpc("coach_take", { u: uid, per_user: limit, global_limit: GLOBAL_PER_DAY });
  if (limitErr) return json({ error: "Serverfehler beim Zählen" }, 500);
  if (!ok) return json({ error: limitMsg(limit), plan, limit }, 429);

  const context = (body.context ?? "").slice(0, 8000);
  const client = new Anthropic({ apiKey });
  try {
    // deno-lint-ignore no-explicit-any
    const res: any = await client.messages.create({
      model: "claude-haiku-5-5",
      max_tokens: 2000,
      output_config: { effort: "low" },
      system: [
        { type: "text", text: SYSTEM, cache_control: { type: "ephemeral" } },
        { type: "text", text: `Daten des Nutzers (heute ${new Date().toISOString().slice(0, 10)}):\n${context || "keine Daten übermittelt"}` },
      ],
      messages: msgs,
    // deno-lint-ignore no-explicit-any
    } as any);

    if (res.stop_reason === "refusal") {
      return json({ reply: "Dazu kann ich leider nichts sagen. Frag mich gern etwas zu Training, Schlaf, Ernährung oder Erholung." });
    }
    // deno-lint-ignore no-explicit-any
    const text = (res.content ?? []).filter((b: any) => b.type === "text").map((b: any) => b.text).join("\n").trim();
    await admin.rpc("coach_tokens", { u: uid, inp: res.usage?.input_tokens ?? 0, outp: res.usage?.output_tokens ?? 0 });
    return json({ reply: text || "Keine Antwort erhalten. Versuch es bitte noch einmal." });
  } catch (e) {
    const status = (e as { status?: number }).status ?? 500;
    console.error("Claude-Fehler", status, String(e));
    const msg = status === 401 ? "Der Claude-Schlüssel auf dem Server ist ungültig."
      : status === 429 ? "Claude ist gerade ausgelastet. Bitte gleich nochmal."
      : status === 400 && String(e).includes("credit") ? "Das API-Guthaben ist aufgebraucht."
      : "Der Coach ist gerade nicht erreichbar.";
    return json({ error: msg }, 502);
  }
});

// Gerät auf dem Foto erkennen und kurz erklären
// deno-lint-ignore no-explicit-any
async function equipment(body: any, uid: string, admin: any, apiKey: string, limit: number): Promise<Response> {
  const ids: string[] = Array.isArray(body.ids) ? body.ids.slice(0, 80).map(String) : [];
  const names: string[] = Array.isArray(body.names) ? body.names.slice(0, 80).map(String) : [];
  const image = typeof body.image === "string" ? body.image : "";
  if (!ids.length || !image || image.length > 2_000_000) return json({ error: "Ungültiges Foto" }, 400);
  const { data: ok } = await admin.rpc("coach_take", { u: uid, per_user: limit, global_limit: GLOBAL_PER_DAY });
  if (!ok) return json({ error: limitMsg(limit), limit }, 429);
  const list = ids.map((id, i) => `${id} = ${names[i] ?? id}`).join("\n");
  const client = new Anthropic({ apiKey });
  try {
    // deno-lint-ignore no-explicit-any
    const res: any = await client.messages.create({
      model: "claude-haiku-5-5",
      max_tokens: 2000,
      output_config: {
        effort: "low",
        format: {
          type: "json_schema",
          schema: {
            type: "object", additionalProperties: false, required: ["id", "name", "tip"],
            properties: {
              id: { type: "string", enum: [...ids, "none"] },
              name: { type: "string" },
              tip: { type: "string" },
            },
          },
        },
      },
      messages: [{
        role: "user",
        content: [
          { type: "image", source: { type: "base64", media_type: "image/jpeg", data: image } },
          { type: "text", text: `Welches Fitnessgerät ist auf dem Foto? Wähle die passende id aus der Liste (oder none, wenn keins passt). name: deutscher Name des Geräts, so wie du es siehst. tip: 2-3 Sätze auf Deutsch, du-Form: wofür das Gerät gut ist, worauf man bei Einstellung und Ausführung achten sollte.\n${list}` },
        ],
      }],
    // deno-lint-ignore no-explicit-any
    } as any);
    if (res.stop_reason === "refusal") return json({ id: "none", name: "", tip: "" });
    // deno-lint-ignore no-explicit-any
    const text = (res.content ?? []).filter((b: any) => b.type === "text").map((b: any) => b.text).join("");
    await admin.rpc("coach_tokens", { u: uid, inp: res.usage?.input_tokens ?? 0, outp: res.usage?.output_tokens ?? 0 });
    try { return json(JSON.parse(text)); } catch { return json({ id: "none", name: "", tip: "" }); }
  } catch (e) {
    console.error("Claude-Fehler (Gerät)", String(e));
    return json({ error: "Erkennung gerade nicht möglich." }, 502);
  }
}

// Mahlzeit per Foto schätzen oder Wochenplan erstellen (strukturierte Antwort)
// deno-lint-ignore no-explicit-any
async function structured(body: any, uid: string, admin: any, apiKey: string, limit: number): Promise<Response> {
  const { data: ok } = await admin.rpc("coach_take", { u: uid, per_user: limit, global_limit: GLOBAL_PER_DAY });
  if (!ok) return json({ error: limitMsg(limit), limit }, 429);
  const context = String(body.context ?? "").slice(0, 8000);
  // deno-lint-ignore no-explicit-any
  let content: any[]; let schema: any;
  if (body.mode === "meal") {
    const image = typeof body.image === "string" ? body.image : "";
    if (!image || image.length > 2_000_000) return json({ error: "Ungültiges Foto" }, 400);
    content = [
      { type: "image", source: { type: "base64", media_type: "image/jpeg", data: image } },
      { type: "text", text: "Schätze die Mahlzeit auf dem Foto. Gib jede erkennbare Komponente einzeln an: deutscher Name, geschätzte Menge in Gramm und Nährwerte pro 100 g (kcal, Protein, Kohlenhydrate, Fett in g). Realistische Portionsgrößen. Wenn kein Essen zu sehen ist, gib eine leere Liste zurück." },
    ];
    schema = {
      type: "object", additionalProperties: false, required: ["items"],
      properties: { items: { type: "array", items: {
        type: "object", additionalProperties: false, required: ["name", "grams", "kcal100", "protein100", "carbs100", "fat100"],
        properties: { name: { type: "string" }, grams: { type: "number" }, kcal100: { type: "number" }, protein100: { type: "number" }, carbs100: { type: "number" }, fat100: { type: "number" } },
      } } },
    };
  } else {
    content = [{ type: "text", text: `Erstelle einen Trainingsplan für die nächsten 7 Tage ab heute, passend zu den Daten unten (Tagesform, Erholung, Ziel, bisheriges Training). Mindestens 1-2 Ruhetage oder lockere Tage. kind: run (Laufen/GPS-Ausdauer), gym (Kraft im Studio), home (Körpergewicht zuhause), mobility (Dehnen/Yoga/Atmen) oder rest. title kurz (max 40 Zeichen), detail 1-3 Sätze mit konkreten Übungen, Dauer oder Intensität (z. B. Pulszone). note: ein Satz, warum der Plan so aufgebaut ist.\n\nDaten:\n${context}` }];
    schema = {
      type: "object", additionalProperties: false, required: ["days", "note"],
      properties: {
        note: { type: "string" },
        days: { type: "array", items: {
          type: "object", additionalProperties: false, required: ["day", "kind", "title", "detail"],
          properties: { day: { type: "integer" }, kind: { type: "string", enum: ["run", "gym", "home", "mobility", "rest"] }, title: { type: "string" }, detail: { type: "string" } },
        } },
      },
    };
  }
  const client = new Anthropic({ apiKey });
  try {
    // deno-lint-ignore no-explicit-any
    const res: any = await client.messages.create({
      model: "claude-haiku-5-5",
      max_tokens: 4000,
      output_config: { effort: "low", format: { type: "json_schema", schema } },
      system: [{ type: "text", text: SYSTEM }],
      messages: [{ role: "user", content }],
    // deno-lint-ignore no-explicit-any
    } as any);
    if (res.stop_reason === "refusal") return json({ error: "Dazu kann der Coach leider nichts sagen." }, 422);
    // deno-lint-ignore no-explicit-any
    const text = (res.content ?? []).filter((b: any) => b.type === "text").map((b: any) => b.text).join("");
    await admin.rpc("coach_tokens", { u: uid, inp: res.usage?.input_tokens ?? 0, outp: res.usage?.output_tokens ?? 0 });
    try { return json(JSON.parse(text)); } catch { return json({ error: "Antwort nicht lesbar, bitte nochmal." }, 502); }
  } catch (e) {
    console.error("Claude-Fehler (strukturiert)", String(e));
    return json({ error: "Der Coach ist gerade nicht erreichbar." }, 502);
  }
}
