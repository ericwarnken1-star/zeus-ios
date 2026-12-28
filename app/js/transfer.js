/* Umzug in einen anderen Browser: eine Datei mit Passwort, in der alles steckt, was DigiFit hier speichert, auch das, was nie auf den Server geht.
   Aufbau wie auf Android und iPhone (cloud/Transfer.kt): „DIGIFIT“, 1 Byte Fassung, 4 Byte Runden (Big Endian), 16 Byte Salz, 12 Byte Startwert,
   dann AES-256-GCM. Der Schlüssel kommt aus PBKDF2-HMAC-SHA256 über das Passwort (ohne Leerzeichen am Rand, NFC, UTF-8), der Kopf ist mit abgesichert.
   Darin steckt JSON, gepackt mit Deflate ohne Kopf: version, platform, created, app, files {Name: Text}, prefs. */
'use strict';
const Transfer = {
  MIN: 8, FORMAT: 1, ROUNDS: 600000, HEAD: 40, MAX_FILE: 100e6, KEEP: 30 * DAY,
  /** Einstellungen, die mitziehen. Jede neue gehört hierher oder in STAY. */
  MOVE: ['areas', 'bedNote', 'bigText', 'bpPdf', 'bpRemind', 'contrast', 'cycleOn', 'design', 'feedShare', 'glucose.mmol', 'glucose.range', 'heart', 'intro', 'liveShare', 'menuList', 'moodXp', 'notes', 'pantry', 'pantryAuto', 'raceMode', 'radar', 'recents', 'voiceCoach', 'weekNote'],
  /** Bleiben hier: Anmeldung, Einwilligungen, Pro, gekoppelte Geräte und was nur zu diesem Browser gehört */
  STAY: ['alarmStore', 'alarms', 'cloud', 'consent', 'days', 'fctoken', 'fluseloLinked', 'homeTidy', 'mealshare', 'moderation', 'plan', 'session', 'strava', 'today', 'transfer', 'watchName'],
  /** Gerade laufende Trainings */
  STAY_FILES: ['run-active.json', 'workout-active.json', 'family-list.json'], NAME: /^[a-z0-9-]{1,40}\.json$/,
  Problem: class extends Error { },
  meta: () => Store.load('p.transfer', {}), setMeta(o) { Store.save({ ...this.meta(), ...o }, 'p.transfer'); },
  fileName: () => `DigiFit-Umzug-${Day.key(Date.now())}.digifit`,
  can: () => !!(globalThis.crypto?.subtle && globalThis.CompressionStream && globalThis.DecompressionStream),
  /** Was drin ist, in Worten: „112 Blutdruck-Messungen“ */
  summary(c) { return [['workouts', 'Training', 'Trainings'], ['foods', 'Essens-Eintrag', 'Essens-Einträge'], ['weights', 'Gewichtswert', 'Gewichtswerte'], ['bp-diary', 'Blutdruck-Messung', 'Blutdruck-Messungen'], ['labs', 'Laborbefund', 'Laborbefunde'], ['glucose', 'Zuckerwert', 'Zuckerwerte'], ['meds', 'Medikament', 'Medikamente'], ['mood', 'Stimmungs-Eintrag', 'Stimmungs-Einträge'], ['measures', 'Tag mit Körpermaßen', 'Tage mit Körpermaßen'], ['recipes', 'Rezept', 'Rezepte']].map(([f, one, many]) => { let n = 0; try { const l = JSON.parse(c.files[f + '.json']); n = Array.isArray(l) ? l.length : 0; } catch { } return !n ? '' : n === 1 ? '1 ' + one : `${nf(n)} ${many}`; }).filter(Boolean); },
  names() { const pre = 'p.'; return Store.names().filter(n => n.startsWith(pre) ? this.MOVE.includes(n.slice(pre.length)) : this.NAME.test(n) && !this.STAY_FILES.includes(n)); },
  collect() { const files = {}, prefs = {}; this.names().sort().forEach(n => { if (n.startsWith('p.')) prefs[n.slice(2)] = Store.load(n); else files[n] = Store.raw(n); }); return JSON.stringify({ version: this.FORMAT, platform: 'web', created: Date.now(), app: 'web', files, prefs }); },
  async pipe(b, s) { return new Uint8Array(await new Response(new Blob([b]).stream().pipeThrough(s)).arrayBuffer()); },
  async key(password, salt, rounds, use) { const k = await crypto.subtle.importKey('raw', new TextEncoder().encode(password.trim().normalize('NFC')), 'PBKDF2', false, ['deriveKey']); return crypto.subtle.deriveKey({ name: 'PBKDF2', hash: 'SHA-256', salt, iterations: rounds }, k, { name: 'AES-GCM', length: 256 }, false, [use]); },
  // ---------------------------------------------------------- Sichern
  export(password) { return this.seal(this.collect(), password); },
  async seal(text, password, rounds = this.ROUNDS) {
    const head = new Uint8Array(this.HEAD); head.set(new TextEncoder().encode('DIGIFIT')); head[7] = this.FORMAT; new DataView(head.buffer).setUint32(8, rounds); crypto.getRandomValues(head.subarray(12));
    const c = await crypto.subtle.encrypt({ name: 'AES-GCM', iv: head.slice(28), additionalData: head }, await this.key(password, head.slice(12, 28), rounds, 'encrypt'), await this.pipe(new TextEncoder().encode(text), new CompressionStream('deflate-raw'))), o = new Uint8Array(this.HEAD + c.byteLength); o.set(head); o.set(new Uint8Array(c), this.HEAD); return o;
  },
  // ---------------------------------------------------------- Zurückholen
  /** Sieht am Anfang nach, ob es überhaupt eine Umzugsdatei ist, bevor jemand sein Passwort eintippt */
  looksRight(b) { return b.length > this.HEAD + 16 && new TextDecoder().decode(b.subarray(0, 7)) === 'DIGIFIT'; },
  async open(b, password) {
    const X = this.Problem, broken = 'Die Datei ist beschädigt.', newer = 'Diese Datei kommt aus einer neueren DigiFit-Version. Bitte lade DigiFit zuerst neu.'; if (!this.looksRight(b)) throw new X('Das ist keine Umzugsdatei von DigiFit.'); if (b[7] !== this.FORMAT) throw new X(newer);
    const head = b.slice(0, this.HEAD), rounds = new DataView(head.buffer).getUint32(8); if (rounds < 100000 || rounds > 5000000) throw new X(broken);
    let plain; try { plain = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: head.slice(28), additionalData: head }, await this.key(password, head.slice(12, 28), rounds, 'decrypt'), b.slice(this.HEAD)); } catch { throw new X('Das Passwort stimmt nicht, oder die Datei ist beschädigt.'); }
    let text; try { text = new TextDecoder().decode(await this.pipe(plain, new DecompressionStream('deflate-raw'))); } catch { throw new X(broken); } return this.read(text);
  },
  read(text) {
    const X = this.Problem; let o; try { o = JSON.parse(text); } catch { } if (!o || typeof o !== 'object') throw new X('Die Datei ist beschädigt.'); if (!(o.version <= this.FORMAT)) throw new X('Diese Datei kommt aus einer neueren DigiFit-Version. Bitte lade DigiFit zuerst neu.');
    if (o.platform !== 'web') throw new X('Diese Datei kommt aus der DigiFit-App vom Handy. Hier gehen nur Dateien, die du in DigiFit im Browser gesichert hast.');
    const files = Object.fromEntries(Object.entries(o.files || {}).filter(([n, t]) => { if (typeof t !== 'string' || !this.NAME.test(n) || this.STAY_FILES.includes(n)) return false; try { JSON.parse(t); return true; } catch { return false; } })); if (!Object.keys(files).length) throw new X('In dieser Datei sind keine Daten.');
    return { created: +o.created || 0, files, prefs: Object.fromEntries(Object.entries(o.prefs || {}).filter(([n]) => this.MOVE.includes(n))) };
  },
  /** Ersetzt alles in diesem Browser durch den Inhalt der Datei. Der alte Stand bleibt 30 Tage für undo liegen. Danach muss DigiFit neu laden. */
  async restore(c) { await this.vault('put', { t: Date.now(), text: this.collect() }); this.apply(c); this.setMeta({ welcome: true, undo: Date.now() }); Store.frozen = true; },
  /** Zurück zum Stand vor dem letzten Zurückholen */
  async undo() { const o = await this.vault('get'); if (!o) throw new this.Problem('Der alte Stand ist nicht mehr da.'); this.apply(this.read(o.text)); await this.forgetUndo(); Store.frozen = true; },
  undoDate() { const t = this.meta().undo; if (t && Date.now() - t > this.KEEP) { this.forgetUndo(); return null; } return t || null; }, async forgetUndo() { this.setMeta({ undo: null }); await this.vault('delete').catch(() => { }); },
  /** Schreibt alles auf einmal: Reicht der Platz nicht, bleibt der alte Stand ganz */
  apply(c) {
    const old = new Map(this.names().map(n => [n, Store.raw(n)])), wipe = () => this.names().forEach(n => Store.del(n)), put = (n, s) => { if (Store.memory) Store.memory[n] = s; else localStorage.setItem(Store.P + n, s); }; wipe();
    try { for (const n in c.files) put(n, c.files[n]); for (const n in c.prefs) if (c.prefs[n] !== undefined) put('p.' + n, JSON.stringify(c.prefs[n])); put('p.intro', 'true'); } catch { wipe(); old.forEach((s, n) => put(n, s)); throw new this.Problem('Im Speicher des Browsers ist nicht genug Platz.'); }
  },
  /** Der alte Stand liegt in einer eigenen Datenbank des Browsers, denn der normale Speicher ist dafür zu klein */
  vault(what, v) { return new Promise((ok, no) => { const r = indexedDB.open('digifit-umzug', 1); r.onupgradeneeded = () => r.result.createObjectStore('s'); r.onerror = () => no(r.error); r.onsuccess = () => { const d = r.result, t = d.transaction('s', what === 'get' ? 'readonly' : 'readwrite'), s = t.objectStore('s'), q = what === 'put' ? s.put(v, 'alt') : what === 'get' ? s.get('alt') : s.delete('alt'); t.oncomplete = () => { d.close(); ok(q.result); }; t.onerror = t.onabort = () => { d.close(); no(t.error); }; }; }); },
  /** Einmal nach dem Neuladen, wenn gerade Daten zurückgeholt wurden */
  welcome() { if (!this.meta().welcome) return; this.setMeta({ welcome: false }); ask('Deine Daten sind da', 'Verbinde jetzt noch deine Uhr. Wenn du ein Konto hast, melde dich unter Mehr › Konto wieder an.', 'Uhr verbinden', { no: 'Später' }).then(y => y && Router.open('UHR')); },
};
