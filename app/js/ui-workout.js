/* Trainings-Liste, die Seite zu einem einzelnen Training und die Pausen-Uhr fürs Krafttraining */
'use strict';
ICONS.stop = '<rect x="6" y="6" width="12" height="12" rx="2.5"/>';
ICONS.trending_up = '<path d="M16 6l2.29 2.29-4.88 4.88-4-4L2 16.59 3.41 18l6-6 4 4 6.3-6.29L22 12V6z"/>';
/** Free zeigt die letzten 7 Tage */
const workoutCut = () => Pro.active() ? 0 : Date.now() - 7 * DAY;
const workTime = s => s < 3600 ? `${Math.trunc(s / 60)} min` : `${Math.trunc(s / 3600)} h ${Math.trunc(s % 3600 / 60)} min`;
/** „3 Trainings · 2 h 10 min · 14,2 km“ */
const workSum = l => [`${l.length} ${l.length === 1 ? 'Training' : 'Trainings'}`, workTime(sum(l, workSecs)), sum(l, w => w.meters) >= 100 ? nf(sum(l, w => w.meters) / 1000, 1) + ' km' : null].filter(Boolean).join(' · ');
function WorkoutRow(w) {
  const s = sport(w.sport), far = w.meters > 0, small = far ? workTime(workSecs(w)) : w.avgHr ? `Ø ${w.avgHr} BPM` : `${nf(w.kcal)} kcal`;
  return h('button.exrow.wrow', { onclick: () => Nav.open('WORKOUT', w.start), type: 'button' }, IconChip(sportIcon(w.sport), sportColors(w.sport)[1], 40), h('div.grow', h('b', soft(s.label)), h('small', `${WD[Day.wd(w.start)]} ${dt(w.start, { day: '2-digit', month: '2-digit' })} · ${w.manual ? 'von Hand' : fTime(w.start)}`)), h('div.right', h('b', far ? nf(w.meters / 1000, 2) + ' km' : workTime(workSecs(w))), h('small', small)), icon('chevron_right', 20));
}
const olderNote = old => old ? P(`${old === 1 ? 'Ein älteres Training siehst' : old + ' ältere Trainings siehst'} du mit Pro (Free zeigt die letzten 7 Tage).`) : null;
/** Im Reiter „Training“: diese Woche und die letzten fünf */
function WorkoutList() {
  const l = Workouts.list(), cut = workoutCut(), show = l.filter(w => w.start >= cut).reverse(), week = l.filter(w => w.start >= Day.add(Day.today(), -Day.wd(Day.today())));
  if (!l.length) return Empty('Noch keine Trainings. Eigene Dateien (GPX, TCX) holst du unter Mehr › Import.');
  return [week.length ? P('Diese Woche: ' + workSum(week)) : null, show.length ? Card({ class: 'list' }, show.slice(0, 5).map(WorkoutRow)) : null, olderNote(l.length - show.length), show.length > 5 ? Btn(`Alle ${show.length} Trainings`, () => Nav.open('WORKOUTS')) : null];
}
/** Alle Trainings nach Monaten, auf Wunsch nur eine Sportart */
function WorkoutsPage() {
  const only = sig(''), n = sig(40);
  return [() => {
    const cut = workoutCut(), all = Workouts.list(), l = all.filter(w => w.start >= cut).reverse(), kinds = [...by(l, w => w.sport)].sort((a, b) => b[1].length - a[1].length), k = only(), show = k ? l.filter(w => w.sport === k) : l, months = by(show.slice(0, n()), w => { const d = new Date(w.start); return d.getFullYear() * 12 + d.getMonth(); });
    return [kinds.length > 1 ? h('div.sportfilter', h('div', [['', 'Alle'], ...kinds.map(([id]) => [id, sport(id).label])].map(([id, t]) => Btn(t, () => { only(id); n(40); }, { active: id === k, cls: 'slim' })))) : null, olderNote(all.length - l.length),
      [...months].map(([m, x]) => { const whole = show.filter(w => { const d = new Date(w.start); return d.getFullYear() * 12 + d.getMonth() === m; }); return [Sect(dt(new Date(Math.floor(m / 12), m % 12, 1), { month: 'long', year: 'numeric' })), P(workSum(whole)), Card({ class: 'list' }, x.map(WorkoutRow))]; }), show.length > n() ? Btn('Mehr anzeigen', () => n(n.peek() + 60)) : null, show.length ? null : Empty('Hier steht noch nichts.')];
  }];
}
/** Pulskurve in den Farben der Pulszonen, Lücken bleiben leer */
function PulseCurve(w) {
  const v = Detail.curve(w.hr, w.start, w.end, 90), has = v.filter(x => x != null), lo = Math.min(...has) - 6, hi = Math.max(...has) + 6;
  const cv = Canvas(120, (g, W, H0) => {
    const at = i => [W * (i + .5) / v.length, 3 + (H0 - 6) * (1 - (v[i] - lo) / (hi - lo))]; let last = -1; g.fillStyle = cssv('--fill'); g.beginPath(); g.moveTo(at(v.findIndex(x => x != null))[0], H0); v.forEach((x, i) => x != null && g.lineTo(...at(i))); g.lineTo(at(v.findLastIndex(x => x != null))[0], H0); g.fill(); g.lineWidth = 3; g.lineCap = 'round';
    v.forEach((x, i) => { if (x == null) return; const z = Prof.zone(x), col = z ? ZONE_COLORS[z - 1] : cssv('--dim'); if (last >= 0 && i - last <= 3) { const [a, b] = at(last), [c, d] = at(i); g.beginPath(); g.moveTo(a, b); g.lineTo(c, d); g.strokeStyle = col; g.stroke(); } last = i; });
  }, 'chart'), mins = Math.round((w.end - w.start) / 60000);
  return Panel(Row(L2('Puls'), h('i.sp'), h('small.dim', `Ø ${w.avgHr} · Max ${w.maxHr} BPM`)), cv, h('div.axis', h('span', '0 min'), h('span', `${Math.round(mins / 2)} min`), h('span', `${mins} min`)), sum(w.zoneSeconds) ? ZoneBars(w.zoneSeconds) : null , Row(h('small.dim.grow', `Zonen aus deinem Maximalpuls von etwa ${Prof.max()}`), h('button.link', { onclick: () => Nav.open('KOERPER'), type: 'button' }, 'Ändern')));
}
/** Zeit für jeden Kilometer, der schnellste ist hervorgehoben. Längere Balken sind schneller. */
function SplitRows(w) {
  const s = Detail.splits(w.route, w.meters); if (!s?.km.length) return null; const { rows, best } = Detail.rows(s.km), fast = Math.min(...rows.map(r => r.s)), run = sport(w.sport).pace, T = x => run ? pace(x) : nf(3600 / x, 1);
  return Panel(Row(L2(rows.some(r => r.to > r.from) ? 'Tempo unterwegs' : 'Kilometerzeiten'), h('i.sp'), h('small.dim', run ? 'min pro km' : 'km/h')), h('div.splits', rows.map((r, i) => [h('span', r.from === r.to ? `km ${r.from}` : `km ${r.from}–${r.to}`), h('i', { class: i === best ? 'best' : '', style: { width: Math.max(8, fast / r.s * 100) + '%' } }), h('b', { class: i === best ? 'green' : '' }, T(r.s))]),
    s.rest ? [h('span', `+ ${nf(Math.round(s.rest.m / 10) * 10)} m`), h('i.rest', { style: { width: Math.min(100, Math.max(8, fast / (s.rest.s / s.rest.m * 1000) * 100)) + '%' } }), h('b.dim', T(s.rest.s / s.rest.m * 1000))] : null), best >= 0 ? P(`Am schnellsten warst du ${rows[best].from === rows[best].to ? `auf Kilometer ${rows[best].from}` : `zwischen Kilometer ${rows[best].from} und ${rows[best].to}`}.`) : null);
}
function WorkoutPage(start) {
  const w = untrack(Workouts.list).find(x => x.start === start); if (!w) return Empty('Dieses Training gibt es nicht mehr.');
  const s = sport(w.sport), secs = workSecs(w), up = Detail.climb(w.route), line = untrack(() => Detail.of(w)), T = (t, v, u) => Card({ class: 'tile' }, L2(t), Big(v, u, 22)), far = w.meters > 0;
  return [Row(IconChip(sportIcon(w.sport), sportColors(w.sport)[1], 48), h('div.grow', h('b.t20', dt(w.start, { weekday: 'long', day: 'numeric', month: 'long' })), h('small.dim', `${fTime(w.start)} bis ${fTime(w.end)} Uhr${w.manual ? ' · von Hand eingetragen' : ''}`))),
    w.route?.length > 1 ? RouteMap(() => w.route, { height: 280 }) : null, line ? Panel(Row(IconChip('trending_up', Hue.training, 34), h('b.grow.wline', line))) : null,
    h('div.tiles3', T('Zeit', hms(secs)), far ? T('Strecke', nf(w.meters / 1000, 2), 'km') : null, w.meters > 500 ? s.pace ? T('Ø Tempo', pace(secs * 1000 / w.meters), '/km') : T('Ø Tempo', nf(w.meters / secs * 3.6, 1), 'km/h') : null, w.avgHr ? T('Ø Puls', w.avgHr, 'BPM') : null, w.maxHr ? T('Max. Puls', w.maxHr, 'BPM') : null, T('Kalorien', nf(w.kcal), 'kcal'), up >= 10 ? T('Anstieg', nf(up), 'm') : null, w.pausedSec >= 60 ? T('Pausen', hms(w.pausedSec)) : null),
    SplitRows(w), w.hr?.length > 5 ? PulseCurve(w) : sum(w.zoneSeconds) ? Panel(L2('Pulszonen'), ZoneBars(w.zoneSeconds)) : null,
    ShoeOfWorkout(w), WorkoutFile(w), StravaOfWorkout(w),
    Btn('Training löschen', async () => { if (!await ask('Training löschen?', `${s.label} vom ${fDT(w.start)} verschwindet aus der Liste und aus der Statistik.`, 'Löschen', { danger: true })) return; Workouts.remove(w); Nav.back(); toast('Training gelöscht.'); }, { icon: 'delete_forever' })];
}
// ------------------------------------------------------------ Pausen-Uhr
/** Zählt nach einem Satz die Pause herunter. Läuft weiter, wenn man die Seite wechselt. */
const Rest = {
  secs: pref('restSecs', 90), left: sig(0), total: 0, end: 0, t: 0, CHOICES: [[0, 'Aus'], [60, '1 min'], [90, '1:30'], [120, '2 min'], [180, '3 min']],
  start() { const s = this.secs.peek(); if (s) this.run(s); },
  run(s) { if (!this.t) Wake.on(); clearInterval(this.t); this.total = s; this.end = Date.now() + s * 1000; this.left(s); this.sound(true); this.t = setInterval(() => this.tick(), 250); },
  tick() { const l = Math.max(0, Math.ceil((this.end - Date.now()) / 1000)); if (l !== this.left.peek()) this.left(l); if (l > 0) return; this.stop(); this.sound(); navigator.vibrate?.([250, 120, 250]); if (document.hidden) Notes.post('Pause vorbei', 'Weiter mit dem nächsten Satz.', 'rest'); },
  add(d) { this.end += d * 1000; this.total = Math.max(this.total, Math.ceil((this.end - Date.now()) / 1000)); this.tick(); },
  stop() { if (!this.t) return; clearInterval(this.t); this.t = 0; this.left(0); Wake.off(); },
  /** Zwei kurze Töne. Browser erlauben Ton nur nach einem Tipp, deshalb wird er beim Speichern des Satzes vorbereitet. */
  sound(prepare) { try { const a = this.audio ??= new AudioContext(); a.resume(); if (prepare) return; [0, .22].forEach(d => { const o = a.createOscillator(), g = a.createGain(); o.frequency.value = 880; g.gain.setValueAtTime(.001, a.currentTime + d); g.gain.exponentialRampToValueAtTime(.3, a.currentTime + d + .02); g.gain.exponentialRampToValueAtTime(.001, a.currentTime + d + .18); o.connect(g).connect(a.destination); o.start(a.currentTime + d); o.stop(a.currentTime + d + .2); }); } catch { } },
};
function RestCard() {
  const on = sig(false); effect(() => on(Rest.left() > 0));
  return dyn(() => on() ? Panel(Row(L2('Pause'), h('i.sp'), h('b.t30.acc', { role: 'timer' }, () => mmss(Rest.left()))), () => Bar(Rest.left() / Math.max(1, Rest.total)), Btns(Btn('− 15 s', () => Rest.add(-15)), Btn('+ 15 s', () => Rest.add(15)), Btn('Überspringen', () => Rest.stop()))) : null);
}
const RestSetup = () => Panel(L2('Pause nach jedem Satz'), () => Segmented(Rest.CHOICES.map(c => c[1]), Rest.CHOICES.findIndex(c => c[0] === Rest.secs()), i => Rest.secs(Rest.CHOICES[i][0])), P('Nach „Satz speichern“ läuft die Pause von selbst. Am Ende gibt es einen Ton, auf Android vibriert das Handy.'));
