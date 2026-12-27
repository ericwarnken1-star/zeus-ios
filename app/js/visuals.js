/* Farben und gemeinsame Bausteine wie in Android (ui/Visuals.kt) */
'use strict';
/** Feste Farbe je Messwert: Schritte sind überall orange, Wasser überall blau. So erkennt man Werte, ohne zu lesen. */
const Hue = { pulse: '#FF375F', steps: '#FF6B3D', training: '#8B6CFF', water: '#22A7F2', food: '#34B84A', sleep: '#6E6BFF', calories: '#FF5E3A', oxygen: '#1FB3C9', pressure: '#E0457B', breath: '#1DB8A0', stress: '#B45CF0', distance: '#22B573', battery: '#34B84A', level: '#F2A81D', day: '#FF9F0A', weight: '#5B7BA6', protein: '#FF4F9A', carbs: '#FFB02E', fat: '#7C6BFF' };
const techy = () => Look.design.peek() === 'CYBER';
/** In Cyber trägt alles die Akzentfarbe */
const hue = c => techy() ? 'var(--accent)' : c, lighter = c => `color-mix(in srgb, ${c} 66%, #fff)`;
const MEAL_LOOK = { BREAKFAST: ['wb_sunny', '#FFA62B'], LUNCH: ['restaurant', Hue.food], DINNER: ['bedtime', Hue.sleep], SNACK: ['apple', Hue.pulse] };
function svgEl(tag, attrs = {}, ...kids) { const e = document.createElementNS(SVGNS, tag); for (const k in attrs) if (attrs[k] != null) e.setAttribute(k, attrs[k]); e.append(...kids.filter(Boolean)); return e; }
/** Kleines farbiges Symbol vor einem Wert oder Titel */
const IconChip = (ic, color, size = 30) => h('i.ichip', { style: { '--c': hue(color), width: size + 'px', height: size + 'px' } }, icon(ic, Math.round(size * .6)));
// ------------------------------------------------------------ Ringe
let _gid = 0;
const gradient = (color, attrs) => { const id = 'g' + ++_gid; return [id, svgEl('linearGradient', { id, ...attrs }, svgEl('stop', { offset: 0, style: `stop-color:${lighter(color)}` }), svgEl('stop', { offset: 1, style: `stop-color:${color}` }))]; };
/** Herz als offene Linie: beginnt in der Kerbe oben und läuft im Uhrzeigersinn. i = 0 außen, 1, 2 innen. */
function heartPath(i, s) { const k = 1 - .3 * i, top = .24 + .095 * i, p = (x, y) => `${(((x - .5) * k + .5) * s).toFixed(2)},${(((y - .24) * k + top) * s).toFixed(2)}`; return `M${p(.5, .24)}C${p(.58, .05)} ${p(.8, 0)} ${p(.91, .14)}C${p(1.04, .31)} ${p(.96, .5)} ${p(.5, .92)}C${p(.04, .5)} ${p(-.04, .31)} ${p(.09, .14)}C${p(.2, 0)} ${p(.42, .05)} ${p(.5, .24)}`; }
/** Das Zeichen von DigiFit als Tagesziel: bis zu drei Herzen ineinander, die sich mit Schritten, Training und Wasser füllen. goals: [Name, Wert, Anteil, Farbe] */
function HeartRings(goals, cls = '') {
  const s = 100, w = s * .068, line = (i, o) => svgEl('path', { d: heartPath(i, s), fill: 'none', 'stroke-width': w, 'stroke-linecap': 'round', 'stroke-linejoin': 'round', pathLength: 1, ...o }), out = svgEl('svg', { viewBox: '-5 -3 110 104', class: 'hrings ' + cls, role: 'img', 'aria-label': goals.map(g => `${g[0]} ${Math.trunc(g[2] * 100)} Prozent`).join(', ') });
  goals.slice(0, 3).forEach(([, , f, c], i) => { const [id, g] = gradient(c, { x1: .4, y1: 0, x2: .7, y2: 1 }), v = clamp(f || 0, 0, 1); out.append(svgEl('defs', {}, g), line(i, { style: `stroke:${c};opacity:.2` })); if (v > .005) out.append(line(i, { stroke: `url(#${id})`, class: 'draw', 'stroke-dasharray': `${v} 2` })); }); return out;
}
/** Zeile neben den Herz-Ringen: Farbpunkt, Name, Wert */
const GoalLine = ([label, value, , color]) => h('div.goalline', h('i', { style: { background: `linear-gradient(${lighter(color)},${color})` } }), h('span', h('small', label), h('b', value)));
/** Runder Fortschritt mit Farbverlauf, in der Mitte freier Inhalt */
function GradientRing(f, color, size = 112, width = 12, ...kids) {
  const r = (size - width) / 2, c = size / 2, [id, g] = gradient(color, { x1: 0, y1: 0, x2: 1, y2: 1 }), v = clamp(f || 0, 0, 1), o = { cx: c, cy: c, r, fill: 'none', 'stroke-width': width };
  return h('div.gring', { style: { width: size + 'px', height: size + 'px' } }, svgEl('svg', { viewBox: `0 0 ${size} ${size}`, 'aria-hidden': 'true' }, svgEl('defs', {}, g), svgEl('circle', { ...o, style: `stroke:${color};opacity:.18` }), v > .002 ? svgEl('circle', { ...o, stroke: `url(#${id})`, 'stroke-linecap': 'round', pathLength: 1, 'stroke-dasharray': `${v} 2`, transform: `rotate(-90 ${c} ${c})`, class: 'draw' }) : null), h('div', kids));
}
// ------------------------------------------------------------ Wasser, Balken, Auswahl
/** Wasserstand mit sanften Wellen; füllt die Fläche von unten */
function WaterWaves(f, color = Hue.water) {
  f = clamp(f || 0, 0, 1); if (f < .001) return h('i.waves'); const top = f > .985 ? 0 : 3.5, d = (() => { let s = 'M0,20'; for (let x = 0; x <= 400; x += 10) s += `L${x},${(top + top * Math.sin(x / 200 * 2 * Math.PI)).toFixed(2)}`; return s + 'L400,20Z'; })(), wave = cls => h('span', { class: cls }, svgEl('svg', { viewBox: '0 0 400 20', preserveAspectRatio: 'none' }, svgEl('path', { d })), h('u'));
  return h('i.waves', { style: { '--c': color, '--h': f * 100 + '%' }, 'aria-hidden': 'true' }, wave('back'), wave('front'));
}
/** Kleine Balken ohne Beschriftung: der letzte Tag leuchtet */
const MiniBars = (vals, color, goal = 0) => { const mx = Math.max(...vals, goal, 1); return h('span.minibars', { style: { '--c': color, '--l': lighter(color) }, 'aria-hidden': 'true' }, vals.map((v, i) => h('i', { style: { height: v / mx * 100 + '%', opacity: v <= 0 ? .18 : i === vals.length - 1 ? 1 : .42 } }))); };
/** Auswahl nebeneinander wie in iOS: eine Leiste, der gewählte Teil liegt als Kapsel darauf. In Cyber bleiben es einzelne Knöpfe. list: Texte, sel: Stelle, lock: Stelle mit Schloss */
let _segMove = null;
function Segmented(list, sel, pick, lock = -1) {
  /* Nach einem Tipp entsteht die Leiste neu: die Kapsel gleitet dann von der alten Stelle los */
  const key = list.join('|'), m = _segMove, from = m && m.key === key && m.from >= 0 && m.from !== sel && performance.now() - m.t < 300 ? m.from : -1; if (from >= 0) _segMove = null;
  return h('div.seg', { role: 'group', class: list.length === 4 ? 'four' : '', style: { '--n': list.length, '--i': sel, '--l': Math.max(...list.map((t, i) => Math.max(...t.split(/[ -]/).map(w => w.length)) + (i === lock ? 2 : 0))) } }, sel >= 0 ? h('i', from >= 0 ? { class: 'go', style: { '--from': from } } : null) : null, list.map((t, i) => h('button', { type: 'button', class: i === sel ? 'on' : '', 'aria-pressed': String(i === sel), onclick: () => { _segMove = { key, from: sel, t: performance.now() }; pick(i); } }, h('span', t), i === lock ? icon('lock', 14) : null)));
}
/** Auswahl zum Ankreuzen; color für „Vertrage ich nicht“ in Rot */
const Chip = (t, on, onclick, color) => h('button.chip', { type: 'button', role: 'checkbox', 'aria-checked': String(!!on), onclick, class: on ? 'on' : '', style: color ? { '--c': color } : null }, t);
const ChipRow = (...k) => h('div.chiprow', ...k);
/** Zeile zum Abhaken. note: zweite, kleinere Zeile. strike: Erledigtes durchstreichen, bei einer Auswahl nicht. */
function CheckRow(name, amount, done, onclick, { note = '', strike = true, remove } = {}) {
  return h('div.checkrow', { class: done && strike ? 'struck' : '' }, h('button.cr', { type: 'button', role: 'checkbox', 'aria-checked': String(!!done), onclick }, h('i', { class: done ? 'on' : '' }, done ? icon('check', 16) : null), h('span.grow', h('span.crn', name), note ? h('small', note) : null), amount ? h('span.cra', amount) : null), remove ? h('button.x', { type: 'button', 'aria-label': name + ' entfernen', onclick: remove }, icon('close', 18)) : null);
}
/** Zeile, die auf- und zuklappt: Symbol, kleine Zeile, Titel, Pfeil */
const FoldHead = (ic, color, title, sub, open, onclick, subFirst) => h('button.foldhead', { type: 'button', 'aria-expanded': String(!!open), onclick }, ic ? IconChip(ic, color, 38) : null, h('span.grow', subFirst ? h('small', sub) : null, h('b', title), subFirst || !sub ? null : h('small', sub)), h('i.chev', { class: open ? 'open' : '' }, icon('chevron_right', 20)));
// ------------------------------------------------------------ Farbkarten
/** Große farbige Karte mit Lichtschein und durchscheinendem Symbol */
const HeroCard = (colors, ic, ...kids) => h('section.hero', { style: { '--a': colors[0], '--b': colors[1] } }, h('span.heroi', icon(ic, 190)), h('div.heroin', ...kids));
const HeroChip = (t, ic, onclick) => h('button.herochip', { type: 'button', onclick }, icon(ic, 16), t), HeroText = (t, cls = '') => h('p.herotext', { class: cls }, t);
/** Knopf auf einer Farbkarte: weiß gefüllt oder leise durchscheinend */
const HeroButton = (t, onclick, quiet) => h('button.herobtn', { type: 'button', class: quiet ? 'quiet' : '', onclick }, t);
/** Seite, die ein Konto braucht: worum es geht und der Weg zur Anmeldung */
const SignIn = (ic, color, title, text) => Card({ class: 'signin' }, IconChip(ic, color, 64), h('h2', title), P(text), Btn('Anmelden oder Konto erstellen', () => Router.open('KONTO'), { filled: true }));
/** Lange Sportarten nur an der Wortfuge trennen */
const soft = t => t.replace(/^(Rad|Treppen|Wellen|Gewicht|Mountain|Schnee|Eigen|Gleit|Wind|Kite|Frei|Schwimm|Wasser|Snow|Trail|Roll|Eis|Fitness|Ruder|Cross|Basket|Volley|Tisch|Kampf|Garten)(?=(ergometer|steigen|reiten|heben|bike|schuh|gewicht|schirm|surfen|wasser-Schwimmen|bad|ball|board|lauf|stuhl|laufen|hockey|kurs|gerät|trainer|tennis|sport|arbeit)$)/, '$1\u00ad').replace('-Schwimmen', '-Schwim\u00admen');
const persons = n => n === 1 ? '1 Person' : n + ' Personen';
/** KI erst mit Anmeldung und Zustimmung */
const needAi = then => Cloud.me ? Consent.need('ai', then) : Router.open('KONTO');
/** Datum wählen: das Feld des Browsers als Knopf */
const DateBtn = (text, value, pick, o = {}) => { const i = h('input', { type: 'date', value, min: o.min, max: o.max, 'aria-label': o.label || text, oninput: () => Iso.ok(i.value) && pick(i.value) }); return h('label.btn.datebtn', { onclick: e => { if (e.target !== i) return; try { i.showPicker?.(); } catch { } } }, h('span', text), i); };
// ------------------------------------------------------------ Sport
const sportIcon = id => ({ WALK: 'directions_walk', HIKE: 'directions_walk', NORDIC: 'directions_walk', BIKE: 'bike', MTB: 'bike', EBIKE: 'bike', ERGO: 'bike', HIIT: 'local_fire_department' })[id] || { OUTDOOR: 'directions_run', WATER: 'waves', WINTER: 'snow', FITNESS: 'fitness_center', INDOOR: 'monitor_heart', BALL: 'ball', FIGHT: 'local_fire_department' }[SPORTS[id]?.cat] || 'timer';
/** Verlauf der großen Trainingskarte, je Art von Sport eine eigene Stimmung */
const sportColors = id => ['WALK', 'HIKE', 'NORDIC', 'TRAIL'].includes(id) ? ['#3FCF8E', '#0F8A6D'] : ['BIKE', 'MTB', 'EBIKE', 'ERGO'].includes(id) ? ['#4FA8FF', '#4A4FE0'] : { OUTDOOR: ['#FF8A3D', '#EE2F5E'], WATER: ['#36C8E8', '#1767C9'], WINTER: ['#8FC7F5', '#4A6FD0'], FITNESS: ['#FF6A5E', '#B02A7C'], INDOOR: ['#B06CF5', '#5E3FD0'], BALL: ['#7CCB45', '#1E8E5A'], FIGHT: ['#FF8A4A', '#C4233B'] }[SPORTS[id]?.cat] || ['#8A93A8', '#4B5470'];
/** Zuletzt gemachte Sportart als Kachel mit Symbol */
const SportIconTile = (id, active, pick) => h('button.panel.stile', { type: 'button', class: active ? 'active' : '', 'aria-pressed': String(active), style: { '--c': hue(sportColors(id)[0]) }, onclick: () => pick(id) }, IconChip(sportIcon(id), sportColors(id)[1], 38), h('span', soft(sport(id).label)));
/** Werkzeug als Kachel: Symbol oben, Name darunter */
const ToolTile = (ic, color, text, onclick, locked) => h('button.panel.ttile', { type: 'button', onclick }, h('span', IconChip(ic, color, 38), locked ? () => locked() ? icon('lock', 16, '#E8B830') : null : null), h('b', text));
const MINI_LOOK = { morning: ['wb_sunny', '#FFB63D', '#F26A3D'], office: ['self_improvement', '#45B8F0', '#2E6BD9'], hiit7: ['local_fire_department', '#FF6A5E', '#C4245C'], core: ['fitness_center', '#B06CF5', '#6A3FD0'], legs: ['directions_run', '#3FCF8E', '#138A72'], calm: ['bedtime', '#6E7BFF', '#3A3AA8'] };
/** Mini-Workout als farbige Karte zum seitlichen Wischen */
const MiniCard = (m, onclick) => { const [ic, a, b] = MINI_LOOK[m.id] || MINI_LOOK.calm; return h('button.minicard', { type: 'button', onclick, 'aria-label': `${m.name}, ${m.minutes} Minuten`, style: { '--a': a, '--b': b } }, h('span.heroi', icon(ic, 108)), h('i', m.minutes + ' min'), h('b', m.name), h('small', m.goal)); };
/** Diese Woche von Montag bis Sonntag: Tage mit Training sind gefüllt, heute hat einen Rand */
function WeekDots(color) { const t = Day.today(), mo = Day.add(t, -((new Date(t).getDay() + 6) % 7)), done = new Set(Workouts.list().map(w => Day.start(w.start))); return h('span.weekdots', { style: { '--c': color, '--l': lighter(color) } }, ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'].map((n, i) => { const d = Day.add(mo, i), on = done.has(d); return h('span', { class: d === t ? 'now' : '' }, h('i', { class: on ? 'on' : '' }, on ? icon('check', 18) : null), n); })); }
/** Geschlängelter Weg mit Punkt am erreichten Stand (virtuelle Strecke) */
function Trail(f, color) {
  const box = h('span.trail'), p = svgEl('path', { d: 'M6,74C50,81 10,29 48,37S52,2 94,6', fill: 'none' }), draw = () => {
    const w = box.clientWidth, hh = box.clientHeight; if (!w || !hh) return; const r = 5, d = `M${r * 1.5},${hh - r * 1.5}C${w * .5},${hh * 1.02} ${w * .1},${hh * .36} ${w * .48},${hh * .46}C${w * .86},${hh * .56} ${w * .52},${hh * .02} ${w - r * 1.5},${r * 1.5}`, a = (o) => svgEl('path', { d, fill: 'none', 'stroke-linecap': 'round', ...o }), way = a({ style: `stroke:${color}`, 'stroke-width': 5, pathLength: 1, 'stroke-dasharray': `${clamp(f, 0, 1)} 2` }), s = svgEl('svg', { viewBox: `0 0 ${w} ${hh}` }, a({ style: 'stroke:var(--text);opacity:.28', 'stroke-width': 3, 'stroke-dasharray': '1 8' }), f > .005 ? way : null); box.replaceChildren(s); const at = way.getPointAtLength?.(0) && (() => { const q = a({}); s.append(q); const z = q.getPointAtLength(q.getTotalLength() * clamp(f, 0, 1)); q.remove(); return z; })(); if (at) s.append(svgEl('circle', { cx: at.x, cy: at.y, r: r + 2, fill: '#fff' }), svgEl('circle', { cx: at.x, cy: at.y, r, style: `fill:${color}` })); };
  const ro = new ResizeObserver(draw); ro.observe(box); onOff(() => ro.disconnect()); return box;
}
/** Nährwert als Zeile mit eigenem Balken */
const MacroBar = (l, v, goal, color) => h('span.mbar', h('span', h('small', l), h('b', Math.trunc(v) + ' g')), h('i', h('i', { style: { width: clamp(v / Math.max(1, goal) * 100, 0, 100) + '%', background: color } })));
/** Abzeichen-Serie: Ring bis zum nächsten Abzeichen, in der Mitte das Symbol */
function StreakTile(ic, color, title, days, best, next, earned) { const c = hue(color); return Panel(h('div.streak', GradientRing(next ? days / next : 1, c, 54, 6, icon(ic, 24, c)), h('span', h('b', days), h('small', days === 1 ? 'Tag' : 'Tage'))), h('div', h('b.sttl', title), h('small.dim', next ? `Nächstes: ${next} Tage` : 'Alle Abzeichen geschafft'), h('small.dim', `Rekord ${best} · ${earned} Abzeichen`))); }
/** Leuchtende Kugel des Coachs: Farben fließen langsam im Kreis */
const CoachOrb = () => h('div.orb', { 'aria-hidden': 'true' }, h('i'), h('u'), icon('auto_awesome', 51));
/** Vorschlag für eine Frage oder Seite: Symbol, Text, Pfeil */
const AskCard = (ic, color, text, onclick) => h('button.panel.askcard', { type: 'button', onclick }, IconChip(ic, color, 38), h('b.grow', text), icon('chevron_right', 20));
// ------------------------------------------------------------ Tagesziele
/** Bewegungsziel pro Tag in Minuten */
const TRAINING_GOAL = 30;
/** Die drei Tagesziele für die Herz-Ringe: Schritte, Trainingsminuten und Wasser */
function heartGoals() {
  const t = Day.today(), g = Food.goals(), steps = stepsToday() || 0, run = Workouts.run(), min = sum(Workouts.list().filter(w => w.start >= t), durMin) + (run ? Math.trunc(Workouts.secs(run) / 60) : 0), ml = Food.ml(Date.now());
  return [['Schritte', nf(steps), steps / Math.max(1, g.steps), Hue.steps], ['Training', `${min} / ${TRAINING_GOAL} min`, min / TRAINING_GOAL, Hue.training], ['Trinken', `${liters(ml)} / ${liters(g.waterMl)} l`, ml / Math.max(1, g.waterMl), Hue.water]];
}
/** Schritte der letzten 7 Tage, heute zuletzt */
function stepsWeek() { const t = Day.today(), d = by(Watch.history().steps.filter(b => b.t >= Day.add(t, -6)), b => Day.start(b.t)), v = Array.from({ length: 7 }, (_, i) => sum(d.get(Day.add(t, i - 6)) || [], b => b.steps)); v[6] = Math.max(v[6], Watch.live().steps || 0); return v; }
/** Schritte heute: was die Uhr meldet oder, wenn sie nicht verbunden ist, was der Verlauf schon weiß. null = noch nichts bekannt */
function stepsToday() { const n = stepsWeek().at(-1); return n || (Watch.live().steps ?? null); }
/** Farbton oben auf der Seite: jeder Bereich hat seinen eigenen. Grau nimmt die Farbe des Herzens, Gelb wird Orange, weil es auf Schwarz braun wirkt. */
function pageTint(c) { if (!c) return null; const [r, g, b] = [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16) / 255); return Math.max(r, g, b) - Math.min(r, g, b) < .25 ? null : r > .9 && g > .55 ? Hue.steps : c; }
