/* Startseite wie beim Handy: Seiten mit Symbolen, Ordnern und Widgets, frei anzuordnen */
'use strict';
const WIDGETS = {
  PULS: ['Puls', 'favorite', 'LIVE'], SCHRITTE: ['Schritte', 'directions_walk', 'STATISTIK'], TAGESFORM: ['Tagesform', 'wb_sunny', 'TAGESFORM', true], SCHLAF: ['Schlaf', 'bedtime', 'TAGESFORM', true], GEGESSEN: ['Gegessen', 'restaurant', 'ERNAEHRUNG'], WASSER: ['Wasser', 'water_drop', 'ERNAEHRUNG'],
  PLAN: ['Trainingsplan', 'calendar_month', 'PLAN'], GEWICHT: ['Gewicht', 'monitor_weight', 'ERNAEHRUNG'], LEVEL: ['Level', 'emoji_events', 'LEVEL'], STRECKE: ['Virtuelle Strecke', 'route', 'LEVEL'], STIMMUNG: ['Stimmung', 'sentiment_satisfied', 'STIMMUNG'], WETTER: ['Wetter zum Training', 'cloud', 'GPS'],
};
const SIZES = ['', 'Klein', 'Mittel', 'Groß'], MOODS = ['😞', '🙁', '😐', '🙂', '😄'];
const HomeStore = {
  app: d => ({ id: uuid(), kind: 'app', dest: d, size: 1, name: '', apps: [] }), folder: (name, apps) => ({ id: uuid(), kind: 'folder', size: 1, name, apps }), w: (widget, size) => ({ id: uuid(), kind: 'widget', widget, size, name: '', apps: [] }),
  defaults() { const a = this.app, w = this.w, f = (n, k) => this.folder(n, DEST[k].kids); return [[{ id: uuid(), kind: 'coach', size: 1, apps: [] }, { id: uuid(), kind: 'heart', size: 3, apps: [] }, ...['TAGESFORM', 'GPS', 'TRAINING', 'ESSEN', 'WASSER', 'COACH'].map(a), f('Auswertung', 'F_AUSWERTUNG'), f('Fitness', 'F_TRAINING'), f('Freunde', 'F_FREUNDE'), a('UHR'), a('ALLE')], [w('SCHRITTE', 1), w('SCHLAF', 1), w('GEGESSEN', 2), w('TAGESFORM', 1), w('WASSER', 1), w('PLAN', 2), a('LIVE'), a('FREUNDE'), a('AUSSEHEN'), a('PRO'), f('Wohlbefinden', 'F_WOHL'), w('LEVEL', 1), w('STRECKE', 1)]]; },
  init() { const p = Store.load('home.json'); this.pages = sig(Array.isArray(p) && p.length ? p : this.defaults()); },
  set(p) { p = p.map(l => l.filter(i => !(i.kind === 'folder' && !i.apps.length)).map(i => i.kind === 'folder' && i.apps.length === 1 ? { ...this.app(i.apps[0]), id: i.id } : i)); if (p.length > 1) p = p.filter(l => l.length); if (!p.length) p = [[]]; Store.save(p, 'home.json'); this.pages(p); },
  item(id) { return this.pages.peek().flat().find(i => i.id === id); }, without(id) { return this.pages.peek().map(l => l.filter(i => i.id !== id)); },
  update(id, o) { this.set(this.pages.peek().map(l => l.map(i => i.id === id ? { ...i, ...o } : i))); }, remove(id) { this.set(this.without(id)); },
  move(id, target, after) { const s = this.item(id), l = this.without(id), p = l.find(x => x.some(i => i.id === target)); if (!s || !p || id === target) return; p.splice(p.findIndex(i => i.id === target) + (after ? 1 : 0), 0, s); this.set(l); },
  toPage(id, n) { const s = this.item(id), l = this.without(id); if (!s) return; while (l.length <= n) l.push([]); l[n].push(s); this.set(l); },
  merge(id, into) { const s = this.item(id), d = this.item(into); if (!s || !d || s.kind !== 'app' || id === into) return; const n = d.kind === 'folder' ? { ...d, apps: d.apps.includes(s.dest) ? d.apps : [...d.apps, s.dest] } : { ...this.folder('Ordner', [d.dest, s.dest]), id: d.id }; this.set(this.without(id).map(l => l.map(i => i.id === into ? n : i))); },
  takeOut(id, d) { this.set(this.pages.peek().map(l => l.some(i => i.id === id) ? [...l.map(i => i.id === id ? { ...i, apps: i.apps.filter(a => a !== d) } : i), this.app(d)] : l)); },
  add(i, n) { const l = this.pages.peek().map(x => x.slice()); (l[n] || l.at(-1)).push(i); this.set(l); }, newPage() { const l = [...this.pages.peek(), []]; this.pages(l); return l.length - 1; },
  span: i => i.kind === 'coach' ? [4, 1] : i.kind === 'heart' ? [4, i.size === 3 ? 3 : 2] : i.kind === 'widget' ? [[2, 2], [4, 2], [4, 4]][i.size - 1] || [2, 2] : [1, 1],
  /** Raster von links oben nach rechts unten auffüllen */
  layout(items) { const used = new Set(), out = []; items.forEach(it => { const [w, hh] = this.span(it); for (let row = 0; ; row++) for (let col = 0; col <= 4 - w; col++) { const c = []; for (let r = 0; r < hh; r++) for (let k = 0; k < w; k++) c.push((row + r) * 4 + col + k); if (c.some(x => used.has(x))) continue; c.forEach(x => used.add(x)); out.push({ it, col, row, w, h: hh }); return; } }); return out; },
};
const HomeUi = { editing: sig(false), page: 0, drag: null };

/** App-Symbol mit Name; ohne Pro zeigen Pro-Funktionen ein Schloss */
function AppIcon(d, onclick, o = {}) {
  const x = DEST[d]; if (!x) return null;
  return h('button.app', { onclick, type: 'button', 'aria-label': x.title, style: { '--c': x.color, '--s': (o.size || 58) + 'px' } }, h('span.appi', icon(x.icon, Math.round((o.size || 58) * .46)), x.pro ? () => Pro.active() ? null : h('i.lock', icon('lock', 12)) : null), h('span.appl', x.title));
}
const IconGrid = (list, pick) => h('div.icongrid', list.map(d => AppIcon(d, () => pick(d))));
const SearchBox = (hint, oninput) => { const i = h('input', { type: 'search', placeholder: hint, 'aria-label': hint, oninput: () => oninput(i.value) }); const b = h('label.searchbox.glass', icon('search', 20), i); b.input = i; return b; };
const Mini = (ic, v, l) => h('div.mini', h('b', icon(ic, 14), v), h('span', l));

function HomeScreen() {
  const pager = h('div.pager', { onscroll: () => { const n = Math.round(pager.scrollLeft / Math.max(1, pager.firstElementChild?.offsetWidth || 1)); if (n !== cur.peek()) { cur(n); HomeUi.page = n; } } }), cur = sig(HomeUi.page), ed = HomeUi.editing;
  const go = n => requestAnimationFrame(() => pager.children[n]?.scrollIntoView({ behavior: 'smooth', inline: 'center', block: 'nearest' }));
  effect(() => { const pages = HomeStore.pages(), e = ed(); Look.big(); const tops = [...pager.children].map(x => x.scrollTop), left = pager.scrollLeft; untrack(() => pager.replaceChildren(...pages.map((items, n) => h('div.hpage', { onclick: ev => { if (e && !ev.target.closest('.cell')) ed(false); } }, Grid(items, n, e, go))))); [...pager.children].forEach((x, i) => { x.scrollTop = tops[i] || 0; }); pager.scrollLeft = left; });
  requestAnimationFrame(() => { if (HomeUi.page) pager.children[HomeUi.page]?.scrollIntoView({ inline: 'center', block: 'nearest', behavior: 'instant' }); });
  const key = e => { if (e.key === 'Escape' && ed.peek() && !Dialogs.size) ed(false); }; addEventListener('keydown', key); onOff(() => { removeEventListener('keydown', key); ed(false); });
  return h('div.home', dyn(() => h('header.htop', ed() ? [RoundBtn('add', 'Hinzufügen', () => AddToHome(HomeUi.page)), h('i.sp'), Pill('Neue Seite', () => go(HomeStore.newPage())), Pill('Fertig', () => ed(false), { filled: true })] : [
    h('button.pill.glass.watchpill', { onclick: () => Router.open('UHR'), type: 'button' }, () => { const u = Watch.ui(), on = Watch.on(u), b = Watch.live().battery; return [h('i.dot', { class: on ? 'on' : '' }), on ? 'Uhr' + (b ? ` · ${b} %` : '') : 'Uhr getrennt']; }), h('i.sp'),
    h('div.capsule.glass', h('button.iconbtn', { onclick: () => SearchOverlay(), 'aria-label': 'Suche', type: 'button' }, icon('search')), h('button.iconbtn', { onclick: () => ed(true), 'aria-label': 'Startseite bearbeiten', type: 'button' }, icon('edit', 22)), h('button.iconbtn', { onclick: () => Router.open('KONTO'), 'aria-label': 'Konto', type: 'button' }, icon('account_circle')))])),
    pager, dyn(() => { const n = HomeStore.pages().length, c = cur(); return n > 1 ? h('div.dots', h('div.glass', Array.from({ length: n }, (_, i) => h('button', { class: i === c ? 'on' : '', 'aria-label': 'Seite ' + (i + 1), onclick: () => go(i), type: 'button' })))) : null; }));
}
function Grid(items, page, editing, go) {
  const pl = HomeStore.layout(items), rows = Math.max(5, ...pl.map(p => p.row + p.h)), g = h('div.hgrid', { style: { '--rows': rows } });
  pl.forEach((p, i) => { const icn = p.it.kind === 'app' || p.it.kind === 'folder', c = h('div.cell', { class: (icn ? 'isicon ' : '') + (editing ? 'wig' : ''), style: { left: p.col * 25 + '%', top: p.row / rows * 100 + '%', width: p.w * 25 + '%', height: p.h / rows * 100 + '%', '--d': -(i % 7) * 40 + 'ms' } }, Cell(p.it, editing), editing ? h('button.minus', { 'aria-label': 'Entfernen', onclick: e => { e.stopPropagation(); HomeStore.remove(p.it.id); }, type: 'button' }, icon('remove', 16)) : null); dragCell(c, p, pl, g, page, go); g.append(c); });
  return g;
}
/** Halten und ziehen; im Bearbeiten-Modus genügt ziehen */
function dragCell(c, p, pl, g, page, go) {
  let x0, y0, on = false, t, moved = false;
  const ed = HomeUi.editing, stop = e => { if (on || ed.peek()) e.preventDefault(); };
  c.addEventListener('touchmove', stop, { passive: false }); c.addEventListener('contextmenu', e => { if (e.target.closest('input')) return; e.preventDefault(); if (!on && e.pointerType !== 'touch') ed(true); });
  const move = e => { const dx = e.clientX - x0, dy = e.clientY - y0, d = Math.hypot(dx, dy); if (!on) { if (d < 8) return; clearTimeout(t); if (!ed.peek()) return end(); on = true; } moved = moved || d > 8; c.classList.add('drag'); c.style.translate = `${dx}px ${dy}px`; };
  const end = e => { clearTimeout(t); removeEventListener('pointermove', move); removeEventListener('pointerup', end); removeEventListener('pointercancel', end); const w = on && moved; on = false; c.classList.remove('drag'); c.style.translate = ''; if (w && e?.type === 'pointerup') { HomeUi.skip = Date.now(); drop(e.clientX - x0, e.clientY - y0); } else if (!ed.peek() && HomeUi.pend) { HomeUi.skip = Date.now(); ed(true); } HomeUi.pend = false; };
  c.addEventListener('pointerdown', e => { if (e.button || e.target.closest('input,.minus')) return; x0 = e.clientX; y0 = e.clientY; moved = false; HomeUi.pend = false; if (!ed.peek()) t = setTimeout(() => { on = true; HomeUi.pend = true; c.classList.add('drag'); navigator.vibrate?.(15); }, 480); addEventListener('pointermove', move); addEventListener('pointerup', end); addEventListener('pointercancel', end); });
  c.addEventListener('click', e => { if (Date.now() - (HomeUi.skip || 0) < 350) { e.stopPropagation(); e.preventDefault(); } }, true);
  function drop(dx, dy) {
    HomeUi.pend = false; const cw = g.clientWidth / 4, ch = g.clientHeight / +g.style.getPropertyValue('--rows'), cx = (p.col + p.w / 2) * cw + dx, cy = (p.row + p.h / 2) * ch + dy, id = p.it.id; ed(true);
    if (cx < -cw * .15 && page > 0) { HomeStore.toPage(id, page - 1); return go(page - 1); } if (cx > cw * 4.15) { HomeStore.toPage(id, page + 1); return go(page + 1); }
    const q = pl.find(q => q.it.id !== id && cx >= q.col * cw && cx < (q.col + q.w) * cw && cy >= q.row * ch && cy < (q.row + q.h) * ch);
    if (q) { const rx = cx - q.col * cw, ry = cy - q.row * ch, tw = q.w * cw, th = q.h * ch; if (Math.abs(rx - tw / 2) < tw * .28 && Math.abs(ry - th / 2) < th * .3 && (q.it.kind === 'app' || q.it.kind === 'folder') && p.it.kind === 'app') HomeStore.merge(id, q.it.id); else HomeStore.move(id, q.it.id, rx > tw / 2); } else HomeStore.toPage(id, page);
  }
}
function Cell(it, ed) {
  const menu = () => ItemMenu(it);
  if (it.kind === 'app') return AppIcon(it.dest, () => ed ? menu() : Router.open(it.dest));
  if (it.kind === 'folder') return h('button.app', { onclick: () => FolderOverlay(it.id), type: 'button', 'aria-label': 'Ordner ' + it.name }, h('span.appi.fold.glass', it.apps.slice(0, 9).map(d => DEST[d] ? h('i', { style: { background: DEST[d].color } }, icon(DEST[d].icon, 8)) : null)), h('span.appl', it.name));
  if (it.kind === 'coach') return CoachBar(ed); if (it.kind === 'heart') return HeartWidget(it, ed, menu);
  const k = WIDGETS[it.widget]; if (!k) return null; return h('button.widget.glass', { type: 'button', 'aria-label': k[0], onclick: () => ed ? menu() : Router.open(k[3] && !untrack(() => Pro.active()) ? 'PRO' : k[2]) }, h('span.wt', icon(k[1], 16), k[0]), h('i.sp'), () => Widget(it.widget, it.size, k));
}
function CoachBar(ed) {
  const send = () => { const t = i.value.trim(); if (t) { Coach.draft = t; Coach.auto = true; i.value = ''; } Router.open('COACH'); }, i = h('input', { placeholder: 'Frag den Coach …', 'aria-label': 'Frag den Coach', disabled: ed, enterkeyhint: 'send' });
  return h('form.coachbar.glass', { onsubmit: e => { e.preventDefault(); if (!ed) send(); } }, icon('auto_awesome', 20), i, h('button', { 'aria-label': 'Senden', disabled: ed, type: 'submit' }, icon('arrow_upward', 20)));
}
function HeartWidget(it, ed, menu) {
  const big = it.size === 3, mode = sig(''); effect(() => mode(Run.s().running ? 'run' : Workouts.run() ? 'wo' : ''));
  return h('div.heartw', { role: 'button', tabindex: '0', 'aria-label': 'Herz und Puls', onkeydown: e => { if (e.key === 'Enter') e.currentTarget.click(); }, onclick: () => ed ? menu() : Router.open(Run.s.peek().running ? 'GPS' : Workouts.run.peek() ? 'TRAINING' : 'LIVE') }, () => {
    const m = mode(), sp = id => cap1(sport(id).label.toLowerCase());
    if (m === 'run') return untrack(() => [RouteMap(() => Run.s().route, { cls: 'fill', still: true }), h('div.minis', () => { const r = Run.s(); return [Mini('map', nf(r.meters / 1000, 2) + ' km', sp(r.sport)), Mini('timer', hms(r.elapsed), 'Zeit'), Mini('favorite', Watch.live().bpm ?? '--', 'Puls')]; })]);
    if (m === 'wo') return untrack(() => [HeartView(), h('div.minis', () => { const w = Workouts.run(); return w ? [Mini('favorite', w.bpm ?? '--', 'Puls'), Mini('timer', hms((w.now - w.start) / 1000), sp(w.sport)), Mini('local_fire_department', Math.round(w.kcal), 'kcal')] : null; }), h('small.runs', 'Training läuft · tippen zum Öffnen')]);
    return untrack(() => [HeartView(), h('div.bpm', { class: big ? 'xl' : '' }, h('b', () => Watch.live().bpm ?? '--'), h('span', 'BPM')), big ? h('div.minis', () => { const s = Recovery.scores(); return [Mini('wb_sunny', Pro.active() ? s.readiness ?? '--' : 'Pro', 'Tagesform'), Mini('directions_walk', nf(Watch.live().steps), 'Schritte'), Mini('bedtime', s.sleepHours ? nf(s.sleepHours, 1) + ' h' : '--', 'Schlaf')]; }) : null]);
  });
}
function Widget(k, size, d) {
  const B = (v, u) => h('span.wb', h('b', v), u ? h('small', u) : null), F = f => h('span.wbar', h('i', { style: { width: clamp(f * 100, 0, 100) + '%' } })), S = (t, n = 2) => h('span.ws', { style: { '-webkit-line-clamp': n, webkitLineClamp: n } }, t), more = size > 1, now = Date.now();
  if (d[3] && !Pro.active()) return [h('span.wpro', icon('lock', 18), 'Mit Pro'), S('Tippen für mehr')];
  const live = Watch.live(), g = Food.goals();
  switch (k) {
    case 'PULS': return [B(live.bpm ?? '--', 'bpm'), more ? LineChart(live.trace.slice(-60), size === 3 ? 180 : 56) : null];
    case 'SCHRITTE': return [B(nf(live.steps), more ? 'von ' + nf(g.steps) : ''), F((live.steps || 0) / g.steps)];
    case 'TAGESFORM': { const s = Recovery.scores(); return [B(s.readiness ?? '--', '/ 100'), more ? S(s.text, size === 3 ? 6 : 2) : null]; }
    case 'SCHLAF': { const s = Recovery.scores(); return [B(s.sleepHours ? nf(s.sleepHours, 1) : '--', 'Std.'), S(s.sleepScore != null ? 'Score ' + s.sleepScore : 'Noch keine Nacht')]; }
    case 'GEGESSEN': { const t = Food.totals(now); return [B(nf(Math.round(t.kcal)), `/ ${nf(Math.round(g.kcal))} kcal`), F(t.kcal / Math.max(1, g.kcal)), more ? S(`Eiweiß ${nf(t.protein)} g · KH ${nf(t.carbs)} g · Fett ${nf(t.fat)} g`) : null]; }
    case 'WASSER': { const ml = Food.ml(now); return [B(nf(Math.round(ml)), 'ml'), F(ml / Math.max(1, g.waterMl))]; }
    case 'PLAN': { const n = Plans.visibleNext(); return n ? [h('b.wn', n.title), more ? S(n.detail, size === 3 ? 6 : 2) : null] : S('Plan wählen'); }
    case 'GEWICHT': return B(Food.kg() ? nf(Food.kg(), 1) : '--', 'kg');
    case 'LEVEL': { const l = XP.level(), p = XP.s().points; return [B(l, XP.title(l)), F(XP.progress()), more ? S(`${nf(p)} XP · noch ${nf(XP.need(l + 1) - p)} bis Level ${l + 1}`) : null]; }
    case 'STRECKE': { const a = Adv.active(), km = Adv.s().m / 1000; if (!a) return S('Tippen und eine Strecke starten, z. B. Jakobsweg', 4); const n = a.stops.find(s => s[0] > km); return [B(nf(km), `/ ${nf(a.km)} km`), F(km / a.km), more ? S(`${a.icon} ${a.name}` + (n ? ' · nächste Etappe ' + n[1] : '')) : null]; }
    case 'STIMMUNG': { const t = Well.today(); return t ? h('span.wmood', MOODS[t.mood - 1]) : S('Wie geht’s dir heute? Tippen zum Eintragen', 4); }
    case 'WETTER': { const c = Workouts.chosen(), sp = Wx.profile(c) ? c : 'RUN', ok = Geo.allowed() || DEMO, x = Wx.s(), n = x?.hours[0]; if (!ok) return S('Tippen und im GPS-Training den Standort erlauben', 4); if (!x) untrack(() => { if (!Wx.error.peek()) Wx.refresh(sp); }); if (!n) return S(Wx.error() || 'Wetter wird geladen …'); return [B(`${Wx.emoji(n.symbol)} ${Math.round(n.temp)}`, `°C · ${Math.round(n.wind || 0)} km/h`), h('span.ws', { style: { color: { gut: 'var(--green)', geht: 'var(--amber)' }[x.verdict] || 'var(--red)', fontWeight: 600 } }, Wx.verdict(x.verdict)), more && x.hints[0] ? S(x.hints[0].text, size === 3 ? 5 : 2) : null]; }
  }
}
function ItemMenu(it) {
  const sizes = it.kind === 'heart' ? [2, 3] : it.kind === 'widget' ? [1, 2, 3] : null, t = it.kind === 'heart' ? 'Herz' : it.kind === 'widget' ? WIDGETS[it.widget][0] : DEST[it.dest]?.title || it.name, here = HomeStore.pages.peek().findIndex(l => l.some(i => i.id === it.id));
  dialog(t, close => [sizes ? [L2('Größe'), h('div.pills', sizes.map(s => Pill(SIZES[s] + (it.size === s ? ' ✓' : ''), () => { HomeStore.update(it.id, { size: s }); close(); }, { filled: it.size === s })))] : null, L2('Verschieben'), HomeStore.pages.peek().map((_, n) => n === here ? null : Pill('Auf Seite ' + (n + 1), () => { HomeStore.toPage(it.id, n); close(); })), Pill('Auf neue Seite', () => { HomeStore.toPage(it.id, HomeStore.pages.peek().length); close(); }), Pill('Entfernen', () => { HomeStore.remove(it.id); close(); })], { sheet: true });
}
/** Vollbild-Ebene (Suche, Galerie) */
function overlay(cls, body) { const back = document.activeElement, l = $('#layers'); let n, off; const close = () => { if (!Dialogs.has(close)) return; off(); n.remove(); Dialogs.delete(close); removeEventListener('keydown', key, true); back?.focus?.({ preventScroll: true }); }, key = e => { if (e.key === 'Escape') { e.stopPropagation(); close(); } };[n, off] = scope(() => h('div.over', { class: cls, role: 'dialog', 'aria-modal': 'true' }, body(close))); l.append(n); Dialogs.add(close); addEventListener('keydown', key, true); return close; }
function FolderOverlay(id) {
  overlay('dim', close => { let name = HomeStore.item(id)?.name; const done = () => { const i = HomeStore.item(id); if (i?.kind === 'folder' && name.trim() && i.name !== name.trim()) HomeStore.update(id, { name: name.trim() }); close(); }; return h('div.folder', { onclick: e => { if (e.target === e.currentTarget) done(); } }, () => { HomeStore.pages(); const it = HomeStore.item(id), ed = HomeUi.editing(); if (!it || it.kind !== 'folder') { queueMicrotask(close); return null; } return [ed ? h('input.fname', { value: name, 'aria-label': 'Name des Ordners', maxlength: 30, oninput: e => { name = e.target.value; } }) : h('h2', it.name), h('div.fbox.glass', it.apps.map(d => h('div.fi', AppIcon(d, () => { done(); Router.open(d); }), ed ? h('button.minus', { 'aria-label': 'Herausnehmen', onclick: () => HomeStore.takeOut(id, d), type: 'button' }, icon('remove', 14)) : null)))]; }); });
}
function AddToHome(page) {
  const q = sig(''), size = sig(1), hit = s => !q().trim() || s.toLowerCase().includes(q().trim().toLowerCase());
  overlay('full', close => { const add = i => { HomeStore.add(i, page); close(); }; return h('div.overin', h('div.ohead', h('h1', 'Hinzufügen'), RoundBtn('close', 'Schließen', close)), SearchBox('Widgets und Symbole suchen', q), Sect('Widgets'), () => h('div.pills', [1, 2, 3].map(s => Pill(SIZES[s], () => size(s), { filled: size() === s }))), () => { const s = size(), g = []; if (hit('herz puls')) g.push(['Herz', 'favorite', () => ({ id: uuid(), kind: 'heart', size: Math.max(2, s), apps: [] })]); if (hit('coach frag ki')) g.push(['Coach-Leiste', 'auto_awesome', () => ({ id: uuid(), kind: 'coach', size: 1, apps: [] })]); Object.entries(WIDGETS).forEach(([k, w]) => { if (hit(w[0])) g.push([w[0], w[1], () => HomeStore.w(k, s)]); }); return h('div.gallery', g.map(([t, ic, f]) => h('button.glass', { onclick: () => add(f()), type: 'button' }, icon(ic, 24), h('b', t), h('small', '+ ' + SIZES[s])))); }, Sect('Symbole'), () => IconGrid(searchable().filter(d => hit(DEST[d].title + ' ' + DEST[d].kw)), d => add(HomeStore.app(d)))); });
}
const searchable = () => Object.keys(DEST).filter(d => !d.startsWith('F_'));
function SearchOverlay() {
  const q = sig(''); overlay('full', close => { const s = SearchBox('Suchen, z. B. Schlaf, Kajak, Wasser …', q); setTimeout(() => s.input.focus(), 30); const find = () => { const t = q().trim().toLowerCase(); return Object.keys(DEST).filter(d => t ? !d.startsWith('F_') && (DEST[d].title + ' ' + DEST[d].kw).toLowerCase().includes(t) : !d.startsWith('F_')); }; return h('div.overin', h('form.ohead', { onsubmit: e => { e.preventDefault(); const f = untrack(find); if (f[0]) { close(); Router.open(f[0]); } } }, s, Pill('Fertig', close)), () => { const l = find(), t = q().trim(), sp = t.length > 1 ? Sports.search(t).slice(0, 6) : []; return h('div.results', l.map(d => h('button.res', { onclick: () => { close(); Router.open(d); }, type: 'button' }, h('i.ri', { style: { background: DEST[d].color } }, icon(DEST[d].icon, 20)), h('span', DEST[d].title), DEST[d].pro && !Pro.active() ? icon('lock', 16, '#E8B830') : null, icon('chevron_right', 20))), sp.map(x => h('button.res', { onclick: () => { close(); Workouts.chosen(x.id); if (x.gps) Run.setSport(x.id); Router.open(x.gps ? 'GPS' : 'TRAINING'); }, type: 'button' }, h('i.ri', { style: { background: '#FF5E3A' } }, icon('directions_run', 20)), h('span', x.label), h('small', 'Sportart'), icon('chevron_right', 20))), l.length + sp.length ? null : Empty('Nichts gefunden.')); }); });
}
function SwitcherOverlay() {
  overlay('dim', close => h('div.switcher', { onclick: e => { if (!e.target.closest('.scard')) close(); } }, () => { const k = [...Router.recents()].reverse(); return [h('p', k.length ? 'Zuletzt geöffnet' : 'Noch nichts geöffnet'), h('div.scards', k.map(x => { const [t, ic, c] = Router.info(x); let y0 = null; const el = h('div.scard', { style: { '--c': c }, onpointerdown: e => { y0 = e.clientY; el.setPointerCapture(e.pointerId); }, onpointermove: e => { if (y0 != null) { const d = Math.min(0, e.clientY - y0); el.style.translate = `0 ${d}px`; el.style.opacity = clamp(1 + d / 500, .2, 1); } }, onpointerup: e => { const d = e.clientY - y0; y0 = null; el.style.translate = el.style.opacity = ''; if (d < -110) Router.forget(x); }, onpointercancel: () => { y0 = null; el.style.translate = el.style.opacity = ''; }, onclick: () => { close(); Router.openRecent(x); }, role: 'button', tabindex: '0', onkeydown: e => { if (e.key === 'Enter') el.click(); } }, h('b', h('i', icon(ic, 15)), t, h('button', { 'aria-label': t + ' schließen', onpointerdown: e => e.stopPropagation(), onclick: e => { e.stopPropagation(); Router.forget(x); }, type: 'button' }, icon('close', 16))), h('div.sface', icon(ic, 56), h('span', t))); return el; })), h('small', 'Nach oben wischen zum Schließen · tippen zum Öffnen')]; }));
}
