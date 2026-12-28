/* Rechenwerk: Training, Erholung, Pläne, Kraft, Ernährung, Wohlbefinden, Level (gleiche Regeln wie in den Handy-Apps) */
'use strict';
const sport = id => SPORTS[id] || SPORTS.OTHER;
const Sports = {
  search(q, gps) { const t = q.trim().toLowerCase(); return Object.values(SPORTS).filter(s => (!gps || s.gps) && (!t || `${s.label} ${s.id.replace(/_/g, ' ')} ${s.kw}`.toLowerCase().includes(t))); },
  ios: id => SPORT_TO_IOS[id] || 'other',
  from(id) { if (!id) return null; const k = String(id).trim(); if (SPORTS[k.toUpperCase()]) return k.toUpperCase(); const l = k.toLowerCase(); return SPORT_FROM_IOS[l] || Object.keys(SPORT_TO_IOS).find(x => SPORT_TO_IOS[x] === l) || null; },
  label(id) { const s = this.from(id); return s ? SPORTS[s].label : cap1(String(id || '')); },
};
const _ex = {}; [...EX_BODY, ...EQUIPMENT.flatMap(e => e.exercises)].forEach(e => _ex[e.id] = e);
const exercise = id => _ex[id] || EX_BODY.at(-1);
const mini = id => MINIS.find(m => m.id === id);
const miniSeconds = m => sum(m.steps, s => s[1]);

// ------------------------------------------------------------ Körperdaten, Zonen
const profile = fileSig('profile.json', { age: 35, weightKg: 75, male: true });
const Prof = {
  max: (p = profile.peek()) => 220 - p.age,
  zone(bpm, p = profile.peek()) { const x = Math.trunc(bpm * 100 / this.max(p)); return x >= 90 ? 5 : x >= 80 ? 4 : x >= 70 ? 3 : x >= 60 ? 2 : x >= 50 ? 1 : 0; },
  /** kcal je Minute nach Keytel u. a. (2005) */
  kcal(b, p = profile.peek()) { return Math.max(0, p.male ? (-55.0969 + .6309 * b + .1988 * p.weightKg + .2017 * p.age) / 4.184 : (-20.4022 + .4472 * b - .1263 * p.weightKg + .074 * p.age) / 4.184); },
  zones(hr, maxGap = 10) { const z = [0, 0, 0, 0, 0]; for (let i = 1; i < hr.length; i++) { const k = this.zone(hr[i].v); if (k) z[k - 1] += Math.min(maxGap, Math.trunc((hr[i].t - hr[i - 1].t) / 1000)); } return z; },
};

/** Körperdaten für das Kalorienziel. Rechnet auf Android (Body.kt), iPhone (Body.swift) und hier gleich. body.json bleibt in diesem Browser und geht nie in die Sicherung. */
const Body = {
  info: fileSig('body.json', { cm: null, male: null, activity: null, aim: null, asked: false }),
  /** Tagesbedarf nach Mifflin-St Jeor, mal Bewegung (0 bis 2), plus oder minus Ziel (-1, 0, 1). Unter 18 gibt es keinen Vorschlag. */
  goal(age, cm, kg, male, activity, aim) {
    if (age < 18) return { kcal: null, note: 'YOUNG' }; const rest = 10 * kg + 6.25 * cm - 5 * age + (male === true ? 5 : male === false ? -161 : -78), light = aim < 0 && kg / (cm / 100) ** 2 < 18.5;
    const need = rest * [1.4, 1.6, 1.8][clamp(activity, 0, 2)] + (light ? 0 : aim < 0 ? -400 : aim > 0 ? 300 : 0); return { kcal: clamp(Math.round(Math.max(need, rest, 1200) / 50) * 50, 1200, 4500), note: light ? 'LIGHT' : 'NONE' };
  },
  /** Leere Felder ändern nichts */
  save(v, kcal) {
    const p = profile.peek(), k = untrack(() => Food.kg()); if (v.age != null || v.kg != null || v.male != null) profile({ ...p, age: v.age ?? p.age, weightKg: v.kg == null ? p.weightKg : Math.round(v.kg), male: v.male ?? p.male });
    if (v.kg != null && (k == null || Math.abs(k - v.kg) >= .1)) Food.importWeights([{ id: uuid(), date: Date.now(), kg: v.kg, fatPercent: null, source: 'Über dich' }]); if (kcal != null) Food.goals({ ...Food.goals.peek(), kcal });
    this.info({ cm: v.cm, male: v.male, activity: v.activity, aim: v.aim, asked: this.info.peek().asked || v.age != null || v.kg != null });
  },
};

// ------------------------------------------------------------ Serien und Abzeichen
const BADGES = { STEPS: ['Schrittziel', '👟'], WATER: ['Wasserziel', '💧'], WORKOUT: ['Training', '🔥'], SLEEP: ['7 h+ Schlaf', '🌙'] };
const Badges = {
  levels: [3, 7, 14, 30, 60, 100, 365], days: fileSig('badges.json', {}),
  record(k, t = Date.now()) { const d = this.days.peek(), key = Day.key(t), s = d[k] || []; if (s.includes(key)) return; this.days({ ...d, [k]: [...s, key] }); const st = this.streak(k); if (this.levels.includes(st)) Notes.post(`🏅 Neues Abzeichen: ${st} Tage ${BADGES[k][0]}`, 'Starke Serie! Mach weiter.', 'badge.' + k); },
  has(k, t) { return (this.days()[k] || []).includes(Day.key(t)); },
  streak(k) { const s = new Set(this.days()[k] || []); let d = Day.today(); if (!s.has(Day.key(d))) d = Day.add(d, -1); let n = 0; while (s.has(Day.key(d))) { n++; d = Day.add(d, -1); } return n; },
  best(k) { let b = 0, c = 0, p = null; [...(this.days()[k] || [])].sort().forEach(x => { const d = +new Date(x + 'T00:00'); c = p != null && Day.add(p, 1) === d ? c + 1 : 1; b = Math.max(b, c); p = d; }); return b; },
  earned(k) { const m = Math.max(this.streak(k), this.best(k)); return this.levels.filter(l => l <= m); },
};
// ------------------------------------------------------------ Level, Abenteuer
const XP = {
  s: fileSig('xp.json', { points: 0, log: [], days: [] }),
  need: l => 100 * l * (l - 1) / 2,
  levelOf(p) { let l = 1; while (p >= this.need(l + 1)) l++; return l; },
  level() { return this.levelOf(this.s().points); },
  progress() { const l = this.level(), a = this.need(l), b = this.need(l + 1); return (this.s().points - a) / Math.max(1, b - a); },
  title: l => l < 3 ? 'Einsteiger' : l < 6 ? 'Aktiv' : l < 10 ? 'Athlet' : l < 15 ? 'Profi' : l < 25 ? 'Elite' : 'Legende',
  add(n, why) { if (n <= 0) return; const s = this.s.peek(), b = this.levelOf(s.points); this.s({ ...s, points: s.points + n, log: [`+${n} XP · ${why}`, ...s.log].slice(0, 30) }); const l = this.levelOf(s.points + n); if (l > b) { const u = Object.values(HEARTS).filter(x => x.lvl > b && x.lvl <= l).map(x => x.label); Notes.post(`⭐ Level ${l}: ${this.title(l)}`, u.length ? 'Neuer Herz-Stil freigeschaltet: ' + u.join(', ') : 'Weiter so!', 'xp'); } },
  workout(min, m) { const n = Math.trunc(min * 2) + Math.trunc(m / 1000 * 5); if (n > 0) this.add(Math.min(n, 400), 'Training'); Adv.meters(m); },
  daily(steps, goal) { if (steps == null || steps < goal) return; const s = this.s.peek(), k = Day.key(Date.now()); if ((s.days || []).includes(k)) return; this.s({ ...s, days: [...(s.days || []), k].slice(-60) }); this.add(30, 'Schrittziel'); const st = Badges.streak('STEPS'); if (st >= 3) this.add(Math.min(st, 30) * 2, `Serie ${st} Tage`); },
  open: id => XP.level() >= HEARTS[id].lvl,
};
const ADVENTURES = [
  ['alpen', 'Alpen\u00adüberquerung', '🏔️', 245, [[0, 'Oberstdorf'], [35, 'Memminger Hütte'], [70, 'Zams'], [110, 'Braunschweiger Hütte'], [150, 'Vent'], [185, 'Similaunhütte'], [215, 'Meran'], [245, 'Bozen']]],
  ['jakob', 'Jakobsweg (Camino Francés)', '🐚', 780, [[0, 'Saint-Jean-Pied-de-Port'], [70, 'Pamplona'], [180, 'Logroño'], [300, 'Burgos'], [480, 'León'], [600, 'Ponferrada'], [700, 'Sarria'], [780, 'Santiago de Compostela']]],
  ['rhein', 'Rhein: Quelle bis Nordsee', '🌊', 1230, [[0, 'Tomasee'], [180, 'Bodensee'], [380, 'Basel'], [560, 'Mannheim'], [690, 'Mainz'], [860, 'Köln'], [1000, 'Duisburg'], [1230, 'Hoek\u00a0van\u00a0Holland']]],
  ['zugspitze', 'Zugspitze in Höhenmetern\u00a0×10', '⛰️', 30, [[0, 'Garmisch'], [10, 'Partnachklamm'], [20, 'Reintalangerhütte'], [30, 'Gipfel 2.962 m']]],
  ['berlin', 'Berlin bis München', '🚴', 585, [[0, 'Berlin'], [150, 'Leipzig'], [280, 'Hof'], [390, 'Nürnberg'], [480, 'Ingolstadt'], [585, 'München']]],
].map(([id, name, icon, km, stops]) => ({ id, name, icon, km, stops }));
const Adv = {
  s: fileSig('adventure.json', { id: null, m: 0, done: [], steps: 0, day: 0 }),
  active() { return ADVENTURES.find(a => a.id === this.s().id) || null; },
  start(a) { this.s({ ...this.s.peek(), id: a.id, m: 0, steps: 0, day: Day.today() }); }, stop() { this.s({ ...this.s.peek(), id: null }); },
  meters(m) { if (m > 0 && untrack(() => this.active())) this.advance(m); },
  syncSteps(total) { if (!untrack(() => this.active())) return; let s = this.s.peek(); if (s.day !== Day.today()) s = { ...s, day: Day.today(), steps: 0 }; const d = total - s.steps; if (d > 0) { this.s({ ...s, steps: total }); this.advance(d); } },
  advance(m) { const a = untrack(() => this.active()), s = this.s.peek(), b = s.m / 1000, n = (s.m + m) / 1000, done = [...s.done]; a.stops.forEach(([at, name]) => { if (at > b && at <= n) { Notes.post(`${a.icon} ${name} erreicht!`, `${at} von ${a.km} km auf „${a.name}“.`, 'adv'); XP.add(25, 'Etappe ' + name); } }); if (n >= a.km && !done.includes(a.id)) { done.push(a.id); Notes.post(`🏁 ${a.name} geschafft!`, `Alle ${a.km} km. Wahnsinn!`, 'adv'); XP.add(200, a.name); } this.s({ ...this.s.peek(), m: s.m + m, done }); },
};

// ------------------------------------------------------------ Trainings
const Workouts = {
  list: fileSig('workouts.json', []), run: sig(null), chosen: sig('RUN'), info: sig(''), busy: sig(false), lastBpm: null, lastAt: 0, tick: null, snap: 0,
  init() { const l = this.list.peek(); if (l.length) this.chosen(l.reduce((a, b) => a.start > b.start ? a : b).sport); this.recover(); },
  recover() { const s = Store.load('workout-active.json'); if (!s) return; Store.del('workout-active.json'); const ms = s.now - s.start - (s.pausedMs || 0); if (ms < 60000 || this.list.peek().some(w => w.start === s.start)) return; const v = s.hr.map(x => x.v); this.save(this.make(s.start, s.now, s.sport, s.kcal, v, s.zoneSeconds, s.hr, 0, [], s.pausedMs)); Notes.post('Training gerettet', `${sport(s.sport).label}: ${Math.trunc(ms / 60000)} min. Die Seite war geschlossen, gespeichert ist der letzte Stand.`, 'wrec'); },
  make: (start, end, sp, kcal, v, zoneSeconds, hr, meters = 0, route = [], pausedMs = 0) => ({ start, end, sport: sp, kcal, avgHr: v.length ? Math.trunc(avg(v)) : 0, maxHr: v.length ? Math.trunc(Math.max(...v)) : 0, zoneSeconds, hr, exported: false, meters, route, pausedSec: Math.max(0, Math.trunc(pausedMs / 1000)) }),
  active() { return !!this.run.peek() || this.busy.peek(); },
  onBpm(v) { this.lastBpm = v; this.lastAt = Date.now(); const r = this.run.peek(); if (r && !r.paused && !(r.hr.length && this.lastAt - r.hr.at(-1).t < 5000)) this.run({ ...r, hr: [...r.hr, { t: this.lastAt, v }] }); },
  recent(n = 6) { return [...new Set([...this.list()].sort((a, b) => b.start - a.start).map(w => w.sport).concat(['RUN', 'BIKE', 'WALK', 'GYM', 'HIKE', 'SWIM_POOL']))].slice(0, n); },
  start(sp) { if (this.run.peek()) return; const now = Date.now(); this.run({ sport: sp, start: now, now, bpm: null, zone: 0, zoneSeconds: [0, 0, 0, 0, 0], kcal: 0, hr: [], paused: false, pausedMs: 0 }); this.info(''); this.snap = now; Wake.on(); this.tick = setInterval(() => this.step(), 1000); },
  /** Im Hintergrund meldet sich die Seite nur alle paar Sekunden oder Minuten: Ein Puls gilt höchstens 5 s, der Rest zählt nach Sportart */
  step() {
    const r = this.run.peek(); if (!r) return; const now = Date.now(), all = Math.max(0, (now - r.now) / 1000), d = Math.min(all, 5), bpm = now - this.lastAt < 15000 ? this.lastBpm : null, p = profile.peek(), z = bpm && !r.paused ? Prof.zone(bpm) : 0, zs = r.zoneSeconds.slice(); if (z) zs[z - 1] += Math.round(d);
    if (r.paused) this.run({ ...r, now, bpm, zone: 0, pausedMs: r.pausedMs + now - r.now }); else this.run({ ...r, now, bpm, zone: z, zoneSeconds: zs, kcal: r.kcal + (bpm ? Prof.kcal(bpm) * d / 60 : 0) + sport(r.sport).met * p.weightKg * (bpm ? all - d : all) / 3600 });
    if (now - this.snap >= 30000) this.keep();
  },
  keep() { this.snap = Date.now(); Store.save(this.run.peek(), 'workout-active.json'); },
  /** Pause: Zeit, Kalorien und Pulszonen stehen still */
  togglePause() { this.pause(!this.run.peek()?.paused); },
  pause(on) { this.step(); const r = this.run.peek(); if (!r || r.paused === on) return; this.run({ ...r, paused: on }); this.keep(); },
  secs: r => Math.trunc((r.now - r.start - r.pausedMs) / 1000),
  stop(save = true, fallback) {
    const r = this.run.peek(); if (!r) return; clearInterval(this.tick); this.run(null); Wake.off(); Store.del('workout-active.json');
    if (!save || this.secs(r) < 60) { this.info(save ? 'Training verworfen (kürzer als 1 Minute).' : 'Training verworfen.'); return; }
    this.save(this.make(r.start, r.now, r.sport, fallback && r.kcal < fallback / 2 ? fallback : r.kcal, r.hr.map(x => x.v), r.zoneSeconds, r.hr, 0, [], r.pausedMs));
  },
  save(w, day = Date.now(), feed = true) { Badges.record('WORKOUT', day); XP.workout(workSecs(w) / 60, w.meters); this.list([...this.list.peek(), w].sort((a, b) => a.start - b.start).slice(-1500)); this.info('Training gespeichert.'); Cloud.uploadWorkout(w); Strava.saved(w); if (feed) Social.postToFeed(w); },
  /** Von Hand nachgetragen: zählt für den Tag, an dem trainiert wurde. Ältere Trainings kommen nicht mehr in den Feed der Freunde. */
  addLate(w) { this.save(w, w.start, Date.now() - w.end < LateWorkout.FEED); this.info(''); },
  importMany(l) { const have = this.list.peek(), seen = new Set(), fresh = l.filter(n => { const k = Math.trunc(n.start / 60000); if (seen.has(k) || have.some(w => Math.abs(w.start - n.start) < 60000)) return false; seen.add(k); return true; }); if (fresh.length) { this.list([...have, ...fresh].sort((a, b) => a.start - b.start).slice(-1500)); fresh.forEach(w => Cloud.uploadWorkout(w)); } return fresh.length; },
  remove(w) { Strava.forget(w); this.list(this.list.peek().filter(x => x.start !== w.start)); if (w.manual) Cloud.deleteWorkout(w); },
};
/** Trainingszeit ohne Pausen */
const workSecs = w => Math.trunc((w.end - w.start) / 1000) - (w.pausedSec || 0), durMin = w => Math.trunc(workSecs(w) / 60);

// ------------------------------------------------------------ Rekorde
const Records = {
  run: fileSig('records.json', { meters: 0, fastestKm: null, longestMeters: 0, fastest5k: null }),
  note(m, splits) {
    const r = { ...this.run.peek() }; r.meters += m; const f = splits.length ? Math.min(...splits) : null;
    if (f && f < (r.fastestKm ?? 1e9)) { r.fastestKm = f; Notes.post('🏆 Neuer Rekord: schnellster Kilometer', pace(f) + ' min', 'pr.km'); }
    if (m > r.longestMeters) { if (r.longestMeters > 0) Notes.post('🏆 Neuer Rekord: längste Strecke', nf(m / 1000, 2) + ' km', 'pr.dist'); r.longestMeters = m; }
    if (splits.length >= 5) { const t = sum(splits.slice(0, 5)); if (t < (r.fastest5k ?? 1e9)) r.fastest5k = t; } this.run(r);
  },
  all(hd, live) {
    const o = [], top = (m) => [...m].reduce((a, b) => !a || b[1] > a[1] ? b : a, null);
    const st = top([...by(hd.steps, x => Day.start(x.t))].map(([k, l]) => [k, sum(l, x => x.steps)])); if (st) o.push(['Meiste Schritte', nf(st[1]), st[0]]);
    if (live.restingHR.length) { const m = live.restingHR.reduce((a, b) => b.v < a.v ? b : a); o.push(['Tiefster Ruhepuls', Math.trunc(m.v) + ' BPM', m.t]); }
    const sl = top([...by(hd.sleep.filter(s => s.stage !== 'AWAKE'), nightOf)].map(([k, l]) => [k, sum(l, s => s.end - s.start) / H])); if (sl) o.push(['Längster Schlaf', nf(sl[1], 1) + ' h', sl[0]]);
    const r = this.run(); if (r.fastestKm) o.push(['Schnellster km', pace(r.fastestKm) + ' min']); if (r.fastest5k) o.push(['Schnellste 5 km', mmss(r.fastest5k) + ' min']); if (r.longestMeters) o.push(['Längste GPS-Strecke', nf(r.longestMeters / 1000, 2) + ' km']); if (r.meters) o.push(['GPS-Kilometer gesamt', nf(r.meters / 1000, 1) + ' km']);
    [...by(Lifts.sets(), s => s.exercise)].sort((a, b) => a[0] < b[0] ? -1 : 1).forEach(([e, l]) => { const k = Lifts.kind(e), v = LiftRules.byReps(k, l) ? s => s.kg > 0 ? -1 : s.reps : rm1, b = l.reduce((x, y) => v(y) > v(x) ? y : x); o.push([exercise(e).name, LiftRules.set(k, b), b.date]); });
    return o;
  },
};
// ------------------------------------------------------------ Kraft-Logbuch
const rm1 = LiftRules.rm1;
const Lifts = {
  sets: fileSig('lifts.json', []),
  history(e) { return this.sets().filter(s => s.exercise === e).sort((a, b) => a.date - b.date); },
  best(e) { const l = this.history(e); return l.length ? Math.max(...l.map(rm1)) : null; }, kind: e => LiftRules.kind(e), short(e) { return LiftRules.short(this.kind(e), this.history(e)); }, record(e) { return LiftRules.record(this.kind(e), this.history(e)); },
  add(e, kg, reps) { const old = untrack(() => this.history(e)), k = this.kind(e), s = { id: uuid(), date: Date.now(), exercise: e, kg, reps }; this.sets([...this.sets.peek(), s]); if (LiftRules.beats(k, old, s)) Notes.post('🏆 Neuer Rekord: ' + exercise(e).name, LiftRules.set(k, s) + (kg > 0 ? ` (geschätztes Maximum ${LiftRules.kg(rm1(s))})` : ''), 'pr'); Badges.record('WORKOUT'); },
  remove(s) { this.sets(this.sets.peek().filter(x => x.id !== s.id)); }, restore(s) { this.sets([...this.sets.peek().filter(x => x.id !== s.id), s].sort((a, b) => a.date - b.date)); },
  today(e) { return this.history(e).filter(s => Day.isToday(s.date)); },
  last(e) { const o = this.history(e).filter(s => !Day.isToday(s.date)); return o.length ? o.filter(s => Day.same(s.date, o.at(-1).date)) : []; },
  suggestion(e) { return LiftRules.suggestion(this.kind(e), this.last(e)); },
  recovery() { const m = {}; this.sets().forEach(s => exercise(s.exercise).muscles.split(',').forEach(x => { x = x.trim(); if ((m[x] || 0) < s.date) m[x] = s.date; })); return Object.entries(m).map(([k, t]) => [k, (Date.now() - t) / H]).filter(x => x[1] < 168).sort((a, b) => a[1] - b[1]); },
  /** Bestwert je Tag: Wiederholungen oder Sekunden, wenn es ohne Gewicht zählt, sonst das geschätzte Maximum */
  daily(e) { const k = this.kind(e), l = this.history(e), r = LiftRules.byReps(k, l); return [...by(r ? l.filter(s => !(s.kg > 0)) : l, s => Day.start(s.date))].sort((a, b) => a[0] - b[0]).map(([, l]) => Math.max(...l.map(s => r ? s.reps : rm1(s)))); },
};
// ------------------------------------------------------------ Trainingspläne
const PLANS = (() => {
  const dur = s => s >= 60 ? `${s / 60} min` : `${s} s`, c = [], b = [], g = [];
  [[60, 90, 8], [90, 120, 6], [180, 90, 5], [300, 150, 4], [480, 180, 3], [600, 120, 3], [1200, 0, 1], [1800, 0, 1]].forEach(([run, walk, reps], i) => {
    const raw = [300]; for (let r = 0; r < reps; r++) { raw.push(run); if (r < reps - 1) raw.push(walk); } raw.push(300);
    const d = walk ? `${reps}× ${dur(run)} laufen, ${dur(walk)} gehen` : `${run / 60} min am Stück laufen`;
    for (let k = 1; k <= 3; k++) c.push({ id: `c25k.${i + 1}.${k}`, week: i + 1, title: `Woche ${i + 1} · Lauf ${k}`, detail: d + '. Davor und danach 5 min gehen. Die Sprachansage sagt dir, wann du wechselst.', kind: 'run', iv: raw.map((s, j) => [j % 2 ? 'Laufen' : 'Gehen', s]) });
  });
  const rot = ['hiit7', 'core', 'legs']; for (let w = 1; w <= 6; w++) for (let d = 0; d < 3; d++) { const m = mini(rot[(d + w) % 3]), r = w <= 2 ? 1 : w <= 4 ? 2 : 3; b.push({ id: `bw.${w}.${d + 1}`, week: w, title: `Woche ${w} · ${m.name}`, detail: `${r} Runde${r > 1 ? 'n' : ''} (nach jeder Runde 1 min Pause, dann neu starten)`, kind: 'mini', mini: m.id }); }
  const A = ['bb_squat', 'bb_bench', 'cable_row', 'sp_press', 'mat_crunch'], B = ['bb_dead', 'lat_pull', 'db_press', 'lp_press', 'hy_ext'];
  for (let w = 1; w <= 8; w++) for (let d = 1; d <= 3; d++) { const a = (w + d) % 2 === 0, e = a ? A : B; g.push({ id: `gym.${w}.${d}`, week: w, title: `Woche ${w} · Ganzkörper ${a ? 'A' : 'B'}`, detail: `${w <= 2 ? '3 × 12, leicht' : w <= 6 ? '3 × 8–12' : '4 × 6–8, schwer'}: ${e.map(x => exercise(x).name).join(', ')}. Das Logbuch schlägt dir das Gewicht vor.`, kind: 'gym', ex: e }); }
  return [{ id: 'c25k', name: 'Couch zu 5 km', goal: 'In 8 Wochen 30 Minuten am Stück laufen', weeks: 8, sessions: c }, { id: 'bw', name: 'Fit mit Körpergewicht', goal: '6 Wochen, ohne Geräte, 3× pro Woche', weeks: 6, sessions: b }, { id: 'gym', name: 'Gym-Einsteiger', goal: '8 Wochen Ganzkörper, Kraft aufbauen', weeks: 8, sessions: g }];
})();
const Plans = {
  s: fileSig('plans.json', { activeId: null, done: [] }), aiFile: fileSig('plan-ai.json', null),
  ai() { const p = this.aiFile(); if (!p?.days) return null; const st = Math.trunc(p.created / 1000); return { id: 'ai', name: 'KI-Wochenplan', goal: p.note, weeks: 1, sessions: [...p.days].sort((a, b) => a.day - b.day).map((d, i) => ({ id: `ai${st}.${i}`, week: 1, title: `${WD[Day.wd(Day.add(p.created, i))]} · ${d.title}`, detail: d.detail, kind: { run: 'run', gym: 'gym', home: 'mini', mobility: 'mini' }[d.kind] || 'free', mini: d.kind === 'home' ? 'hiit7' : 'calm', ex: [] })) }; },
  /** 'kt' ist der KI-Trainingsplan (train.js), 'ai' der frühere KI-Wochenplan: neue gibt es nicht mehr, laufende gehen weiter */
  all() { return [TrainPlans.training(), this.ai(), ...PLANS].filter(Boolean); },
  active() { return this.all().find(p => p.id === this.s().activeId) || null; },
  isDone(x) { return this.s().done.includes(x.id); },
  next() { const p = this.active(); return p?.id === 'kt' ? TrainPlans.next(p.sessions, this.s().done) : p?.sessions.find(x => !this.isDone(x)) || null; },
  /** Feste Pläne brauchen Pro, der KI-Plan nicht */
  free() { return ['kt', 'ai'].includes(this.s().activeId); },
  visibleNext() { return Pro.active() || this.free() ? this.next() : null; },
  progress(p) { return p.sessions.filter(x => this.isDone(x)).length / Math.max(1, p.sessions.length); },
  start(p) { this.s({ activeId: p.id, done: this.s.peek().done.filter(d => !d.startsWith(p.id + '.')) }); }, end() { const old = this.s.peek(); this.s({ ...old, activeId: null }); undoable('Plan beendet.', () => this.s({ ...this.s.peek(), activeId: old.activeId })); },
  resume(id) { this.s({ ...this.s.peek(), activeId: id }); }, reopen(id) { const s = this.s.peek(); this.s({ ...s, done: s.done.filter(d => d !== id) }); },
  complete(x) { const s = this.s.peek(); if (s.done.includes(x.id)) return; this.s({ ...s, done: [...s.done, x.id] }); const p = untrack(() => this.active()); if (p && untrack(() => this.progress(p)) >= 1) Notes.post('🏁 Plan geschafft: ' + p.name, `Alle ${p.sessions.length} Einheiten erledigt. Respekt!`, 'plan'); },
  miniDone(id) { const n = untrack(() => this.next()); if (n?.kind === 'mini' && n.mini === id) this.complete(n); },
};
// ------------------------------------------------------------ GPS-Training
function geoDist(a, b) { const R = 6371008.8, r = Math.PI / 180, x = Math.sin((b.lat - a.lat) * r / 2) ** 2 + Math.cos(a.lat * r) * Math.cos(b.lat * r) * Math.sin((b.lon - a.lon) * r / 2) ** 2; return 2 * R * Math.asin(Math.min(1, Math.sqrt(x))); }
const GEO_ERR = { 1: 'Bitte den Standort für diese Seite im Browser erlauben.', 2: 'Kein Standort verfügbar. Ist GPS eingeschaltet?', 3: 'Der Standort braucht zu lange. Geh kurz nach draußen und versuch es noch mal.' };
const Geo = {
  last: null, allowed: sig(false),
  async init() { try { const p = await navigator.permissions.query({ name: 'geolocation' }); this.allowed(p.state === 'granted'); p.onchange = () => this.allowed(p.state === 'granted'); } catch { } },
  get() { if (DEMO) return Promise.resolve({ lat: 52.51, lon: 13.38 }); return new Promise((r, j) => { if (!navigator.geolocation) return j(Error('Dieser Browser kennt keinen Standort.')); if (this.last && Date.now() - this.last.t < 600e3) return r(this.last); navigator.geolocation.getCurrentPosition(p => { this.last = { lat: p.coords.latitude, lon: p.coords.longitude, t: Date.now() }; this.allowed(true); r(this.last); }, e => j(Error(GEO_ERR[e.code] || 'Standort nicht verfügbar.')), { enableHighAccuracy: false, timeout: 15000, maximumAge: 600e3 }); }); },
};
/** Zeit zum Vorlesen: „45 Sekunden“, „eine Minute“, „2 Minuten 30“, ab zehn Minuten nur ganze */
const spokenTime = s => { if (s >= 600) s = Math.round(s / 60) * 60; const m = Math.trunc(s / 60), r = s % 60; return !m ? r + ' Sekunden' : (m === 1 ? 'eine Minute' : m + ' Minuten') + (r ? ' ' + r : ''); };
const RUN0 = { sport: 'RUN', running: false, paused: false, start: 0, route: [], meters: 0, elapsed: 0, splits: [], hr: [], iv: '', result: '', gps: '', plan: null, follow: null, guide: [], wasFollow: false, race: null };
const Run = {
  s: sig(RUN0), voice: pref('voiceCoach', true), raceMode: pref('raceMode', 'last'), rival: null, watch: null, timer: null, lastTick: 0, splitAt: 0, ivNow: -2, hrAt: 0, snapAt: 0, gap: false, liveAt: 0,
  init() { this.recover(); },
  recover() { const n = Store.load('run-active.json'); if (!n) return; Store.del('run-active.json'); if (n.elapsed <= 60 || Workouts.list.peek().some(w => w.start === n.start)) return; Workouts.save(Workouts.make(n.start, n.savedAt, n.sport, sport(n.sport).met * profile.peek().weightKg * n.elapsed / 3600, n.hr.map(x => x.v), Prof.zones(n.hr), n.hr, n.meters, n.route, n.savedAt - n.start - n.elapsed * 1000)); Records.note(n.meters, n.splits); Notes.post('GPS-Training gerettet', `Die Seite war geschlossen. Gespeichert bis zum letzten Stand: ${nf(n.meters / 1000, 2)} km, ${Math.trunc(n.elapsed / 60)} min.`, 'runrec'); },
  set(o) { this.s({ ...this.s.peek(), ...o }); },
  pace: s => s.meters > 50 ? s.elapsed / (s.meters / 1000) : null, kmh: s => s.elapsed > 0 ? s.meters / s.elapsed * 3.6 : 0,
  kcal: s => sport(s.sport).met * profile.peek().weightKg * s.elapsed / 3600,
  setSport(id) { if (!this.s.peek().running) this.set({ sport: id }); },
  prepare(plan) { const s = this.s.peek(); if (s.running) return; this.s(plan ? { ...RUN0, plan, sport: plan.sport || 'RUN' } : { ...RUN0, sport: s.sport, follow: s.follow, guide: s.guide }); },
  follow(r, pts) { if (!this.s.peek().running) this.s({ ...RUN0, sport: Sports.from(r.kind) || 'RUN', follow: r, guide: pts }); }, unfollow() { if (!this.s.peek().running) this.set({ follow: null, guide: [] }); },
  begin() {
    const p = this.s.peek(); if (p.running) return; if (TrainRun.s.peek()?.started) return toast('Es läuft schon ein Training. Beende es zuerst.'); if (!navigator.geolocation && !DEMO) return this.set({ result: 'Dieser Browser kennt keinen Standort.' });
    const now = Date.now(); this.s({ ...RUN0, sport: p.sport, plan: p.plan, follow: p.follow, guide: p.guide, running: true, start: now, gps: 'Suche GPS-Signal …' });
    Object.assign(this, { rival: null, lastTick: now, splitAt: 0, ivNow: -2, hrAt: 0, snapAt: now, gap: false, zoneNow: 0, zoneSince: now, zoneSaid: 0, statusMin: 0 }); Workouts.busy(true); Wake.on();
    if (DEMO) this.demo(); else this.watch = navigator.geolocation.watchPosition(l => this.onLoc(l), e => { if (e.code === 1) { this.discard(GEO_ERR[1]); } else this.set({ gps: GEO_ERR[e.code] || 'Suche GPS-Signal …' }); }, { enableHighAccuracy: true, maximumAge: 0, timeout: 30000 });
    this.timer = setInterval(() => this.tick(), 1000); say(sport(p.sport).label + ' gestartet');
  },
  demoAt: a => ({ lat: 52.5145 + .0022 * Math.sin(a) + .0006 * Math.sin(3 * a), lon: 13.3501 + .0062 * Math.cos(a) }),
  /** Vorführung: das letzte Mal auf derselben Runde, ein bisschen langsamer als heute */
  demoRun() { const start = Day.at(Day.add(Day.today(), -7), 18, 5); return { start, sport: this.s.peek().sport, route: Array.from({ length: 540 }, (_, i) => ({ ...this.demoAt((i + 1) * .012), t: start + i * 1040, s: i * 1.04 })) }; },
  demo() { let a = 0; const i = setInterval(() => { if (!this.s.peek().running) return clearInterval(i); a += .012; const p = this.demoAt(a); this.onLoc({ timestamp: Date.now(), coords: { latitude: p.lat, longitude: p.lon, accuracy: 6, altitude: 38 } }); }, 1000); },
  toggle() { const s = this.s.peek(); if (!s.running) return; this.lastTick = Date.now(); if (s.paused) this.gap = true; this.set({ paused: !s.paused }); if (!s.paused) this.snap(); say(s.paused ? 'Weiter' : 'Pause'); },
  snap() { this.snapAt = Date.now(); const { sport, start, route, meters, elapsed, splits, hr } = this.s.peek(); Store.save({ sport, start, route, meters, elapsed, splits, hr, savedAt: this.snapAt }, 'run-active.json'); },
  tick() {
    const s = this.s.peek(); if (!s.running) return; const now = Date.now();
    if (!s.paused) {
      const n = { ...s, elapsed: s.elapsed + (now - this.lastTick) / 1000 }, b = Watch.freshBpm();
      if (b && now - this.hrAt >= 5000) { this.hrAt = now; n.hr = [...n.hr, { t: now, v: b }]; } this.intervals(n);
      if (this.voice.peek()) { if (b) this.coach(b, now); const m = Math.trunc(n.elapsed / 60); if (m && m % 10 === 0 && m !== this.statusMin && !n.plan?.iv?.length) { this.statusMin = m; say(`${m} Minuten. ${nf(n.meters / 1000, 1)} Kilometer.${b ? ` Puls ${b}.` : ''} Weiter so!`); } }
      if (this.rival) n.race = this.raceView(n.elapsed); this.s(n); if (now - this.snapAt > 30000) this.snap();
    }
    this.lastTick = now;
  },
  /** Rennen gegen sich selbst: beim ersten GPS-Punkt die früheren Trainings in der Nähe laden. Bei Intervallen gibt der Plan das Tempo vor. */
  startRace(s, p) { const mode = this.raceMode.peek(); this.rival = mode === 'off' || s.plan?.iv?.length ? null : new RaceEngine(raceTracks(DEMO ? [this.demoRun()] : Workouts.list.peek(), s.sport, p), mode); },
  raceView(sec) { return { ...this.rival.view(sec), mode: this.rival.mode }; },
  coach(b, now) { const z = Math.max(1, Prof.zone(b)); if (z !== this.zoneNow) { this.zoneNow = z; this.zoneSince = now; return; } if (now - this.zoneSince < 20000 || now - this.zoneSaid < 60000 || this.zoneSaid >= this.zoneSince) return; this.zoneSaid = now; say(['Zone 1, ganz locker. Du kannst etwas zulegen.', 'Zone 2, Grundlagenausdauer. Perfektes Tempo für lange Einheiten.', 'Zone 3, Ausdauer. Gut so, gleichmäßig atmen.', 'Zone 4, Schwelle. Das ist hart, halte es nicht zu lange.', 'Zone 5, Maximum. Bitte etwas langsamer werden.'][z - 1]); },
  intervals(n) { const iv = n.plan?.iv; if (!iv?.length) return; let t = 0, i = -1; for (let k = 0; k < iv.length; k++) { if (Math.trunc(n.elapsed) < t + iv[k][1]) { i = k; break; } t += iv[k][1]; } if (i !== this.ivNow) { this.ivNow = i; say(i >= 0 ? `${iv[i][0]}, ${spokenTime(iv[i][1])}` : 'Intervalle geschafft. Locker auslaufen.'); } n.iv = i >= 0 ? `${iv[i][0]} · noch ${mmss(t + iv[i][1] - Math.trunc(n.elapsed))} · ${i + 1}/${iv.length}` : 'Intervalle fertig'; },
  onLoc(l) {
    const s = this.s.peek(), c = l.coords; if (!s.running || s.paused) return; if (!(c.accuracy <= 30)) return this.set({ gps: `GPS ungenau (${Math.round(c.accuracy)} m), warte …` });
    const sec = s.elapsed + Math.max(0, Date.now() - this.lastTick) / 1000, p = { lat: c.latitude, lon: c.longitude, t: Math.round(l.timestamp), alt: c.altitude ?? null, s: Math.round(sec * 10) / 10 }, prev = s.route.at(-1), gap = this.gap; let m = s.meters;
    if (prev && !gap) { const d = geoDist(prev, p); if (d < 3 && !DEMO) return this.set({ gps: `GPS gut (${Math.round(c.accuracy)} m)` }); m += d; } this.gap = false;
    const n = { ...s, route: [...s.route, p], meters: m, gps: `GPS gut (${Math.round(c.accuracy)} m)` }, km = Math.trunc(m / 1000);
    if (!s.route.length) this.startRace(s, p); const race = this.rival?.point(p, sec, m) || null;
    if (km > n.splits.length) { const t = n.elapsed - this.splitAt; this.splitAt = n.elapsed; n.splits = [...n.splits, t]; const b = Watch.freshBpm(); if (this.voice.peek()) say(`Kilometer ${km}. Zeit für diesen Kilometer: ${Math.trunc(t / 60)} Minuten ${Math.trunc(t % 60)} Sekunden.${b ? ` Puls ${b}.` : ''}${race ? '' : this.rival?.extra(sec) || ''}`); }
    if (race && this.voice.peek()) say(race); if (this.rival) n.race = this.raceView(sec);
    this.s(n); Geo.last = { ...p, t: Date.now() };
    if (Social.liveShare.peek() && p.t - this.liveAt > 30000) { this.liveAt = p.t; Social.sendLive(p.lat, p.lon, Watch.freshBpm(), Sports.ios(n.sport), m, n.start); }
  },
  end() { clearInterval(this.timer); if (this.watch != null) navigator.geolocation.clearWatch(this.watch); this.watch = null; Store.del('run-active.json'); Workouts.busy(false); Wake.off(); if (Social.liveShare.peek()) Social.stopLive(); this.liveAt = 0; },
  finish() {
    const s = this.s.peek(); if (!s.running) return; this.end(); const o = { running: false, paused: false, follow: null, guide: [] };
    if (s.elapsed <= 30) return this.set({ ...o, result: 'Zu kurz, nicht gespeichert.' }); say('Training beendet'); Records.note(s.meters, s.splits); const won = this.rival?.summary(); let note = won ? '\n' + won : '';
    if (s.plan) { const pl = sum(s.plan.iv || [], x => x[1]); if (s.elapsed >= (pl ? pl * .8 : 600)) Plans.complete(s.plan); else note += '\nPlan-Einheit noch nicht erledigt (zu kurz).'; }
    this.set({ ...o, wasFollow: !!s.follow, result: `Gespeichert: ${nf(s.meters / 1000, 2)} km, ${Math.trunc(s.elapsed / 60)} min, ${Math.trunc(this.kcal(s))} kcal` + note });
    Workouts.save(Workouts.make(s.start, Date.now(), s.sport, this.kcal(s), s.hr.map(x => x.v), Prof.zones(s.hr), s.hr, s.meters, s.route, Date.now() - s.start - s.elapsed * 1000));
    if (s.follow) { const a = RouteMath.attempt(s.guide, s.route); if (!a) return this.more('Route nicht vollständig abgefahren, keine Zeit gewertet.'); Routes.addAttempt(s.follow, a[0], a[1], s.hr.length ? avg(s.hr.map(x => x.v)) : null).then(t => t && this.more(t)); }
  },
  more(l) { this.set({ result: this.s.peek().result + '\n' + l }); },
  discard(why = 'Verworfen.') { if (!this.s.peek().running) return; this.end(); this.set({ running: false, paused: false, follow: null, guide: [], route: [], race: null, result: why }); },
};
const RouteMath = {
  length: l => { let m = 0; for (let i = 1; i < l.length; i++) m += geoDist(l[i - 1], l[i]); return m; },
  ascent(l) { let up = 0, ref = null; l.forEach(p => { if (p.alt == null) return; if (ref == null) ref = p.alt; else if (p.alt - ref >= 3) { up += p.alt - ref; ref = p.alt; } else if (ref - p.alt >= 3) ref = p.alt; }); return up; },
  attempt: null, simplify: null, // in cloud.js
};

// ------------------------------------------------------------ Ernährung
const MEALS = { BREAKFAST: 'Frühstück', LUNCH: 'Mittag', DINNER: 'Abend', SNACK: 'Snack' };
const mealNow = () => { const x = new Date().getHours(); return x < 11 ? 'BREAKFAST' : x < 15 ? 'LUNCH' : x < 21 ? 'DINNER' : 'SNACK'; };
const foodVal = (f, k) => f[k + '100'] * f.grams / 100;
const Food = {
  foods: fileSig('foods.json', []), water: fileSig('water.json', []), weights: fileSig('weights.json', []),
  goals: fileSig('goals.json', { kcal: 2200, proteinPerKg: 1.6, waterMl: 2500, targetKg: null, steps: 10000 }),
  kg() { const l = this.weights(); return l.length ? l.reduce((a, b) => b.date > a.date ? b : a).kg : null; },
  proteinGoal() { return (this.kg() ?? profile().weightKg) * this.goals().proteinPerKg; },
  day(d) { const s = Day.start(d), e = Day.add(s, 1); return this.foods().filter(f => f.date >= s && f.date < e); },
  ml(d) { const s = Day.start(d), e = Day.add(s, 1); return sum(this.water().filter(w => w.t >= s && w.t < e), w => w.v); },
  totals(d) { const l = this.day(d); return { kcal: sum(l, f => foodVal(f, 'kcal')), protein: sum(l, f => foodVal(f, 'protein')), carbs: sum(l, f => foodVal(f, 'carbs')), fat: sum(l, f => foodVal(f, 'fat')) }; },
  /** Ballaststoffe, Zucker und Salz des Tages, siehe naehrwerte.js */
  more(d) { return Nutri.total(this.day(d).map(f => ({ name: f.name, grams: f.grams, ...Nutri.of(f) }))); },
  /** Fehlende Angaben nachtragen, bei allen Einträgen desselben Lebensmittels. Was schon da ist, bleibt. */
  setMore(f, x) { const n = Nutri.entry(x); this.foods(this.foods.peek().map(y => y.name === f.name && y.kcal100 === f.kcal100 ? { ...y, ...n, ...Nutri.entry(Nutri.of(y)) } : y)); },
  /** Zuletzt gegessen. Was es bei dieser Mahlzeit schon gab, steht zuerst. */
  recents(meal) { const s = new Set(); return [...this.foods()].sort((a, b) => (b.meal === meal) - (a.meal === meal) || b.date - a.date).filter(f => !s.has(f.name) && s.add(f.name)).slice(0, 12); },
  time(day) { const n = Day.minute(Date.now()); return Day.isToday(day) ? Date.now() : Day.at(day, Math.trunc(n / 60), n % 60); },
  add(e) { this.foods([...this.foods.peek(), { id: uuid(), barcode: null, ...e }]); },
  addProduct(p, grams, meal, day) { this.add({ date: this.time(day), meal, name: p.name, grams, kcal100: p.kcal, protein100: p.protein, carbs100: p.carbs, fat100: p.fat, ...Nutri.entry(p), barcode: p.barcode || null }); },
  /** Dasselbe Lebensmittel mit derselben Menge noch einmal eintragen */
  addAgain(f, meal, day) { const e = { ...f, id: uuid(), meal, date: this.time(day) }; this.add(e); return e; },
  setGrams(f, grams) { this.foods(this.foods.peek().map(x => x.id === f.id ? { ...x, grams } : x)); },
  /** Dieselben Einträge an einem anderen Tag noch einmal; liefert, wie sie wieder verschwinden */
  repeat(items, day) { const n = items.map(f => ({ ...f, id: uuid(), date: this.time(day) })), ids = new Set(n.map(f => f.id)); this.foods([...this.foods.peek(), ...n]); return () => this.foods(this.foods.peek().filter(f => !ids.has(f.id))); },
  remove(f) { this.foods(this.foods.peek().filter(x => x.id !== f.id)); }, restore(f) { this.foods([...this.foods.peek().filter(x => x.id !== f.id), f].sort((a, b) => a.date - b.date)); },
  addWater(ml, day = Date.now()) { const g = this.goals.peek().waterMl; this.water([...this.water.peek(), { t: this.time(day), v: ml }]); const n = untrack(() => this.ml(day)); if (Day.isToday(day) && n >= g) { Badges.record('WATER'); if (n - ml < g) Notes.once('Wasserziel erreicht 💧', `${Math.trunc(g)} ml heute getrunken.`, 'water'); } },
  undoWater(day) { const l = this.water.peek().filter(w => Day.same(w.t, day)); if (!l.length) return; const x = l.reduce((a, b) => b.t > a.t ? b : a); this.water(this.water.peek().filter(w => w !== x)); },
  addWeight(kg, fat = null, source = 'Manuell') { this.weights([...this.weights.peek(), { id: uuid(), date: Date.now(), kg, fatPercent: fat, source }]); profile({ ...profile.peek(), weightKg: clamp(Math.round(kg), 30, 250) }); },
  /** Vertippt: letzter Eintrag wieder weg, im Profil gilt das Gewicht davor */
  undoWeight(before) { this.weights(this.weights.peek().slice(0, -1)); profile({ ...profile.peek(), weightKg: before }); },
  importFoods(l) { const k = f => Math.trunc(f.date / 60000) + f.name, h0 = new Set(this.foods.peek().map(k)), n = l.filter(f => !h0.has(k(f))); if (n.length) this.foods([...this.foods.peek(), ...n].sort((a, b) => a.date - b.date)); return n.length; },
  importWeights(l) { const k = f => Math.trunc(f.date / 60000), s = new Set(this.weights.peek().map(k)), n = l.filter(f => !s.has(k(f)) && s.add(k(f))); if (n.length) this.weights([...this.weights.peek(), ...n].sort((a, b) => a.date - b.date)); return n.length; },
  // Open Food Facts (offen, ohne Konto)
  product(p, code) { const n = p.nutriments || {}, v = k => num(n[k]) || 0; let name = p.product_name_de || p.product_name || ''; if (!name.trim()) return null; if (p.brands) name += ' · ' + String(p.brands).split(',')[0].trim(); return { name, kcal: v('energy-kcal_100g') || v('energy_100g') / 4.184, protein: v('proteins_100g'), carbs: v('carbohydrates_100g'), fat: v('fat_100g'), ...Nutri.product(n), barcode: code || null, serving: Everyday.size(p.serving_quantity, 1, 2000), pack: Everyday.size(p.product_quantity, 10, 5000), allergy: Allergy.facts(p) }; },
  async lookup(code) { code = code.replace(/\D/g, ''); if (!code) return null; const r = await fetch(`https://world.openfoodfacts.org/api/v2/product/${code}.json?fields=product_name,product_name_de,brands,nutriments,serving_quantity,product_quantity,${Allergy.FIELDS}`); if (r.status === 404) return null; if (!r.ok) throw Error('Datenbank gerade nicht erreichbar.'); const j = await r.json(); return j.product ? this.product(j.product, code) : null; },
  async search(q) { const r = await fetch(`https://world.openfoodfacts.org/cgi/search.pl?search_terms=${encodeURIComponent(q)}&search_simple=1&json=1&page_size=25&fields=code,product_name,product_name_de,brands,nutriments,serving_quantity,product_quantity,${Allergy.FIELDS}&lc=de`); if (!r.ok) throw Error('Datenbank gerade nicht erreichbar.'); return ((await r.json()).products || []).map(p => this.product(p, p.code)).filter(Boolean); },
};
const Fasting = {
  s: fileSig('fasting.json', { hours: 16, start: null, log: [] }), plans: [['13:11', 13], ['16:8', 16], ['18:6', 18], ['20:4', 20], ['36 h', 36]],
  end: s => s.start ? s.start + s.hours * H : null,
  phase(s) { if (!s.start) return 'Kein Fasten aktiv'; const x = (Date.now() - s.start) / H; return x < 4 ? 'Verdauung läuft' : x < 12 ? 'Blutzucker sinkt, Körper nutzt Speicher' : x < 18 ? 'Fettverbrennung steigt' : 'Tiefe Fastenphase'; },
  arm() { const s = this.s.peek(); if (s.start) Timers.at('fast', this.end(s), () => Notes.post('Fasten geschafft 🎉', `${s.hours} Stunden sind um. Guten Appetit!`, 'fast')); },
  begin() { this.s({ ...this.s.peek(), start: Date.now() }); this.arm(); },
  stop() { const s = this.s.peek(), x = (Date.now() - s.start) / H; this.s({ ...s, start: null, log: (x > 1 ? [...s.log, { t: Date.now(), v: x }] : s.log).slice(-200) }); Timers.cancel('fast'); },
};

// ------------------------------------------------------------ Wohlbefinden (bleibt immer nur auf diesem Gerät)
const LOCAL_ONLY = ['mood.json', 'cycle.json', 'meds.json', 'meds-taken.json', 'meds-log.json', 'arzttermin.json', 'bp-diary.json', 'body.json', 'labs.json', 'glucose.json', 'habits.json', 'measures.json'];
/** Wie lange die Packung noch reicht. stock: Stück in der Packung, per: Stück je Einnahme, times: Einnahmen am Tag, open: davon heute noch offen.
 *  Gleiche Regeln wie Android (fitness/MedStock.kt) und iPhone, Testfälle: gesundheit/testfaelle.json */
function medStock(stock, per, times, open, today = Day.today()) {
  const n = per > 0 ? Math.floor(stock / per + 1e-6) : 0, have = `Noch ${Number(stock).toLocaleString('de-DE', { maximumFractionDigits: 3 })} Stück`, r = (days, text) => ({ days, text, low: days <= 7 });
  if (stock <= 0) return r(0, 'Packung leer'); if (!n) return r(0, have + ', zu wenig für die nächste Einnahme'); if (n < open) return r(-1, have + ', reicht heute nicht mehr');
  const days = Math.floor((n - open) / Math.max(1, times)); return r(days, `${have}, reicht bis ` + (['heute', 'morgen'][days] || dt(Day.add(today, days), { day: 'numeric', month: 'long', ...(days > 300 ? { year: 'numeric' } : {}) })));
}
const Well = {
  moods: fileSig('mood.json', []), cycle: fileSig('cycle.json', []), cycleOn: pref('cycleOn', false), meds: fileSig('meds.json', []), 
  /** Genommen: Tag („2026-12-21“) → „Medikament-Minuten“. Vorher stand in meds-taken.json nur die letzte Einnahme. */
  log: fileSig('meds-log.json', Object.entries(Store.load('meds-taken.json', {})).reduce((o, [k, t]) => { (o[Day.key(t)] ||= []).push(k); return o; }, {})),
  xpDay: pref('moodXp', ''),
  /** energy 0 = nicht angegeben. true = dafür gab es XP. Ändern oder neu Eintragen am selben Tag zählt nicht noch einmal. */
  addMood(mood, energy, note) { this.moods([...this.moods.peek().filter(m => !Day.isToday(m.date)), { id: uuid(), date: Date.now(), mood, energy, note: note.slice(0, 200) }].sort((a, b) => a.date - b.date)); const k = Day.key(Date.now()), first = this.xpDay.peek() !== k; if (first) { this.xpDay(k); XP.add(5, 'Stimmung eingetragen'); } return first; },
  removeMood(m) { this.moods(this.moods.peek().filter(x => x.id !== m.id)); }, setNote(m, note) { this.moods(this.moods.peek().map(x => x.id === m.id ? { ...x, note: note.slice(0, 200) } : x)); },
  today() { return this.moods().findLast(m => Day.isToday(m.date)); },
  insights(hd) {
    const m = this.moods(), o = []; if (m.length < 5) return ['Trag ein paar Tage deine Stimmung ein, dann zeigt dir DigiFit Zusammenhänge mit Schlaf und Training.'];
    const sl = d => sum(hd.sleep.filter(s => s.stage !== 'AWAKE' && nightOf(s) === Day.start(d)), s => s.end - s.start) / H, a = (l, k) => avg(l.map(x => x[k])) || 0;
    const e = m.filter(x => x.energy > 0), g = e.filter(x => sl(x.date) >= 7), b = e.filter(x => { const v = sl(x.date); return v > 0 && v < 6.5; }); if (g.length >= 2 && b.length >= 2) { const d = a(g, 'energy') - a(b, 'energy'); if (Math.abs(d) >= .4) o.push(`Nach 7+ Stunden Schlaf ist deine Energie im Schnitt ${nf(Math.abs(d), 1)} Punkte ${d > 0 ? 'höher' : 'niedriger'}.`); }
    const w = m.filter(x => Badges.has('WORKOUT', x.date)), n = m.filter(x => !Badges.has('WORKOUT', x.date)); if (w.length >= 2 && n.length >= 2) { const d = a(w, 'mood') - a(n, 'mood'); if (Math.abs(d) >= .4) o.push(`An Trainingstagen ist deine Stimmung im Schnitt ${nf(Math.abs(d), 1)} Punkte ${d > 0 ? 'besser' : 'schlechter'}.`); }
    const l7 = m.slice(-7); if (l7.length >= 5 && a(l7, 'mood') <= 2.2) o.push('Deine Stimmung war die letzten Tage oft niedrig. Wenn das länger anhält, sprich gern mit jemandem, dem du vertraust, oder mit deiner Hausärztin bzw. deinem Hausarzt.');
    return o.length ? o : ['Noch kein deutlicher Zusammenhang. Weiter eintragen!'];
  },
  setFlow(f, day) { const d = Day.start(day); this.cycle([...this.cycle.peek().filter(c => c.day !== d), ...(f > 0 ? [{ day: d, flow: f }] : [])].sort((a, b) => a.day - b.day)); },
  flow(day) { const d = Day.start(day); return this.cycle().find(c => c.day === d)?.flow || 0; },
  starts() { const o = []; let l = null; this.cycle().forEach(c => { if (!(l != null && c.day - l <= 2.5 * DAY)) o.push(c.day); l = c.day; }); return o; },
  length() { const s = this.starts(), g = s.slice(1).map((x, i) => Day.between(s[i], x)).filter(x => x >= 18 && x <= 45).slice(-6); return g.length ? Math.round(avg(g)) : 28; },
  day() { const s = this.starts().at(-1); return s ? Day.between(s, Date.now()) + 1 : null; }, nextPeriod() { const s = this.starts().at(-1); return s ? Day.add(s, this.length()) : null; },
  phase() { const d = this.day(), l = this.length(); if (!d) return null; return d <= 5 ? ['Menstruation', 'Energie oft niedriger. Lockeres Training, Mobility und genug Eisen tun gut.'] : d <= l / 2 - 2 ? ['Follikelphase', 'Viele fühlen sich jetzt kräftig. Guter Zeitpunkt für harte Einheiten und Kraftrekorde.'] : d <= l / 2 + 1 ? ['Eisprung (geschätzt)', 'Leistung oft hoch. Achte auf gutes Aufwärmen.'] : ['Lutealphase', 'Puls und Temperatur können etwas höher sein, Erholung braucht länger. Etwas mehr Schlaf einplanen.']; },
  saveMed(m) { m = { since: Day.today(), ...m }; const l = this.meds.peek(); this.meds(l.some(x => x.id === m.id) ? l.map(x => x.id === m.id ? m : x) : [...l, m]); this.arm(); }, delMed(m) { this.meds(this.meds.peek().filter(x => x.id !== m.id)); this.arm(); },
  arm() { Object.keys(Timers.m).filter(k => k.startsWith('med')).forEach(k => Timers.cancel(k)); this.meds.peek().filter(m => m.on).forEach(m => m.minutes.slice(0, 12).forEach((x, i) => { let t = Day.at(Day.today(), Math.trunc(x / 60), x % 60); if (t <= Date.now()) t = Day.at(Day.add(Day.today(), 1), Math.trunc(x / 60), x % 60); Timers.at(`med${m.id}${i}`, t, () => { const s = untrack(() => this.stock(m)); if (!this.isTaken(m, x)) Notes.post('💊 ' + m.name, (m.dose ? `Zeit für ${m.name}: ${m.dose}` : `Zeit für ${m.name}.`) + (s?.low ? `\n${s.text}.` : ''), `med${m.id}${i}`); setTimeout(() => this.arm(), 61000); }); })); },
key: (m, x) => `${m.id}-${x}`,
  /** Am Tag von day genommen? */
  isTaken(m, x, day = Date.now()) { return (this.log()[Day.key(day)] || []).includes(this.key(m, x)); },
  mark(m, x) { this.setTaken(m, x, !untrack(() => this.isTaken(m, x))); },
  setTaken(m, x, on, day = Date.now()) {
    if (untrack(() => this.isTaken(m, x, day)) === on) return; const d = Day.key(day), k = this.key(m, x), l = { ...this.log.peek() }, first = Day.key(Day.add(Date.now(), -60));
    l[d] = on ? [...(l[d] || []), k] : l[d].filter(y => y !== k); this.log(Object.fromEntries(Object.entries(l).filter(([q, v]) => q >= first && v.length)));
    /* Die Packung zählt mit, Zurücknehmen legt die Tabletten wieder hinein */
    if (this.meds.peek().some(y => y.id === m.id && y.stock != null)) this.meds(this.meds.peek().map(y => y.id === m.id && y.stock != null ? { ...y, stock: Math.max(0, Math.round((y.stock + (on ? -1 : 1) * (y.per || 1)) * 1000) / 1000) } : y));
  },
  /** Vorrat, null = wird nicht mitgezählt */
  stock(m) { return m.stock == null ? null : medStock(m.stock, m.per || 1, m.minutes.length, m.minutes.filter(x => !this.isTaken(m, x)).length); },
  /** Die letzten 7 Tage, der älteste zuerst: [genommen, geplant]. null = da gab es das Medikament hier noch nicht. Heute zählt nur, was schon fällig oder genommen ist. */
  week(m, now = Date.now()) { return Array.from({ length: 7 }, (_, i) => { const day = Day.add(now, i - 6), had = Math.min(m.minutes.length, (this.log()[Day.key(day)] || []).filter(k => k.startsWith(m.id + '-')).length); return day < (m.since || 0) && !had ? null : [had, i < 6 ? m.minutes.length : m.minutes.filter(x => x <= Day.minute(now) || this.isTaken(m, x, now)).length]; }); },
};
/* Bei älteren Einträgen zählt der Verlauf ab heute */
if (Well.meds.peek().some(m => !m.since)) Well.meds(Well.meds.peek().map(m => m.since ? m : { ...m, since: Day.today() }));
/** Blutdruck-Tagebuch: bewusst ohne Bewertung, DigiFit ist kein Medizinprodukt */
const Bp = {
  list: fileSig('bp-diary.json', []),
  save(e) { this.list([...this.list.peek().filter(x => x.id !== e.id), e].sort((a, b) => a.date - b.date)); }, remove(e) { this.list(this.list.peek().filter(x => x.id !== e.id)); },
  last(l, n) { return n > 0 ? l.filter(e => e.date >= Day.add(Day.today(), 1 - n)) : l; },
  stats(l) { if (!l.length) return null; const m = k => l.map(e => e[k]).filter(x => x != null), p = m('pulse'), r = x => Math.round(avg(x)); return { count: l.length, sys: r(m('sys')), dia: r(m('dia')), pulse: p.length ? r(p) : null, sysR: [Math.min(...m('sys')), Math.max(...m('sys'))], diaR: [Math.min(...m('dia')), Math.max(...m('dia'))] }; },
  csv: l => '\uFEFF' + ['Datum;Uhrzeit;Systolisch (mmHg);Diastolisch (mmHg);Puls (/min);Notiz', ...l.map(e => { let n = (e.note || '').replace(/\n/g, ' ').replace(/"/g, '""'); if (/^[=+\-@]/.test(n)) n = "'" + n; return `${fDate(e.date)};${fTime(e.date)};${e.sys};${e.dia};${e.pulse ?? ''};"${n}"`; })].join('\r\n'),
};

// ------------------------------------------------------------ Tagesform, Belastung, Schlaf
const Recovery = {
  noon: t => { let m = Day.minute(t); return m < 720 ? m + 1440 : m; },
  sleep(seg, usual) { const a = seg.filter(s => s.stage !== 'AWAKE'), hh = l => sum(l, s => (s.end - s.start) / H); if (!a.length) return null; const t = hh(a); if (t <= 1) return null; let s = Math.min(1, t / 8) * 50 + Math.min(1, hh(a.filter(x => x.stage === 'DEEP' || x.stage === 'REM')) / t / .4) * 25 + Math.max(0, 1 - hh(seg.filter(x => x.stage === 'AWAKE'))) * 15; s += usual != null ? Math.max(0, 1 - Math.abs(this.noon(Math.min(...a.map(x => x.start))) - usual) / 90) * 10 : 7; return [Math.round(s), t]; },
  strain(hr, day, max) { const p = hr.filter(x => Day.same(x.t, day)).sort((a, b) => a.t - b.t); let t = 0; for (let i = 1; i < p.length; i++) { const f = p[i].v / max; t += (f < .5 ? 0 : f < .6 ? 1 : f < .7 ? 2 : f < .8 ? 3 : f < .9 ? 4 : 5) * Math.min(10, (p[i].t - p[i - 1].t) / 60000); } return Math.min(21, 21 * (1 - Math.exp(-t / 220))); },
  compute(hd, live, age) {
    const today = Day.today(), nights = by(hd.sleep, nightOf), hh = l => sum(l.filter(s => s.stage !== 'AWAKE'), s => (s.end - s.start) / H);
    const beds = [...nights].filter(([k]) => k < today && k > today - 14 * DAY).map(([, v]) => v.filter(s => s.stage !== 'AWAKE').map(s => s.start)).filter(l => l.length).map(l => this.noon(Math.min(...l)));
    const sl = nights.has(today) ? this.sleep(nights.get(today), beds.length >= 3 ? avg(beds) : null) : null; let debt = 0; for (let i = 0; i < 7; i++) { const n = nights.get(Day.add(today, -i)); if (n) debt += Math.max(0, 8 - hh(n)); }
    const wakes = [...nights].filter(([k]) => k > today - 8 * DAY).map(([, v]) => Day.minute(Math.max(...v.map(s => s.end)))); let bedtime = null; if (wakes.length) { let m = avg(wakes) - (480 + Math.min(90, debt * 60 / 7) + 15); while (m < 0) m += 1440; bedtime = Day.at(today, Math.trunc(m / 60), Math.trunc(m % 60)); }
    const r = {}; live.restingHR.forEach(x => r[Day.start(x.t)] = x.v); const resting = r[today] ?? r[Day.add(today, -1)] ?? null, base = Object.entries(r).filter(([k]) => +k < today && +k > today - 30 * DAY).map(x => x[1]), rb = base.length >= 3 ? avg(base) : null;
    const all = hd.hr.length + live.hr.length ? [...hd.hr.slice(-6000), ...live.hr.slice(-3000)].filter(x => x.t >= Day.add(today, -1)) : [], max = 220 - age, strain = this.strain(all, today, max), ys = this.strain(all, Day.add(today, -1), max);
    let sc = 60, parts = 0; if (sl) { sc += (sl[0] - 70) * .5; parts++; } if (resting != null && rb != null) { sc -= (resting - rb) * 3; parts++; } sc -= Math.max(0, ys - 14) * 3 + Math.min(15, debt * 2);
    let readiness = null, text = '', lo = 8, hi = 14; if (parts) { readiness = Math.round(clamp(sc, 1, 100)); [text, lo, hi] = readiness >= 67 ? ['Top erholt. Heute darfst du Gas geben.', 14, 18] : readiness >= 34 ? ['Mittel erholt. Normales Training ist okay, höre auf deinen Körper.', 9, 14] : ['Wenig erholt. Heute lieber locker: Spaziergang, Mobility, früh schlafen.', 0, 8]; }
    const now = Date.now(), rr = live.resp.filter(x => x.t > now - DAY).map(x => x.v), r0 = live.resp.filter(x => x.t < now - DAY).map(x => x.v), sick = resting != null && rb != null && resting > rb + 6 && rr.length > 0 && r0.length >= 5 && avg(rr) > avg(r0) + 2;
    return { readiness, text, strain, lo, hi, sleepScore: sl?.[0] ?? null, sleepHours: sl?.[1] ?? null, debt, bedtime, resting, restingBase: rb, sick };
  },
  c: null, ck: null,
  /** Tageswerte; neu gerechnet nur, wenn neue Daten da sind */
  scores() { const hd = Watch.history(), l = Watch.liveLog(), a = profile().age, k = [hd, l, a, Day.today()]; if (!this.ck || k.some((x, i) => x !== this.ck[i])) { this.ck = k; this.c = this.compute(hd, l, a); } return this.c; },
};
const Fit = { vo2: (age, r) => r == null || r <= 30 ? null : 15.3 * (220 - age) / r, age: v => Math.round(clamp(20 + (45 - v) / .35, 18, 90)), rating(v, age) { const d = v - (45 - .35 * Math.max(0, age - 20)); return d >= 8 ? 'hervorragend' : d >= 3 ? 'gut' : d >= -3 ? 'durchschnittlich' : 'ausbaufähig'; } };
/** Zu welchem Tag ein Schlafabschnitt zählt: dem, an dem man aufwacht. Durch die 6 Stunden gehört auch der Schlaf vor Mitternacht dazu. */
const nightOf = s => Day.start(s.end + 6 * H);
function lastNight(hd, now = Date.now()) { const c = Day.at(Day.add(now, -1), 18, 0); return hd.sleep.filter(s => s.end > c); }
function weekly(hd, live) {
  const t = Day.today(), w1 = Day.add(t, -7), w2 = Day.add(t, -14), e = Day.add(t, 1), out = [];
  const per = (l, d, v, a, b) => { const m = {}; l.forEach(x => { const q = d(x); if (q >= a && q < b) m[Day.start(q)] = (m[Day.start(q)] || 0) + v(x); }); return avg(Object.values(m)); };
  const add = (n, u, a, b, dg, up) => { if (a == null) return; const d = b == null ? null : a - b; out.push({ title: n, now: nf(a, dg) + (u && ' ' + u), change: d == null ? 'neu' : (d >= 0 ? '+' : '−') + nf(Math.abs(d), dg), good: d == null || up == null || Math.abs(d) <= .01 ? null : (d > 0) === up }); };
  const st = (a, b) => per(hd.steps, x => x.t, x => x.steps, a, b), sl = (a, b) => per(hd.sleep.filter(s => s.stage !== 'AWAKE'), nightOf, s => (s.end - s.start) / H, a, b), rg = (l, k, v, a, b) => avg(l.filter(x => x[k] >= a && x[k] < b).map(x => x[v]));
  add('Schritte pro Tag', '', st(w1, e), st(w2, w1), 0, true); add('Schlaf pro Nacht', 'h', sl(w1, e), sl(w2, w1), 1, true); add('Ruhepuls', 'BPM', rg(live.restingHR, 't', 'v', w1, e), rg(live.restingHR, 't', 'v', w2, w1), 0, false);
  const kc = a => avg([0, 1, 2, 3, 4, 5, 6].map(i => Food.totals(Day.add(t, -i - a)).kcal).filter(x => x > 0)); add('Gegessen pro Tag', 'kcal', kc(0), kc(7), 0, null);
  const tg = Food.goals().targetKg; add('Gewicht', 'kg', rg(Food.weights(), 'date', 'kg', w1, e), rg(Food.weights(), 'date', 'kg', w2, w1), 1, tg == null ? null : !(tg < (Food.kg() || 0)));
  const n = [0, 1, 2, 3, 4, 5, 6].filter(i => Badges.has('WORKOUT', Day.add(t, -i))).length; out.push({ title: 'Trainingstage', now: `${n} von 7`, change: '', good: n >= 3 }); return out;
}
/** Bericht: verständliche Hinweise aus den Trends, keine Diagnose */
function insights(hd, live) {
  const out = [], add = (level, area, title, text) => out.push({ level, area, title, text }), today = Day.today(), M = { steps: {}, sleep: {}, deep: {}, awake: {}, bed: {}, rest: {} };
  hd.steps.forEach(b => { const d = Day.start(b.t); M.steps[d] = (M.steps[d] || 0) + b.steps; });
  hd.sleep.forEach(s => { const n = nightOf(s), x = (s.end - s.start) / H, k = s.stage === 'AWAKE' ? 'awake' : 'sleep'; M[k][n] = (M[k][n] || 0) + x; if (s.stage === 'DEEP') M.deep[n] = (M.deep[n] || 0) + x; if (k === 'sleep' && !(M.bed[n] < s.start)) M.bed[n] = s.start; }); live.restingHR.forEach(r => M.rest[Day.start(r.t)] = r.v);
  const last = (m, n, o = 0) => Array.from({ length: n }, (_, i) => m[Day.add(today, -i - o)]).filter(x => x != null), hm = x => fmtMin(x * 60);
  const n7 = last(M.sleep, 7), a = avg(n7);
  if (a != null && n7.length >= 2) {
    if (a < 6) add('warn', 'Schlaf', `Zu wenig Schlaf: Ø ${hm(a)}`, 'Erwachsene brauchen meist 7–9 Stunden. Versuch, 30 Minuten früher ins Bett zu gehen, und lass das Handy ab einer Stunde vorher weg.'); else if (a < 7) add('info', 'Schlaf', `Schlaf knapp: Ø ${hm(a)}`, 'Etwas unter den empfohlenen 7 Stunden. Feste Schlafenszeiten helfen am meisten, auch am Wochenende.'); else add('good', 'Schlaf', `Gute Schlafdauer: Ø ${hm(a)}`, 'Weiter so.');
    const dp = last(M.deep, 7), sh = sum(dp) / sum(n7); if (dp.length && sh < .12) add('info', 'Schlaf', `Wenig Tiefschlaf (${Math.trunc(sh * 100)} %)`, 'Üblich sind etwa 13–23 %. Alkohol, spätes Essen, Koffein nach 14 Uhr und ein warmes Schlafzimmer verkürzen den Tiefschlaf. Bewegung am Tag verlängert ihn.');
    const aw = avg(last(M.awake, 7)); if (aw > .75) add('info', 'Schlaf', `Oft wach in der Nacht (Ø ${hm(aw)})`, 'Häufiges Aufwachen kann an Lärm, Licht, Stress oder spätem Trinken liegen. Ein dunkler, kühler Raum hilft.');
    const bd = last(M.bed, 8).map(Recovery.noon), bm = avg(bd); if (bd.length >= 4) { const sd = Math.sqrt(avg(bd.map(x => (x - bm) ** 2))); if (sd > 60) add('info', 'Schlaf', `Unregelmäßige Schlafenszeiten (±${Math.trunc(sd)} min)`, 'Dein Einschlafzeitpunkt schwankt stark. Ein fester Rhythmus verbessert die Schlafqualität oft mehr als zusätzliche Stunden.'); }
  } else add('info', 'Schlaf', 'Noch zu wenige Schlafdaten', 'Trag die Uhr nachts und tippe morgens auf „Verlauf holen“.');
  const r = avg(last(M.rest, 3)), bl = last(M.rest, 14, 3), b = avg(bl);
  if (r != null) { if (r > 100 || r < 40) add('alert', 'Herz', `Ruhepuls außerhalb des Normalbereichs (${Math.trunc(r)})`, 'Normal sind etwa 50–90 Schläge pro Minute in Ruhe. Bleibt der Wert so, lass das bitte ärztlich abklären.'); else if (bl.length >= 4 && r > b + 5) add('warn', 'Herz', `Ruhepuls erhöht: ${Math.trunc(r)} statt Ø ${Math.trunc(b)}`, 'Ein steigender Ruhepuls zeigt oft Stress, Schlafmangel, Übertraining, Alkohol oder einen beginnenden Infekt. Gönn dir Erholung und trink genug.'); else if (bl.length >= 4 && r < b - 3) add('good', 'Herz', `Ruhepuls sinkt: ${Math.trunc(r)} statt Ø ${Math.trunc(b)}`, 'Ein sinkender Ruhepuls ist meist ein Zeichen für bessere Fitness und Erholung.'); else add('good', 'Herz', `Ruhepuls stabil bei ${Math.trunc(r)}`, 'Keine Auffälligkeiten.'); }
  const wk = last(M.steps, 7, 1), pv = last(M.steps, 7, 8), s = avg(wk);
  if (s != null && wk.length >= 3) { const p = avg(pv), c = pv.length >= 3 && p > 0 ? Math.trunc((s - p) / p * 100) : null, t = c == null ? '' : !c ? ' (wie in der Vorwoche)' : ` (${c > 0 ? '+' : '−'}${Math.abs(c)}\u00a0% zur Vorwoche)`, n = nf(Math.trunc(s)); if (s < 5000) add('warn', 'Aktivität', `Wenig Bewegung: Ø ${n} Schritte${t}`, 'Ziel sind etwa 7.000–10.000 Schritte. Schon 2 kurze Spaziergänge von 15 Minuten bringen dich deutlich näher.'); else if (s < 8000) add('info', 'Aktivität', `Ø ${n} Schritte${t}`, 'Solide. Mit Treppe statt Aufzug und einem Spaziergang nach dem Essen schaffst du die 8.000.'); else add('good', 'Aktivität', `Sehr aktiv: Ø ${n} Schritte${t}`, 'Stark, weiter so.'); }
  const ox = hd.spo2.filter(x => x.t > Date.now() - 14 * DAY && x.v >= 70).map(x => x.v), om = avg(ox); if (om != null) { const lw = ox.filter(x => x < 90).length; if (om < 94 || lw / ox.length > .05) add('alert', 'Sauerstoff', `SpO₂ öfter niedrig (Ø ${Math.trunc(om)} %, ${lw}× unter 90 %)`, 'Uhren messen ungenauer als medizinische Geräte, besonders bei lockerem Sitz. Wiederholt niedrige Nachtwerte können aber auf Atemaussetzer hindeuten. Sprich das bei einem Arzt an, vor allem bei Schnarchen oder Tagesmüdigkeit.'); else add('good', 'Sauerstoff', `SpO₂ im Normalbereich (Ø ${Math.trunc(om)} %)`, 'Keine Auffälligkeiten.'); }
  const sl = hd.stress.filter(x => x.t > Date.now() - 7 * DAY).map(x => x.v), sm = avg(sl); if (sl.length >= 10) { if (sm > 60) add('warn', 'Stress', `Hohes Stresslevel (Ø ${Math.trunc(sm)})`, 'Probier täglich 5 Minuten langsames Atmen (4 s ein, 6 s aus), Pausen ohne Bildschirm und Bewegung an der frischen Luft.'); else if (sm > 40) add('info', 'Stress', `Mittleres Stresslevel (Ø ${Math.trunc(sm)})`, 'Achte auf kurze Pausen im Alltag und genug Schlaf.'); else add('good', 'Stress', `Entspannt (Ø ${Math.trunc(sm)})`, 'Dein Stresslevel ist niedrig.'); }
  return out;
}
