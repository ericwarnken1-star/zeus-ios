/* Menü „Mehr“: Scheibe zum Drehen mit einer Karte je Bereich, oder dieselben Karten als Liste */
'use strict';
const AREAS = [
  ['Mein Tag', 'Mein Tag', 'TAGESFORM', 'TAGESFORM', ['WOCHE', 'STATISTIK', 'BERICHT', 'LEVEL']], ['Training', 'Training', 'F_TRAINING', 'TRAINING', ['GPS', 'KIPLAN', 'NACHTRAGEN', 'KRAFT', 'PLAN', 'GERAETE', 'ROUTEN', 'ENTDECKEN']],
  ['Ernährung', 'Essen', 'ERNAEHRUNG', 'ERNAEHRUNG', ['ESSENSPLAN', 'EINKAUF', 'ANGEBOTE', 'VORRAT', 'ESSEN', 'ESSEN_SPRACHE', 'FOTO_ESSEN', 'WASSER', 'ZIELE']], ['Uhr & Live-Werte', 'Uhr', 'UHR', 'UHR', ['LIVE', 'WAAGEN', 'ANLEITUNG']],
  ['Wohlbefinden', 'Wohl', 'F_WOHL', 'F_WOHL', ['WERTE', 'BLUTDRUCK', 'STIMMUNG', 'ZYKLUS', 'MEDIS', 'ATMEN', 'BUDDY']], ['Coach', 'Coach', 'COACH', 'COACH', ['KIPLAN', 'FOTO_ESSEN', 'BERICHT']],
  ['Freunde', 'Freunde', 'F_FREUNDE', 'FREUNDE', ['ROUTEN', 'KONTO', 'WUSEL']], ['Einstellungen', 'Einstellungen', 'EINSTELLUNGEN', 'EINSTELLUNGEN', ['AUSSEHEN', 'KONTO', 'UMZUG', 'IMPORT', 'ANLEITUNG', 'PRO', 'RECHT']],
].map(([title, short, face, open, items], i) => ({ i, title, short, face, open, items, color: DEST[face].color }));
const Menu = { list: pref('menuList', false), pos: 0 };
const STEP = 36, HUB = 540, RIM = 214, UNDER = 84;
const wrapN = i => ((i % AREAS.length) + AREAS.length) % AREAS.length, near = x => { const n = AREAS.length, d = ((x % n) + n) % n; return d > n / 2 ? d - n : d; };
const perDay = (l, t, v) => { const o = Array(7).fill(0), d0 = Day.today(); l.forEach(x => { const d = Day.between(t(x), d0); if (d >= 0 && d < 7) o[6 - d] += v(x); }); return o; };
/** Werte einer Karte: Zahl, Einheit, Zeile darunter, Anteil, Verlauf, Woche */
function areaValue(i) {
  const now = Date.now(), live = Watch.live(), g = Food.goals();
  if (i === 0) { const s = Recovery.scores(), w = stepsWeek(), n = stepsToday(); return { v: nf(n), u: `von ${nf(g.steps)} Schritten`, s: [Pro.active() && s.readiness != null ? 'Tagesform ' + s.readiness : null, s.sleepHours ? `Schlaf ${nf(s.sleepHours, 1)} Std.` : null].filter(Boolean).join(' · '), f: (n || 0) / Math.max(1, g.steps), w }; }
  if (i === 1) { const l = Workouts.list(), k = l.filter(w => w.start > now - 7 * DAY), m = sum(k, durMin), n = Plans.visibleNext(); return { v: k.length, u: k.length === 1 ? 'Training in 7 Tagen' : 'Trainings in 7 Tagen', s: n ? 'Als Nächstes: ' + n.title : m ? `${Math.trunc(m / 60)} Std. ${m % 60} Min. insgesamt` : 'Tippen und loslegen', w: perDay(l, w => w.start, durMin) }; }
  if (i === 2) { const k = Food.totals(now).kcal, g = Tuning.goals(now); return { v: nf(Math.round(k)), u: `von ${nf(Math.round(g.kcal))} kcal`, s: `Wasser ${nf(Math.round(Food.ml(now)))} ml`, f: k / Math.max(1, g.kcal), w: perDay(Food.foods(), f => f.date, f => foodVal(f, 'kcal')) }; }
  if (i === 3) return Watch.on() ? { v: live.bpm ?? '--', u: 'BPM', s: [live.spo2 ? `SpO₂ ${live.spo2} %` : null, live.battery ? `Akku ${live.battery} %` : null].filter(Boolean).join(' · '), t: live.trace.slice(-60) } : { v: 'Uhr getrennt', s: 'Tippen zum Verbinden' };
  if (i === 4) { const e = Bp.list().at(-1); return e ? { v: `${e.sys}/${e.dia}`, u: 'mmHg', s: 'Blutdruck vom ' + dt(e.date, { day: 'numeric', month: 'long' }) } : { v: 'Wie geht’s dir?', s: 'Stimmung oder Blutdruck eintragen' }; }
  if (i === 5) return { v: 'Frag den Coach', s: 'Training, Schlaf und Ernährung' };
  if (i === 6) { const f = Cloud.friends(), n = f.filter(x => !x.pending).length, r = f.filter(x => x.pending && x.incoming).length; return Cloud.loggedIn() ? { v: n, u: n === 1 ? 'Freund' : 'Freunde', s: r ? `${r} offene Anfrage${r > 1 ? 'n' : ''}` : 'Feed, Duelle und Live' } : { v: 'Zusammen aktiv', s: 'Anmelden für Feed und Duelle' }; }
  return { v: DESIGNS[Look.design()][0], u: 'Design', s: Pro.active() ? 'DigiFit Pro ist aktiv' : 'Du nutzt DigiFit Free' };
}
function AreaCard(a, fill, open) {
  return [h('div.ach', h('i', { style: { background: a.color } }, icon(DEST[a.face].icon, 20)), h('b', a.title), icon('chevron_right', 22)),
    () => { const v = areaValue(a.i); return [h('div.acv', h('b', { class: String(v.v).length > 9 ? 'long' : '' }, v.v), v.u ? h('span', v.u) : null), v.s ? h('div.acs', v.s) : null, v.f != null ? Bar(v.f, a.color, { cls: 'soft' }) : null, v.t?.length > 1 ? LineChart(v.t, fill ? 84 : 70, { color: a.color }) : v.w && v.w.filter(x => x > 0).length > 1 ? h('div.week', v.w.map((x, i) => h('div', h('span', h('i', { style: { height: clamp(x / Math.max(1, ...v.w) * 100, 5, 100) + '%', background: a.color, opacity: i === 6 ? 1 : .5 } })), WD[Day.wd(Day.add(Day.today(), i - 6))]))) : null]; },
    h('i.sp'), h('div.aci', { class: fill ? 'three' : 'four' }, a.items.map(d => AppIcon(d, e => { e.stopPropagation(); open(d); }, { size: fill ? 44 : 50 })))];
}
function MenuTab() {
  const box = h('div.mbody'), room = sig(true), ro = new ResizeObserver(() => room(box.clientHeight === 0 || box.clientHeight - UNDER - RIM >= 284 * (Look.big.peek() ? 1.2 : 1))); ro.observe(box); onOff(() => ro.disconnect());
  effect(() => { const list = Menu.list() || !room(); untrack(() => box.replaceChildren(list ? h('div.mlist', Pro.active() ? null : ProBanner(), h('div.mcards', AREAS.map(a => h('section.acard.glass', { onclick: () => Router.open(a.open) }, AreaCard(a, false, d => Router.open(d))))), LegalLinks()) : Wheel())); });
  return h('div.menu', h('header.bt', h('h1', 'Mehr'), RoundBtn('search', 'Suche', () => SearchOverlay()), () => room() ? RoundBtn(Menu.list() ? 'dial' : 'view_list', Menu.list() ? 'Als Scheibe zeigen' : 'Als Liste zeigen', () => Menu.list(!Menu.list.peek())) : null), box);
}
function Wheel() {
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches, wh = h('div.wheel', { tabindex: '0', role: 'group', 'aria-label': 'Bereiche, mit den Pfeiltasten drehen' }), disc = h('canvas.disc'); let W = 0, HH = 0, cardH = 340, cy = 0, hub = 0, q = 0, pos = Menu.pos, v = 0, target = null, id, front = -1;
  const cards = AREAS.map(a => h('section.acard.glass', { onclick: e => { if (wh.moved) return; a.i === wrapN(Math.round(pos)) ? Router.open(a.open) : bring(a.i); } }, AreaCard(a, true, d => a.i === wrapN(Math.round(pos)) ? Router.open(d) : bring(a.i)))), names = AREAS.map(a => h('button.wname', { onclick: () => { if (!wh.moved) bring(a.i); }, tabindex: '-1', 'aria-label': a.title + ' nach vorn drehen', type: 'button' }, icon(DEST[a.face].icon, 26), h('span', a.short)));
  const ptr = h('i.wptr'); wh.append(disc, ...names, ptr, ...cards);
  const layout = () => { W = wh.clientWidth; HH = wh.clientHeight; if (!W || !HH) return; const free = HH - UNDER - RIM; cardH = clamp(free, 284, 384); cy = Math.max(4, (free - cardH) / 2) + cardH / 2; hub = cy + HUB; q = HUB - cardH / 2 - 24; const r = Math.min(2, devicePixelRatio || 1); disc.width = W * r; disc.height = HH * r; cards.forEach(c => { c.style.height = cardH + 'px'; c.style.top = cy - cardH / 2 + 'px'; }); names.forEach(n => { n.style.top = hub - q + 'px'; n.style.transformOrigin = `50% ${q}px`; }); ptr.style.top = cy + cardH / 2 + 9 + 'px'; paint(); };
  const paint = () => {
    Menu.pos = pos; const f = wrapN(Math.round(pos)); if (f !== front) { if (front >= 0) navigator.vibrate?.(4); front = f; cards.forEach((c, i) => { c.inert = i !== f; c.classList.toggle('front', i === f); }); names.forEach((n, i) => n.classList.toggle('on', i === f)); }
    AREAS.forEach((a, i) => { const d = near(i - pos), r = d * STEP * Math.PI / 180, k = Math.min(1, Math.abs(d)), c = cards[i], n = names[i]; if (Math.abs(d) < 1.9) { c.style.display = ''; c.style.transform = `translate(${HUB * Math.sin(r)}px,${HUB * (1 - Math.cos(r))}px) rotate(${d * STEP}deg) scale(${1 - .2 * k})`; c.style.opacity = 1 - .45 * k; c.style.zIndex = Math.round(10 - Math.abs(d) * 4); } else c.style.display = 'none'; if (Math.abs(d) < 2.4) { n.style.display = ''; n.style.transform = `rotate(${d * STEP}deg)`; n.style.opacity = .62 + .38 * (1 - k); } else n.style.display = 'none'; });
    draw();
  };
  const draw = () => {
    const g = disc.getContext('2d'), r = disc.width / W, light = Look.design.peek() === 'HELL', ink = light ? '#15171A' : '#FFFFFF', base = cssv('--glasstint'), cx = W / 2, T = Math.PI * 2; g.setTransform(r, 0, 0, r, 0, 0); g.clearRect(0, 0, W, HH); const circ = s => { g.beginPath(); g.arc(cx, hub, q, 0, T); g.fillStyle = s; g.fill(); }, rad = (st, x = cx, y = hub, R = q) => { const o = g.createRadialGradient(x, y, 0, x, y, R); st.forEach(([p, c]) => o.addColorStop(p, c)); return o; };
    circ(rad([[0, rgba(base, .94)], [.8, rgba(base, .9)], [1, rgba(base, .72)]])); const al = light ? .16 : .34, z = 'rgba(0,0,0,0)', sh = g.createConicGradient((-pos * STEP) * Math.PI / 180, cx, hub), cs = [null, '#78DCFF', '#BEA0FF', '#FFA0C8', null, null, '#FFD28C', '#8CFFD2', null, null, '#78C8FF', '#DCA0FF', null]; cs.forEach((c, i) => sh.addColorStop(i / 12, c ? rgba(c, al) : z)); circ(sh);
    circ(rad([[0, rgba(ink, 0)], [.74, rgba(ink, 0)], [.745, rgba(ink, .10)], [.88, rgba(ink, .02)], [.955, rgba(ink, .10)], [1, rgba(ink, .18)]])); const col = AREAS[front].color; circ(rad([[0, rgba(col, light ? .28 : .55)], [1, rgba(col, 0)]], cx, hub - q + 60, 170));
    const o = (-pos * STEP) % STEP; g.lineCap = 'round'; for (let a = -72; a <= 72; a += 3) { const big = a % STEP === 0, t = (a + o) * Math.PI / 180, s = Math.sin(t), c = Math.cos(t), r1 = q - 8, r2 = q - (big ? 20 : 15); g.beginPath(); g.moveTo(cx + s * r1, hub - c * r1); g.lineTo(cx + s * r2, hub - c * r2); g.strokeStyle = rgba(ink, big ? .95 : .45); g.lineWidth = big ? 2.2 : 1.2; g.stroke(); }
    const e = g.createLinearGradient(0, hub - q, 0, hub - q + 170); e.addColorStop(0, rgba(ink, light ? .25 : .85)); e.addColorStop(1, rgba(ink, .12)); g.beginPath(); g.arc(cx, hub, q, 0, T); g.strokeStyle = e; g.lineWidth = 1.4; g.stroke();
  };
  let last = 0; const step = ms => { const d = Math.min(.032, (ms - last) / 1000 || .016); last = ms; if (target == null) return; for (let i = 0; i < 4; i++) { const a = 130 * (target - pos) - 2 * .8 * Math.sqrt(130) * v; v += a * d / 4; pos += v * d / 4; } if (Math.abs(target - pos) < .001 && Math.abs(v) < .01) { pos = wrapN(target); target = null; v = 0; paint(); return; } paint(); id = requestAnimationFrame(step); };
  const turn = (n, vel = 0) => { cancelAnimationFrame(id); target = n; v = vel; if (calm) { pos = wrapN(n); target = null; return paint(); } last = performance.now(); id = requestAnimationFrame(step); }, by = n => turn(Math.round(target ?? pos) + n), bring = i => { const p = Math.round(pos); turn(p + near(i - p)); };
  // Der Finger zieht wie an einer echten Scheibe: gerechnet wird der Winkel um die Nabe
  const ang = e => { const b = wh.getBoundingClientRect(); return Math.atan2(e.clientX - b.left - W / 2, hub - (e.clientY - b.top)) * 180 / Math.PI; }; let a0, p0, tr = null;
  wh.addEventListener('pointerdown', e => { if (e.button) return; wh.moved = false; a0 = ang(e); p0 = pos; tr = { x: e.clientX, y: e.clientY, l: [[e.timeStamp, pos]] }; });
  const mv = e => { if (!tr) return; if (!wh.moved) { if (Math.hypot(e.clientX - tr.x, e.clientY - tr.y) < 7) return; wh.moved = true; cancelAnimationFrame(id); target = null; p0 = pos; a0 = ang(e); } pos = p0 - (ang(e) - a0) / STEP; tr.l.push([e.timeStamp, pos]); if (tr.l.length > 6) tr.l.shift(); paint(); };
  const up = e => { if (!tr) return; const l = tr.l; tr = null; if (!wh.moved) return; setTimeout(() => { wh.moved = false; }, 30); const a = l[0], b = l.at(-1), vel = e.timeStamp - b[0] < 80 && b[0] > a[0] ? clamp((b[1] - a[1]) / ((b[0] - a[0]) / 1000), -14, 14) : 0; let n = Math.round(pos + clamp(vel * .16, -3, 3)); const s = Math.round(p0); if (n === s && Math.abs(vel) > 1.1) n = s + Math.sign(vel); turn(n, vel); };
  addEventListener('pointermove', mv); addEventListener('pointerup', up); addEventListener('pointercancel', up); onOff(() => { removeEventListener('pointermove', mv); removeEventListener('pointerup', up); removeEventListener('pointercancel', up); cancelAnimationFrame(id); ro.disconnect(); });
  let wl = 0; wh.addEventListener('wheel', e => { e.preventDefault(); const d = Math.abs(e.deltaX) > Math.abs(e.deltaY) ? e.deltaX : e.deltaY; if (e.timeStamp - wl < 180 || Math.abs(d) < 8) return; wl = e.timeStamp; by(Math.sign(d)); }, { passive: false });
  wh.addEventListener('keydown', e => { if (e.key === 'ArrowRight') by(1); else if (e.key === 'ArrowLeft') by(-1); else if (e.key === 'Enter' && e.target === wh) Router.open(AREAS[wrapN(Math.round(pos))].open); });
  const ro = new ResizeObserver(layout); ro.observe(wh); return wh;
}
