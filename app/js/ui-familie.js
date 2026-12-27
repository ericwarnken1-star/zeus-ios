/* Gemeinsame Einkaufsliste: Ansicht beim Einkaufen und die Seite zum Einladen (Android: ui/FamilyListScreens.kt) */
'use strict';
/** Vorrat und Angebot als Hinweis unter einer Zutat */
const shopHint = n => { const s = Pantry.has(n, Pantry.state()), o = Offers.best(n, Offers.list()); return [s ? 'Noch im Vorrat' + (s.amount ? ': ' + s.amount : '') : '', o ? Offers.line(o) : ''].filter(Boolean).join('\n'); };
const familyOffline = () => FamilyList.failed() ? P('Gerade keine Verbindung zum Server. Du kannst weiter abhaken, die anderen sehen es, sobald die Verbindung wieder da ist.', 'amber') : null;
/** Die gemeinsame Liste. Solange sie offen ist, fragt die App alle drei Sekunden nach Neuem. */
function FamilyShopping() {
  const F = FamilyList, M = MealPlans, f = Field('Für alle dazuschreiben', { max: 80, ondone: () => add() }), add = () => { F.add(f.value); f.value = ''; };
  F.watch(3000);
  return [() => {
    const l = F.view(), n = l.filter(x => !x.done).length, o = F.others().map(m => m.name);
    return Panel(h('b.t20', !l.length ? 'Noch nichts auf der Liste' : n ? `Noch ${n} von ${l.length}` : 'Alles erledigt'), l.length ? Bar((l.length - n) / l.length, hue(Hue.food), { h: 8 }) : null, P(o.length ? `Gemeinsam mit ${FamilyRules.names(o)}` : 'Noch ist niemand dabei. Schick deiner Familie den Code.'), familyOffline(), Btn(o.length ? 'Liste verwalten' : 'Familie einladen', () => Nav.open('FAMILIE'), { filled: !o.length }));
  }, h('div.inrow', f, AddBtn('Eintrag', add)),
  () => {
    const l = F.view(), s = F.cur(), who = new Map(s.members.map(m => [m.id, m.name])), from = id => id && id !== s.uid ? who.get(id) : null;
    const note = x => x.done ? from(x.done_by) ? 'Abgehakt von ' + from(x.done_by) : '' : [from(x.by) ? 'Von ' + from(x.by) : '', shopHint(RecipeText.ingredient(x.name)?.name || x.name)].filter(Boolean).join('\n');
    return M.CATS.map(([id, name], i) => { const g = l.filter(x => x.cat === id || (i === M.CATS.length - 1 && !M.CATS.some(c => c[0] === x.cat))).sort((a, b) => a.name.toLowerCase().localeCompare(b.name.toLowerCase(), 'de') || (a.id < b.id ? -1 : 1)); return g.length ? Panel(L2(name), h('div', g.map(x => CheckRow(x.name, x.amount, x.done, () => F.check(x), { note: note(x), remove: () => { const back = F.remove([x]); undoable(x.name + ' entfernt', back); } })))) : null; });
  },
  () => { const l = F.view().filter(x => x.done); return l.length ? Btn(`Erledigtes entfernen (${l.length})`, () => { const back = F.remove(l); undoable('Erledigtes entfernt', back); }) : null; }];
}
/** Seite „Gemeinsame Liste“: anlegen, einladen, beitreten, wer dabei ist */
function FamilyPage() {
  const F = FamilyList; F.msg(''); F.probe(); const code = sig(F.invite.peek()), found = sig(null), withMine = sig(true), joinMine = sig(false); let name = Cloud.profile.peek()?.display_name || Cloud.profile.peek()?.username || '';
  // Das Profil kann erst nach dem Öffnen ankommen
  const nameField = Field('Dein Name für die anderen', { max: 24, value: name, oninput: v => name = v }); effect(() => { const p = Cloud.profile(); if (p && !name) nameField.value = name = p.display_name || p.username || ''; });
  const codeField = Field('Code, zum Beispiel ABCD-EFGH', { max: 400, value: code.peek() && FamilyRules.showCode(code.peek()), oninput: v => { found(null); code(FamilyRules.code(v)); }, ondone: () => look() });
  const look = async () => { if (code.peek()) found(await F.look(code.peek()) || null); }, named = then => name.trim() ? then() : F.msg('Schreib zuerst deinen Namen dazu, damit die anderen wissen, wer du bist.');
  const msg = () => F.msg() ? P(F.msg(), 'amber') : null, MINE = 'Meine Einkaufsliste dazulegen';
  const fine = h('small.fine', 'Zutat, Menge und dein Name liegen dann auf dem DigiFit-Server. Sehen kann sie nur, wer in der Liste ist. Warum etwas daraufsteht, zum Beispiel ein Rezept oder eine Unverträglichkeit, geht nicht mit.');
  const join = () => Panel(h('b.t18', 'Du hast einen Code?'), codeField, () => found() ? [P(`Das ist die Liste von ${FamilyRules.names(found())}.`), Switch(MINE, joinMine.peek(), joinMine), Btn('Beitreten', () => named(async () => { if (await F.join(code.peek(), name.trim(), joinMine.peek())) toast('Du bist dabei'); }), { filled: true, disabled: F.busy() })] : Btn('Code prüfen', look, { filled: !!F.invite.peek(), disabled: !code() || F.busy() }));
  const create = () => Panel(h('b.t18', 'Neue Liste anlegen'), Switch(MINE, withMine.peek(), withMine), h('small.dim', 'Wochenplan, Rezepte und deine eigenen Einträge stehen dann mit auf der gemeinsamen Liste.'), () => Btn('Liste anlegen und einladen', () => named(() => F.start(name.trim(), withMine.peek())), { filled: !F.invite(), disabled: F.busy() }));
  const ABOUT = 'Eine Liste für alle: Jeder schreibt dazu, jeder hakt ab, und die anderen sehen es nach wenigen Sekunden. Das ist kostenlos. Jeder braucht nur ein DigiFit-Konto.', outside = () => [() => Cloud.loggedIn() || F.ready() === false ? P(ABOUT) : null,
    () => F.ready() === false ? P('Gemeinsame Listen sind auf dem Server gerade noch nicht freigeschaltet. Bitte versuch es später noch einmal.', 'amber') : !Cloud.loggedIn() ? [F.invite() ? P(`Dein Code ${FamilyRules.showCode(F.invite())} ist gemerkt. Melde dich an und komm dann hierher zurück.`) : null, SignIn('groups', DEST.EINKAUF.color, 'Zusammen einkaufen', ABOUT)] : untrack(() => [nameField, msg, F.invite.peek() ? [join(), create()] : [create(), join()]]), fine];
  const invite = async () => { const t = F.inviteText(); try { if (navigator.share) return await navigator.share({ title: 'Gemeinsame Einkaufsliste', text: t }); } catch (e) { if (e.name === 'AbortError') return; } navigator.clipboard.writeText(t).then(() => toast('Einladung kopiert. Du kannst sie jetzt einfügen.'), () => download('Einladung.txt', t)); };
  const inside = () => [msg, familyOffline, () => {
    const s = F.cur(), me = F.me(); return Panel(L2('Wer dabei ist'), s.members.map(m => Row(h('div.grow', h('b.w5', m.name + (m.id === s.uid ? ' (du)' : '')), m.owner ? h('small.dim', { style: 'display:block' }, 'Hat die Liste angelegt') : null), m.id === s.uid ? null : [h('button.x', { type: 'button', 'aria-label': m.name + ' melden oder blockieren', title: 'Melden oder blockieren', onclick: () => ReportDialog('user', m.id, m.id, m.name, () => F.sync()) }, icon('flag', 18)),
      me?.owner ? h('button.x', { type: 'button', 'aria-label': m.name + ' entfernen', title: 'Entfernen', onclick: async () => { if (await ask(`${m.name} entfernen?`, `${m.name} sieht die Liste dann nicht mehr. Die Einträge von ${m.name} verschwinden mit.`, 'Entfernen', { danger: true })) F.kick(m.id); } }, icon('close', 18)) : null])));
  }, () => {
    const s = F.cur(), me = F.me(), boss = s.members.find(m => m.owner)?.name; if (!me?.owner) return boss ? P(`Neue Leute einladen kann nur ${boss}.`) : null; if (s.members.length >= 8) return P('Mehr als 8 Personen passen nicht in eine Liste.');
    return Panel(L2('Einladen'), s.code ? [h('b.famcode', FamilyRules.showCode(s.code)), P(`Gilt bis ${dMonth(+new Date(s.until))}. Wer den Code hat, kann beitreten.`), Btn('Einladung verschicken', invite, { filled: true }), Btn('Neuer Code', () => F.newCode(true), { disabled: F.busy() })] : Btn('Jemanden einladen', () => F.newCode(false), { filled: true, disabled: F.busy() }));
  }, Panel(() => Switch(MINE, F.mine(), v => F.setMine(v)), h('small.dim', 'Wochenplan, Rezepte und deine eigenen Einträge stehen dann mit auf der gemeinsamen Liste. Hakt jemand etwas davon ab, ist es auch bei dir abgehakt.')),
  Btn('Zur Einkaufsliste', () => Router.open('EINKAUF')), () => Btn('Liste verlassen', async () => { const last = F.peek().members.length < 2; if (await ask('Liste verlassen?', last ? 'Außer dir ist niemand dabei. Die gemeinsame Liste wird gelöscht. Was du dort selbst eingetragen hast und noch fehlt, kommt auf deine eigene Liste.' : 'Deine Einträge verschwinden bei den anderen. Was du dort selbst eingetragen hast und noch fehlt, kommt auf deine eigene Liste.', 'Verlassen', { danger: true })) F.leave(); }, { disabled: F.busy() }), fine];
  F.watch(5000);
  return () => { const on = F.on(); return untrack(() => on ? inside() : outside()); };
}
