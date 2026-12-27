/* Meine Werte: Laborbefunde, Blutzucker und die Werte der Uhr an einem Ort (Android: ui/ValuesScreen.kt).
   DigiFit bewertet nicht selbst: „außerhalb“ heißt immer außerhalb des Bereichs, der auf dem Befund steht
   oder den der Nutzer selbst eingetragen hat. Keine eigenen Grenzwerte, keine Alarme, keine Diagnosen. */
'use strict';
const LAB_COLOR = '#8E6BFF', SUGAR_COLOR = Hue.breath, dYear = t => dt(t, { day: 'numeric', month: 'short', year: 'numeric' }), dNum = t => dt(t, { day: '2-digit', month: '2-digit', year: '2-digit' }), dStamp = t => `${fDay(t)}, ${fTime(t)} Uhr`, values = n => `${nf(n)} ${n === 1 ? 'Wert' : 'Werte'}`;
const ValuesNotice = () => h('small.fine', 'Labor- und Zuckerwerte bleiben in diesem Browser und kommen in keine Sicherung auf dem Server. DigiFit bewertet sie nicht, gibt keine Alarme und ersetzt keine ärztliche Beratung.');
/** Merkt sich den Reiter, damit „Zurück“ aus der Kontrolle wieder dort landet */
const valuesTab = sig(0);
function ValuesPage() {
  if (Guides.jump === 'zuckerdatei') valuesTab(2);
  return [() => Segmented(['Übersicht', 'Labor', 'Zucker'], valuesTab(), valuesTab), () => untrack([ValuesOverview, LabTab, SugarTab][valuesTab()])];
}
// ------------------------------------------------------------ Übersicht
/** Höchstens n Werte für kleine Kurven */
const thin = (l, n) => l.length <= n ? l : Array.from({ length: n }, (_, i) => l[Math.floor(i * (l.length - 1) / (n - 1))]);
function ValuesOverview() {
  const tile = (title, ic, color, value, unit, sub, curve, go) => h('button.panel.tap.vtile', { type: 'button', onclick: go }, IconChip(ic, color, 36), h('div.grow', L2(title), Big(value, unit, 24), h('small.dim', sub)), curve.length > 1 ? h('div.vspark', LineChart(curve, 46, { color: techy() ? null : color, pad: (Math.max(...curve) - Math.min(...curve)) * .1 || 1 })) : null);
  const week = m => { const o = []; for (let i = 6; i >= 0; i--) { const v = m.get(Day.add(Day.today(), -i)); if (v != null) o.push(v); } return o; }, daily = (l, t, f) => new Map([...by(l, x => Day.start(t(x)))].map(([k, v]) => [k, f(v)])), stat = () => Router.open('STATISTIK');
  return [() => {
    const r = Labs.reports(), last = Labs.series(r).map(s => s.at(-1)), out = last.filter(p => Labs.outside(p.v));
    if (!r.length) return Panel(h('b.t20', 'Alle Werte an einem Ort'), P('Öffne deinen Laborbefund als PDF, füge den Text ein oder trag die Werte von Hand ein. DigiFit erkennt Werte und Referenzbereiche und zeigt dir den Verlauf.'), Btn('Ersten Befund erfassen', () => valuesTab(1), { filled: true }));
    return Panel(L2(out.length ? 'Außerhalb des Bereichs auf dem Befund' : 'Letzte Laborwerte'), out.length ? h('div', out.map(p => ValueRow(p, null, () => valuesTab(1)))) : P(last.some(p => Labs.place(p.v) === 'IN') ? 'Kein Wert liegt außerhalb der Bereiche, die auf deinen Befunden stehen.' : 'Auf deinen Befunden stehen keine Bereiche.'), h('small.dim', 'Die Bereiche stammen von deinem Befund. Was ein Wert für dich bedeutet, klärt deine Arztpraxis.'));
  }, () => { const from = Date.now() - 7 * DAY, l = Glucose.own().filter(g => g.t >= from), s = Glucose.stats(l); return tile('Blutzucker', 'water_drop', SUGAR_COLOR, s ? Glucose.show(s.avg) : '–', Glucose.unit(), s ? 'Durchschnitt in 7 Tagen' : 'Sensor-Datei öffnen oder Wert eintragen', thin(l.map(g => g.mg), 80), () => valuesTab(2)); },
  () => { const l = Bp.list(), b = l.at(-1); return tile('Blutdruck', 'favorite', Hue.pressure, b ? `${b.sys}/${b.dia}` : '–', 'mmHg', b ? 'Gemessen am ' + (new Date(b.date).getFullYear() === new Date().getFullYear() ? dt(b.date, { day: 'numeric', month: 'short' }) : dYear(b.date)) : 'Messgerät fotografieren', l.slice(-20).map(e => e.sys), () => Router.open('BLUTDRUCK')); },
  () => { const l = week(daily(Watch.liveLog().restingHR, x => x.t, v => v.at(-1).v)); return tile('Ruhepuls', 'monitor_heart', Hue.pulse, l.length ? nf(avg(l)) : '–', 'BPM', l.length ? 'Durchschnitt in 7 Tagen' : 'Noch keine Werte von der Uhr', l, stat); },
  () => { const l = week(daily(Watch.history().sleep.filter(s => s.stage !== 'AWAKE'), nightOf, v => sum(v, s => (s.end - s.start) / H))); return tile('Schlaf', 'bedtime', Hue.sleep, l.length ? fmtMin(avg(l) * 60) : '–', '', l.length ? 'Durchschnitt pro Nacht in 7 Tagen' : 'Noch keine Werte von der Uhr', l, stat); },
  () => { const l = week(daily(Watch.history().steps, x => x.t, v => sum(v, x => x.steps))); return tile('Schritte', 'directions_walk', Hue.steps, l.length ? nf(avg(l)) : '–', '', l.length ? 'Durchschnitt pro Tag in 7 Tagen' : 'Noch keine Werte von der Uhr', l, stat); }, ValuesNotice()];
}
/** Ein Laborwert als Zeile, mit kleinem Verlauf. Der Pfeil zeigt die Lage, damit sie nicht nur an der Farbe hängt. */
function ValueRow({ date, v }, curve, onclick) {
  const out = Labs.outside(v), r = Labs.range(v), place = { LOW: '↓ unter dem Bereich', HIGH: '↑ über dem Bereich', MARKED: '! auf dem Befund markiert' }[Labs.place(v)];
  return h('button.vrow', { type: 'button', onclick }, h('span.grow', h('b.w5', v.name), h('small.dim', dots(r && 'Bereich ' + r, dNum(date)))), curve?.length > 1 ? h('span.vmini', LineChart(curve, 30, { color: techy() ? null : LAB_COLOR, pad: (Math.max(...curve) - Math.min(...curve)) * .15 || 1 })) : null, h('span.vval', { class: out ? 'amber' : '' }, h('span', h('b', Labs.text(v)), v.unit ? h('small', ' ' + v.unit) : null), place ? h('small', place) : null));
}
// ------------------------------------------------------------ Labor
/** Ein Wert in der Kontrolle. Alles ist Text, bis gespeichert wird. */
class LabEdit {
  constructor(v, unsure = false) { const n = x => x == null ? '' : Labs.num(x).replaceAll('.', ''); this.v = v; this.name = v?.name || ''; this.value = v ? Labs.text(v).replaceAll('.', '') : ''; this.unit = v?.unit || ''; this.lo = n(v?.lo); this.hi = n(v?.hi); this.first = this.value; this.unsure = unsure; }
  /** Fertiger Wert oder null, wenn etwas fehlt oder nicht stimmt */
  build() {
    const t = this.value.trim(), sign = /^[<>]/.exec(t)?.[0] || '', p = s => LabParser.number(s.trim())?.[0], n = p(t.slice(sign.length)), lo = this.lo.trim() ? p(this.lo) : null, hi = this.hi.trim() ? p(this.hi) : null, nm = this.name.trim();
    if (n == null || !nm || lo === undefined || hi === undefined || (lo !== null && hi !== null && lo > hi)) return null;
    const same = this.v && nm === this.v.name, item = LabCatalog.find(nm); return { id: same ? this.v.id : item?.id || 'x:' + LabCatalog.norm(nm), name: !same && item ? item.name : nm, value: n, sign, unit: this.unit.trim(), lo, hi, mark: this.v && this.value === this.first ? this.v.mark : '' };
  }
}
const LabDraft = (report, read) => ({ report, title: report?.title || '', date: sig(report ? Day.key(report.date) : read?.date || Iso.today()), known: sig(!!report || !!read?.date), rows: sig(report ? report.values.map(v => new LabEdit(v)) : read ? read.values.map(r => new LabEdit(r.value, r.unsure)) : [new LabEdit()]), read: !!read, info: sig('') });
function LabTab() {
  const busy = sig(false), info = sig(''), check = d => { info(''); Nav.open('LABCHECK', d); };
  const take = p => { if (p?.values.length) return check(LabDraft(null, p)); info('Ich habe keine Laborwerte gefunden. Füge den Text aus dem Befund ein oder trag die Werte von Hand ein.'); };
  const pdf = async () => { const f = await pickFiles('application/pdf,.pdf', { multiple: true }); if (!f.length) return; busy(true); info(''); try { const l = []; for (const x of f) l.push(...await PdfText.read(await x.arrayBuffer())); busy(false); if (!l.length) info('In diesem PDF steht kein lesbarer Text, es ist vermutlich nur ein Bild. Trag die Werte bitte von Hand ein.'); else take(LabParser.parse(l)); } catch { busy(false); info('Das PDF ließ sich nicht öffnen. Mit Passwort geht es nicht. Dann hilft es, den Text zu kopieren und hier einzufügen.'); } };
  const paste = () => dialog('Text einfügen', close => { const t = Field('Untersuchung  Ergebnis  Einheit  Bereich …', { area: true, label: 'Text vom Befund' }), err = sig(''); t.rows = 8; return [P('Öffne den Befund, markiere die Tabelle mit den Werten, kopiere sie und füge sie hier ein.'), t, () => err() ? P(err(), 'amber') : null, Btn('Werte lesen', () => { const p = LabParser.text(t.value); if (!p.values.length) return err('Darin habe ich keine Laborwerte gefunden. Kopiere bitte auch Einheit und Bereich mit.'); close(); check(LabDraft(null, p)); }, { filled: true })]; });
  return [Btn('Befund öffnen (PDF)', pdf, { filled: true }), Btns(Btn('Text einfügen', paste), Btn('Von Hand', () => check(LabDraft()))), () => busy() ? P('Lese den Befund …', 'acc') : info() ? P(info(), 'amber') : null, P('Der Befund wird nur in diesem Browser gelesen und nicht gespeichert, nur die Werte.', 'dim'),
    () => { const s = Labs.series(Labs.reports()); return s.length ? [...by(s, x => LabCatalog.group(x.at(-1).v.id))].map(([g, l]) => Panel(L2(g), h('div', l.map(x => ValueRow(x.at(-1), x.map(p => p.v.value), () => LabDetail(x)))))) : Panel(P('Noch kein Befund. Viele Praxen und Labore schicken ihn auf Wunsch als PDF.')); },
    () => { const l = Labs.reports(); return l.length ? Panel(Row(L2('Befunde'), h('i.sp'), Btn('Tabelle', () => shareFile('DigiFit-Laborwerte.csv', Labs.csv(l), 'text/csv'), { cls: 'slim', aria: 'Laborwerte als Tabelle speichern' })), h('div', [...l].reverse().map(r => Row(h('button.pitem.grow', { type: 'button', 'aria-label': `Befund vom ${dYear(r.date)} ändern`, onclick: () => check(LabDraft(r)) }, h('b.w5', dYear(r.date)), h('small.dim', dots(r.title, values(r.values.length)))), h('button.x', { type: 'button', 'aria-label': 'Befund löschen', onclick: async () => { if (await ask('Befund löschen?', `Befund vom ${dYear(r.date)} mit ${r.values.length} ${r.values.length === 1 ? 'Wert' : 'Werten'} löschen?`, 'Löschen', { danger: true })) Labs.remove(r); } }, icon('close', 18)))))) : null; }, ValuesNotice()];
}
/** Kontrolle vor dem Speichern: jeder gelesene Wert ist änderbar, unsichere müssen bestätigt, geändert oder entfernt werden */
function LabCheck(d) {
  const tick = sig(0), bump = () => tick(tick.peek() + 1), state = () => { tick(); const r = d.rows(), b = r.map(e => e.build()), n = by(b.filter(Boolean), Labs.series1); return { rows: r, built: b, unsure: r.filter(e => e.unsure).length, twice: new Set([...n].filter(x => x[1].length > 1).map(x => x[0])) }; };
  const row = e => {
    const name = sig(e.name), cell = (label, k, filter, max, num = true) => { const f = Field('–', { value: e[k], label: `${label}, ${e.name || 'neuer Wert'}`, num, max, oninput: v => { const x = filter ? v.replace(filter, '') : v; if (x !== v) f.value = x; e[k] = x; e.unsure = false; bump(); } }); return h('label', h('small.dim', label), f); }, warn = sig(false), bad = sig(false); let unit;
    const nameField = Field('Name, z. B. Ferritin', { value: e.name, max: 48, label: 'Name', oninput: v => { e.name = v; name(v); bump(); } }), box = h('div.labrow', h('div.inrow', nameField, h('button.x', { type: 'button', 'aria-label': (e.name || 'Wert') + ' entfernen', onclick: () => d.rows(d.rows.peek().filter(x => x !== e)) }, icon('close', 18))),
      // Vorschläge beim Eintippen von Hand
      () => { const q = LabCatalog.norm(name()); if (q.length < 2 || LabCatalog.find(name()) || LabCatalog.items.some(i => i.name === name())) return null; const l = LabCatalog.items.filter(i => i.words.some(w => w.startsWith(q))).slice(0, 3); return l.length ? ChipRow(l.map(i => h('button.chip', { type: 'button', onclick: () => { e.name = nameField.value = i.name; const u = LabCatalog.usual(i.id); if (!e.unit && u?.length === 1) e.unit = unit.querySelector('input').value = u[0]; name(i.name); bump(); } }, i.name))) : null; },
      h('div.labcells', cell('Wert', 'value', /[^\d<>,. ]/g, 12), unit = cell('Einheit', 'unit', null, 12, false), cell('von', 'lo', /[^\d,.]/g, 9), cell('bis', 'hi', /[^\d,.]/g, 9)),
      () => warn() ? Row(h('span.grow.amber', { style: 'font-size:.85em' }, 'Bitte mit dem Befund vergleichen'), Btn('Stimmt', () => { e.unsure = false; bump(); }, { cls: 'slim', disabled: bad() })) : null);
    effect(() => { const s = state(), b = e.build(); warn(e.unsure); bad(!b); box.classList.toggle('warn', e.unsure || !!b && s.twice.has(Labs.series1(b))); }); return box;
  };
  return [() => { const s = state(); return d.read && s.rows.length ? P(s.unsure ? `${values(s.rows.length)} gelesen, ${s.unsure} davon unsicher. Vergleiche die markierten bitte genau.` : `${values(s.rows.length)} gelesen. Vergleiche sie bitte mit dem Befund.`) : null; },
    () => { const k = d.known(), t = Iso.at(d.date()); return h('div', { class: k ? '' : 'askday' }, DateBtn((k ? 'Blutabnahme: ' : 'Tag der Blutabnahme wählen: ') + dYear(t), d.date.peek(), v => { d.date(v); d.known(true); }, { max: Iso.today(), label: 'Tag der Blutabnahme' })); },
    Field('Notiz, z. B. Hausarzt', { value: d.title, max: 60, oninput: v => { d.title = v; } }), () => { const l = d.rows(); return untrack(() => h('div.stack', l.map(row))); }, Btn('Wert hinzufügen', () => d.rows([...d.rows.peek(), new LabEdit()])),
    () => { const s = state(), ok = s.rows.length && !s.unsure && s.built.every(Boolean) && !s.twice.size; return [ok || !s.rows.length ? null : P(s.unsure ? 'Zum Speichern bitte die markierten Werte bestätigen, ändern oder entfernen.' : s.twice.size ? 'Ein Wert steht doppelt da. Bitte einen davon entfernen.' : 'Bei einem Wert fehlt noch etwas.', 'amber'), Btns(Btn('Abbrechen', () => Nav.back()), Btn('Speichern', () => { Labs.save({ id: d.report?.id || uuid(), date: Day.start(Iso.at(d.date.peek())), title: d.title.trim(), values: s.built }); valuesTab(1); toast(values(s.built.length) + ' gespeichert'); Nav.back(); }, { filled: true, disabled: !ok }))]; }];
}
/** Verlauf eines Laborwerts mit dem Bereich vom letzten Befund */
function LabDetail(s) {
  const { v, date } = s.at(-1), place = Labs.placeText(v); dialog(v.name, close => [h('div', { class: Labs.outside(v) ? 'amber' : '' }, Big(Labs.text(v), v.unit, 34)), P(place ? `${cap1(place)}, laut Befund vom ${dYear(date)}` : 'Befund vom ' + dYear(date)),
    s.length > 1 ? [Trend(s.map(p => [p.date, p.v.value, Labs.outside(p.v)]), { lo: v.lo, hi: v.hi, color: LAB_COLOR, label: x => Labs.num(x) }), h('div.trendx', h('span', dNum(s[0].date)), h('span', dNum(date))), v.lo != null || v.hi != null ? h('small.dim', `Grüne Fläche: Bereich vom letzten Befund (${Labs.range(v)} ${v.unit})`) : null] : P('Mit dem nächsten Befund siehst du hier den Verlauf.'),
    h('div', [...s].reverse().map(p => { const r = Labs.range(p.v), l = Labs.place(p.v); return Row(h('span.grow', dYear(p.date), r ? h('small.dim', { style: 'display:block' }, 'Bereich ' + r) : null), h('b.t17', { class: Labs.outside(p.v) ? 'amber' : '' }, Labs.text(p.v) + ({ LOW: ' ↓', HIGH: ' ↑', MARKED: ' !' }[l] || ''))); })),
    h('small.fine', 'Labore messen verschieden. Vergleiche Werte am besten aus demselben Labor und frag deine Arztpraxis, was sie für dich bedeuten.'), Btn('Schließen', close)]);
}
// ------------------------------------------------------------ Diagramme
/** Skala links, drei Hilfslinien und der Bereich als grüne Fläche; draw zeichnet die Werte */
function ScaleChart(top, bottom, band, fmt, label, draw) {
  const c = Canvas(180, (g, w, hh) => {
    const L = 48, pad = 8, Y = v => pad + (hh - 2 * pad) * (top - v) / (top - bottom), dim = cssv('--dim'); g.font = `12px ${cssv('--mono') || 'monospace'}`; g.textBaseline = 'middle';
    if (band) { const a = Math.max(0, Y(band[1] ?? top)), b = Math.min(hh, Y(band[0] ?? bottom)); g.fillStyle = rgba(cssv('--green'), .16); g.fillRect(L, a, w - L, b - a); }
    [top, (top + bottom) / 2, bottom].forEach(v => { g.globalAlpha = .25; g.strokeStyle = dim; g.lineWidth = 1; g.beginPath(); g.moveTo(L, Y(v)); g.lineTo(w, Y(v)); g.stroke(); g.globalAlpha = 1; g.fillStyle = dim; g.fillText(fmt(v), 0, Y(v)); }); draw(g, Y, L, w);
  }); c.setAttribute('role', 'img'); c.setAttribute('aria-label', label); return c;
}
/** Verlauf über die Zeit; d: [Zeit, Wert, außerhalb]. Punkte außerhalb sind Rauten in Bernstein. */
function Trend(d, { lo, hi, color, label, dots: marks = true, gap = Infinity, from = d[0][0], to = d.at(-1)[0] }) {
  const v = [...d.map(x => x[1]), ...[lo, hi].filter(x => x != null)], mx = v.reduce((a, b) => Math.max(a, b)), mn = v.reduce((a, b) => Math.min(a, b)), span = Math.max(mx - mn, mx * .05, .01), top = mx + span * .12, bottom = Math.max(0, mn - span * .12);
  return ScaleChart(top, bottom, lo != null || hi != null ? [lo, hi] : null, x => nf(x, span >= 20 ? 0 : span >= 2 ? 1 : 2), `Verlauf von ${label(d[0][1])} bis ${label(d.at(-1)[1])}`, (g, Y, L, w) => {
    const X = t => L + 8 + (w - L - 16) * (t - from) / Math.max(1, to - from); g.strokeStyle = g.fillStyle = techy() ? cssv('--accent') : color; g.lineWidth = 2.5; g.lineCap = g.lineJoin = 'round'; g.beginPath(); d.forEach((p, i) => i && p[0] - d[i - 1][0] <= gap ? g.lineTo(X(p[0]), Y(p[1])) : g.moveTo(X(p[0]), Y(p[1]))); g.stroke();
    if (marks) { d.filter(p => !p[2]).forEach(p => { g.beginPath(); g.arc(X(p[0]), Y(p[1]), 4, 0, 7); g.fill(); }); g.fillStyle = cssv('--amber'); d.filter(p => p[2]).forEach(p => { const x = X(p[0]), y = Y(p[1]); g.beginPath(); g.moveTo(x, y - 6); g.lineTo(x + 6, y); g.lineTo(x, y + 6); g.lineTo(x - 6, y); g.fill(); }); }
  });
}
/** Je Tag ein Balken vom niedrigsten zum höchsten Wert, der Strich ist der Durchschnitt */
function DayBars(l, days, r) {
  const m = by(l, g => Day.start(g.t)), s = Glucose.stats(l), top = Math.max(s.hi, r?.[1] || 0) * 1.06, bottom = Math.min(s.lo, r?.[0] ?? 9999) * .9, mm = Glucose.mmol();
  return ScaleChart(top, bottom, r, v => Glucose.show(v, mm), 'Niedrigster und höchster Wert je Tag', (g, Y, L, w) => { const slot = (w - L) / days, bw = clamp(slot * .6, 2, 16); for (let i = 0; i < days; i++) { const d = m.get(Day.add(Day.today(), i - days + 1)); if (!d) continue; const x = L + slot * (i + .5), q = Glucose.stats(d), a = Y(q.hi), b = Math.max(Y(q.lo), a + 3); g.globalAlpha = .75; g.fillStyle = techy() ? cssv('--accent') : SUGAR_COLOR; g.beginPath(); g.roundRect(x - bw / 2, a, bw, b - a, bw / 2); g.fill(); g.globalAlpha = 1; g.strokeStyle = cssv('--text'); g.lineWidth = 2; g.beginPath(); g.moveTo(x - bw / 2, Y(q.avg)); g.lineTo(x + bw / 2, Y(q.avg)); g.stroke(); } });
}
// ------------------------------------------------------------ Blutzucker
const sugarSpan = sig(0);
function SugarTab() {
  const info = sig(''), G = Glucose, open = async () => {
    const f = await pickFiles('.csv,.txt,text/csv,text/plain', { multiple: true }); if (!f.length) return; let n = 0, bad = 0, skipped = 0;
    for (const x of f) { let r = null; if (x.size < 30e6) try { const b = await x.arrayBuffer(), u = new Uint8Array(b); r = GlucoseFile.parse(new TextDecoder(u[0] === 0xFF && u[1] === 0xFE ? 'utf-16le' : 'utf-8').decode(b)); } catch { } if (r) { n += G.addFile(r.values); skipped += r.skipped; } else bad++; }
    info([bad < f.length ? n ? n === 1 ? 'Ein neuer Wert übernommen.' : `${nf(n)} neue Werte übernommen.` : 'Keine neuen Werte in der Datei.' : '', skipped ? `${skipped === 1 ? 'Eine Zeile' : skipped + ' Zeilen'} ohne lesbaren Wert ausgelassen.` : '', bad ? `In ${bad === 1 ? 'einer Datei' : bad + ' Dateien'} habe ich keine Glukosewerte gefunden. Es muss eine CSV-Tabelle sein, z. B. aus LibreView oder Dexcom Clarity.` : ''].filter(Boolean).join(' '));
  };
  return [() => Segmented(['24 Std.', '7 Tage', '30 Tage', '90 Tage'], sugarSpan(), sugarSpan), () => {
    const days = [1, 7, 30, 90][sugarSpan()], now = Date.now(), from = days === 1 ? now - DAY : Day.add(Day.today(), 1 - days), all = G.own(), l = all.filter(g => g.t >= from && g.t <= now), r = G.range(), s = G.stats(l, r), mm = G.mmol(), k = mm ? G.MMOL : 1;
    if (!s) return Panel(P(all.length ? 'In diesem Zeitraum gibt es keine Werte.' : 'Noch keine Werte. Öffne eine Sensor-Datei oder trag einen Wert ein.')); const last = l.at(-1), o = s.below + s.above, pc = o * 100 / s.count;
    return [Panel(L2('Letzter Wert'), Big(G.show(last.mg, mm), G.unit(mm), 34), h('small.dim', dStamp(last.t)), days > 1 ? [DayBars(l, days, r), h('small.dim', 'Balken: niedrigster bis höchster Wert am Tag, Strich: Durchschnitt')] : l.length > 1 ? [Trend(l.map(g => [g.t, g.mg / k]), { lo: r && r[0] / k, hi: r && r[1] / k, color: SUGAR_COLOR, label: Labs.num, dots: l.length < 30, gap: 45 * 6e4, from, to: now }), h('div.trendx', h('span', 'vor 24 Std.'), h('span', 'jetzt'))] : null),
      Panel(L2(`${nf(s.count)} ${s.count === 1 ? 'Messwert' : 'Messwerte'}`), h('div.three', [['Durchschnitt', s.avg], ['Niedrigster', s.lo], ['Höchster', s.hi]].map(([t, v]) => h('div', h('small.dim', t), h('b.t24', G.show(v, mm))))), r ? P(`Dein Bereich ${G.show(r[0], mm)}–${G.show(r[1], mm)}: ` + (o ? `${s.below} ${s.below === 1 ? 'Wert' : 'Werte'} darunter, ${s.above} darüber (${pc < 1 ? 'unter 1' : nf(pc)} % außerhalb)` : 'alle Werte darin'), o ? 'amber' : '') : null)];
  }, Btns(Btn('Sensor-Datei öffnen', open), Btn('Von Hand', AddSugar)), () => info() ? P(info()) : null, GuideCard('zuckerdatei'),
  () => { const mm = G.mmol(), r = G.range(); return Panel(L2('Einheit und Bereich'), Segmented(['mg/dl', 'mmol/l'], mm ? 1 : 0, i => G.mmol(i === 1)), P(r ? `Dein Bereich: ${G.show(r[0], mm)} bis ${G.show(r[1], mm)} ${G.unit(mm)}` : 'Hast du mit deiner Arztpraxis einen Zielbereich vereinbart? Trag ihn ein, dann siehst du ihn im Diagramm.'), Btn(r ? 'Bereich ändern' : 'Bereich eintragen', SugarRange)); },
  () => { const l = G.own(), hand = l.filter(g => g.src === G.HAND).slice(-20).reverse(), file = l.filter(g => g.src === G.CSV).length; return hand.length || file ? Panel(hand.length ? L2('Von Hand eingetragen') : null, hand.map(g => Row(h('span.grow', dStamp(g.t)), h('b.t17', G.show(g.mg)), h('button.x', { type: 'button', 'aria-label': 'Wert löschen', onclick: () => { G.remove(g); undoable('Wert entfernt', () => G.add(g)); } }, icon('close', 18)))), file ? Row(h('span.grow', `${nf(file)} Werte aus Dateien`), Btn('Löschen', async () => { if (await ask('Werte aus Dateien löschen?', 'Alle Werte aus Sensor-Dateien löschen? Von Hand eingetragene bleiben.', 'Löschen', { danger: true })) G.removeFiles(); }, { cls: 'slim', aria: 'Werte aus Dateien löschen' })) : null) : null; },
  P('Nicht für Entscheidungen über Insulin oder Essen gedacht. Dafür gilt die App deines Sensors.'), ValuesNotice()];
}
/** Eingabe in mg/dl, falls sie in der gewählten Einheit möglich ist */
const sugarMg = (s, lo, hi) => { const n = num(s), v = n == null ? null : Glucose.mmol.peek() ? n * Glucose.MMOL : n; return v != null && v >= lo && v <= hi ? v : null; };
function AddSugar() {
  const mm = Glucose.mmol.peek(), v = sig(''), local = t => new Date(t - new Date(t).getTimezoneOffset() * 6e4).toISOString().slice(0, 16), when = h('input.field', { type: 'datetime-local', value: local(Date.now()), max: local(Date.now()), 'aria-label': 'Zeitpunkt' });
  dialog('Blutzucker eintragen', close => { const save = () => { const mg = sugarMg(v.peek(), 10, 1000); if (mg == null) return; Glucose.add({ t: Math.min(Date.now(), +new Date(when.value) || Date.now()), mg, src: Glucose.HAND }); close(); }; return [h('div.inrow', Field(mm ? 'z. B. 5,4' : 'z. B. 98', { num: true, max: 6, label: 'Blutzucker in ' + Glucose.unit(mm), oninput: v, ondone: save }), h('span.dim', Glucose.unit(mm))), when, () => v().trim() && sugarMg(v(), 10, 1000) == null ? P(`Bitte prüf den Wert und die Einheit (${Glucose.unit(mm)}).`, 'amber') : null, () => Btns(Btn('Abbrechen', close), Btn('Speichern', save, { filled: true, disabled: sugarMg(v(), 10, 1000) == null }))]; });
}
function SugarRange() {
  const G = Glucose, mm = G.mmol.peek(), r = G.range.peek(), lo = sig(r ? G.show(r[0], mm) : ''), hi = sig(r ? G.show(r[1], mm) : ''), get = () => { const a = sugarMg(lo(), 20, 600), b = sugarMg(hi(), 20, 600); return a != null && b != null && a < b ? [a, b] : null; }, cell = (t, s) => h('label', h('small.dim', `${t} (${G.unit(mm)})`), Field('–', { num: true, max: 5, value: s.peek(), label: `${t} in ${G.unit(mm)}`, oninput: s }));
  dialog('Dein Bereich', close => [P('Trag den Bereich ein, den du mit deiner Arztpraxis vereinbart hast. DigiFit gibt keinen vor.'), Two(cell('von', lo), cell('bis', hi)), () => lo().trim() && hi().trim() && !get() ? P('Bitte prüf beide Zahlen und die Einheit.', 'amber') : null, () => { const v = get(); return Btns(Btn('Abbrechen', close), Btn('Speichern', () => { G.range(v); close(); }, { filled: true, disabled: !v })); }, r ? Btn('Bereich entfernen', () => { G.range(null); close(); }) : null]);
}
