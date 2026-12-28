/* DigiFit-Server: Konto, Einwilligung, Pro, Sicherung, Freunde, Routen, Coach, Wetter (gleiche Schnittstelle wie die Handy-Apps).
   Hier steht nur der öffentliche Schlüssel. Alle Daten schützt der Server je Konto. */
'use strict';
const API = 'https://lysvcbekyxsykoyhclse.supabase.co', API_KEY = 'sb_publishable_-tNJBQok5I9hst-mBbW3EQ_SLPAlgwG';
const SITE = 'https://ericwarnken1-star.github.io/zeus-ios';
const LEGAL = { IMPRESSUM: SITE + '/impressum.html', DATENSCHUTZ: SITE + '/datenschutz.html', AGB: SITE + '/agb.html', KUENDIGEN: SITE + '/kuendigen.html', WIDERRUFEN: SITE + '/widerrufen.html', MAIL: 'info@immocal.org' };
const FLUSELO = 'https://fluselo.netlify.app';
class CloudError extends Error { constructor(m, code = 0) { super(m); this.code = code; } }
const iso = t => new Date(t).toISOString(), enc = encodeURIComponent, MIN = { Prefer: 'return=minimal' }, UPSERT = { Prefer: 'resolution=merge-duplicates,return=minimal' };
const UNCONFIRMED = 'Bitte erst den Link in der Bestätigungs-E-Mail antippen.', KNOWN = 'Zu dieser E-Mail gibt es schon ein Konto. Melde dich an oder setz dein Passwort neu.';
function german(m) {
  const l = String(m).toLowerCase(), t = [['invalid login', 'E-Mail oder Passwort falsch.'], ['email not confirmed', UNCONFIRMED], ['already registered', KNOWN], ['password should be', 'Das Passwort ist zu kurz.'], ['weak', 'Dieses Passwort ist zu leicht zu erraten. Bitte nimm ein anderes.'], ['validate email', 'Diese E-Mail-Adresse stimmt nicht ganz. Bitte prüf sie noch einmal.'], ['not authorized', `An diese Adresse können wir gerade keine E-Mail schicken. Bitte schreib uns an ${LEGAL.MAIL}.`], ['only request this after', 'Wir haben dir gerade erst eine E-Mail geschickt. Bitte warte eine Minute.'], ['email rate limit', 'Gerade wurden zu viele E-Mails verschickt. Bitte versuch es in einer Stunde noch einmal.'], ['rate limit', 'Zu viele Versuche. Bitte kurz warten.']].find(x => l.includes(x[0]));
  return t ? t[1] : l.includes('duplicate key') && l.includes('username') ? 'Dieser Benutzername ist schon vergeben.' : m;
}
/** Fragen an die KI: brauchen die Zustimmung und haben ein Tageslimit. Essensplan und Prospekt rechnen bis zu zwei Minuten. */
const isAi = p => p.startsWith('/functions/v1/coach') || p === '/functions/v1/angebote', isSlow = p => ['coach-essen', 'coach-training', 'angebote'].includes(p.split('/').at(-1));
const Cloud = {
  session: pref('session', null), profile: sig(null), friends: sig([]), status: sig(''), busy: sig(false), lastSync: sig(null), fluselo: sig(null), switched: sig(null), linked: pref('fluseloLinked', false),
  get me() { return this.session.peek()?.userId || null; },
  loggedIn() { return !!this.session(); },
  uploadAllowed() { return untrack(() => !!this.me && Consent.health() && (Pro.active() || this.linked())); },
  meta: () => Store.load('p.cloud', {}), setMeta(o) { Store.save({ ...this.meta(), ...o }, 'p.cloud'); },
  init() { this.lastSync(this.me ? this.meta()['last_' + this.me] || null : null); },
  setSession(s) {
    const before = this.me; this.session(s); if (s?.userId === before) return;
    if (s) { const m = this.meta(); if (m.lastUser && m.lastUser !== s.userId && m['from_' + s.userId] == null) { const now = Date.now(); this.setMeta({ ['from_' + s.userId]: now }); this.switched(now); } this.setMeta({ lastUser: s.userId }); } else this.switched(null);
    this.init(); Consent.reload(); Moderation.reload(); Backup.reload(); if (!s) Pro.clear();
  },
  takeOld(yes) { if (yes) this.setMeta({ ['from_' + this.me]: 0 }); this.switched(null); },
  async request(path, method = 'GET', body = null, o = {}) {
    if (DEMO) throw new CloudError('In der Vorführung gibt es keine Verbindung zum Server.');
    if (isAi(path) && !Consent.ai.peek()) throw new CloudError('Für die KI-Funktionen brauchen wir erst deine Zustimmung.');
    const auth = o.auth !== false; if (auth) await this.refresh(); const used = this.session.peek()?.access;
    try { return await this.send(path, method, body, o); } catch (e) {
      if (e.code !== 401 || !auth || !this.me || !path.startsWith('/rest')) throw e; await this.refresh(used);
      try { return await this.send(path, method, body, o); } catch (e2) { if (e2.code === 401) { this.setSession(null); this.status('Deine Anmeldung ist abgelaufen. Bitte neu anmelden.'); } throw e2; }
    }
  },
  async send(path, method, body, o = {}) {
    const hd = { apikey: API_KEY, Accept: 'application/json', ...(o.auth !== false && this.me ? { Authorization: 'Bearer ' + this.session.peek().access } : {}), ...o.headers }, pay = method === 'GET' || method === 'DELETE' ? body && JSON.stringify(body) : JSON.stringify(body ?? {}); if (pay) hd['Content-Type'] = 'application/json';
    let r; try { r = await fetch(API + path, { method, headers: hd, body: pay || undefined, signal: AbortSignal.timeout?.(isSlow(path) ? 160000 : 60000), keepalive: !!o.keep }); } catch { throw new CloudError('Keine Verbindung zum Server. Ist Internet an?'); }
    if (o.blob) return r; const text = await r.text(); let j = null; try { j = text ? JSON.parse(text) : null; } catch { }
    if (!r.ok) { const m = german(j?.error_description || j?.msg || j?.message || (typeof j?.error === 'string' ? j.error : '') || 'Serverfehler ' + r.status); if (r.status === 429 && isAi(path)) Pro.limit(m); throw new CloudError(m, /not found/i.test(m) && path.startsWith('/storage') ? 404 : r.status); } return j;
  },
  rpc(n, b) { return this.request('/rest/v1/rpc/' + n, 'POST', b); },
  refresh(rejected) {
    return this._r = (this._r || Promise.resolve()).catch(() => { }).then(async () => {
      const work = async () => {
        // Ein anderer Tab kann die Anmeldung inzwischen erneuert haben
        const st = Store.load('p.session', null); if (st && this.me === st.userId && st.expires > (this.session.peek()?.expires || 0)) this.session(st);
        const s = this.session.peek(); if (!s || (rejected == null ? s.expires > Date.now() : s.access !== rejected)) return;
        try { this.take(await this.send('/auth/v1/token?grant_type=refresh_token', 'POST', { refresh_token: s.refresh }, { auth: false })); }
        catch (e) { if (e.code >= 400 && e.code <= 403 && this.session.peek()?.refresh === s.refresh) { this.setSession(null); this.status('Deine Anmeldung ist abgelaufen. Bitte neu anmelden.'); } throw e; }
      };
      return navigator.locks ? navigator.locks.request('df-refresh', work) : work();
    });
  },
  take(d) { const id = d?.user?.id; if (!d?.access_token || !d.refresh_token || !id) throw new CloudError('Unerwartete Antwort vom Server'); this.setSession({ access: d.access_token, refresh: d.refresh_token, expires: Date.now() + ((d.expires_in || 3600) - 60) * 1000, userId: id, email: d.user.email || '' }); },
  async run(f) { this.busy(true); this.status(''); try { await f(); return true; } catch (e) { this.status(e.message || 'Fehler'); return false; } finally { this.busy(false); } },
  async afterLogin() { await this.loadProfile(); await Pro.refresh(); await Consent.pull(); Moderation.load(); this.loadFriends(); this.loadFluselo(); Strava.check(); },
  // ---- Konto
  /** Neues Konto, dessen Link in der E-Mail noch nicht angetippt ist: { mail, at: zuletzt verschickt } */
  waiting: sig(null), CONFIRMED: '?redirect_to=' + enc(SITE + '/bestaetigt.html'),
  signUp(email, password) { return this.run(async () => { const mail = email.trim(), d = await this.request('/auth/v1/signup' + this.CONFIRMED, 'POST', { email: mail, password }, { auth: false }); if (d?.access_token) { this.take(d); this.status('Konto erstellt und angemeldet.'); return this.afterLogin(); }
    // Bekannte Adresse: der Server meldet keinen Fehler, schickt aber auch keine E-Mail
    if ((d?.user || d)?.identities?.length === 0) throw new CloudError(KNOWN); this.waiting({ mail, at: Date.now() }); }); },
  signIn(email, password) { return this.run(async () => { const mail = email.trim(); try { this.take(await this.request('/auth/v1/token?grant_type=password', 'POST', { email: mail, password }, { auth: false })); } catch (e) { if (e.message === UNCONFIRMED && !this.waiting.peek()) this.waiting({ mail, at: 0 }); throw e; } this.waiting(null); this.status('Angemeldet.'); await this.afterLogin(); }); },
  resend() { return this.run(async () => { const { mail } = this.waiting.peek(); await this.request('/auth/v1/resend' + this.CONFIRMED, 'POST', { type: 'signup', email: mail }, { auth: false }); this.waiting({ mail, at: Date.now() }); this.status('Die E-Mail ist noch einmal unterwegs.'); }); },
  resetPassword(email) { return this.run(async () => { await this.request('/auth/v1/recover?redirect_to=' + enc(SITE + '/passwort.html'), 'POST', { email: email.trim() }, { auth: false }); this.status('Wir haben dir eine E-Mail geschickt. Tipp auf den Link, setz auf der Seite ein neues Passwort und melde dich dann hier an.'); }); },
  drop() { this.setSession(null); this.profile(null); this.friends([]); this.fluselo(null); this.linked(false); Social.liveShare(false); },
  signOut() { const s = this.session.peek(); if (s) { const o = { auth: false, keep: true, headers: { Authorization: 'Bearer ' + s.access } }; this.request('/rest/v1/live_positions?user_id=eq.' + s.userId, 'DELETE', null, o).catch(() => { }).then(() => this.request('/auth/v1/logout', 'POST', null, o)).catch(() => { }); } this.drop(); this.status('Abgemeldet.'); },
  gone: e => e.code === 404 || /could not find/i.test(e.message),
  async deleteAccount() { if (!this.me) return 'Nicht angemeldet.'; await Strava.leave(); try { await this.rpc('delete_account'); } catch (e) { return this.gone(e) ? 'Das Löschen ist auf dem Server gerade noch nicht freigeschaltet. Bitte versuch es später noch einmal oder schreib uns (Kontakt im Impressum).' : e.message; } FamilyList.s(null); this.drop(); this.status('Dein Konto und alle Daten auf dem Server sind gelöscht.'); return null; },
  async deleteHealth() { const u = this.me; if (!u) return 'Nicht angemeldet.'; try { await this.rpc('delete_health_data'); } catch (e) { return this.gone(e) ? 'Das Löschen ist auf dem Server gerade noch nicht freigeschaltet. Bitte versuch es später noch einmal.' : e.message; } const m = this.meta(); delete m['marks_' + u]; delete m['last_' + u]; Store.save(m, 'p.cloud'); this.lastSync(null); Backup.forget(); MealShare.stop().catch(() => { }); return null; },
  async loadProfile() { if (!this.me) return; try { const a = await this.request(`/rest/v1/profiles?id=eq.${this.me}&select=id,username,display_name`); if (a?.[0]) this.profile(a[0]); } catch { } },
  async saveProfile(username, name) { const u = username.toLowerCase().trim(); if (!/^[a-z0-9_]{3,20}$/.test(u)) { this.status('Benutzername: 3–20 Zeichen, nur a–z, 0–9 und _.'); return false; } return this.run(async () => { await this.request('/rest/v1/profiles?id=eq.' + this.me, 'PATCH', { username: u, display_name: (name.trim() || u).slice(0, 40) }, { headers: MIN }); await this.loadProfile(); this.status('Profil gespeichert.'); }); },
  // ---- Messwerte hochladen (nur mit Einwilligung)
  async upsert(table, conflict, rows) { for (let i = 0; i < rows.length; i += 500) { if (!Consent.health.peek()) throw new CloudError('Einwilligung widerrufen.'); await this.request(`/rest/v1/${table}?on_conflict=${conflict}`, 'POST', rows.slice(i, i + 500), { headers: UPSERT }); } },
  row(w) { return { client_id: `${w.sport.toLowerCase()}-${Math.trunc(w.start / 1000)}`, kind: Sports.ios(w.sport), started_at: iso(w.start), ended_at: iso(w.end), duration_s: workSecs(w), kcal: w.kcal, avg_hr: w.avgHr || null, max_hr: w.maxHr || null, distance_m: w.meters || null }; },
  async sync(full = false) {
    if (!this.me) return; if (!Consent.health.peek()) return this.status('Ohne deine Einwilligung werden keine Gesundheitsdaten hochgeladen.'); if (!this.uploadAllowed()) return this.status('Die Sicherung auf dem Server gehört zu DigiFit Pro.');
    const u = this.me, m = this.meta(), marks = m['marks_' + u] || {}, floor = m['from_' + u] || 0, news = {}, from = k => Math.max(floor, full ? 0 : (marks[k] || 0) - 2 * DAY), note = (k, t) => news[k] = Math.max(news[k] || 0, t), hd = Watch.history.peek(), l = Watch.liveLog.peek();
    return this.run(async () => {
      const smp = [], seen = new Set(), add = (kind, list, v, v2) => { const f = from(kind); list.forEach(p => { const k = kind + Math.trunc(p.t / 1000); if (p.t <= f || seen.has(k)) return; seen.add(k); smp.push({ kind, t: iso(p.t), value: v(p), value2: v2 ? v2(p) : null }); note(kind, p.t); }); }, V = p => p.v;
      add('hr', hd.hr, V); add('spo2', hd.spo2, V); add('stress', hd.stress, V); add('resting_hr', l.restingHR, V); add('resp', l.resp, V); add('bp', l.bp, p => p.sys, p => p.dia);
      const uniq = (a, k) => { const s = new Set(); return a.filter(x => !s.has(x[k]) && s.add(x[k])); };
      const st = uniq(hd.steps.filter(x => x.t > from('steps')), 't').map(x => { note('steps', x.t); return { t: iso(x.t), seconds: x.seconds, steps: x.steps, meters: x.meters, kcal: x.kcal }; }), sl = uniq(hd.sleep.filter(x => x.end > from('sleep')), 'start').map(x => { note('sleep', x.end); return { start_at: iso(x.start), end_at: iso(x.end), stage: x.stage.toLowerCase() }; }), wo = Workouts.list.peek().filter(w => w.end > from('workouts')).map(w => { note('workouts', w.end); return this.row(w); });
      await this.upsert('health_samples', 'user_id,kind,t', smp); await this.upsert('step_blocks', 'user_id,t', st); await this.upsert('sleep_segments', 'user_id,start_at', sl); await this.upsert('workouts', 'user_id,client_id', wo);
      for (const k in news) marks[k] = Math.max(marks[k] || 0, news[k]); const now = Date.now(); this.setMeta({ ['marks_' + u]: marks, ['last_' + u]: now }); this.lastSync(now); this.status(`Gesichert: ${smp.length} Messwerte, ${st.length} Schritt-Blöcke, ${sl.length} Schlafabschnitte, ${wo.length} Trainings.`);
    });
  },
  async syncQuietly() { if (DEMO || !this.uploadAllowed()) return; if (await this.sync()) this.status(''); },
  uploadWorkout(w) { if (DEMO || !this.uploadAllowed()) return; this.upsert('workouts', 'user_id,client_id', [this.row(w)]).catch(() => { }); },
  /** Von Hand eingetragenes Training auch auf dem Server und im Feed löschen */
  deleteWorkout(w) { if (DEMO || !this.me) return; ['workouts', 'feed_posts'].forEach(t => this.request(`/rest/v1/${t}?user_id=eq.${this.me}&client_id=eq.${this.row(w).client_id}`, 'DELETE').catch(() => { })); },
  // ---- Freunde
  async loadFriends() {
    const me = this.me; if (!me) return; try {
      const o = (await this.request('/rest/v1/friendships?select=requester,addressee,status')).map(r => ({ id: r.requester === me ? r.addressee : r.requester, pending: r.status === 'pending', incoming: r.addressee === me })), n = {};
      if (o.length) (await this.request(`/rest/v1/profiles?id=in.(${o.map(x => x.id).join(',')})&select=id,username,display_name`)).forEach(p => n[p.id] = p.display_name || p.username || '?');
      this.friends(o.filter(x => !(x.pending && x.incoming && Moderation.has(x.id))).map(x => ({ ...x, name: n[x.id] || '?' })).sort((a, b) => (b.pending - a.pending) || a.name.localeCompare(b.name)));
    } catch { }
  },
  /** Einladung für Freunde: Text zum Verschicken und Link, der die Anfrage im Browser vorbereitet */
  wanted: sig(''), friendName: t => { const s = String(t).trim(), m = /freund=([a-z0-9_]{3,20})/i.exec(s); return (m ? m[1] : s.replace(/^@/, '')).toLowerCase(); },
  inviteText() { const u = this.profile.peek().username; return `Lass uns bei DigiFit zusammen trainieren.\nMein Benutzername: ${u}\nIn der App: Konto › Freund hinzufügen\nOhne App im Browser: ${SITE}/app/#freund=${u}`; },
  friendLink() { const m = /freund=(\w+)/.exec(location.hash); if (!m) return; history.replaceState(history.state, '', location.pathname); this.wanted(this.friendName(m[1])); Router.open('KONTO'); },
  addFriend(name) { name = this.friendName(name); return this.run(async () => { const p = (await this.rpc('find_user', { name }))?.[0]; if (!p) throw new CloudError(`Niemand mit dem Benutzernamen „${name}“ gefunden.`); if (p.id === this.me) throw new CloudError('Das bist du selbst 🙂'); await this.request('/rest/v1/friendships', 'POST', { requester: this.me, addressee: p.id }, { headers: MIN }); await this.loadFriends(); this.status(`Anfrage an ${p.display_name || p.username || name} geschickt.`); }); },
  accept(f) { return this.run(async () => { await this.request(`/rest/v1/friendships?requester=eq.${f.id}&addressee=eq.${this.me}`, 'PATCH', { status: 'accepted', accepted_at: iso(Date.now()) }, { headers: MIN }); await this.loadFriends(); }); },
  unfriend(f) { return this.run(async () => { await this.request('/rest/v1/friendships?or=' + enc(`(and(requester.eq.${this.me},addressee.eq.${f.id}),and(requester.eq.${f.id},addressee.eq.${this.me}))`), 'DELETE'); await this.loadFriends(); }); },
  async leaderboard(metric, from, to) { if (!this.me) return []; try { return (await this.rpc('friends_leaderboard', { metric, from_ts: iso(from), to_ts: iso(to) })).filter(r => !Moderation.has(r.user_id)).map(r => ({ id: r.user_id, name: r.display_name || r.username || '?', total: r.total || 0, rank: r.rank || 0 })); } catch { return []; } },
  // ---- KI (Server-Funktion „coach“, nur angemeldet und mit Zustimmung)
  async ai(body, why) { if (!this.me) throw new CloudError(why + ' bitte zuerst unter Mehr › Konto anmelden.'); const o = await this.request('/functions/v1/coach', 'POST', body); if (o?.error) throw new CloudError(typeof o.error === 'string' ? o.error : 'Keine Antwort'); return o || {}; },
  async coach(messages, context) { const o = await this.ai({ messages, context }, 'Für den Coach'); const t = o.reply || o.text; if (!t) throw new CloudError('Keine Antwort'); return t; },
  async equipment(file) { const o = await this.ai({ mode: 'equipment', image: await jpegBase64(file, 768, .7), ids: EQUIPMENT.map(e => e.id), names: EQUIPMENT.map(e => e.name) }, 'Für die Erkennung'); return o.id || null; },
  async meal(file) { const o = await this.ai({ mode: 'meal', image: await jpegBase64(file, 1024, .7) }, 'Für die Foto-Schätzung'); return (o.items || []).map(i => ({ name: String(i.name || 'Essen'), grams: +i.grams || 100, kcal: +i.kcal100 || 0, protein: +i.protein100 || 0, carbs: +i.carbs100 || 0, fat: +i.fat100 || 0 })); },
  // ---- Fluselo (Kennung auf dem Server: wusel)
  async loadFluselo() { if (!this.me) return this.fluselo(null); try { const a = (await this.request('/rest/v1/app_links?app=eq.wusel&revoked_at=is.null&select=created_at,last_used_at&order=created_at.desc&limit=1'))?.[0] || null; this.fluselo(a); this.linked(!!a); } catch { } },
  async connectFluselo() { let t = null; await this.run(async () => { t = await this.rpc('create_app_link', { p_app: 'wusel' }); if (typeof t !== 'string' || !t.startsWith('dfl_')) { t = null; throw new CloudError('Unerwartete Antwort vom Server'); } await this.loadFluselo(); this.status('Code erstellt. Öffne Fluselo oder füge den Code dort ein.'); }); return t; },
  disconnectFluselo() { return this.run(async () => { await this.rpc('revoke_app_link', { p_app: 'wusel' }); this.fluselo(null); this.linked(false); await MealShare.stop().catch(() => { }); this.status('Fluselo ist getrennt. Fluselo bekommt keine Werte mehr.'); }); },
};
/** Einwilligungen (DSGVO Art. 9): freiwillig, nie vorausgewählt, jederzeit widerrufbar, je Konto */
const Consent = {
  /** Fassung der Texte, geht mit jeder Antwort an den Server. Nennt ein Text neue Daten, bekommt nur er eine neue Fassung, und die KI fragt einmal neu. */
  V: { health: '2026-12-21', ai: '2026-12-27' }, health: sig(false), ai: sig(false), asking: sig(null), wait: null,
  get m() { return Store.load('p.consent', {}); }, put(o) { Store.save({ ...this.m, ...o }, 'p.consent'); }, k(n) { return n + '_' + (Cloud.me || 'anon'); },
  /** Zustimmung zu einem älteren KI-Text gilt nicht für den neuen: vergessen, damit need() noch einmal fragt. Ein Widerruf bleibt. */
  forgetOld() { const m = this.m; if (!m[this.k('ai')] || m[this.k('aiVersion')] === this.V.ai) return;['ai', 'aiAt', 'sent_ai'].forEach(n => delete m[this.k(n)]); Store.save(m, 'p.consent'); },
  reload() { this.forgetOld(); const m = this.m; this.health(!!m[this.k('health')]); this.ai(!!m[this.k('ai')]); this.asking(null); this.wait = null; },
  asked(n) { return this.m[this.k(n)] != null; },
  set(n, on) { this[n](on); this.put({ [this.k(n)]: on, [this.k(n + 'At')]: Date.now(), [this.k(n + 'Version')]: this.V[n] }); if (n === 'health' && !on) Social.stopLive(); return this.report(); },
  async report() { if (!Cloud.me || DEMO) return; for (const n of ['health', 'ai']) { const g = this.m[this.k(n)]; if (g == null) continue; const tag = g + '@' + this.V[n]; if (this.m[this.k('sent_' + n)] === tag) continue; try { await Cloud.rpc('set_consent', { p_kind: n, p_version: this.V[n], p_granted: g }); this.put({ [this.k('sent_' + n)]: tag }); } catch { } } },
  /** Stand vom Server holen, der jüngere Eintrag gewinnt */
  async pull() { if (!Cloud.me || DEMO) return; try { const rows = await Cloud.request('/rest/v1/consents?select=kind,version,granted,at&order=id.desc&limit=20'); for (const n of ['health', 'ai']) { const r = rows.find(x => x.kind === n); if (!r || (n === 'ai' && r.granted && r.version !== this.V.ai)) continue; const at = +new Date(r.at); if (this.m[this.k(n)] !== r.granted && at > (this.m[this.k(n + 'At')] || 0)) { this.put({ [this.k(n)]: r.granted, [this.k(n + 'At')]: at, [this.k(n + 'Version')]: this.V[n], [this.k('sent_' + n)]: r.granted + '@' + r.version }); this[n](r.granted); if (n === 'health' && !r.granted) Social.stopLive(); } } } catch { } await this.report(); },
  /** Führt then erst nach Zustimmung aus */
  need(n, then, no) { if (this[n].peek()) then(); else { this.wait = [then, no]; this.asking(n); } },
  async answer(yes) { const n = this.asking.peek(), w = this.wait; if (!n) return; this.wait = null; this.asking(null); const p = this.set(n, yes); if (yes) { await p; w?.[0]?.(); } else w?.[1]?.(); },
};
/** Inhalte melden und Personen blockieren */
const Moderation = {
  blocked: sig([]), get m() { return Store.load('p.moderation', {}); }, put(o) { Store.save({ ...this.m, ...o }, 'p.moderation'); }, k(n) { return n + '_' + (Cloud.me || 'anon'); },
  reload() { this.blocked(this.m[this.k('blocked')] || []); }, has(id) { return this.blocked.peek().includes(id); }, name(id) { return this.m['name_' + id] || 'Person'; },
  save(l) { this.blocked(l); this.put({ [this.k('blocked')]: l }); }, queue(e) { this.put({ [this.k('queue')]: [...(this.m[this.k('queue')] || []), e].slice(-100) }); },
  async block(id, name) { this.save([...new Set([...this.blocked.peek(), id])]); if (name) this.put({ ['name_' + id]: name }); try { await Cloud.rpc('block_user', { u: id }); return 'Blockiert. Du siehst die Inhalte dieser Person nicht mehr.'; } catch { this.queue(['block', id, '']); return 'Auf diesem Gerät blockiert. Der Server war nicht erreichbar, die Sperre wird nachgesendet.'; } },
  async unblock(id) { this.save(this.blocked.peek().filter(x => x !== id)); try { await Cloud.rpc('unblock_user', { u: id }); } catch { this.queue(['unblock', id, '']); } },
  async report(kind, id, reason) { try { await Cloud.rpc('report_content', { kind, target_id: id, reason: reason.slice(0, 500) }); return 'Danke, die Meldung ist eingegangen. Wir prüfen sie.'; } catch (e) { if (e.code >= 400 && e.code < 500 && e.code !== 404) return e.message; this.queue([kind, id, reason.slice(0, 500)]); return 'Danke, die Meldung ist gespeichert und wird gesendet, sobald der Server erreichbar ist.'; } },
  async load() { if (!Cloud.me) return; await this.flush(); try { const a = await Cloud.request('/rest/v1/user_blocks?select=blocked,created_at'); this.save([...new Set([...this.blocked.peek(), ...a.map(x => x.blocked)])]); } catch { } },
  async flush() { let q = this.m[this.k('queue')] || []; while (q.length) { const [k, t, r] = q[0]; try { await (k === 'block' || k === 'unblock' ? Cloud.rpc(k + '_user', { u: t }) : Cloud.rpc('report_content', { kind: k, target_id: t, reason: r })); } catch (e) { if (!(e.code >= 400 && e.code < 500 && e.code !== 401 && e.code !== 404)) break; } q = q.slice(1); this.put({ [this.k('queue')]: q }); } },
};
/** Free / Pro: Stand kommt vom Server, gilt offline höchstens 7 Tage */
const Pro = {
  MONTH: '4,99 € im Monat', YEAR: '34,99 € im Jahr', DAYS: 7, PORTAL: 'https://billing.stripe.com/p/login/test_dRm00c1iJ9oleOC95p1Nu00', plan: pref('plan', { plan: 'free', at: 0 }), limit: sig(null),
  active() { if (DEMO) return true; const p = this.plan(), s = Cloud.session(); return !!s && p.plan === 'pro' && p.userId === s.userId && Date.now() - p.at < 7 * DAY; },
  async refresh() { const u = Cloud.me; if (!u || DEMO) return; try { let o = await Cloud.rpc('my_plan'); if (Array.isArray(o)) o = o[0]; this.plan({ plan: o?.plan || 'free', status: o?.status, interval: o?.interval, until: o?.until, ends: !!o?.cancel_at_period_end, test: !!o?.test, at: Date.now(), userId: u }); } catch { } },
  clear() { this.plan({ plan: 'free', at: 0 }); },
  buy(year) { const s = Cloud.session.peek(); return s ? `https://buy.stripe.com/${year ? 'test_bJe7sE7H7cAxbCqepJ1Nu05' : 'test_fZu4gs2mN8khaymdlF1Nu04'}?client_reference_id=${s.userId}&prefilled_email=${enc(s.email)}` : null; },
  describe() { if (DEMO) return 'Pro · Vorführung'; if (!this.active()) return 'Free'; const p = this.plan(), per = { year: 'jährlich', month: 'monatlich' }[p.interval]; return 'Pro' + (per ? ' · ' + per : '') + (p.until ? (p.ends ? ' · endet am ' : ' · verlängert am ') + fDate(new Date(p.until)) : '') + (p.test ? ' · Testmodus' : ''); },
  /** Verlauf: Free zeigt 7 Tage */
  days(n) { return this.active() ? n : Math.min(n, this.DAYS); },
};
/** Sicherung der App-Daten im eigenen Ordner. Eigene Datei, damit Handy-Sicherungen unberührt bleiben. */
const Backup = {
  FILES: ['adventure.json', 'badges.json', 'coach.json', 'fasting.json', 'foods.json', 'goals.json', 'history.json', 'home.json', 'lifts.json', 'live.json', 'plan-ai.json', 'plans.json', 'profile.json', 'records.json', 'water.json', 'weights.json', 'workouts.json', 'xp.json'],
  PREFS: ['design', 'heart', 'bigText', 'contrast', 'notes', 'voiceCoach', 'recents', 'menuList', 'autoIv', 'feedShare', 'raceMode'],
  busy: sig(false), status: sig(''), last: sig(null), path: () => `/storage/v1/object/backups/${Cloud.me}/digifit-web-backup.json`,
  reload() { this.last(Cloud.me ? Cloud.meta()['backup_' + Cloud.me] || null : null); }, forget() { Cloud.setMeta({ ['backup_' + Cloud.me]: null }); this.last(null); },
  build() { const files = {}, prefs = {}; this.FILES.filter(f => !LOCAL_ONLY.includes(f)).forEach(f => { const v = Store.load(f); if (v !== undefined) files[f] = f === 'xp.json' ? { ...v, log: [] } : v; }); this.PREFS.forEach(p => { const v = Store.load('p.' + p); if (v !== undefined) prefs[p] = v; }); return { version: 1, platform: 'web', created: iso(Date.now()), files, prefs }; },
  apply(o) { if (o?.platform !== 'web' || !o.files) throw new CloudError('Keine Sicherung der Web-Version gefunden.'); let n = 0; for (const f of this.FILES) if (o.files[f] !== undefined && !LOCAL_ONLY.includes(f)) { Store.save(o.files[f], f); n++; } for (const p of this.PREFS) if (o.prefs?.[p] !== undefined) Store.save(o.prefs[p], 'p.' + p); return n; },
  async auto() { if (DEMO || !Cloud.me || !untrack(() => Pro.active()) || !Consent.health.peek() || (this.last.peek() && Date.now() - this.last.peek() < DAY)) return; this.now(true); },
  async now(quiet) {
    if (!Cloud.me) return this.status('Bitte zuerst anmelden.'); if (!untrack(() => Pro.active())) return this.status('Die Cloud-Sicherung gehört zu DigiFit Pro.'); if (!Consent.health.peek()) return this.status('Ohne deine Einwilligung wird nichts hochgeladen (Mehr › Rechtliches).'); if (this.busy.peek()) return; this.busy(true);
    try { const b = this.build(); await Cloud.request(this.path(), 'POST', b, { headers: { 'x-upsert': 'true' } }); const now = Date.now(); this.last(now); Cloud.setMeta({ ['backup_' + Cloud.me]: now }); this.status(quiet ? '' : `Gesichert (${Math.max(1, Math.round(JSON.stringify(b).length / 1024))} KB).`); } catch (e) { if (!quiet) this.status('Sicherung fehlgeschlagen: ' + e.message); } finally { this.busy(false); }
  },
  async restore() { if (!Cloud.me) return this.status('Bitte zuerst anmelden.'); this.busy(true); try { this.apply(await Cloud.request(this.path().replace('/object/', '/object/authenticated/'))); Store.frozen = true; location.reload(); } catch (e) { this.status(e.code === 404 || e.code === 400 ? 'Auf dem Server liegt noch keine Sicherung der Web-Version von diesem Konto.' : 'Wiederherstellen fehlgeschlagen: ' + e.message); } finally { this.busy(false); } },
  toFile() { download(`DigiFit-Sicherung-${Day.key(Date.now())}.json`, JSON.stringify(this.build()), 'application/json'); },
  async fromFile() { const [f] = await pickFiles('.json,application/json'); if (!f) return; try { const n = this.apply(JSON.parse(await f.text())); Store.frozen = true; toast(`${n} Bereiche wiederhergestellt.`); setTimeout(() => location.reload(), 900); } catch { this.status('Diese Datei ist keine Sicherung der DigiFit-Web-Version.'); } },
  /** Auch die Daten der alten Web-Version (zeus_…), sonst übernimmt der nächste Start sie wieder */
  async wipe() { await Transfer.forgetUndo(); await ProgressPhotos.wipe(); Store.names().forEach(n => Store.del(n)); if (!Store.memory) Object.keys(localStorage).filter(k => k.startsWith('zeus_')).forEach(k => localStorage.removeItem(k)); Store.frozen = true; location.reload(); },
};
const Social = {
  METRICS: [['steps', 'Schritte'], ['kcal', 'kcal'], ['distance_m', 'Distanz'], ['workout_minutes', 'Minuten']], shareFeed: pref('feedShare', false), liveShare: pref('liveShare', false),
  ok() { return !DEMO && !!Cloud.me && untrack(() => Pro.active()) && Consent.health.peek(); },
  fmt: (m, v) => m === 'distance_m' ? nf(v / 1000, 1) + ' km' : nf(v) + (m === 'kcal' ? ' kcal' : m === 'workout_minutes' ? ' min' : ''),
  ago(t) { const m = Math.trunc((Date.now() - new Date(t)) / 60000); return m < 1 ? 'gerade eben' : m < 60 ? `vor ${m} min` : m < 1440 ? `vor ${Math.trunc(m / 60)} h` : fDT(t); },
  /** failed: Der letzte Abruf hat nicht geklappt. Eine leere Liste heißt dann nicht, dass es nichts gibt. */
  failed: sig(false),
  async list(f, k = 'user_id') { if (!Cloud.me) return []; try { const l = ((await f()) || []).filter(x => !Moderation.has(x[k])); this.failed(false); return l; } catch { this.failed(true); return []; } },
  feed() { return this.list(() => Cloud.rpc('feed', { lim: 50 })); }, comments(p) { return this.list(() => Cloud.request(`/rest/v1/feed_comments?post_id=eq.${p.id}&select=id,user_id,body,created_at&order=created_at.asc`)); }, liveFriends() { return this.list(() => Cloud.rpc('live_friends', {})); }, challenges() { return this.list(() => Cloud.request('/rest/v1/challenges?select=id,creator,title,metric,starts_at,ends_at&order=ends_at.desc&limit=50'), 'creator'); }, standings(c) { return this.list(() => Cloud.rpc('challenge_standings', { c: c.id })); },
  postToFeed(w) { if (!this.ok() || !this.shareFeed.peek()) return; Cloud.request('/rest/v1/feed_posts?on_conflict=user_id,client_id', 'POST', [{ client_id: `${w.sport.toLowerCase()}-${Math.trunc(w.start / 1000)}`, sport: Sports.ios(w.sport), title: cap1(sport(w.sport).label.toLowerCase()).slice(0, 80), duration_s: workSecs(w), kcal: w.kcal, distance_m: w.meters || null, avg_hr: w.avgHr || null }], { headers: { Prefer: 'resolution=ignore-duplicates,return=minimal' } }).catch(() => { }); },
  async kudos(p) { try { await (p.my_kudos ? Cloud.request(`/rest/v1/feed_kudos?post_id=eq.${p.id}&user_id=eq.${Cloud.me}`, 'DELETE') : Cloud.request('/rest/v1/feed_kudos', 'POST', { post_id: p.id }, { headers: MIN })); } catch (e) { toast(e.message); } },
  async comment(p, t) { try { await Cloud.request('/rest/v1/feed_comments', 'POST', { post_id: p.id, body: t.slice(0, 500) }, { headers: MIN }); return true; } catch (e) { toast(e.message); return false; } },
  async deletePost(p) { try { await Cloud.request('/rest/v1/feed_posts?id=eq.' + p.id, 'DELETE'); } catch (e) { toast(e.message); } },
  name: id => id === Cloud.me ? 'Du' : Cloud.friends.peek().find(f => f.id === id)?.name || 'Freund',
  sendLive(lat, lon, bpm, sp, meters, start) { if (!this.ok()) return; Cloud.request('/rest/v1/live_positions?on_conflict=user_id', 'POST', [{ lat, lon, sport: sp, meters, started_at: iso(start), updated_at: iso(Date.now()), bpm: bpm || null }], { headers: UPSERT }).catch(() => { }); },
  stopLive() { if (Cloud.me && !DEMO) Cloud.request('/rest/v1/live_positions?user_id=eq.' + Cloud.me, 'DELETE').catch(() => { }); },
  async createChallenge(title, metric, days, friends) { try { const s = Day.today(), id = (await Cloud.request('/rest/v1/challenges', 'POST', { title: title.slice(0, 60), metric, starts_at: iso(s), ends_at: iso(Day.add(s, days)) }, { headers: { Prefer: 'return=representation' } }))?.[0]?.id; if (!id) throw new CloudError('Unerwartete Antwort vom Server'); if (friends.length) await Cloud.request('/rest/v1/challenge_members', 'POST', friends.map(f => ({ challenge_id: id, user_id: f })), { headers: MIN }); return null; } catch (e) { return e.message; } },
  async leave(c) { try { await Cloud.request(c.creator === Cloud.me ? '/rest/v1/challenges?id=eq.' + c.id : `/rest/v1/challenge_members?challenge_id=eq.${c.id}&user_id=eq.${Cloud.me}`, 'DELETE'); } catch (e) { toast(e.message); } },
};
/** Kurze Zusammenfassung für den Coach. Stimmung, Zyklus, Medikamente, Blutdruck-Tagebuch, Laborwerte und Blutzucker sind bewusst nie dabei. */
function coachContext() {
  return untrack(() => {
    const o = ['Alter: ' + profile().age], g = Food.goals(), kg = Food.kg(), hd = Watch.history(), d = Recovery.scores(), t = Day.today(); if (kg) o.push(`Gewicht: ${nf(kg, 1)} kg` + (g.targetKg ? `, Zielgewicht ${nf(g.targetKg, 1)} kg` : '')); o.push(`Kalorienziel: ${Math.trunc(g.kcal)} kcal`);
    if (d.readiness != null) o.push(`Tagesform heute: ${d.readiness}/100`); if (d.sleepScore != null) o.push(`Schlaf-Score letzte Nacht: ${d.sleepScore} (${nf(d.sleepHours, 1)} h)`); o.push(`Schlafschuld 7 Tage: ${nf(d.debt, 1)} h`); if (d.resting) o.push(`Ruhepuls: ${Math.trunc(d.resting)}` + (d.restingBase ? ` (Schnitt ${Math.trunc(d.restingBase)})` : '')); if (d.sick) o.push('Warnzeichen: Ruhepuls deutlich erhöht und HRV/Atmung auffällig');
    o.push('Letzte 7 Tage:\n' + [6, 5, 4, 3, 2, 1, 0].map(i => { const x = Day.add(t, -i); return `${Day.key(x)}: ${sum(hd.steps.filter(s => Day.same(s.t, x)), s => s.steps)} Schritte, ${nf(sum(hd.sleep.filter(s => s.stage !== 'AWAKE' && nightOf(s) === x), s => s.end - s.start) / H, 1)} h Schlaf, ${Math.trunc(Food.totals(x).kcal)} kcal gegessen`; }).join('\n'));
    const w = Workouts.list().filter(x => x.start > t - 14 * DAY); if (w.length) o.push('Trainings letzte 14 Tage: ' + w.map(x => `${Day.key(x.start)} ${sport(x.sport).label} ${durMin(x)} min`).join('; ')); o.push(`Serien: Training ${Badges.streak('WORKOUT')} Tage, Schrittziel ${Badges.streak('STEPS')}, Wasser ${Badges.streak('WATER')}, Schlaf 7h+ ${Badges.streak('SLEEP')}`);
    const p = Plans.active(), n = Plans.next(); if (p) o.push(`Trainingsplan: ${p.name}, ${Math.trunc(Plans.progress(p) * 100)} % erledigt` + (n ? `, nächste Einheit: ${n.title} – ${n.detail}` : '')); const l = Lifts.sets().filter(s => s.date > Date.now() - 14 * DAY); if (l.length) o.push('Krafttraining letzte 14 Tage: ' + [...by(l, s => s.exercise)].map(([e, s]) => `${exercise(e).name}: bestes ${nf(Math.max(...s.map(x => x.kg)), 1)} kg, ${s.length} Sätze`).join('; '));
    return o.join('\n');
  });
}
RouteMath.simplify = pts => { let o = []; pts.forEach(p => { if (!o.length || geoDist(o.at(-1), p) >= 15) o.push(p); }); if (pts.length && o.at(-1) !== pts.at(-1)) o.push(pts.at(-1)); if (o.length > 1000) { const s = o.length / 1000; o = Array.from({ length: 1000 }, (_, i) => o[Math.trunc(i * s)]); } return o; };
/** Start und Ende kürzen, damit die Wohnadresse nicht sichtbar wird */
RouteMath.trim = (p, m) => { if (m <= 0 || p.length <= 4) return p; let a = 0, b = p.length - 1, d = 0; while (a < p.length - 2 && d < m) { d += geoDist(p[a], p[a + 1]); a++; } d = 0; while (b > a + 1 && d < m) { d += geoDist(p[b], p[b - 1]); b--; } return p.slice(a, b + 1); };
/** Zeit auf einer Route: mindestens 80 % der Strecke müssen abgedeckt sein. Liefert [Start, Sekunden]. */
RouteMath.attempt = (route, path) => { if (!route.length || path.length <= 5) return null; const e = route.at(-1), si = path.findIndex(p => geoDist(p, route[0]) < 40); if (si < 0) return null; let ei = -1; for (let i = si + 6; i < path.length; i++) if (geoDist(path[i], e) < 40) { ei = i; break; } if (ei < 0) return null; const seg = path.slice(si, ei + 1), st = Math.max(1, Math.trunc(route.length / 40)), c = route.filter((_, i) => i % st === 0); if (c.filter(q => seg.some(p => geoDist(p, q) < 60)).length / c.length < .8) return null; const s = Math.trunc((path[ei].t - path[si].t) / 1000); return s > 0 ? [path[si].t, s] : null; };
const Routes = {
  async share(title, description, kind, friendsOnly, path, hide) {
    if (!Cloud.me) return 'Bitte zuerst anmelden.'; if (!untrack(() => Pro.active())) return 'Routen teilen gehört zu DigiFit Pro.'; const p = RouteMath.trim(RouteMath.simplify(path), hide ? 200 : 0), r5 = v => Math.round(v * 1e5) / 1e5; if (p.length <= 2 || (hide && RouteMath.length(path) < 500)) return 'Strecke zu kurz zum Teilen.';
    try { await Cloud.request('/rest/v1/routes', 'POST', { title: title.trim().slice(0, 60), description: description.trim().slice(0, 300), kind, visibility: friendsOnly ? 'friends' : 'public', distance_m: RouteMath.length(p), points: p.map(x => [r5(x.lat), r5(x.lon)]), start_lat: p[0].lat, start_lon: p[0].lon }, { headers: MIN }); return null; } catch (e) { return e.message || 'Teilen fehlgeschlagen.'; }
  },
  near(lat, lon, k) { return Social.list(() => Cloud.rpc('routes_near', { lat, lon, radius_km: 100, ...(k ? { k } : {}) }), 'creator'); }, board(id) { return Social.list(() => Cloud.rpc('route_leaderboard', { r: id })); },
  async points(id) { try { return ((await Cloud.request(`/rest/v1/routes?id=eq.${id}&select=points`))?.[0]?.points || []).filter(a => a?.length === 2).map(([lat, lon]) => ({ lat, lon, t: 0 })); } catch { return []; } },
  async myRating(id) { try { return (await Cloud.request(`/rest/v1/route_ratings?route_id=eq.${id}&user_id=eq.${Cloud.me}&select=stars`))?.[0]?.stars || 0; } catch { return 0; } },
  async rate(id, stars) { try { await Cloud.request('/rest/v1/route_ratings?on_conflict=route_id,user_id', 'POST', [{ route_id: id, user_id: Cloud.me, stars }], { headers: UPSERT }); } catch (e) { toast(e.message); } },
  async remove(id) { try { await Cloud.request('/rest/v1/routes?id=eq.' + id, 'DELETE'); return true; } catch (e) { toast(e.message); return false; } },
  async addAttempt(r, start, secs, hr) {
    const me = Cloud.me; if (!me) return null; const b = await this.board(r.id), mine = b.find(x => x.user_id === me)?.best_s, best = b[0]?.best_s;
    try { await Cloud.request('/rest/v1/route_attempts', 'POST', { route_id: r.id, duration_s: secs, started_at: iso(start), avg_hr: Consent.health.peek() && hr ? hr : null }, { headers: MIN }); } catch { return null; }
    let m = `„${r.title}“: ${hms(secs)}`; if (best != null && secs < best) { m = `🏆 Neuer Streckenrekord auf „${r.title}“: ${hms(secs)}!`; Notes.post('🏆 Streckenrekord!', m, 'route.kom'); } else if (!b.length) m += '. Erste Zeit auf dieser Route, der Rekord gehört dir!'; else if (mine != null && secs < mine) m += `. Neue persönliche Bestzeit (vorher ${hms(mine)})`;
    const pl = (await this.board(r.id)).find(x => x.user_id === me)?.rank; return m + (pl ? ` · Platz ${pl}` : '');
  },
};
/** Wetter für Outdoor-Sport: eigene Server-Funktion (Daten MET Norway). Der Ort wird auf etwa 1 km gerundet, ohne Konto. */
const Wx = {
  s: sig(null), error: sig(''), busy: sig(false), key: '',
  profile(id) { const s = sport(id); if (['SAIL', 'SURF', 'KITE', 'WINDSURF'].includes(id)) return 'wind'; if (['BIKE', 'MTB', 'EBIKE'].includes(id)) return 'rad'; if (s.cat === 'WATER') return ['SWIM_POOL', 'WATERPOLO', 'DIVE'].includes(id) ? null : 'paddeln'; if (s.cat === 'WINTER') return id === 'ICE_HOCKEY' ? null : 'winter'; return s.gps ? 'laufen' : null; },
  async refresh(id, force) {
    const p = this.profile(id); if (!p || this.busy.peek()) return; this.busy(true); this.error('');
    try { const g = await Geo.get(), r2 = v => Math.round(v * 100) / 100, k = [r2(g.lat), r2(g.lon), p].join(), c = this.s.peek(); if (!force && c && k === this.key && Date.now() - c.at < 15 * 60e3) return; const o = DEMO ? this.demo(p) : await Cloud.request('/functions/v1/weather', 'POST', { lat: r2(g.lat), lon: r2(g.lon), profile: p }, { auth: false }); this.s({ hours: [], hints: [], attribution: 'Wetterdaten: MET Norway (CC BY 4.0)', ...o, at: Date.now() }); this.key = k; } catch (e) { this.error(e.message || 'Wetter gerade nicht verfügbar.'); } finally { this.busy(false); }
  },
  demo(profile) { const t = Date.now() - Date.now() % H; return { profile, verdict: 'gut', hints: [{ level: 'info', text: 'Zieh dich in Schichten an, es ist kühl.' }], best_hour: iso(t + 2 * H), hours: Array.from({ length: 12 }, (_, i) => ({ t: iso(t + i * H), temp: 7 + Math.sin(i / 3) * 3, feels: 5 + Math.sin(i / 3) * 3, wind: 3.4, gust: 6.8, dir: 240, rh: 71, precip: i > 8 ? .4 : 0, prob: i > 8 ? 45 : 5, symbol: i > 8 ? 'lightrain' : i > 4 ? 'cloudy' : 'partlycloudy_day', uv: 1 })) }; },
  verdict: v => v === 'gut' ? 'Gutes Wetter dafür' : v === 'geht' ? 'Geht, mit Hinweisen' : 'Lieber nicht oder sehr vorsichtig',
  dir: d => ['Nord', 'Nordost', 'Ost', 'Südost', 'Süd', 'Südwest', 'West', 'Nordwest'][Math.trunc((((d % 360) + 382) % 360) / 45)], arrow: d => ['↓', '↙', '←', '↖', '↑', '↗', '→', '↘'][Math.trunc((((d % 360) + 382) % 360) / 45)],
  emoji(s) { if (!s) return '🌡️'; const n = /_(night|polartwilight)$/.test(s), i = x => s.includes(x), a = x => s.startsWith(x); return i('thunder') ? '⛈️' : i('snow') || i('sleet') ? '🌨️' : i('heavyrain') ? '🌧️' : i('rainshowers') ? '🌦️' : i('rain') ? '🌧️' : s === 'fog' ? '🌫️' : s === 'cloudy' ? '☁️' : a('partlycloudy') ? n ? '☁️' : '⛅' : a('fair') ? n ? '🌙' : '🌤️' : a('clearsky') ? n ? '🌙' : '☀️' : '🌡️'; },
  text(x) { const s = (x || '').split('_')[0], i = q => s.includes(q); return i('thunder') ? 'Gewitter' : i('heavysnow') ? 'starker Schnee' : i('snow') ? 'Schnee' : i('sleet') ? 'Schneeregen' : i('heavyrain') ? 'starker Regen' : i('lightrain') ? 'leichter Regen' : i('rainshowers') ? 'Schauer' : i('rain') ? 'Regen' : { fog: 'Nebel', cloudy: 'bedeckt', partlycloudy: 'teils bewölkt', fair: 'fast klar', clearsky: 'klar' }[s] || ''; },
};
