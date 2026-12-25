/* Uhr per Web-Bluetooth: FitCloud-Uhren (Zeus 2.0 u. a.), Standard-Pulsgurte, Waagen, Vorführwerte */
'use strict';
const FC = {
  SERVICE: '000001ff-3c17-d293-8e48-14fe2e4da212', SETTINGS: 2, AUTH: 3, SYNC: 5,
  crc(b) { let c = 0; for (const x of b) { c ^= x; for (let i = 0; i < 8; i++) c = c & 1 ? c >>> 1 ^ 0xA001 : c >>> 1; } return c & 0xFFFF; },
  encode(cmd, key, d, seq) { const p = [cmd, 0, key, d.length >> 8 & 255, d.length & 255, ...d], c = this.crc(p); return Uint8Array.from([0xAB, 0, p.length >> 8, p.length & 255, c >> 8, c & 255, seq >> 8, seq & 255, ...p]); },
  ack: (seq, err) => Uint8Array.from([0xAB, 0x10 | (err ? 0x20 : 0), 0, 0, 0, 0, seq >> 8, seq & 255]),
  be: (b, i) => b[i] << 8 | b[i + 1], u32: (b, i) => i + 3 >= b.length ? 0 : ((b[i] << 24 | b[i + 1] << 16 | b[i + 2] << 8 | b[i + 3]) >>> 0), be16: v => [v >> 8 & 255, v & 255],
  pack(t) { const d = new Date(t), y = d.getFullYear() - 2000, m = d.getMonth() + 1, a = d.getDate(), x = d.getHours(), i = d.getMinutes(); return [y << 2 | m >> 2, m << 6 | a << 1 | x >> 4, x << 4 | i >> 2, i << 6 | d.getSeconds()].map(v => v & 255); },
  minuteTs(b, o) { const y = 2000 + ((b[o] & 0x7E) >> 1), m = (b[o] & 1) << 3 | b[o + 1] >> 5 & 7, q = this.be(b, o + 2); return +new Date(y, Math.max(1, m) - 1, Math.max(1, b[o + 1] & 0x1F), Math.trunc(q / 60), q % 60); },
  secondTs(b, o) { return +new Date(2000 + ((b[o] & 0xFC) >> 2), Math.max(1, (b[o] & 3) << 2 | (b[o + 1] & 0xC0) >> 6) - 1, Math.max(1, (b[o + 1] & 0x3E) >> 1), (b[o + 1] & 1) << 4 | b[o + 2] >> 4, (b[o + 2] & 15) << 2 | b[o + 3] >> 6, b[o + 3] & 0x3F); },
  alarmsIn(d) { const r = []; let o = 0; while (o < d.length) { const l = d[o]; if (l < 5 || o + 1 + l > d.length) break; r.push({ hour: (d[o + 2] & 1) << 4 | d[o + 3] >> 4, minute: (d[o + 3] & 15) << 2 | d[o + 4] >> 6, enabled: !!(d[o + 5] & 0x80), repeatMask: d[o + 5] & 0x7F, id: uuid() }); o += 1 + l; } return r; },
  alarmsOut(l) { return l.slice(0, 8).flatMap((a, p) => { let y = 0, m = 0, d = 0; if (!a.repeatMask) { let t = Day.at(Day.today(), a.hour, a.minute); if (t <= Date.now()) t = Day.at(Day.add(Day.today(), 1), a.hour, a.minute); const w = new Date(t); y = w.getFullYear() - 2000; m = w.getMonth() + 1; d = w.getDate(); } return [5, y << 2 | m >> 2, m << 6 | d << 1 | a.hour >> 4, a.hour << 4 | a.minute >> 2, a.minute << 6 | p << 3, (a.enabled ? 0x80 : 0) | a.repeatMask].map(v => v & 255); }); },
  NEG: new Set([18, 23, 256, 294, 582, 592, 593, 597, 602, 604]),
  feat(f, i) { let b = false; if (i) { const fd = (o, x) => { const k = o - Math.trunc(x / 8); return k >= 0 && k < i.length && !!(i[k] & 1 << x % 8); }; if (f < 256) b = f <= 31 && fd(9, f); else if (f < 512) b = f - 256 <= 47 && fd(37, f - 256); else if (i.length >= 40) { const x = f - 512, k = x >> 3; b = k < i[38] && 39 + k < i.length && !!(i[39 + k] & 1 << x % 8); } } return this.NEG.has(f) ? !b : b; },
  blocks(b, type, size, fn) { let o = 0; while (o + 8 <= b.length) { const n = this.be(b, o), base = this.minuteTs(b, o + 2), iv = this.be(b, o + 6), st = type === 16 || type === 7 ? iv / 1000 : iv * 60; o += 8; for (let i = 0; i < n; i++) { if (o + size > b.length) return; fn(base + Math.trunc(i * st * 1000), o, st); o += size; } } },
  history(type, b, info, hd) {
    const F = f => this.feat(f, info), smp = (size, sec) => { const p = []; this.blocks(b, type, size, (t, o) => { const v = b[o + size - 1]; if (v > 0) p.push({ t: sec ? this.secondTs(b, o) : t, v }); }); return p; };
    const put = (k, l) => [{ ...hd, [k]: merged(hd[k], l) }, l.length];
    if (type === 1) { const ext = F(259), size = ext ? F(539) ? 8 : 6 : 2, p = []; this.blocks(b, 1, size, (t, o, s) => { const n = this.be(b, o); if (n > 0) p.push({ t, seconds: Math.max(60, s), steps: n, meters: ext ? this.be(b, o + 2) * 10 : 0, kcal: ext ? this.be(b, o + 4) / 1000 : 0 }); }); return put('steps', p); }
    if (type === 2) {
      const neu = F(268), rem = F(523), stage = r => ({ 1: 'DEEP', 2: 'LIGHT', 3: 'AWAKE', 4: rem ? 'REM' : null })[neu && r === 0 ? 3 : r] || null, g = [];
      if (!neu) this.blocks(b, 2, 1, (t, o) => { const s = stage(b[o]); if (s) g.push({ start: t, end: t + 60000, stage: s }); });
      else { const m = []; this.blocks(b, 2, 5, (_, o) => m.push([this.minuteTs(b, o), b[o + 4]])); m.sort((x, y) => x[0] - y[0]); for (let i = 1; i < m.length; i++) { const k = stage(m[i][1]), s = m[i - 1][0], e = m[i][0], l = e - s; if (!k || l <= 0 || l > 8 * H || k === 'AWAKE' && l > H) continue; g.push({ start: s, end: e, stage: k }); } }
      const out = []; g.sort((x, y) => x.start - y.start).forEach(s => { const l = out.at(-1); if (l && l.stage === s.stage && Math.abs(s.start - l.end) < 1000) l.end = s.end; else out.push({ ...s }); }); return put('sleep', out);
    }
    const m = { 3: ['hr', 1], 131: ['hr', 5], 4: ['spo2', 1], 132: ['spo2', 5], 18: ['stress', 1], 146: ['stress', 5] }[type]; return m ? put(m[0], smp(m[1], m[1] === 5)) : [hd, 0];
  },
  /** Bleibt gleich, damit die Uhr die Seite wiedererkennt. Die alte Web-Version nutzte dieselbe Kennung. */
  token() { let t = Store.load('p.fctoken') || (DEMO ? null : localStorage.getItem('zeus_token')); if (!t) t = Date.now().toString(36); Store.save(t, 'p.fctoken'); const o = new Uint8Array(32); o.set(new TextEncoder().encode(t).slice(0, 28)); return [...o]; },
};
/** Schreibt der Reihe nach, höchstens 20 Byte je Paket */
class Pipe { constructor(c) { this.c = c; this.q = Promise.resolve(); } write(b) { const s = this.c; this.q = this.q.then(async () => { for (let i = 0; i < b.length; i += 20) { const p = b.slice(i, i + 20); if (s.properties.writeWithoutResponse && s.writeValueWithoutResponse) await s.writeValueWithoutResponse(p); else if (s.writeValueWithResponse) await s.writeValueWithResponse(p); else await s.writeValue(p); } }).catch(e => Watch.log('Schreibfehler: ' + e.message)); } }
const bytesOf = v => new Uint8Array(v.buffer, v.byteOffset, v.byteLength);

class FitCloud {
  constructor(w, n, server) { this.pipe = new Pipe(w); this.n = n; this.server = server; this.seq = 0; this.rx = null; this.logged = false; this.live = true; this.info = null; this.type = -1; this.t = []; this.iv = []; }
  title = 'FitCloud (Zeus 2.0 u. a.)';
  caps() { const c = ['LIVE_HR', 'SPO2', 'BP', 'RESP', 'STRESS', 'STEPS', 'BATTERY', 'FIND', 'LIVE_TOGGLE']; return this.logged ? [...c, 'HISTORY', 'SLEEP', 'ALARMS', 'REMINDERS', 'TIME', 'WRIST', 'DND', 'RHR'] : [...c, 'BIND']; }
  async start() {
    this.cb = e => this.onNotify(bytesOf(e.target.value)); this.n.addEventListener('characteristicvaluechanged', this.cb); await this.n.startNotifications();
    try { const c = await (await this.server.getPrimaryService(0xFEE7)).getCharacteristic(0xFEA1), f = v => this.wechat(bytesOf(v)); c.addEventListener('characteristicvaluechanged', e => f(e.target.value)); f(await c.readValue()); await c.startNotifications(); } catch { }
    Watch.log('FitCloud-Dienst bereit, melde an…'); this.send(FC.AUTH, 19, FC.token());
    this.login = this.after(20000, () => { if (this.logged) return; Watch.up({ status: 'BIND', caps: this.caps(), message: 'Die Uhr antwortet nicht auf die Anmeldung. Live-Werte laufen weiter. Uhr neu starten oder unten „Mit Uhr koppeln“ versuchen.' }); this.limited(); });
  }
  after(ms, f) { const i = setTimeout(() => { if (!this.dead) f(); }, ms); this.t.push(i); return i; }
  loop(ms, f) { this.iv.push(setInterval(() => { if (!this.dead) f(); }, ms)); }
  stop() { this.dead = true; this.t.forEach(clearTimeout); this.iv.forEach(clearInterval); }
  send(cmd, key, d = []) { if (this.dead) return; const f = FC.encode(cmd, key, d, this.seq); this.seq = this.seq + 1 & 0xFFFF; Watch.log(cmd === FC.AUTH ? `→ ${cmd}/${key} (${d.length} Bytes, Inhalt ausgeblendet)` : `→ ${cmd}/${key} ${hex(f)}`); this.pipe.write(f); }
  wechat(b) { if (b.length < 4) return; const u = i => i + 2 < b.length ? b[i] | b[i + 1] << 8 | b[i + 2] << 16 : 0, f = b[0]; Watch.steps(f & 1 ? u(1) : null, f & 2 && b.length >= 7 ? u(4) : null, f & 4 && b.length >= 10 ? Math.trunc(u(7) / 1000) : null); }
  onNotify(v) {
    if (!this.rx) { if (v.length < 8 || v[0] !== 0xAB) return Watch.log('← ? ' + hex(v)); if (v[1] & 0x10) return; if (v[1] & 0x40) return Watch.log('← verschlüsselt (nicht unterstützt)'); this.rx = { len: FC.be(v, 2), crc: FC.be(v, 4), seq: FC.be(v, 6), buf: [...v.slice(8)] }; } else this.rx.buf.push(...v);
    const r = this.rx; if (r.buf.length < r.len) return; this.rx = null; const p = r.buf.slice(0, r.len); if (FC.crc(p) !== r.crc) { Watch.log('← CRC-Fehler'); return this.pipe.write(FC.ack(r.seq, true)); }
    this.pipe.write(FC.ack(r.seq, false)); Watch.log(p[0] === FC.AUTH ? `← ${p[0]} (Inhalt ausgeblendet)` : '← ' + hex(p));
    for (let o = 2; o + 3 <= p.length;) { const k = p[o], l = FC.be(p, o + 1); o += 3; if (o + l > p.length) break; this.handle(p[0], k, p.slice(o, o + l)); o += l; }
  }
  handle(cmd, key, d) {
    if (cmd === FC.AUTH) {
      if (key === 20) { clearTimeout(this.login); if (d[0] === 0) { Watch.log('Login OK'); this.ready(); } else if (d[0] === 1) { Watch.up({ status: 'BIND', caps: this.caps(), message: 'Live-Werte laufen. Für Verlauf, Schlaf und Einstellungen den Browser mit der Uhr koppeln.' }); this.limited(); } else Watch.up({ status: 'FAILED', message: `Login fehlgeschlagen (Code ${d[0]})` }); }
      else if (key === 18) { if (d[0] === 0) { Watch.log('Kopplung OK'); this.ready(); } else Watch.up({ status: 'BIND', message: 'Kopplung fehlgeschlagen: ' + ({ 2: 'auf der Uhr abgebrochen', 3: 'Zeit abgelaufen', 5: 'Uhr muss zurückgesetzt werden' }[d[0]] || 'Code ' + d[0]) }); }
    } else if (cmd === FC.SETTINGS) {
      if (key === 28 && d.length >= 3) Watch.battery(d[2], d[0] === 1); else if (key === 172) this.send(2, 27); else if (key === 226) { for (let o = d.length - 5; o >= 0; o -= 5) if (d[o + 4] > 0) { Watch.resting(FC.secondTs(d, o), d[o + 4]); break; } }
      else if (key === 33) this.config(d); else if (key === 4) Watch.setAlarms(FC.alarmsIn(d)); else if (key === 109) this.send(2, 3); else if (key === 81) this.send(2, 32); else if (key === 60) Watch.phoneAlarm(true); else if (key === 124) Watch.phoneAlarm(false);
    } else if (cmd === FC.SYNC) {
      if (key === 7) this.started = true; else if (key === 48) { if (this.started) { for (const x of d) this.buf.push(x); clearTimeout(this.to); this.to = this.after(15000, () => this.miss()); } } else if (key === 8) this.fin(d);
      else if (key === 34 && d.length >= 24) { const k = FC.u32(d, 8); Watch.steps(FC.u32(d, 0), FC.u32(d, 4), k > 20000 ? Math.trunc(k / 1000) : k); }
      else if (key === 36 && d.length >= 8) { if (d[6]) Watch.bpm(d[6]); const l = {}; if (d[7]) l.spo2 = d[7]; if (d.length > 9 && d[8] && d[9]) Watch.bp(d[9], d[8]); if (d.length > 10 && d[10]) Watch.resp(d[10]); const s = d.length === 12 ? 11 : d.length >= 17 ? 16 : -1; if (s > 0 && d[s]) l.stress = d[s]; Watch.set(l); }
    }
  }
  config(d) {
    for (let o = 0; o + 2 <= d.length;) { const t = d[o], n = d[o + 1], i = d.slice(o + 2, o + 2 + n), u = Watch.ui.peek(); o += 2 + n;
      if (t === 17 && i.length >= 38) { this.info = i; Watch.up({ caps: this.caps() }); Watch.log(`Geräte-Info: Firmware ${i[26]}.${p2(i[27])}`); } else if (t === 36 && i.length >= 5) Watch.up({ hr: { on: i[0] === 1, interval: i.length >= 7 ? FC.be(i, 5) : u.hr.interval } }); else if (t === 39 && i.length >= 7) Watch.up({ move: { on: !!(i[0] & 1), interval: FC.be(i, 5) } }); else if (t === 42 && i.length >= 7) Watch.up({ drink: { on: i[0] === 1, interval: FC.be(i, 1) } }); else if (t === 45 && i.length >= 5) Watch.up({ wrist: i[0] === 1 }); else if (t === 78 && i.length >= 6) Watch.up({ dnd: i[0] === 1 }); }
  }
  limited() { this.rt(); this.send(2, 27); this.send(5, 33); this.loops(); }
  loops() { this.iv.forEach(clearInterval); this.iv = []; this.loop(150000, () => this.rt()); this.loop(30000, () => this.send(5, 33)); this.loop(300000, () => this.send(2, 27)); if (this.logged) this.loop(3600000, () => this.sync()); }
  ready() { this.logged = true; Watch.up({ status: 'CONNECTED', message: '', caps: this.caps() }); this.send(2, 80, [0, 0, 0, 7]); this.time(); this.send(2, 32); this.rt(); this.send(2, 27); this.send(5, 33); this.send(2, 225); this.send(2, 3); this.after(4000, () => this.sync()); this.loops(); }
  bind() { Watch.up({ status: 'CONFIRM', message: 'Bitte die Kopplung auf der Uhr bestätigen' }); this.send(FC.AUTH, 17, FC.token()); }
  rt() { if (this.live) this.send(5, 35, [0, 0x43, 5, 3]); }
  setLive(on) { this.live = on; on ? this.rt() : this.send(5, 35, [0, 0, 5, 3]); }
  refresh() { this.send(2, 27); this.send(5, 33); if (this.logged) this.send(2, 225); }
  time() { this.send(2, 1, FC.pack(Date.now())); } find(on) { this.send(2, on ? 59 : 224); } wrist(on) { this.send(2, 43, [+on, 0, 0, 5, 0x9F, 0, 0, 0, 0]); } dnd(on) { this.send(2, 76, [+on, 0, 5, 0x28, 1, 0x68]); } alarms(a) { this.send(2, 2, FC.alarmsOut(a)); }
  remind(k, on, iv) { const o = +on, B = FC.be16; if (k === 'move') this.send(2, 37, [o, ...B(480), ...B(1200), ...B(iv)]); else if (k === 'drink') this.send(2, 40, [o, ...B(iv), ...B(480), ...B(1200), 0, 0]); else this.send(2, 34, [o, 0, 0, ...B(1439), ...(FC.feat(274, this.info) ? B(iv) : [])]); }
  sync() { if (!this.logged || this.type !== -1) return; const f = x => FC.feat(x, this.info), q = [1, 2]; if (f(0) || !this.info) q.push(3); if (f(22)) q.push(131); if (f(1) || !this.info) q.push(4); if (f(22) && f(1)) q.push(132); if (f(13)) q.push(18); if (f(22) && f(13)) q.push(146); this.queue = q; this.total = q.length; Watch.up({ syncInfo: 'Hole Verlauf…' }); this.next(); }
  next() { clearTimeout(this.to); Watch.up({ sync: (this.total - this.queue.length) / this.total }); const t = this.queue.shift(); if (t == null) { this.type = -1; return Watch.historyDone(); } this.type = t; this.started = false; this.buf = []; this.send(5, 1, [t]); this.to = this.after(15000, () => this.miss()); }
  miss() { Watch.log(`Sync Typ ${this.type} ohne Antwort`); this.next(); }
  fin(d) { if (this.type === -1) return; clearTimeout(this.to); const n = d.length === 4 ? FC.u32(d, 0) : -1, ok = n === this.buf.length; this.send(5, 32, [ok ? 0 : 1]); if (ok) { const [hd, c] = FC.history(this.type, this.buf, this.info, Watch.history.peek()); Watch.history.set(hd); Watch.log(`Verlauf Typ ${this.type}: ${c} Einträge`); } else Watch.log(`Sync Typ ${this.type}: Länge passt nicht (${n} / ${this.buf.length})`); this.next(); }
}
const hex = b => [...b].map(x => x.toString(16).padStart(2, '0')).join(' ');
/** Pulswert nach Bluetooth-Standard; ohne Hautkontakt kein Wert */
function hrValue(v) { const b = bytesOf(v); if (b.length < 2 || (b[0] & 4 && !(b[0] & 2))) return null; const n = b[0] & 1 && b.length >= 3 ? b[1] | b[2] << 8 : b[1]; return n >= 25 && n <= 250 ? n : null; }

const LINK = { IDLE: 'Getrennt', CONNECTING: 'Verbinde…', BIND: 'Nur live', CONFIRM: 'Auf Uhr bestätigen', CONNECTED: 'Verbunden', FAILED: 'Fehler' };
const LIVE0 = { bpm: null, spo2: null, sys: null, dia: null, resp: null, stress: null, steps: null, meters: null, kcal: null, battery: null, charging: false, resting: null, trace: [] };
const Watch = {
  ui: sig({ status: 'IDLE', message: '', name: Store.load('p.watchName', null), title: null, caps: [], alarms: Store.load('p.alarms', []), sync: 0, syncInfo: 'Holt Schritte, Schlaf, Puls, SpO₂ und Stress der letzten Tage von der Uhr.', finding: false, ringing: false, liveOn: true, wrist: true, dnd: false, move: { on: false, interval: 60 }, drink: { on: false, interval: 60 }, hr: { on: false, interval: 30 }, demo: false }),
  live: sig(LIVE0), logs: sig([]), driver: null, dev: null, bpmAt: 0, lastHr: 0, lastLog: 0, high: 0, low: 0,
  history: (() => { const f = fileSig('history.json', { hr: [], spo2: [], stress: [], steps: [], sleep: [] }); f.set = v => { f(v); }; return f; })(),
  liveLog: fileSig('live.json', { bp: [], resp: [], restingHR: [], hr: [] }),
  supported: () => !!navigator.bluetooth,
  up(o) { this.ui({ ...this.ui.peek(), ...o }); }, set(o) { this.live({ ...this.live.peek(), ...o }); },
  log(s) { this.logs([...this.logs.peek(), `[${dt(Date.now(), { hour: '2-digit', minute: '2-digit', second: '2-digit' })}] ${s}`].slice(-300)); },
  linked(u = this.ui()) { return ['CONNECTED', 'BIND', 'CONFIRM'].includes(u.status); }, on(u = this.ui()) { return u.demo || this.linked(u); }, can(c, u = this.ui()) { return u.demo || u.caps.includes(c); },
  freshBpm() { return Date.now() - this.bpmAt < 15000 ? this.live.peek().bpm : null; },
  // ---- Werte
  bpm(v) {
    const now = Date.now(), prev = this.bpmAt; this.bpmAt = now; if (prev && now - prev > 120000) this.high = this.low = 0; clearTimeout(this.stale); this.stale = setTimeout(() => this.set({ bpm: null }), 15500);
    this.set({ bpm: v, trace: [...this.live.peek().trace, v].slice(-120) }); Workouts.onBpm(v); const demo = this.ui.peek().demo, n = Notes.s.peek(); if (demo) return;
    if (n.highHR && v >= n.highHRLimit && !Workouts.active()) Notes.post(`Hoher Puls: ${v} BPM`, `Dein Puls liegt über ${n.highHRLimit}. Kurz durchatmen?`, 'hr', 900000);
    if (!this.ui.peek().caps.includes('HISTORY') && now - this.lastHr >= 60000) { this.lastHr = now; const l = this.liveLog.peek(); this.liveLog({ ...l, hr: merged(l.hr, [{ t: now, v }], 20000) }); }
    if (!n.restAlert || Workouts.active()) { this.high = this.low = 0; return; } this.high = v >= n.restHigh ? this.high || now : 0; this.low = v < n.restLow ? this.low || now : 0;
    if (this.high && now - this.high > 600000) Notes.post('Puls dauerhaft hoch', `Seit über 10 Minuten über ${n.restHigh} BPM, ohne Training. Alles okay?`, 'sHigh', 3 * H); if (this.low && now - this.low > 600000) Notes.post('Puls dauerhaft niedrig', `Seit über 10 Minuten unter ${n.restLow} BPM.`, 'sLow', 3 * H);
  },
  slow(k, x) { const now = Date.now(); this._sl ??= {}; if (now - (this._sl[k] || 0) < 300000) return; this._sl[k] = now; const l = this.liveLog.peek(); this.liveLog({ ...l, [k]: merged(l[k], [{ t: now, ...x }]) }); },
  bp(sys, dia) { this.set({ sys, dia }); this.slow('bp', { sys, dia }); }, resp(v) { this.set({ resp: v }); this.slow('resp', { v }); },
  resting(t, v) { this.set({ resting: v }); const l = this.liveLog.peek(), n = Notes.s.peek(); this.liveLog({ ...l, restingHR: merged(l.restingHR, [{ t, v }]) }); if (n.restAlert && (v > n.restHigh || v < n.restLow)) Notes.once(`Ruhepuls auffällig: ${v} BPM`, `Dein Ruhepuls liegt ${v > n.restHigh ? 'über ' + n.restHigh : 'unter ' + n.restLow} BPM. Beobachte das und sprich bei Beschwerden mit einer Ärztin oder einem Arzt.`, 'rest'); },
  steps(s, m, k) { const l = this.live.peek(); this.set({ steps: s ?? l.steps, meters: m ?? l.meters, kcal: k ?? l.kcal }); if (this.ui.peek().demo) return; const g = Food.goals.peek().steps; if (s != null && s >= g) { Badges.record('STEPS'); if (Notes.s.peek().stepGoal) Notes.once('Schrittziel geschafft! 🎉', nf(s) + ' Schritte heute. Stark!', 'steps'); } XP.daily(s, g); if (m != null) Adv.syncSteps(m); if (s != null) Store.save({ d: Day.today(), s, m, k }, 'p.today'); },
  battery(v, charging) { this.set({ battery: v, charging }); if (Notes.s.peek().lowBattery && !charging && v >= 1 && v <= 20) Notes.post('Uhr-Akku schwach', `Deine Uhr hat noch ${v} %. Zeit zum Laden.`, 'batt', 6 * H); },
  setAlarms(a) { this.up({ alarms: a }); Store.save(a, 'p.alarms'); },
  phoneAlarm(on) { this.up({ ringing: on }); clearInterval(this.ring); if (!on) return; const beep = () => { try { const a = this.ac ??= new AudioContext(); [0, .25, .5].forEach(d => { const o = a.createOscillator(), g = a.createGain(); o.frequency.value = 1100; g.gain.value = .4; o.connect(g).connect(a.destination); o.start(a.currentTime + d); o.stop(a.currentTime + d + .15); }); } catch { } }; beep(); this.ring = setInterval(beep, 1200); Notes.post('Hier bin ich!', 'Deine Uhr sucht dieses Gerät.', 'find'); setTimeout(() => this.phoneAlarm(false), 30000); },
  historyDone() { const x = this.history.peek(); this.up({ sync: 1, syncInfo: `Fertig: ${x.hr.length} Pulswerte, ${x.steps.length} Schritt-Blöcke, ${x.sleep.length} Schlafabschnitte, ${x.spo2.length} SpO₂, ${x.stress.length} Stress.` }); const s = lastNight(x), e = s.at(-1)?.end; if (e && Notes.s.peek().sleepReport && Day.isToday(e)) { const m = k => sum(s.filter(q => q.stage === k), q => q.end - q.start) / 60000, t = m('DEEP') + m('LIGHT') + m('REM'); if (t >= 420) Badges.record('SLEEP'); if (t > 60) Notes.once('Schlaf: ' + fmtMin(t), `Tief ${fmtMin(m('DEEP'))} · Leicht ${fmtMin(m('LIGHT'))} · REM ${fmtMin(m('REM'))} · Wach ${fmtMin(m('AWAKE'))}`, 'sleep'); } Cloud.syncQuietly(); },
  // ---- Verbindung
  async connect() {
    if (!this.supported()) return toast('Dieser Browser kann kein Bluetooth.'); if (this.ui.peek().demo && !DEMO) this.demo(false);
    try { const d = await navigator.bluetooth.requestDevice({ acceptAllDevices: true, optionalServices: [FC.SERVICE, 0x180D, 0x180F, 0xFEE7] }); await this.open(d); }
    catch (e) { if (e.name === 'NotFoundError') return; this.log('Fehler: ' + e.message); this.up({ status: 'IDLE', message: 'Verbindung fehlgeschlagen: ' + e.message }); }
  },
  /** Bereits erlaubte Uhr ohne neue Auswahl verbinden (nur manche Browser) */
  async auto() { if (!this.ui.peek().name || !navigator.bluetooth?.getDevices || DEMO) return; try { const d = (await navigator.bluetooth.getDevices()).find(x => x.name === this.ui.peek().name); if (!d) return; if (d.watchAdvertisements) { const ac = new AbortController(); d.addEventListener('advertisementreceived', () => { ac.abort(); this.open(d).catch(() => this.up({ status: 'IDLE' })); }, { once: true }); await d.watchAdvertisements({ signal: ac.signal }); } } catch { } },
  async open(d) {
    if (this.dev && this.dev !== d) this.drop(); this.dev = d; this.want = true; const name = d.name || 'Uhr'; Store.save(name, 'p.watchName'); this.up({ status: 'CONNECTING', name, message: '', caps: [], title: null }); this.log('Verbinde mit ' + name);
    if (!d._df) { d._df = true; d.addEventListener('gattserverdisconnected', () => this.lost(d)); }
    const s = await d.gatt.connect(); let drv = null; try { const v = await s.getPrimaryService(FC.SERVICE); drv = new FitCloud(await v.getCharacteristic(0xFF02), await v.getCharacteristic(0xFF03), s); } catch { }
    if (drv) { this.driver = drv; this.up({ title: drv.title, caps: drv.caps() }); return drv.start(); }
    try { const c = await (await s.getPrimaryService(0x180D)).getCharacteristic(0x2A37); c.addEventListener('characteristicvaluechanged', e => { const v = hrValue(e.target.value); if (v) this.bpm(v); }); await c.startNotifications(); const caps = ['LIVE_HR']; try { const b = await (await s.getPrimaryService(0x180F)).getCharacteristic(0x2A19); this.battery((await b.readValue()).getUint8(0), false); caps.push('BATTERY'); } catch { } this.up({ status: 'CONNECTED', title: 'Standard-Herzfrequenz (Bluetooth)', caps }); this.log('Standard-Pulsdienst aktiv'); }
    catch { this.want = false; d.gatt.disconnect(); this.up({ status: 'FAILED', message: 'Dieses Gerät wird (noch) nicht unterstützt. Unterstützt sind Uhren der App FitCloudPro und Geräte mit Standard-Puls.' }); }
  },
  lost(d) { if (this.driver) { this.driver.stop(); this.driver = null; } clearTimeout(this.stale); this.set({ bpm: null }); this.log('Getrennt'); if (!this.want || this.dev !== d) return; this.up({ status: 'CONNECTING', caps: [], message: 'Verbindung verloren, verbinde neu…' }); if (Notes.s.peek().disconnect) Notes.post('Uhr getrennt', 'Die Uhr ist nicht mehr verbunden.', 'disc', 1800000); let n = 0; const go = () => { if (!this.want || this.dev !== d) return; this.open(d).catch(() => { if (++n < 6) setTimeout(go, 2000 * 2 ** n); else this.up({ status: 'IDLE', message: 'Verbindung verloren. Tippe auf „Verbinden“.' }); }); }; setTimeout(go, 1500); },
  drop() { this.want = false; this.driver?.stop(); this.driver = null; try { this.dev?.gatt.disconnect(); } catch { } this.dev = null; clearTimeout(this.stale); },
  disconnect() { this.drop(); Store.del('p.watchName'); this.live(LIVE0); this.up({ status: 'IDLE', caps: [], title: null, message: '', name: null }); },
  toggleLive() { const on = !this.ui.peek().liveOn; this.up({ liveOn: on }); this.driver?.setLive?.(on); },
  find() { const on = !this.ui.peek().finding; this.up({ finding: on }); this.driver?.find?.(on); clearTimeout(this.ft); if (on) this.ft = setTimeout(() => this.ui.peek().finding && this.find(), 20000); },
  remind(k, on, iv) { this.up({ [k]: { on, interval: iv } }); this.driver?.remind?.(k, on, iv); },
  demo(on = !this.ui.peek().demo) { clearInterval(this.dt); this.up({ demo: on }); if (!on) { this.live(LIVE0); return; } let st = 4200; const r = n => Math.floor(Math.random() * n), f = () => { this.bpm(66 + r(15)); st += r(4); this.set({ spo2: 97 + r(2), steps: st, meters: st * .72, kcal: Math.trunc(st / 28), sys: 118 + r(7), dia: 76 + r(5), resp: 14 + r(3), stress: 28 + r(7), battery: 82, resting: 58 }); }; f(); this.dt = setInterval(f, 1000); },
  csv() { const x = this.history.peek(), l = this.liveLog.peek(), f = t => { const o = -new Date(t).getTimezoneOffset(); return new Date(t + o * 60000).toISOString().slice(0, 19) + (o < 0 ? '-' : '+') + p2(Math.abs(o) / 60) + ':' + p2(Math.abs(o) % 60); }, r = ['typ;zeit;wert;ende'], a = (n, q) => q.forEach(s => r.push(`${n};${f(s.t)};${Math.trunc(s.v)};`)); a('puls', x.hr); a('puls_live', l.hr); a('spo2', x.spo2); a('stress', x.stress); x.steps.forEach(s => r.push(`schritte;${f(s.t)};${s.steps};`)); x.sleep.forEach(s => r.push(`schlaf_${s.stage.toLowerCase()};${f(s.start)};;${f(s.end)}`)); l.bp.forEach(s => r.push(`blutdruck;${f(s.t)};${s.sys}/${s.dia};`)); a('atmung', l.resp); return r.join('\n'); },
};
/** Weitere Geräte über offene Bluetooth-Standards: Pulsgurte und Waagen. Es wird nur gelesen. */
const Sensors = {
  list: sig([]), info: sig(''), fat: null, last: 0,
  async add() {
    if (!Watch.supported()) return toast('Dieser Browser kann kein Bluetooth.');
    try {
      const d = await navigator.bluetooth.requestDevice({ filters: [{ services: [0x180D] }, { services: [0x181D] }, { services: [0x181B] }], optionalServices: [0x180D, 0x181D, 0x181B] }); this.info('Verbinde…'); const s = await d.gatt.connect(), name = d.name || 'Gerät'; let kind = '';
      const sub = async (sv, c, f) => { try { const ch = await (await s.getPrimaryService(sv)).getCharacteristic(c); ch.addEventListener('characteristicvaluechanged', e => f(e.target.value)); await ch.startNotifications(); return true; } catch { return false; } };
      if (await sub(0x180D, 0x2A37, v => { const b = hrValue(v); if (b) Watch.linked(Watch.ui.peek()) ? Workouts.onBpm(b) : Watch.bpm(b); })) kind = 'Puls'; if (await sub(0x181B, 0x2A9C, v => { if (v.byteLength >= 4) { const f = v.getUint16(2, true) / 10; if (f > 0 && f < 70) this.fat = f; } })) kind = 'Waage'; if (await sub(0x181D, 0x2A9D, v => this.weight(v, name))) kind = 'Waage';
      if (!kind) { d.gatt.disconnect(); return this.info('Dieses Gerät liefert keine lesbaren Werte.'); } this.list([...this.list.peek().filter(x => x.d !== d), { d, name, kind }]); this.info(kind === 'Waage' ? 'Verbunden. Jetzt auf die Waage stellen.' : 'Verbunden. Der Puls läuft ein.'); d.addEventListener('gattserverdisconnected', () => this.list(this.list.peek().filter(x => x.d !== d)));
    } catch (e) { if (e.name !== 'NotFoundError') this.info('Fehler: ' + e.message); }
  },
  weight(v, name) { if (v.byteLength < 3) return; const kg = v.getUint16(1, true) * (v.getUint8(0) & 1 ? .01 * .45359237 : .005); if (kg <= 2 || kg >= 300 || Date.now() - this.last < 60000) return; this.last = Date.now(); const r = Math.round(kg * 10) / 10; Food.addWeight(r, this.fat, name); this.fat = null; this.info(`Gewogen: ${nf(r, 1)} kg, gespeichert.`); },
};
