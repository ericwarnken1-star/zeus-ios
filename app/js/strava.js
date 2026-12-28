/* Trainings von selbst zu Strava schicken. Oben die Regeln, unten Speicher, Versand und Seite.
   Die Regeln müssen auf Android (fitness/StravaRules.kt), iPhone (Fitness/StravaRules.swift) und hier gleich bleiben, Testfälle: strava/testfaelle.json.
   Der Zugang zu Strava liegt nur auf dem Server (Funktion „strava“). Solange der nicht freigeschaltet ist, zeigt die App nichts davon. */
'use strict';
/* Stand: { on: verbunden, wait: [Beginn], sent: { Beginn: Nummer bei Strava, 0 = unbekannt }, bad: { Beginn: Meldung } } */
const StravaRules = {
  DAY: 86400000, SEND: 30, KEEP: 90, EMPTY: { on: false, wait: [], sent: {}, bad: {} },
  /** Von selbst geht nur, was gerade in DigiFit aufgezeichnet wurde. Nachgetragenes und Importiertes nicht, sonst stünde es bei Strava doppelt. */
  takes: (manual, secs) => !manual && secs >= 60,
  add(s, start) { const k = String(start); if (k in s.sent || s.wait.includes(start)) return s; const bad = { ...s.bad }; delete bad[k]; return { ...s, wait: [...s.wait, start], bad }; },
  /** Antwort des Servers: done und pending heißen angekommen, bad heißt, dass Strava es nicht nimmt */
  settle(s, start, r) { const k = String(start), wait = s.wait.filter(x => x !== start); return r.state === 'bad' ? { ...s, wait, bad: { ...s.bad, [k]: r.error } } : { ...s, wait, sent: { ...s.sent, [k]: r.activity || 0 } }; },
  forget(s, start) { const k = String(start), sent = { ...s.sent }, bad = { ...s.bad }; delete sent[k]; delete bad[k]; return { ...s, wait: s.wait.filter(x => x !== start), sent, bad }; },
  /** Was nach 30 Tagen nicht rausging, bleibt hier. Alte Vermerke verschwinden nach 90 Tagen. */
  tidy(s, now) { const young = o => Object.fromEntries(Object.entries(o).filter(([k]) => now - k < this.KEEP * this.DAY)); return { ...s, wait: s.wait.filter(t => now - t < this.SEND * this.DAY), sent: young(s.sent), bad: young(s.bad) }; },
  /** Ein einzelnes älteres Training darf man selbst schicken */
  canSend(s, start, manual, secs, now) { const k = String(start); return s.on && secs >= 60 && !manual && now - start < this.SEND * this.DAY && !(k in s.sent) && !s.wait.includes(start); },
  label(s) { const n = s.wait.length; return !s.on ? 'Nicht verbunden' : !n ? 'Verbunden' : n === 1 ? 'Verbunden, 1 Training wartet' : `Verbunden, ${n} Trainings warten`; },
  line(s, start) { const k = String(start); return k in s.sent ? 'Ist bei Strava' : s.wait.includes(start) ? 'Geht zu Strava, sobald es klappt' : s.bad[k] || null; },
  link: id => id > 0 ? `https://www.strava.com/activities/${id}` : null,
};
const Strava = {
  s: pref('strava', { uid: null, ready: false, ...StravaRules.EMPTY }), busy: sig(false), running: false,
  /** Stand für das angemeldete Konto */
  now() { Cloud.session(); const s = this.s(); return s.uid === Cloud.me ? s : { uid: Cloud.me, ready: false, ...StravaRules.EMPTY }; },
  get cur() { return untrack(() => this.now()); }, set(o) { this.s({ ...this.cur, ...o, uid: Cloud.me }); },
  /** Zu sehen erst, wenn der Server Strava freigegeben hat */
  visible() { return !!Cloud.loggedIn() && this.now().ready; },
  call(b) { return Cloud.request('/functions/v1/strava', 'POST', b); },
  /** Beim Öffnen: Gibt es Strava schon, und ist das Konto noch verbunden? Danach Liegengebliebenes schicken. */
  async check() {
    if (DEMO || !Cloud.me) return; const me = Cloud.me;
    try { const r = await this.call({ action: 'status' }); if (Cloud.me !== me) return; this.set({ ready: r?.ready === true, on: r?.connected === true }); } catch (e) { if (e.code === 404 && Cloud.me === me) this.set({ ready: false }); return; }
    this.flush();
  },
  /** Ein Training ist fertig */
  saved(w) { if (DEMO || !this.cur.on || !StravaRules.takes(w.manual, workSecs(w))) return; this.push(w.start); },
  push(start) { this.set(StravaRules.add(this.cur, start)); this.flush(); },
  forget(w) { if (this.cur.wait.includes(w.start)) this.set(StravaRules.forget(this.cur, w.start)); },
  body(w) {
    const hr = (w.hr || []).filter(x => x.v > 0), kind = RunFile.kind(w.route?.length || 0, hr.length), sp = Sports.ios(w.sport), name = sport(w.sport).label;
    return { action: 'upload', sport: sp, name, start: w.start, offset: -new Date(w.start).getTimezoneOffset(), secs: workSecs(w), meters: w.meters || 0, ...(kind ? { kind, file: kind === 'gpx' ? RunFile.gpx(name, sp, w.route, hr) : RunFile.tcx(sp, w.start, workSecs(w), w.meters, w.kcal, hr) } : {}) };
  },
  async flush() {
    if (DEMO || this.running || !this.cur.on) return; this.running = true;
    const work = async () => {
      const me = Cloud.me, tried = new Set(); this.set(StravaRules.tidy(this.cur, Date.now()));
      // Kommt währenddessen eins dazu, geht es gleich mit
      for (let start; (start = this.cur.wait.find(x => !tried.has(x))) != null;) {
        tried.add(start); const w = Workouts.list.peek().find(x => x.start === start); if (!w) { this.set(StravaRules.forget(this.cur, start)); continue; }
        let r; try { r = await this.call(this.body(w)); } catch (e) {
          if (Cloud.me !== me) return;
          if (e.code === 409) { this.set({ on: false }); toast(e.message, 6000); return; }
          // 422: mit diesem Training stimmt etwas nicht. Alles andere (kein Netz, Strava überlastet) geht beim nächsten Mal.
          if (e.code !== 422) return; r = { state: 'bad', error: e.message };
        }
        if (Cloud.me !== me) return; this.set(StravaRules.settle(this.cur, start, r));
      }
    };
    try { await (navigator.locks ? navigator.locks.request('df-strava', { ifAvailable: true }, l => l && work()) : work()); } finally { this.running = false; }
  },
  async connect() { if (this.busy.peek()) return; this.busy(true); try { const { url } = await this.call({ action: 'start', from: 'web' }); if (!/^https:\/\/www\.strava\.com\//.test(url)) throw new CloudError('Unerwartete Antwort vom Server'); location.href = url; } catch (e) { toast(e.message, 6000); } finally { this.busy(false); } },
  /** Zurück von Strava: Der Code steht hinter dem # und kommt sofort aus der Adresszeile */
  async back() {
    const m = /^#strava\?(.*)$/.exec(location.hash); if (!m) return; const q = new URLSearchParams(m[1]); history.replaceState(history.state, '', location.pathname);
    if (q.get('error') || !q.get('code')) return toast('Strava wurde nicht verbunden.', 5000); if (!Cloud.me) return toast('Bitte melde dich erst in DigiFit an und verbinde Strava dann noch einmal.', 6000);
    this.busy(true); try { await this.call({ action: 'finish', code: q.get('code'), scope: q.get('scope'), state: q.get('state') }); this.set({ ready: true, on: true }); Nav.open('STRAVA'); toast('Strava ist verbunden.'); } catch (e) { toast(e.message, 7000); } finally { this.busy(false); }
  },
  async disconnect() { this.busy(true); try { await this.call({ action: 'disconnect' }); this.set({ on: false, wait: [] }); toast('Strava ist getrennt.'); } catch (e) { toast(e.message, 6000); } finally { this.busy(false); } },
  /** Vor dem Löschen des Kontos: auch bei Strava abmelden, sonst stünde DigiFit dort weiter in der Liste */
  async leave() { if (this.cur.on) await this.call({ action: 'disconnect' }).catch(() => { }); },
  init() { addEventListener('online', () => this.flush()); document.addEventListener('visibilitychange', () => { if (!document.hidden) this.flush(); }); },
};
// ------------------------------------------------------------ Seite und Zeile im Training
const STRAVA_TEXT = ['Jedes Training, das du mit DigiFit aufzeichnest, geht danach von selbst zu Strava: Sportart, Zeit, Strecke mit Start und Ziel, Höhe und Puls.', 'Das gilt für alle Geräte, auf denen du mit diesem Konto angemeldet bist. Die Daten laufen über unseren Server, wir speichern sie dort dafür nicht. Strava sitzt in den USA.', 'Wer deine Trainings bei Strava sieht, legst du in Strava fest. Schau dort am besten vorher unter „Privatsphäre“ nach.'];
function StravaPage() {
  return () => {
    const s = Strava.now(), busy = Strava.busy(); if (!Strava.visible()) return P('Strava steht in DigiFit gerade nicht zur Verfügung.');
    const bad = Object.keys(s.bad).length;
    return s.on ? [Panel(Row(IconChip('directions_run', Hue.training, 34), h('div.grow', h('b', 'Strava'), h('small.dim', StravaRules.label(s)))), P('Neue Trainings gehen von selbst zu Strava. Nachgetragene und importierte bleiben hier.')),
      s.wait.length ? Btn('Jetzt schicken', () => Strava.flush(), { filled: true, disabled: busy }) : null, bad ? P(`${bad === 1 ? '1 Training hat' : bad + ' Trainings hat'} Strava nicht angenommen. Der Grund steht im Training.`) : null,
      Btn('Strava trennen', async () => { if (await ask('Strava trennen?', 'Neue Trainings gehen dann nicht mehr zu Strava. Was schon dort ist, bleibt.', 'Trennen')) Strava.disconnect(); }, { disabled: busy }), h('small.fine', 'Löschst du ein Training in DigiFit, bleibt es bei Strava. Dort löschst du es selbst.')]
      : [Panel(STRAVA_TEXT.map(t => P(t))), Btn('Zustimmen und mit Strava verbinden', () => Strava.connect(), { filled: true, disabled: busy }), h('small.fine', 'Du kannst die Verbindung hier jederzeit wieder trennen.')];
  };
}
/** Auf der Seite eines Trainings */
function StravaOfWorkout(w) {
  return () => {
    if (!Strava.visible()) return null; const s = Strava.now(), t = StravaRules.line(s, w.start), url = StravaRules.link(s.sent[w.start]);
    if (StravaRules.canSend(s, w.start, w.manual, workSecs(w), Date.now())) return [t ? P(t) : null, Btn(t ? 'Noch einmal an Strava schicken' : 'An Strava schicken', () => Strava.push(w.start), { icon: 'share' })];
    return !t ? null : Panel(Row(IconChip('directions_run', Hue.training, 34), h('b.grow', t), url ? h('a.link', { href: url, target: '_blank', rel: 'noopener' }, 'Auf Strava ansehen') : null));
  };
}
