/* Kern: Signale, DOM-Helfer, Speicher, Datum, Formatierung */
'use strict';
// ------------------------------------------------------------ Signale (kleine Reaktivität ohne Bibliothek)
let _owner = null, _tracker = null;
const _queue = new Set(); let _queued = false;
function _flush() { _queued = false; const q = [..._queue]; _queue.clear(); q.forEach(e => { if (!e.dead) e.run(); }); }
/** Wert mit Beobachtern: s() liest, s(neu) setzt */
function sig(v) {
  const subs = new Set();
  const f = function (n) {
    if (arguments.length === 0) { if (_tracker) { subs.add(_tracker); _tracker.deps.add(subs); } return v; }
    if (Object.is(n, v)) return v;
    v = n; subs.forEach(e => _queue.add(e));
    if (!_queued && subs.size) { _queued = true; queueMicrotask(_flush); }
    return v;
  };
  f.peek = () => v;
  f.up = fn => f(fn(v));
  return f;
}
function _dispose(e) { e.dead = true; _clean(e); }
function _clean(e) { e.deps.forEach(s => s.delete(e)); e.deps.clear(); e.kids.forEach(_dispose); e.kids = []; e.off.forEach(f => { try { f(); } catch (x) { console.error(x); } }); e.off = []; }
/** Führt fn aus und wiederholt sie, wenn sich gelesene Signale ändern */
function effect(fn) {
  const e = { deps: new Set(), kids: [], off: [], dead: false, run() {
    _clean(e); const po = _owner, pt = _tracker; _owner = e; _tracker = e;
    try { fn(); } catch (x) { console.error(x); } finally { _owner = po; _tracker = pt; }
  } };
  if (_owner) _owner.kids.push(e);
  e.run();
  return () => _dispose(e);
}
function untrack(fn) { const t = _tracker; _tracker = null; try { return fn(); } finally { _tracker = t; } }
/** Aufräumen, sobald die Ansicht verschwindet */
function onOff(f) { if (_owner) _owner.off.push(f); }
/** Eigener Besitzbereich (Seite): liefert Knoten und Aufräum-Funktion */
function scope(fn) { let node; const e = { deps: new Set(), kids: [], off: [], dead: false, run() {} }; const po = _owner, pt = _tracker; _owner = e; _tracker = null; try { node = fn(); } finally { _owner = po; _tracker = pt; } return [node, () => _dispose(e)]; }
function every(ms, f) { const i = setInterval(f, ms); onOff(() => clearInterval(i)); return i; }

// ------------------------------------------------------------ DOM
const SVGNS = 'http://www.w3.org/2000/svg';
/** Zahl und Einheit, Tag und Monat, „z. B.“ und „Ø 97“ gehören zusammen: dort bricht keine Zeile um */
const together = t => t.replace(/(\d) (?=(?:h|min|Min\.|Std\.|Uhr|kcal|km|km\/h|m|cm|mm|g|kg|mg|ml|l|%|°C|€|XP|BPM|bpm|mmHg|mg\/dl|mmol\/l)(?![\wäöüß]))|(\d\.) (?=(?:Jan|Feb|Mär|Apr|Mai|Jun|Jul|Aug|Sep|Okt|Nov|Dez))|([zZ]\.) (?=B\.)|(Ø) (?=\d)/g, (_, a, b, c, d) => (a || b || c || d) + '\u00a0');
function _add(el, c) {
  if (c == null || c === false || c === true) return;
  if (Array.isArray(c)) return c.forEach(x => _add(el, x));
  if (typeof c === 'function') return el.append(dyn(c));
  el.append(c instanceof Node ? c : document.createTextNode(together(String(c))));
}
/** h('div.klasse', {onclick, style:{}, …}, Kinder…). Text landet immer als Text im Dokument, nie als HTML. */
function h(tag, props, ...kids) {
  const [t, ...cls] = tag.split('.');
  const el = document.createElement(t || 'div');
  if (cls.length) el.className = cls.join(' ');
  if (props != null && (props instanceof Node || Array.isArray(props) || typeof props !== 'object')) { kids.unshift(props); props = null; } // auch eine 0 ist ein Inhalt
  if (props) for (const k in props) {
    const v = props[k];
    if (v == null || v === false) continue;
    if (k === 'class') el.className += (el.className ? ' ' : '') + v;
    else if (k === 'style') { if (typeof v === 'string') el.style.cssText = v; else for (const s in v) s.startsWith('--') ? el.style.setProperty(s, v[s]) : el.style[s] = v[s]; }
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
    else if (k === 'value' || k === 'checked' || k === 'disabled' || k === 'selected') el[k] = v;
    else el.setAttribute(k, v === true ? '' : v);
  }
  _add(el, kids);
  return el;
}
/** Bereich, der sich bei Änderungen selbst neu zeichnet */
function dyn(fn) {
  const box = h('div.dyn');
  effect(() => { const r = fn(); box.replaceChildren(); _add(box, r); });
  return box;
}
function icon(name, size = 24, color) {
  const d = ICONS[name] || ICONS.apps, s = document.createElementNS(SVGNS, 'svg');
  s.setAttribute('viewBox', Array.isArray(d) ? `0 0 ${d[1]} ${d[1]}` : '0 0 24 24');
  s.setAttribute('width', size); s.setAttribute('height', size); s.setAttribute('fill', 'currentColor'); s.setAttribute('aria-hidden', 'true');
  s.innerHTML = Array.isArray(d) ? d[0] : d; // nur eigene, feste Pfade
  if (color) s.style.color = color;
  s.classList.add('ic');
  return s;
}
const $ = s => document.querySelector(s);

// ------------------------------------------------------------ Speicher (gleiche Dateinamen wie in der Android-App)
const Store = {
  /** frozen: gerade wurden Daten eingespielt, bis zum Neuladen schreibt die laufende Seite nichts mehr */
  P: 'df:', memory: null, warned: false, frozen: false,
  raw(name) { if (this.memory) return this.memory[name] ?? null; try { return localStorage.getItem(this.P + name); } catch { return null; } },
  load(name, def) { const s = this.raw(name); if (s == null) return def; try { return JSON.parse(s); } catch { return def; } },
  save(v, name) {
    if (this.frozen) return true; const s = JSON.stringify(v);
    if (this.memory) { this.memory[name] = s; return true; }
    try { localStorage.setItem(this.P + name, s); return true; } catch (e) {
      if (!this.warned) { this.warned = true; setTimeout(() => toast('Der Speicher des Browsers ist voll. Bitte alte Trainings löschen oder sichern.', 6000), 0); }
      return false;
    }
  },
  del(name) { if (this.memory) { delete this.memory[name]; return; } try { localStorage.removeItem(this.P + name); } catch { } },
  names() { if (this.memory) return Object.keys(this.memory); const o = []; for (let i = 0; i < localStorage.length; i++) { const k = localStorage.key(i); if (k.startsWith(this.P)) o.push(k.slice(this.P.length)); } return o; },
};
/** Vorführung: nichts wird gespeichert, nichts verschickt */
const DEMO = /(^#|&)demo/.test(location.hash);
if (DEMO) Store.memory = {};
/** Einstellung mit Signal */
function pref(name, def) { const s = sig(Store.load('p.' + name, def)); const f = function (v) { if (!arguments.length) return s(); Store.save(v, 'p.' + name); return s(v); }; f.peek = s.peek; return f; }
/** Datei mit Signal */
function fileSig(name, def) { const s = sig(Store.load(name, def)); const f = function (v) { if (!arguments.length) return s(); Store.save(v, name); return s(v); }; f.peek = s.peek; f.reload = () => s(Store.load(name, def)); fileSig.all[name] = f; return f; }
fileSig.all = {};
const uuid = () => crypto.randomUUID ? crypto.randomUUID() : 'xxxxxxxx-xxxx-4xxx-8xxx-xxxxxxxxxxxx'.replace(/x/g, () => (Math.random() * 16 | 0).toString(16));

// ------------------------------------------------------------ Tage (lokale Zeit, Millisekunden)
const H = 3600e3, DAY = 86400e3;
const Day = {
  start(t) { const d = new Date(t); d.setHours(0, 0, 0, 0); return +d; },
  today() { return this.start(Date.now()); },
  add(t, n) { const d = new Date(t); d.setHours(0, 0, 0, 0); d.setDate(d.getDate() + n); return +d; },
  same(a, b) { return this.start(a) === this.start(b); },
  isToday(t) { return this.same(t, Date.now()); },
  key(t) { const d = new Date(t); return `${d.getFullYear()}-${p2(d.getMonth() + 1)}-${p2(d.getDate())}`; },
  minute(t) { const d = new Date(t); return d.getHours() * 60 + d.getMinutes(); },
  at(day, hh, mm) { const d = new Date(day); d.setHours(hh, mm, 0, 0); return +d; },
  between(a, b) { return Math.round((this.start(b) - this.start(a)) / DAY); },
  /** 0 = Montag */
  wd(t) { return (new Date(t).getDay() + 6) % 7; },
};
const WD = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

// ------------------------------------------------------------ Zahlen und Texte
function p2(n) { return String(Math.trunc(n)).padStart(2, '0'); }
const nf = (n, d = 0) => (n == null || !isFinite(n)) ? '--' : Number(n).toLocaleString('de-DE', { minimumFractionDigits: d, maximumFractionDigits: d });
const clamp = (x, a, b) => Math.min(b, Math.max(a, x));
const sum = (l, f = x => x) => l.reduce((a, x) => a + f(x), 0);
const avg = l => l.length ? sum(l) / l.length : null;
const by = (l, f) => { const m = new Map(); l.forEach(x => { const k = f(x); m.has(k) ? m.get(k).push(x) : m.set(k, [x]); }); return m; };
const mmss = s => `${Math.floor(s / 60)}:${p2(s % 60)}`;
const hms = s => s >= 3600 ? `${Math.floor(s / 3600)}:${p2(s % 3600 / 60)}:${p2(s % 60)}` : mmss(s);
const fmtMin = v => { const m = Math.round(v || 0); return v == null || v <= 0 ? '--' : m < 60 ? `${m}\u00a0min` : `${Math.floor(m / 60)}\u00a0h\u00a0${m % 60}\u00a0min`; };
/** 1.250 ml sind „1,25“, 1.300 ml „1,3“ */
const liters = ml => { const c = Math.round(ml / 10); return nf(c / 100, c % 10 ? 2 : 1); };
const pace = s => (s == null || !isFinite(s) || s >= 3600) ? '--:--' : mmss(s);
const num = s => { const v = parseFloat(String(s ?? '').trim().replace(',', '.')); return isFinite(v) ? v : null; };
const dt = (t, o) => new Date(t).toLocaleString('de-DE', o);
const fDate = t => dt(t, { day: '2-digit', month: '2-digit', year: 'numeric' });
const fDay = t => dt(t, { weekday: 'short', day: 'numeric', month: 'short' });
const fTime = t => dt(t, { hour: '2-digit', minute: '2-digit' });
const fDT = t => dt(t, { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });
const cap1 = s => s ? s[0].toUpperCase() + s.slice(1) : s;
/** Neue Messwerte ohne Dubletten einsortieren */
function merged(list, items, limit = 40000, key = x => x.t ?? x.start) {
  if (!items.length) return list;
  const seen = new Set(list.map(key)), out = list.slice();
  for (const i of items) { const k = key(i); if (!seen.has(k)) { seen.add(k); out.push(i); } }
  out.sort((a, b) => key(a) - key(b));
  return out.length > limit ? out.slice(-limit) : out;
}
function download(name, text, type = 'text/plain') {
  const u = URL.createObjectURL(text instanceof Blob ? text : new Blob([text], { type }));
  const a = h('a', { href: u, download: name }); document.body.append(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(u), 5000);
}
/** Teilen über das Teilen-Menü, sonst herunterladen */
async function shareFile(name, text, type) {
  const f = new File([text], name, { type });
  if (matchMedia('(pointer:coarse)').matches && navigator.canShare && navigator.canShare({ files: [f] })) { try { await navigator.share({ files: [f], title: name }); return; } catch (e) { if (e.name === 'AbortError') return; } }
  download(name, text, type);
}

// ------------------------------------------------------------ Hinweise
let _toastT;
/** Kurze Meldung; mit `back` 7 Sekunden lang und mit „Rückgängig“ */
function toast(s, ms = 2600, back = null) {
  const t = $('#toast'); if (!t) return; const off = () => { clearTimeout(_toastT); t.classList.remove('on'); t.querySelector('button')?.remove(); };
  t.replaceChildren(h('span', s)); if (back) t.append(h('button', { onclick: () => { off(); back(); }, type: 'button' }, 'Rückgängig')); t.classList.add('on'); clearTimeout(_toastT); _toastT = setTimeout(off, back ? 7000 : ms);
}
/** Kleine Einträge verschwinden sofort und lassen sich zurückholen. Vor größeren Sachen fragt `ask`. */
const undoable = (s, back) => toast(s, 0, back);
const Notes = {
  s: pref('notes', { highHR: true, highHRLimit: 130, lowBattery: true, sleepReport: true, stepGoal: true, disconnect: false, restAlert: true, restHigh: 100, restLow: 40, system: false, nudge: true, nudgeMinute: 1110 }),
  last: {},
  /** Meldung in der App, auf Wunsch zusätzlich vom Browser. open: Seite, die ein Tipp öffnet, pic: Bild dazu als Zeichenfläche */
  post(title, body, id, gap = 0, { open, pic } = {}) {
    const now = Date.now(); if (gap && this.last[id] && now - this.last[id] < gap) return; this.last[id] = now;
    const go = () => { if (open) Router.open(open); }, el = h('button.note', { class: pic ? 'pic' : '', onclick: () => { el.remove(); go(); } }, pic, h('b', title), h('span', body));
    $('#notes')?.append(el); setTimeout(() => el.classList.add('on'), 20); setTimeout(() => { el.classList.remove('on'); setTimeout(() => el.remove(), 400); }, 7000);
    if (this.s.peek().system && 'Notification' in window && Notification.permission === 'granted') {
      const o = { body, tag: id, icon: pic ? pic.toDataURL() : 'icons/icon-192.png', data: { open } };
      navigator.serviceWorker?.getRegistration().then(r => { if (r) return r.showNotification(title, o); const n = new Notification(title, o); n.onclick = () => { focus(); n.close(); go(); }; }).catch(() => { });
    }
  },
  once(title, body, id) { const k = 'day.' + id, d = Store.load('p.days', {}); if (d[k] === Day.key(Date.now())) return; d[k] = Day.key(Date.now()); Store.save(d, 'p.days'); this.post(title, body, id); },
};
/** Erinnerungen, solange die App offen ist */
const Timers = { m: {}, at(id, t, f) { this.cancel(id); const w = t - Date.now(); if (w > 0 && w < 2 ** 31) this.m[id] = setTimeout(f, w); }, cancel(id) { clearTimeout(this.m[id]); delete this.m[id]; } };
function say(text) {
  if (!('speechSynthesis' in window)) return;
  try { const u = new SpeechSynthesisUtterance(text); u.lang = 'de-DE'; const v = speechSynthesis.getVoices().find(v => v.lang.startsWith('de')); if (v) u.voice = v; speechSynthesis.speak(u); } catch { }
}
/** Bildschirm anlassen (Training, Atmen) */
const Wake = {
  n: 0, lock: null,
  async on() { this.n++; this.get(); }, off() { this.n = Math.max(0, this.n - 1); if (!this.n && this.lock) { this.lock.release().catch(() => { }); this.lock = null; } },
  async get() { if (!this.n || this.lock || !navigator.wakeLock || document.hidden) return; try { this.lock = await navigator.wakeLock.request('screen'); this.lock.addEventListener('release', () => { this.lock = null; }); if (!this.n) { this.lock.release(); } } catch { } },
};
document.addEventListener('visibilitychange', () => Wake.get());

// ------------------------------------------------------------ Aussehen
const HEARTS = {
  MECH: { label: 'Mech', c: '#9DFF1A', c2: '#D8FF8A', a2: '#FF2BD6', tint: '#9DFF1A', dark: '#30D158', light: '#248A3D', lvl: 1 },
  CIRCUIT: { label: 'Circuit', c: '#FF2A3A', c2: '#FF9AA5', a2: '#FFB23D', tint: '#FF2A3A', dark: '#FF4245', light: '#D70015', lvl: 1 },
  REAL: { label: 'Echt', c: '#FF4D5E', c2: '#FFB0B8', a2: '#FF8A3D', tint: '#B40A1E', dark: '#FF375F', light: '#D30F45', lvl: 1 },
  SHATTER: { label: 'Splitter', c: '#FF6A2A', c2: '#FFC39A', a2: '#FF2A3A', tint: '#FF5A1E', dark: '#FF9230', light: '#C93400', lvl: 12 },
  HOLO: { label: 'Holo', c: '#29D9FF', c2: '#9CF0FF', a2: '#FF2E7A', tint: '#29D9FF', dark: '#2E9BFF', light: '#0071E3', lvl: 3 },
  NEON: { label: 'Cyber', c: '#19FFD1', c2: '#A8FFF0', a2: '#FF2BD6', tint: '#FF2BD6', dark: '#00DAC3', light: '#0C817B', lvl: 8 },
  GRID: { label: 'Gitter', c: '#29D9FF', c2: '#9CF0FF', a2: '#FFB23D', tint: '#29D9FF', dark: '#3CD3FE', light: '#0071A4', lvl: 5 },
  CLASSIC: { label: 'Klassik', c: '#FF5C7A', c2: '#FFC2CF', a2: '#FFD23D', tint: '#FF3C64', dark: '#FF375F', light: '#D30F45', lvl: 1 },
};
const DESIGNS = {
  CYBER: ['Cyber', 'Leuchtendes HUD mit Gitter und Ecken'], GLAS: ['Glas', 'Wie das neue iOS: klares Glas, ruhige Karten'],
  WARM: ['Warm', 'Warmer Abendhimmel, runde Symbole'], DUNKEL: ['Schlicht dunkel', 'Reines Schwarz wie im iOS-Dunkelmodus'], HELL: ['Schlicht hell', 'Hell und klar wie im iOS-Hellmodus'],
};
const Look = { design: pref('design', 'GLAS'), heart: pref('heart', 'CLASSIC'), big: pref('bigText', false), contrast: pref('contrast', false) };
const rgb = x => [1, 3, 5].map(i => parseInt(x.slice(i, i + 2), 16));
const rgba = (x, a) => `rgba(${rgb(x).join(',')},${a})`;
const mix = (x, y, a) => { const p = rgb(x), q = rgb(y); return '#' + p.map((v, i) => p2x(Math.round(v * a + q[i] * (1 - a)))).join(''); };
const p2x = v => v.toString(16).padStart(2, '0');
const lum = x => { const [r, g, b] = rgb(x).map(v => { v /= 255; return v <= .03928 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4; }); return .2126 * r + .7152 * g + .0722 * b; };
function palette() {
  const d = Look.design(), s = HEARTS[Look.heart()] || HEARTS.CLASSIC, cy = d === 'CYBER', warm = d === 'WARM', light = d === 'HELL';
  const accent = warm ? '#F08A24' : cy ? s.c : light ? s.light : s.dark;
  return { d, cy, warm, light, accent, accent2: warm ? '#FFC27A' : cy ? s.c2 : accent, hot: warm ? '#E0603A' : s.a2, on: cy ? '#001018' : lum(accent) > .5 ? '#0B0B0F' : '#FFFFFF', tint: warm ? '#8A5A44' : s.tint };
}
const cssv = n => getComputedStyle(document.documentElement).getPropertyValue(n).trim();
const ZONE_COLORS = ['#7FA6BD', '#29D9FF', '#3DFFA2', '#FFB23D', '#FF2E4D'];
const ZONE_NAMES = ['Aufwärmen', 'Fettverbrennung', 'Ausdauer', 'Schwelle', 'Maximum'];

// ------------------------------------------------------------ Bausteine
const Btn = (text, onclick, o = {}) => h('button.btn', { class: (o.icon ? 'ib ' : '') + (o.filled ? 'filled ' : '') + (o.active ? 'active ' : '') + (o.cls || ''), onclick, disabled: o.disabled, style: o.style, 'aria-label': o.aria, type: 'button' }, o.icon ? icon(o.icon, 20) : null, text);
const Row = (...k) => h('div.row', ...k);
const Panel = (...k) => h('section.panel', ...k);
const Card = (props, ...k) => h('section.panel', props, ...k);
const Sect = t => h('h2.sect', t);
const L2 = t => h('div.l2', t);
const P = (t, cls = '') => h('p.body', { class: cls }, t);
const Big = (v, u, size = 26) => h('div.big', h('b', { style: { fontSize: `calc(${size}px * var(--fs))` } }, v), u ? h('span', u) : null);
function Switch(text, val, onchange, o = {}) {
  const b = h('button.switch', { role: 'switch', 'aria-checked': String(!!val), 'aria-label': text, disabled: o.disabled, type: 'button', onclick: () => { const n = b.getAttribute('aria-checked') !== 'true'; b.setAttribute('aria-checked', String(n)); onchange(n); } }, h('i'));
  return h('label.swrow', { class: o.disabled ? 'off' : '' }, h('span', text), b);
}
function Stepper(label, value, unit, onchange, { min = 0, max = 999, step = 1, fmt } = {}) {
  let v = value; const out = h('b'); const show = () => out.textContent = (fmt ? fmt(v) : nf(v, step % 1 ? 1 : 0)) + (unit ? ' ' + unit : '');
  const go = d => { v = clamp(+(v + d * step).toFixed(3), min, max); show(); onchange(v); }; show();
  return h('div.stepper', h('span', label), h('div.stepc', h('button', { onclick: () => go(-1), 'aria-label': label + ' weniger', type: 'button' }, '−'), out, h('button', { onclick: () => go(1), 'aria-label': label + ' mehr', type: 'button' }, '+')));
}
function Field(placeholder, o = {}) {
  const i = h(o.area ? 'textarea.field' : 'input.field', { placeholder, 'aria-label': o.label || placeholder, type: o.area ? null : o.type || 'text', inputmode: o.num ? 'decimal' : null, value: o.value ?? '', autocomplete: o.auto || 'off', maxlength: o.max, rows: o.area ? 3 : null, min: o.min, max: o.maxv,
    oninput: e => o.oninput?.(e.target.value), onkeydown: e => { if (e.key === 'Enter' && o.ondone && !o.area) { e.preventDefault(); o.ondone(i.value); } } });
  return i;
}
const Bar = (f, color, o = {}) => h('div.bar', { class: o.cls || '', style: o.h ? { height: o.h + 'px' } : null }, h('i', { style: { width: clamp((f || 0) * 100, 0, 100) + '%', background: o.over && f > 1 ? 'var(--red)' : color || 'var(--accent)' } }));
const Tile = (t, v, u, f, live, look) => Card({ class: 'tile' }, h('div.tileh', look ? IconChip(look[0], look[1], 26) : null, L2(t), h('i.sp'), live ? h('i.dot') : null), Big(v, u), Bar(f, look && hue(look[1])));
const Chips = (list, cur, pick) => h('div.chips', list.map(([k, l]) => Btn(l, () => pick(k), { active: k === cur })));
const Empty = t => h('p.empty', t);
/** Auswahl mit Knöpfen, die ihren Zustand selbst merkt */
function Seg(list, s) { return dyn(() => Chips(list, s(), k => s(k))); }

/** Zeichenfläche in Gerätepixeln, zeichnet bei Größen- und Farbwechsel neu */
function Canvas(height, draw, cls = '') {
  const c = h('canvas.cv', { class: cls, style: { height: typeof height === 'number' ? height + 'px' : height } });
  const go = () => { const w = c.clientWidth, hh = c.clientHeight; if (!w || !hh) return; const r = Math.min(3, devicePixelRatio || 1); c.width = w * r; c.height = hh * r; const g = c.getContext('2d'); g.scale(r, r); draw(g, w, hh); };
  const ro = new ResizeObserver(go); ro.observe(c); onOff(() => ro.disconnect()); c.redraw = go;
  return c;
}
function LineChart(vals, height = 90, o = {}) {
  return Canvas(height, (g, w, hh) => {
    if (vals.length < 2) return; const lo = Math.min(...vals) - (o.pad ?? 5), hi = Math.max(...vals) + (o.pad ?? 5), acc = o.color || cssv('--accent');
    const xy = vals.map((v, i) => [w * i / (vals.length - 1), 2 + (hh - 4) * (1 - (v - lo) / Math.max(.1, hi - lo))]);
    const l = () => { g.beginPath(); xy.forEach(([x, y], i) => i ? g.lineTo(x, y) : g.moveTo(x, y)); };
    const gr = g.createLinearGradient(0, 0, 0, hh); gr.addColorStop(0, rgba(acc, .35)); gr.addColorStop(1, rgba(acc, 0));
    l(); g.lineTo(w, hh); g.lineTo(0, hh); g.fillStyle = gr; g.fill(); l(); g.strokeStyle = acc; g.lineWidth = 2.5; g.lineJoin = g.lineCap = 'round'; g.stroke();
  }, 'chart');
}
function BarChart(vals, labels, goal, o = {}) {
  const cy = techy(), mx = Math.max(...vals, goal || 0, 1) * (cy ? 1 : 1.06), f = o.fmt || (v => nf(v)), soft = v => !cy && goal && v < goal;
  return h('div.barchart', { style: { '--c': hue(o.color || 'var(--accent)'), '--l': lighter(o.color || 'var(--accent)') } }, h('div.bars', { style: { height: (o.h || 110) + 'px' } }, goal ? h('u', { style: { bottom: goal / mx * 100 + '%' } }) : null,
    vals.map((v, i) => h('i', { title: `${labels[i] || ''} ${f(v)}`.trim(), style: { height: Math.max(v > 0 ? 1.5 : 0, v / mx * 100) + '%', background: cy && goal && v >= goal ? 'var(--green)' : null, opacity: i < vals.length - 1 && (o.last || soft(v)) ? .5 : 1 } }))),
    labels.length ? h('div.blabels', labels.map(l => h('span', l))) : null);
}
const STAGES = { DEEP: ['Tief', '#5B3CFF', 3], LIGHT: ['Leicht', null, 2], REM: ['REM', '#FF2BD6', 1], AWAKE: ['Wach', '#FF9F0A', 0] };
const stageColor = s => STAGES[s][1] || cssv('--accent');
function Hypno(seg, height = 90) {
  return Canvas(height, (g, w, hh) => {
    if (!seg.length) return; const st = seg[0].start, en = seg.at(-1).end; if (en <= st) return;
    seg.forEach(s => { const x = (s.start - st) / (en - st) * w, ww = Math.max(1, (s.end - s.start) / (en - st) * w), y = STAGES[s.stage][2] * hh / 4 + 1; g.fillStyle = stageColor(s.stage); g.beginPath(); g.roundRect(x, y, ww, hh / 4 - 2, Math.min(5, ww / 2)); g.fill(); });
  });
}
/** Fenster kurz ausblenden und dann entfernen */
const leave = el => { if (matchMedia('(prefers-reduced-motion:reduce)').matches) return el.remove(); el.inert = true; el.classList.add('out'); setTimeout(() => el.remove(), 170); };
/** Dialog; body(schließen) liefert den Inhalt */
function dialog(title, body, o = {}) {
  let off; const back = document.activeElement;
  const close = () => { if (!Dialogs.has(close)) return; off(); leave(wrap); removeEventListener('keydown', key, true); Dialogs.delete(close); back?.focus?.(); };
  const key = e => { if (e.key === 'Escape') { e.stopPropagation(); close(); } };
  const wrap = h('div.modal', { class: o.sheet ? 'sheet' : '', onclick: e => { if (e.target === wrap) close(); } }); let n;
  [n, off] = scope(() => h('div.dlg', { role: 'dialog', 'aria-modal': 'true', 'aria-label': title, tabindex: '-1' }, h('div.dlgh', h('h3', title), RoundBtn('close', 'Schließen', close)), body(close)));
  wrap.append(n); $('#layers').append(wrap); addEventListener('keydown', key, true); Dialogs.add(close); n.focus({ preventScroll: true }); return close;
}
const Dialogs = new Set();
/** Rückfrage; löst mit true oder false auf */
const ask = (title, text, yes = 'Ja', o = {}) => new Promise(r => { let done = false; const c = dialog(title, close => { onOff(() => { if (!done) r(false); }); return [text ? P(text) : null, Btn(yes, () => { done = true; r(true); close(); }, { filled: true, cls: o.danger ? 'danger' : '' }), Btn(o.no || 'Abbrechen', () => close())]; }); void c; });
const RoundBtn = (ic, label, onclick, size = 20) => h('button.round.glass', { onclick, 'aria-label': label, title: label, type: 'button' }, icon(ic, size));
const Pill = (t, onclick, o = {}) => h('button.pill', { class: (o.filled ? 'filled' : 'glass') + ' ' + (o.cls || ''), onclick, type: 'button' }, t);
const AddBtn = (what, onclick) => h('button.addbtn', { onclick, 'aria-label': what + ' hinzufügen', type: 'button' }, icon('add', 24));
/** Bild auswählen oder aufnehmen */
function pickFiles(accept, o = {}) { return new Promise(r => { const i = h('input', { type: 'file', accept, multiple: o.multiple, capture: o.camera ? 'environment' : null, style: 'display:none' }); i.onchange = () => { r([...i.files]); i.remove(); }; i.oncancel = () => { r([]); i.remove(); }; document.body.append(i); i.click(); }); }
async function loadImage(file) { try { return await createImageBitmap(file, { imageOrientation: 'from-image' }); } catch { const u = URL.createObjectURL(file); try { const im = new Image(); im.src = u; await im.decode(); return im; } finally { setTimeout(() => URL.revokeObjectURL(u), 1000); } } }
/** Verkleinertes JPEG als Base64 (ohne Metadaten wie den Aufnahmeort) */
async function jpegBase64(file, max = 1024, q = .8) { const b = await loadImage(file), s = Math.min(1, max / Math.max(b.width, b.height)), c = h('canvas'); c.width = Math.round(b.width * s); c.height = Math.round(b.height * s); c.getContext('2d').drawImage(b, 0, 0, c.width, c.height); return c.toDataURL('image/jpeg', q).split(',')[1]; }
