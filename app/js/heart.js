/* 3D-Herz auf Canvas, schlägt im Takt des Pulses. Gleicher Aufbau wie in der Android-App, ohne Bibliothek. */
'use strict';
const HeartMesh = (() => { const n = 64, k = 18, p = []; const o = Array.from({ length: n }, (_, i) => { const a = i * 2 * Math.PI / n; return [1.6 * Math.sin(a) ** 3, (13 * Math.cos(a) - 5 * Math.cos(2 * a) - 2 * Math.cos(3 * a) - Math.cos(4 * a)) / 10 + .15]; }); for (let r = 0; r <= k; r++) { const f = -Math.PI / 2 + Math.PI * r / k, s = Math.sqrt(Math.max(0, Math.cos(f))), z = Math.sin(f) * .62; for (let i = 0; i < n; i++) p.push([o[i][0] * s, o[i][1] * s, z]); } return { n, k, p }; })();
// Grundfarbe, Eigenleuchten, Stärke, Glanz, Deckkraft, Gitter, Gitter-Deckkraft, Umriss, Umriss-Deckkraft
const HEART_MAT = {
  HOLO: ['#2A0418', '#FF0A6C', .4, .8, .78, '#29D9FF', .55, '#FF2E7A', .18], NEON: ['#000000', '#19FFD1', .25, .4, 1, '#19FFD1', 1, '#FF2BD6', .22], GRID: [null, '#000000', 0, 0, 0, '#29D9FF', 1, '#29D9FF', .08], CLASSIC: ['#FF1838', '#5A0010', 1, .6, 1, null, 0, null, 0],
  REAL: ['#4A0208', '#120002', 1, 1.1, 1, null, 0, null, 0], MECH: ['#1A1D1F', '#223300', 1, .95, 1, '#9DFF1A', .9, null, 0], CIRCUIT: ['#14030A', '#FF2A3A', .25, .6, 1, '#FF2A3A', 1, '#FFB23D', .1], SHATTER: ['#3A0508', '#FF3A10', .5, .4, 1, '#FF7A3A', .7, null, 0, true],
};
const beatScale = p => { const l = (a, b, x) => a + (b - a) * x; return p < .12 ? l(1, 1.12, 1 - (1 - p / .12) ** 2) : p < .3 ? l(1.12, .98, ((p - .12) / .18) ** 2) : p < .4 ? l(.98, 1.05, (p - .3) / .1) : l(1.05, 1, (p - .4) / .6); };
function drawHeart(g, w, hh, style, pal, t, scale, pulse, rings = true) {
  const cx = w / 2, cy = hh / 2, S = Math.min(w, hh), s = S / 400, unit = S * .235, TAU = Math.PI * 2; g.clearRect(0, 0, w, hh); g.lineCap = 'butt'; g.lineJoin = 'round';
  if (rings) {
    const ring = (r, lw, dash, a, deg) => { g.save(); g.translate(cx, cy); g.rotate(deg * Math.PI / 180); g.setLineDash(dash ? dash.map(x => x * s) : []); g.beginPath(); g.arc(0, 0, r * s, 0, TAU); g.strokeStyle = rgba(pal.accent, a); g.lineWidth = Math.max(.6, lw * s); g.stroke(); g.restore(); };
    ring(188, 1, null, .25, 0); ring(188, 3, [2, 10], .6, t * 9); ring(170, 2, [120, 40, 20, 40], .8, t * 15); ring(154, 6, [60, 180], .45, -t * 25.7); ring(146, 1, null, .4, 0);
    g.save(); g.translate(cx, cy); g.rotate(-t * Math.PI / 4); g.strokeStyle = rgba(pal.accent, .9); g.lineWidth = 2 * s; [3, 1].forEach(q => { g.beginPath(); g.arc(0, 0, 130 * s, q * Math.PI / 2, (q + 1) * Math.PI / 2); g.stroke(); }); g.restore();
    g.beginPath(); g.arc(cx, cy, (.7 + .55 * pulse) * 150 * s, 0, TAU); g.strokeStyle = rgba(pal.hot, clamp(.9 * (1 - pulse), 0, 1)); g.lineWidth = 2 * s; g.stroke();
  }
  const [base, em, ea, sp, al, wire, wa, ghost, ga, shards] = HEART_MAT[style], { n, k, p } = HeartMesh, ay = .5 * Math.sin(t * TAU / 8), cyA = Math.cos(ay), syA = Math.sin(ay), cxA = Math.cos(-.12), sxA = Math.sin(-.12), cam = 7.2;
  const gl = g.createRadialGradient(cx, cy, 0, cx, cy, unit * 2.4); gl.addColorStop(0, rgba(pal.accent, Math.min(1, .22 * scale))); gl.addColorStop(1, rgba(pal.accent, 0)); g.fillStyle = gl; g.fillRect(cx - unit * 2.4, cy - unit * 2.4, unit * 4.8, unit * 4.8);
  const X = drawHeart.X ??= new Float32Array(p.length), Y = drawHeart.Y ??= new Float32Array(p.length), Z = drawHeart.Z ??= new Float32Array(p.length);
  p.forEach((v, i) => { const x0 = v[0] * scale, y0 = v[1] * scale, z0 = v[2] * scale, x1 = x0 * cyA + z0 * syA, z1 = -x0 * syA + z0 * cyA, z2 = y0 * sxA + z1 * cxA, f = cam / (cam - z2); X[i] = cx + x1 * f * unit; Y[i] = cy - (y0 * cxA - z1 * sxA) * f * unit; Z[i] = z2; });
  if (base) {
    const B = rgb(base).map(v => v / 255), E = rgb(em).map(v => v / 255), F = [], cc = [.16, .85, 1], pp = [1, .1, .55], hl = Math.hypot(.38, .5, 1.78);
    for (let r = 0; r < k; r++) for (let i = 0; i < n; i++) {
      const j = (i + 1) % n, a = r * n + i, b = r * n + j, c = a + n - i + j, d = a + n, z = (Z[a] + Z[c]) / 2; if (z < -.05 && al >= 1) continue;
      const ux = X[c] - X[a], uy = Y[c] - Y[a], uz = (Z[c] - Z[a]) * unit, vx = X[d] - X[b], vy = Y[d] - Y[b], vz = (Z[d] - Z[b]) * unit; let nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx; const len = Math.hypot(nx, ny, nz); if (len < 1e-6) continue; nx /= len; ny /= -len; nz /= len; if (nz < 0) { nx = -nx; ny = -ny; nz = -nz; }
      const lam = Math.max(0, nx * .38 + ny * .5 + nz * .78), cl = Math.max(0, -nx * .8 + ny * .4 + nz * .3), pl = Math.max(0, nx * .4 - ny * .6 + nz * .6), spec = sp * .8 * Math.max(0, (nx * .38 + ny * .5 + nz * 1.78) / hl) ** 48;
      F.push([z, a, b, c, d, `rgba(${[0, 1, 2].map(q => Math.trunc(Math.min(1, E[q] * ea * .8 + B[q] * (.22 + 1.25 * lam) + cc[q] * cl * .12 + pp[q] * pl * .1 + spec) * 255)).join(',')},${al})`]);
    }
    F.sort((a, b) => a[0] - b[0]); g.lineWidth = .9; for (const f of F) { g.beginPath(); g.moveTo(X[f[1]], Y[f[1]]); g.lineTo(X[f[2]], Y[f[2]]); g.lineTo(X[f[3]], Y[f[3]]); g.lineTo(X[f[4]], Y[f[4]]); g.closePath(); g.fillStyle = f[5]; g.fill(); if (al >= 1) { g.strokeStyle = f[5]; g.stroke(); } }
  }
  if (wire) { g.lineWidth = Math.max(.5, Math.min(1.2, S / 220)); const L = [[], []], sg = (a, b) => { const fr = (Z[a] + Z[b]) / 2 > -.05 || !base; if (!fr && al >= 1) return; L[fr ? 0 : 1].push(a, b); }; for (let r = 1; r < k; r += 2) for (let i = 0; i < n; i++) sg(r * n + i, r * n + (i + 1) % n); for (let i = 0; i < n; i += 4) for (let r = 0; r < k; r++) sg(r * n + i, (r + 1) * n + i); L.forEach((l, q) => { g.beginPath(); for (let i = 0; i < l.length; i += 2) { g.moveTo(X[l[i]], Y[l[i]]); g.lineTo(X[l[i + 1]], Y[l[i + 1]]); } g.strokeStyle = rgba(wire, wa * (q ? .25 : 1)); g.stroke(); }); }
  if (ghost) { const m = k / 2 * n; g.beginPath(); for (let i = 0; i <= n; i++) { const q = m + i % n, x = cx + (X[q] - cx) * 1.06, y = cy + (Y[q] - cy) * 1.06; i ? g.lineTo(x, y) : g.moveTo(x, y); } [[10, .25], [5, .5], [2, 1]].forEach(([lw, a]) => { g.lineWidth = lw * Math.min(1, S / 260); g.strokeStyle = rgba(ghost, Math.min(1, ga * 3 * a)); g.stroke(); }); }
  if (shards) for (let i = 0; i < 18; i++) { const a = i / 18 * TAU, sx = Math.cos(a) * 2.1, sy = Math.sin(a * 1.7) * 1.4, sz = Math.sin(a) * .8, x1 = sx * cyA + sz * syA, f = cam / (cam + sx * syA - sz * cyA), px = cx + x1 * f * unit, py = cy - sy * f * unit, rot = t * (.5 + i * 37 % 10 / 10) * 2 + i, r = .11 * unit * f; g.beginPath(); for (let j = 0; j < 3; j++) { const q = rot + j * 2.094; g.lineTo(px + Math.cos(q) * r * (j ? 1 : 1.4), py + Math.sin(q) * r); } g.closePath(); g.fillStyle = i % 2 ? '#8A1206' : '#FF2A10'; g.fill(); }
}
/** Lebendes Herz; hält an, wenn es nicht zu sehen ist, und respektiert „Bewegung reduzieren“ */
function HeartView(o = {}) {
  const c = h('canvas.heart', { 'aria-hidden': 'true' }), calm = matchMedia('(prefers-reduced-motion: reduce)').matches; let id, last = 0, ph = 0, pulse = 1, vis = true, dead = false;
  const pal = () => { const s = o.style; if (!s) return untrack(palette); const q = HEARTS[s]; return { accent: q.c, hot: q.a2 }; };
  const paint = ms => { const w = c.clientWidth, hh = c.clientHeight; if (!w || !hh) return; const r = Math.min(2, devicePixelRatio || 1); if (c.width !== Math.round(w * r) || c.height !== Math.round(hh * r)) { c.width = Math.round(w * r); c.height = Math.round(hh * r); } const g = c.getContext('2d'), t = ms / 1000, d = last ? clamp(t - last, 0, .1) : 0; last = t; const b = clamp((o.still ? null : Watch.live.peek().bpm) || 60, 40, 200), n = ph + d * b / 60; if (n >= 1) pulse = 0; ph = n % 1; pulse = Math.min(1, pulse + d * 1.6); g.setTransform(r, 0, 0, r, 0, 0); drawHeart(g, w, hh, o.style || Look.heart.peek(), pal(), calm || o.still ? 1.2 : t, calm || o.still ? 1 : beatScale(ph), calm ? 1 : pulse, o.rings !== false); };
  const loop = ms => { if (dead) return; if (vis && !document.hidden) paint(ms); id = requestAnimationFrame(loop); }, io = new IntersectionObserver(e => { vis = e[0].isIntersecting; if (vis && (calm || o.still)) paint(0); }); io.observe(c);
  if (calm || o.still) { const ro = new ResizeObserver(() => paint(0)); ro.observe(c); onOff(() => ro.disconnect()); } else id = requestAnimationFrame(loop);
  onOff(() => { dead = true; cancelAnimationFrame(id); io.disconnect(); }); return c;
}
