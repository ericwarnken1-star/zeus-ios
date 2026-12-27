import { createRequire } from "node:module"; const require = createRequire(import.meta.url);
import { AREAS, allowed, blockSecs, cardios, CARDIO, EX, intervals, METHODS, methods, missing, patch, readPrefs, resolve, schema, sports, planPrompt, weekPrefs, SPORTS } from "./logic.ts";
import { GOALS } from "./goals.ts";
import { aims } from "./logic.ts";
import assert from "node:assert"; import fs from "node:fs";
const pics = Object.keys(JSON.parse(fs.readFileSync("/root/w/pic/uebungsbilder.json", "utf8")).uebungen);
for (const e of EX) assert(pics.includes(e.id), e.id);
console.log("nicht im Plan:", pics.filter((x) => !EX.some((e) => e.id === x)).join(" "));
let seed = 7; const rnd = (n: number) => (seed = (seed * 48271) % 2147483647) % n, some = (l: string[], c = 3) => l.filter(() => !rnd(c));
const miss = [0, 0, 0, 0]; let n = 0, off: number[] = [], worst: any = [];
for (let k = 0; k < 6000; k++) {
  let p = readPrefs({ goal: rnd(4) ? Object.keys(GOALS)[rnd(Object.keys(GOALS).length)] : "fit", areas: rnd(2) ? [] : some(Object.keys(AREAS), 2), focus: some(["brust", "beine", "bauch"]), methods: rnd(2) ? [] : some([...Object.keys(METHODS), ...Object.keys(CARDIO)], 6), place: ["studio", "zuhause", "draussen"][rnd(3)], gear: some(["dumbbell", "band", "bench", "kettlebell", "bike", "barbell"]), sports: some(Object.keys(SPORTS), 4), level: 1 + rnd(3), days: [0, 1, 2, 3, 4, 5, 6].filter(() => rnd(2)), minutes: [10, 15, 20, 30, 45, 60, 90][rnd(7)], weeks: 4, avoid: some(["knie", "ruecken", "schulter", "handgelenk", "nacken", "huefte", "spruenge"], 4), age: 12 + rnd(70) }); if (rnd(2)) p = weekPrefs(p, rnd(2));
  const ok = new Set(allowed(p).map((e) => e.id)), ms = methods(p), sp = sports(p);
  assert(ms.length || sp.length, JSON.stringify(p)); schema(p, p.days);
  const l = p.days.map((d) => {
    const s = resolve({ title: "T", area: Object.keys(AREAS)[rnd(5)], hard: "mittel", why: "w", sport: rnd(3) ? "none" : (sp[rnd(sp.length || 1)] ?? "none"), cardio: Object.keys(CARDIO)[rnd(6)], cardio_minutes: rnd(60), blocks: Array.from({ length: rnd(5) }, () => ({ method: Object.keys(METHODS)[rnd(18)], rounds: rnd(30), items: Array.from({ length: rnd(10) }, () => ({ ex: EX[rnd(EX.length)].id, reps: rnd(40) })) })) }, d, p)!;
    assert(s, "leer " + JSON.stringify(p)); n++;
    for (const b of s.blocks) { assert(b.items.length); for (const i of b.items) { assert(ok.has(i.ex)); assert((i.secs > 0) !== (i.reps > 0), JSON.stringify(b)); } if (b.method === "superset") assert(b.items.length % 2 === 0); assert(b.phase !== "main" || ms.includes(b.method)); }
    const iv = s.iv.reduce((a, x) => a + x.secs, 0); assert(s.sport ? iv > 0 : !iv); assert(s.sport || s.blocks.some((b) => b.phase === "main"));
    if (p.calm) assert(s.hard !== "hart"); assert(s.minutes <= 190); const r = s.minutes / p.minutes / (s.cardio === "long" ? 1.0001 : 1); if (s.cardio !== "long") off.push(r); if (r < .75 || r > 1.25) worst.push([r.toFixed(2), p.minutes, p.level, s.sport, s.blocks.map((b) => `${b.method}${b.rounds}x${b.items.length}`).join(",")].join(" "));
    return s;
  });
  const was = missing(l, p); patch(l, p); const now = missing(l, p); miss[0] += was.methods.length; miss[1] += now.methods.length; miss[2] += was.areas.length; miss[3] += now.areas.length;
  for (const s of l) for (const b of s.blocks) assert(b.items.every((i) => ok.has(i.ex)) && b.items.length);
}
console.log('fehlt vorher/nachher Methoden, Bereiche', miss); off.sort((a, b) => a - b); console.log(n, "Einheiten, Zeit/Wunsch 1%/50%/99%:", off[Math.floor(off.length * .01)], off[off.length >> 1], off[Math.floor(off.length * .99)], "daneben:", worst.length, worst.slice(0, 12));
for (const k of Object.keys(CARDIO)) for (const lv of [1, 2, 3]) for (const m of [10, 20, 45, 90]) { const iv = intervals(k, m, lv, "run"), t = iv.reduce((a, x) => a + x.secs, 0); if (Math.abs(t - m * 60) > 75) console.log(k, lv, m, t / 60); }
console.log(JSON.stringify(intervals("intervals", 30, 2, "run"))); console.log(planPrompt(readPrefs({ place: "studio", level: 2, days: [0, 2, 4, 6], minutes: 45 }), "", []).length);

{ const p = readPrefs({ place: "studio", level: 3, days: [0, 1, 2, 3, 4], weeks: 4 }), a = weekPrefs(p, 0).methods, b = weekPrefs(p, 1).methods; console.log(a.join(), "|", b.join()); assert(new Set([...a, ...b]).size === 24);
  // Mit den echten Antworten vom Server: nach dem Ergänzen fehlt nur, was nicht passt
}
{ const ziele = require("../ziele.cjs").flatMap((g: any) => g[1]); const a = ziele.map((z: any) => z[0]), b = Object.keys(GOALS);
  assert.deepEqual([...a].sort(), [...b].sort()); console.log(a.length, "Ziele");
  for (const z of ziele) assert(!!GOALS[z[0]].adult === (z[3] === 18), z[0]);
  for (const id of b) { const g = GOALS[id]; for (const e of g.ex ?? []) assert(EX.some((x) => x.id === e), id + " " + e); for (const m of [...(g.pool ?? []), ...(g.base ?? [])]) assert(m in METHODS || m in CARDIO, id + " " + m); for (const m of g.base ?? []) assert(!g.pool || g.pool.includes(m), id + " base " + m);
    for (const place of ["studio", "zuhause"]) for (const level of [1, 2]) { const p = readPrefs({ goal: id, place, level, age: 30, days: [0, 2, 4], minutes: 45 }); if (level === 2) console.log(id.padEnd(14), place.padEnd(8), [0, 1].map((w) => { const q = weekPrefs(p, w); return methods(q).join(" ") + (sports(q).length ? " + " + cardios(q).join(" ") + " @" + sports(q).join(" ") : ""); }).join("  |  ")); } } }

{ assert.deepEqual(aims("Brust und Trizeps"), ["brust", "trizeps"]); assert.deepEqual(aims("Beine und Po"), ["beine", "po"]); assert.deepEqual(aims("Zirkel"), []); assert.deepEqual(aims("Posture"), []);
  const p = weekPrefs(readPrefs({ goal: "bodybuilding", place: "studio", level: 2, days: [0, 1, 2, 4, 5], minutes: 70, weeks: 8, age: 29 }), 1);
  for (const [t, bad] of [["Beine und Po", ["brust", "arme", "schultern"]], ["Brust und Trizeps", ["beine", "po", "ruecken"]], ["Rücken und Bizeps", ["beine", "brust", "po"]]] as [string, string[]][]) { const s = resolve({ title: t, area: "kraft", blocks: [] }, 0, p)!; const l = s.blocks.filter((b) => b.phase === "main" && METHODS[b.method].area === "kraft").flatMap((b) => b.items.map((i) => i.ex)); console.log(t, s.minutes, l.join(" ")); for (const e of l) assert(!bad.includes(EX.find((x) => x.id === e)!.parts[0]), t + " " + e); } }

{ const { umlauts } = await import("./logic.ts"); assert.equal(umlauts("Ruecken und Beinbeuger fuer das Kreuzheben kraeftigen"), "Rücken und Beinbeuger für das Kreuzheben kräftigen"); assert.equal(umlauts("Neue Kraft aus der Quelle"), "Neue Kraft aus der Quelle"); assert.equal(umlauts("Steuern, bauen und gleichmaessig ueben, neue Uebung"), "Steuern, bauen und gleichmäßig üben, neue Übung");
  const p = readPrefs({ goal: "dreikampf", place: "studio", level: 3, days: [0], minutes: 75, weeks: 1, age: 30 }), s = resolve({ title: "Kniebeuge schwer", area: "kraft", hard: "hart", why: "w", sport: "none", cardio: "none", blocks: [{ method: "heavy", rounds: 5, items: [{ ex: "bb_squat", reps: 4 }] }, { method: "sets", rounds: 3, items: [{ ex: "bb_row", reps: 8 }, { ex: "lc_curl", reps: 12 }] }] }, 0, p)!;
  console.log(s.minutes, s.blocks.map((b) => b.method + b.rounds + " " + b.items.map((i) => i.ex).join(",")).join(" / ")); assert(s.blocks.every((b) => b.items.every((i) => !["bb_dead", "bb_bench"].includes(i.ex)))); }
