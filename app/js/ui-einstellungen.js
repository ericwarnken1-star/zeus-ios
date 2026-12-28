/* Alle Einstellungen an einem Ort. Jede Einstellung steht genau einmal in SETTINGS: Daraus entstehen die Seiten je Bereich und die Suche.
   Eine neue Einstellung bitte hier eintragen, auch wenn ihr Schalter zusätzlich auf einer anderen Seite steht.
   Bereiche und Reihenfolge sind auf Android (ui/SettingsHub.kt), iPhone (App/SettingsHub.swift) und hier gleich. */
'use strict';
// ------------------------------------------------------------ Zeilen
/** Zeile, die eine Seite öffnet; value ist der aktuelle Stand als Text oder Funktion */
const SetLink = (title, value, onclick) => h('button.setlink', { type: 'button', onclick }, h('span.grow', h('b', title), typeof value === 'function' ? () => { const v = value(); return v ? h('small', v) : null; } : value ? h('small', value) : null), icon('chevron_right', 22));
const setHint = t => h('small.sethint', t);
/** Zeigt make() nur, solange when() stimmt, und baut es nicht bei jeder Änderung neu */
const showIf = (when, make) => { const on = sig(!!untrack(when)); effect(() => on(!!when())); return dyn(() => on() ? untrack(make) : null); };
const openSet = id => Nav.open('SETAREA', id), clockOf = m => `${p2(m / 60)}:${p2(m % 60)}`;

/** words ist für die Suche, row() baut die Zeile */
const setting = (title, words, row) => ({ title, words, row }), setLink = (title, words, value, open) => setting(title, words, () => SetLink(title, value, open)), setPage = (title, words, dest, value) => setLink(title, words, value, () => Router.open(dest));
const setSwitch = (title, words, s, o = {}) => setting(title, words, () => [Switch(o.label || title, s.peek(), v => { s(v); o.then?.(v); }), o.hint ? setHint(o.hint) : null]);
/** Schalter in einer Einstellung mit mehreren Feldern */
const setField = (s, k) => { const f = v => v === undefined ? s()[k] : s({ ...s.peek(), [k]: v }); f.peek = () => s.peek()[k]; return f; };
const setStep = (title, s, k, unit, o) => Stepper(title, s.peek()[k], unit, v => s({ ...s.peek(), [k]: v }), o);
const setNote = (title, words, k, more) => setting(title, words, () => [Switch(title, Notes.s.peek()[k], v => Notes.s({ ...Notes.s.peek(), [k]: v })), more ? showIf(() => Notes.s()[k], more) : null]);
/** Schalter auf der Uhr. Kann die verbundene Uhr das nicht, fehlt die Zeile. */
const setWatch = (title, words, need, on, toggle, live) => setting(title, words, () => dyn(() => { const u = Watch.ui(), linked = Watch.linked(u) || u.demo; return linked && !Watch.can(need, u) ? null : Switch(title, on(u), toggle, { disabled: !(live ? linked : u.status === 'CONNECTED' || u.demo) }); }));
const setRemind = (title, words, k, minutes) => setting(title, words, () => dyn(() => { const u = Watch.ui(), s = u[k], ok = u.status === 'CONNECTED'; return (Watch.linked(u) || u.demo) && !Watch.can('REMINDERS', u) && !u.caps.includes('BIND') ? null : [Switch(title, s.on, v => Watch.remind(k, v, s.interval), { disabled: !ok }), s.on ? Btns(minutes.map(m => Btn(m + ' min', () => Watch.remind(k, s.on, m), { active: s.interval === m, disabled: !ok }))) : null]; }));

/** Browser-Mitteilungen brauchen erst eine Erlaubnis */
async function setSystemNotes(v) { if (v && await Notification.requestPermission() !== 'granted') { toast('Dein Browser blockiert Mitteilungen. Tippe auf das Symbol neben der Adresse und erlaube sie dort.', 6000); return Nav.refresh(); } Notes.s({ ...Notes.s.peek(), system: v }); }
/** Freunde sehen mich beim Training (Pro, mit Einwilligung) */
const LiveShareSwitch = () => GateSwitch('Freunde sehen mich live, solange ich trainiere' + (untrack(() => Pro.active()) ? '' : ' (Pro)'), Social.liveShare, (y, n) => untrack(() => Pro.active()) ? Consent.need('health', y, n) : Nav.pro('FREUNDE'));
/** Trainings im Feed der Freunde teilen (mit Einwilligung) */
const FeedShareSwitch = () => GateSwitch('Meine Trainings im Feed teilen (nur Freunde sehen sie)', Social.shareFeed, (y, n) => Consent.need('health', y, n));
/** DigiFit als eigene App auf dem Startbildschirm */
const InstallInfo = () => () => Install.standalone ? P('DigiFit ist hier als App installiert.') : Install.ready() ? [P('DigiFit bekommt ein eigenes Symbol und startet auch ohne Internet.'), Btn('Installieren', () => { Install.ev?.prompt(); Install.ready(false); }, { filled: true })] : P(IOS ? 'Tippe in Safari auf „Teilen“ und dann auf „Zum Home-Bildschirm“. Dann startet DigiFit wie eine App, auch ohne Internet.' : 'Öffne das Menü deines Browsers und wähle „App installieren“ oder „Zum Startbildschirm hinzufügen“.');
const shareWatchCsv = () => shareFile('DigiFit-Verlauf.csv', '\uFEFF' + Watch.csv(), 'text/csv'), shareWatchLog = () => shareFile('DigiFit-Log.txt', Watch.logs.peek().join('\n'), 'text/plain');
/** Erinnerung an die Schlafenszeit, gehört zu Pro */
const setBed = Object.assign(v => { if (v === undefined) return BedNote() && Pro.active(); BedNote(v); armBed(); }, { peek: () => BedNote.peek() });
/** Nur in der Suche und auf der Seite, solange when() stimmt */
const setWhen = (when, s) => ({ ...s, when, row: () => showIf(when, s.row) });
const count = (n, none, one, many) => n === 0 ? none : n === 1 ? one : `${n} ${many}`;

// ------------------------------------------------------------ Alle Einstellungen: [Überschrift, Einstellungen, Hinweis darunter]
const SETTINGS = [
  { id: 'ICH', title: 'Körper und Ziele', sub: 'Alter, Gewicht, Schritte, Kalorien, Wasser', icon: 'track_changes', color: Hue.food, blocks: [
    ['Dein Körper', [
      setting('Alter', 'geburtstag jahre pulszonen maximalpuls', () => setStep('Alter', profile, 'age', 'Jahre', { min: 10, max: 99 })),
      setting('Gewicht', 'kg kilo körpergewicht', () => setStep('Gewicht', profile, 'weightKg', 'kg', { min: 30, max: 250 })),
      setting('Geschlecht', 'mann frau', () => () => Segmented(['Mann', 'Frau'], profile().male ? 0 : 1, i => profile({ ...profile.peek(), male: i === 0 }))),
      setLink('Größe, Bewegung und Kalorienziel ausrechnen', 'grundumsatz bedarf abnehmen zunehmen cm', '', () => Nav.open('KOERPER')),
    ], 'Daraus rechnet die App Pulszonen und Kalorien.'],
    ['Ziele am Tag', [
      setting('Schritte', 'schrittziel ziel', () => setStep('Schritte', Food.goals, 'steps', '', { min: 2000, max: 25000, step: 500 })),
      setting('Kalorien', 'kalorienziel kcal ziel essen', () => setStep('Kalorien', Food.goals, 'kcal', 'kcal', { min: 1200, max: 4500, step: 50 })),
      setting('Wasser', 'wasserziel trinken ml ziel', () => setStep('Wasser', Food.goals, 'waterMl', 'ml', { min: 1000, max: 5000, step: 250 })),
      setPage('Eiweiß und Wunschgewicht', 'protein zielgewicht abnehmen', 'ZIELE', () => { const g = Food.goals(); return `${nf(g.proteinPerKg, 1)} g je kg${g.targetKg ? `, Ziel ${nf(g.targetKg, 1)} kg` : ''}`; }),
    ]],
  ] },
  { id: 'AUSSEHEN', title: 'Aussehen', sub: 'Design, Schrift, Farben, Startseite', icon: 'palette', color: Hue.stress, blocks: [
    ['Design', [
      setPage('Design', 'glas warm cyber schlicht dunkel hell dunkelmodus hellmodus theme', 'AUSSEHEN', () => (DESIGNS[Look.design()] || DESIGNS.GLAS)[0]),
      setPage('Herz und Farbe', 'herzstil akzentfarbe', 'AUSSEHEN', () => (HEARTS[Look.heart()] || HEARTS.CLASSIC).label),
    ]],
    ['Lesbarkeit', [
      setSwitch('Größere Schrift', 'schriftgröße text lesen groß', Look.big, { hint: 'Alle Texte und Zahlen etwa 20 % größer' }),
      setSwitch('Mehr Kontrast', 'lesen hell deutlich sehen', Look.contrast, { hint: 'Nebentexte heller, Flächen deckend statt gläsern' }),
    ]],
    ['Startseite und Menü', [
      setLink('Startseite bearbeiten', 'widgets kacheln anordnen verschieben', '', () => { Router.home(); HomeUi.editing(true); }),
      setting('Fluselo auf der Startseite', 'figur maskottchen herz', () => Switch('Fluselo neben dem Herz zeigen', untrack(() => Fluselo.saved()).home, v => Fluselo.set({ home: v }))),
      setSwitch('Menü als Liste', 'mehr scheibe drehen rad', Menu.list, { label: 'Menü „Mehr“ als Liste', hint: 'Aus: als Scheibe zum Drehen' }),
      setLink('Startseite zurücksetzen', 'standard widgets kacheln', '', () => { const old = HomeStore.pages.peek(); HomeStore.set(HomeStore.defaults()); undoable('Startseite zurückgesetzt', () => HomeStore.set(old)); }),
      setLink('Einführung noch einmal ansehen', 'tour hilfe erster start', '', () => Intro()),
    ]],
  ] },
  { id: 'BEREICHE', title: 'Meine Bereiche', sub: 'Ausblenden, was du nicht brauchst', icon: 'grid_view', color: '#8E6BFF', note: 'Was du ausschaltest, verschwindet aus dem Menü und von der Startseite. Deine Daten bleiben, Erinnerungen laufen weiter, und über die Suche findest du alles wieder.', blocks: [
    ['Das brauche ich', [setting('Meine Bereiche', 'ausblenden einblenden verstecken menü aufräumen weniger übersichtlich anpassen training essen coach freunde zyklus medikamente fluselo', AreaSwitches)]],
  ] },
  { id: 'HINWEISE', title: 'Mitteilungen und Erinnerungen', head: 'Mitteilungen', sub: 'Puls, Schlaf, Schrittziel, Blutdruck, Vorrat', icon: 'notifications', color: Hue.pulse, note: 'Mitteilungen kommen nur, solange DigiFit im Browser offen ist.', blocks: [
    ['Puls', [
      setNote('Hoher Puls', 'warnung herz grenze bpm', 'highHR', () => setStep('Grenze', Notes.s, 'highHRLimit', 'BPM', { min: 90, max: 200, step: 5 })),
      setNote('Ruhepuls-Warnung (auffällig hoch/niedrig)', 'auffällig hoch niedrig grenze herz bpm', 'restAlert', () => [setStep('Obergrenze', Notes.s, 'restHigh', 'BPM', { min: 70, max: 150, step: 5 }), setStep('Untergrenze', Notes.s, 'restLow', 'BPM', { min: 30, max: 60, step: 5 }), setHint('Meldet einen Ruhepuls außerhalb der Grenzen und einen Puls, der 10 Minuten lang ohne Training darüber oder darunter liegt. Ersetzt keine ärztliche Untersuchung.')]),
    ]],
    ['Tag und Schlaf', [
      setNote('Schrittziel erreicht', 'schritte', 'stepGoal'),
      setNote('Schlafbericht am Morgen', 'schlaf nacht', 'sleepReport'),
      setting('Wochenrückblick am Sonntag', 'woche rückblick wochenbericht story bilder 19 uhr', () => Switch('Wochenrückblick am Sonntag um 19 Uhr', WeekNote.peek(), setWeekNote)),
      setting('Schlafenszeit', 'bett müde schlaf erinnerung', () => () => { const pro = Pro.active(); return GateSwitch('30 Minuten vor der Schlafenszeit' + (pro ? '' : ' (Pro)'), setBed, yes => pro ? yes() : Nav.pro('TAGESFORM')); }),
    ]],
    ['Erinnerungen', [
      setting('Fluselo stupst dich an', 'anstupser schritte trinken bewegen motivation maskottchen uhrzeit', () => NudgeSwitch()),
      setting('Blutdruck messen', 'messgerät erinnerung uhrzeit', () => [Switch('Blutdruck messen', BpReminder.s.peek().on, v => BpReminder.set(v, BpReminder.s.peek().minutes)), showIf(() => BpReminder.s().on, () => SetLink('Uhrzeiten', () => BpReminder.s().minutes.map(clockOf).join(', '), () => Router.open('BLUTDRUCK')))]),
      setPage('Medikamente', 'tabletten pillen einnahme erinnerung', 'MEDIS', () => count(Well.meds().filter(m => m.on).length, 'Keine Erinnerung', '1 Medikament mit Erinnerung', 'Medikamente mit Erinnerung')),
      setting('Vorrat läuft ab', 'mhd haltbarkeit lebensmittel erinnerung', () => [Switch('Bevor im Vorrat etwas abläuft', Pantry.remind.peek().on, v => Pantry.remind({ ...Pantry.remind.peek(), on: v })), showIf(() => Pantry.remind().on, () => [() => TimeBtn(Pantry.remind().minute, m => Pantry.remind({ ...Pantry.remind.peek(), minute: m })), setHint('Nur wenn heute oder morgen etwas weg muss')])]),
      setLink('Bewegen und Trinken', 'erinnerung pause wasser aufstehen vibrieren', 'Kommt direkt von der Uhr', () => openSet('UHR')),
    ]],
    ['Uhr und App', [
      setNote('Uhr-Akku unter 20 %', 'batterie laden', 'lowBattery'),
      setNote('Uhr getrennt', 'verbindung abbruch', 'disconnect'),
      setting('Mitteilung vom Browser', 'system benachrichtigung push erlauben', () => 'Notification' in window ? Switch('Auch als Mitteilung vom Browser zeigen', Notes.s.peek().system && Notification.permission === 'granted', setSystemNotes) : null),
      setting('Test-Mitteilung', 'ausprobieren probe', () => Btn('Test-Mitteilung', () => Notes.post('DigiFit', 'So sehen Hinweise aus.', 'test'))),
    ]],
  ] },
  { id: 'UHR', title: 'Uhr und Geräte', sub: 'Verbinden, Wecker, Erinnerungen der Uhr', icon: 'watch', color: Hue.weight, blocks: [
    ['Verbindung', [
      setPage('Uhr', 'verbinden koppeln trennen bluetooth zeus', 'UHR', () => { const u = Watch.ui(); return u.demo ? 'Vorführung ohne Uhr' : (u.name && Watch.linked(u) ? u.name + ', ' : '') + LINK[u.status]; }),
      setPage('Waagen und Gurte', 'brustgurt waage sensoren bluetooth', 'WAAGEN'),
    ]],
    ['Auf der Uhr', [
      setWatch('Live-Messung', 'puls dauerhaft messen', 'LIVE_TOGGLE', u => u.liveOn, () => Watch.toggleLive(), true),
      setWatch('Beim Anheben einschalten', 'display handgelenk aufwecken', 'WRIST', u => u.wrist, v => { Watch.up({ wrist: v }); Watch.driver?.wrist?.(v); }),
      setWatch('Nicht stören', 'ruhe stumm nacht', 'DND', u => u.dnd, v => { Watch.up({ dnd: v }); Watch.driver?.dnd?.(v); }),
      setRemind('Bewegungs-Erinnerung', 'aufstehen sitzen', 'move', [30, 60, 90, 120]),
      setRemind('Trink-Erinnerung', 'wasser trinken', 'drink', [30, 60, 90, 120]),
      setRemind('Automatische Pulsmessung', 'herz intervall messen', 'hr', [5, 10, 30, 60]),
      setting('Uhr nicht verbunden', '', () => () => { const u = Watch.ui(); return u.status === 'CONNECTED' || u.demo ? null : P('Verbinde zuerst deine Uhr, dann kannst du diese Schalter ändern.', 'amber'); }),
      setPage('Wecker', 'alarm aufwachen klingeln', 'UHR', () => count(Watch.ui().alarms.filter(a => a.enabled).length, 'Keiner an', '1 Wecker an', 'Wecker an')),
    ], 'Mitteilungen und Wetter schickt nur die Handy-App an die Uhr. Ein Browser darf das nicht.'],
  ] },
  { id: 'TRAINING', title: 'Training', sub: 'Sprach-Coach, Rennen, Regenradar, Plan', icon: 'directions_run', color: Hue.steps, blocks: [
    ['Beim Training', [
      setSwitch('Sprach-Coach', 'ansage stimme vorlesen kilometer pulszonen', Run.voice, { hint: 'Sagt Pulszonen, Kilometer und alle 10 Minuten einen Zwischenstand an' }),
      setSwitch('Regenradar auf der Karte', 'wetter regen karte', RadarOn),
      setting('Rennen gegen dich selbst', 'bestzeit letztes mal strecke vergleich schneller', () => [h('b.setname', 'Rennen gegen dich selbst'), () => Segmented(RACE_MODES.map(m => m[1]), Math.max(0, RACE_MODES.findIndex(m => m[0] === Run.raceMode())), i => Run.raceMode(RACE_MODES[i][0]))]),
    ]],
    ['Planen', [
      setPage('Trainingsplan wählen', 'ziel tage ki wochenplan', 'PLAN', () => Plans.active()?.name || 'Noch keiner gewählt'),
      setLink('Vorlieben für den KI-Trainingsplan', 'ziel bodybuilding muskeln abnehmen laufen tage geräte studio schonen methoden', () => { const p = TrainPlans.prefs(); return `${TrainPlans.goal(p.goal)[1]}, ${p.days.length === 1 ? '1 Tag' : p.days.length + ' Tage'}, ${p.minutes} min`; }, () => Nav.open('TRAINPREFS')),
      setSwitch('Nach schlechter Nacht leichter trainieren', 'schlaf tagesform müde erholung leichte fassung', setField(Tuning.s, 'training'), { hint: 'Stellt die Einheit nach wenig Schlaf oder bei niedriger Tagesform leichter ein. Umschalten geht immer.' }),
      setLink('Alter und Gewicht für Pulszonen', 'körperdaten maximalpuls', () => `${profile().age} Jahre, ${profile().weightKg} kg`, () => openSet('ICH')),
      setPage('Training nachtragen', 'vergessen eintragen manuell', 'NACHTRAGEN'),
    ]],
  ] },
  { id: 'ESSEN', title: 'Essen und Einkauf', sub: 'Vorlieben, Märkte, Vorrat, Zutaten teilen', icon: 'restaurant', color: Hue.food, blocks: [
    ['Essensplan', [
      setLink('Vorlieben und Unverträglichkeiten', 'allergie vegan vegetarisch laktose gluten mag ich nicht ernährungsweise', '', () => Nav.open('MEALPREFS')),
      setSwitch('Günstig einkaufen', 'sparen preis', setField(MealPlans.prefs, 'cheap')),
      setSwitch('Vorkochen für zwei Tage', 'meal prep reste', setField(MealPlans.prefs, 'repeat')),
      setSwitch('Nach hartem Training mehr essen', 'sport kalorien eiweiß kohlenhydrate snack verbrauch', setField(Tuning.s, 'food'), { hint: 'Erhöht das Kalorienziel für diesen Tag und schlägt dir etwas Passendes vor.' }),
      setSwitch('Kalorienziel jede Woche prüfen', 'kcal anpassen gewicht abnehmen verbrauch vorschlag', setField(KcalGoal.s, 'on'), { hint: 'Rechnet aus Essen und Gewicht nach und schlägt dir ein neues Ziel vor. Geändert wird nur, was du annimmst.' }),
    ]],
    ['Einkaufen', [
      setPage('Postleitzahl und Märkte', 'plz supermarkt angebote prospekt rewe edeka lidl aldi', 'ANGEBOTE', () => { const p = Offers.prefs(); return p.plz ? `${p.plz}, ${count(p.markets.length, 'kein Markt', '1 Markt', 'Märkte')}` : ''; }),
      setLink('Gemeinsame Einkaufsliste', 'familie teilen einladen code zusammen einkaufen partner wg', () => { const n = FamilyList.others().map(m => m.name); return !FamilyList.on() ? 'Mit der Familie einkaufen, alle sehen dieselbe Liste' : n.length ? 'Mit ' + FamilyRules.names(n) : 'Noch ist niemand dabei'; }, () => Nav.open('FAMILIE')),
      setting('Zutaten an die Zentrale', 'einkaufsliste teilen fluselo', () => () => { const me = Cloud.loggedIn(); return [Switch('Zutaten an die Einkaufsliste der Zentrale geben', MealShare.on(), v => v ? MealShare.set(true) : MealShare.stop().catch(() => { }), { disabled: !me }), setHint(me ? 'Zutat, Menge und Tag liegen dann auf dem DigiFit-Server.' : 'Dafür musst du angemeldet sein.')]; }),
      setSwitch('Eingekauftes kommt von selbst in den Vorrat', 'abhaken vorrat automatisch einkaufsliste', AutoStock.on, { hint: 'Sobald du es auf der Einkaufsliste abhakst. Gewürze und Haushaltssachen bleiben draußen.' }),
      setLink('Erinnerung, bevor etwas abläuft', 'vorrat mhd haltbarkeit', () => { const r = Pantry.remind(); return r.on ? `An, um ${clockOf(r.minute)} Uhr` : 'Aus'; }, () => openSet('HINWEISE')),
    ]],
  ] },
  { id: 'GESUNDHEIT', title: 'Gesundheit', sub: 'Blutzucker, Zyklus, Verlauf', icon: 'monitor_heart', color: Hue.pressure, blocks: [
    ['Wohlbefinden', [
      setting('Blutzucker-Einheit', 'mg/dl mmol/l diabetes glukose zucker', () => [h('b.setname', 'Blutzucker in'), () => Segmented(['mg/dl', 'mmol/l'], Glucose.mmol() ? 1 : 0, i => Glucose.mmol(i === 1))]),
      setPage('Zielbereich für Blutzucker', 'mg/dl mmol/l diabetes glukose grenze', 'WERTE', () => { const r = Glucose.range(), mm = Glucose.mmol(); return r ? `${Glucose.show(r[0], mm)} bis ${Glucose.show(r[1], mm)} ${Glucose.unit(mm)}` : 'Keiner eingetragen'; }),
      setSwitch('Zyklus-Tracking nutzen', 'periode regel eisprung', Well.cycleOn, { hint: 'Bleibt nur in diesem Browser' }),
    ]],
    ['Messwerte', [setPage('Verlauf holen und exportieren', 'statistik csv alles neu', 'STATISTIK')], 'Health Connect und Apple Health gibt es nur in der Handy-App.'],
  ] },
  { id: 'PRIVAT', title: 'Datenschutz und Freunde', head: 'Datenschutz', sub: 'Einwilligungen, KI, Feed, Live', icon: 'lock', color: Hue.oxygen, blocks: [
    ['Deine Einwilligungen', [
      setting('Gesundheitsdaten auf dem Server', 'einwilligung dsgvo widerrufen hochladen sicherung', () => HealthSwitch('Gesundheitsdaten auf dem DigiFit-Server speichern')),
      setting('KI-Funktionen', 'einwilligung coach claude anthropic foto widerrufen', () => () => Switch('KI-Funktionen (Coach, Pläne, Fotos)', Consent.ai(), v => Consent.set('ai', v))),
      setPage('Wortlaut lesen und Daten löschen', 'einwilligung server löschen datenschutz', 'RECHT'),
    ]],
    ['Freunde', [
      setting('Trainings im Feed teilen', 'freunde beitrag', () => [FeedShareSwitch(), setHint('Geteilt werden Sportart, Dauer, Strecke, Kalorien und dein Durchschnittspuls.')]),
      setting('Live-Standort beim Training', 'freunde sehen karte', LiveShareSwitch),
      setPage('Name und Freunde verwalten', 'benutzername profil anzeigename blockieren', 'KONTO'),
    ]],
  ] },
  { id: 'DATEN', title: 'Sichern und Umziehen', sub: 'Sicherung, neues Gerät, Import, Export', icon: 'cloud', color: Hue.water, blocks: [
    ['Behalten', [
      setPage('Sicherung auf dem Server', 'backup cloud zurückholen wiederherstellen', 'KONTO', () => !Pro.active() ? 'Gehört zu DigiFit Pro' : Backup.last() ? `Zuletzt ${dt(Backup.last(), { day: 'numeric', month: 'long' })}, ${fTime(Backup.last())} Uhr` : 'Noch keine'),
      setPage('Umzug auf ein anderes Gerät', 'handywechsel datei passwort übertragen backup browser', 'UMZUG', 'Alles in einer Datei, ohne Server'),
    ]],
    ['Holen und weitergeben', [
      setPage('Import', 'gpx tcx csv strava garmin komoot myfitnesspal', 'IMPORT', 'Strava, Garmin, Komoot, MyFitnessPal'),
      setWhen(() => Strava.visible(), setLink('Trainings von selbst zu Strava', 'strava automatisch hochladen verbinden teilen', () => StravaRules.label(Strava.now()), () => Nav.open('STRAVA'))),
      setLink('Messwerte als Tabelle speichern', 'export csv excel', 'CSV-Datei für Excel und andere Programme', shareWatchCsv),
      setPage('Daten in diesem Browser löschen', 'alles löschen leeren zurücksetzen', 'KONTO'),
    ]],
  ] },
  { id: 'APP', title: 'App und Hilfe', sub: 'Installieren, Anleitungen, Kontakt, Rechtliches', icon: 'help', color: '#7C7F8A', blocks: [
    ['Auf dem Handy oder PC installieren', [setting('Als App installieren', 'startbildschirm home-bildschirm symbol offline update version', InstallInfo)], 'Neue Versionen kommen von selbst, sobald du DigiFit mit Internet öffnest.'],
    ['Hilfe', [
      setPage('Anleitungen', 'hilfe verbinden schritt für schritt', 'ANLEITUNG'),
      setPage('Alle Funktionen', 'übersicht seiten liste', 'ALLE'),
      setLink('Hilfe und Kontakt', 'support e-mail fragen problem', LEGAL.MAIL, () => { location.href = 'mailto:' + LEGAL.MAIL; }),
      setLink('System-Log teilen', 'fehler protokoll support', 'Hilft beim Finden von Fehlern mit der Uhr', shareWatchLog),
    ]],
    ['Rechtliches', [setPage('Impressum, Datenschutz und AGB', 'rechtliches lizenzen', 'RECHT')]],
  ] },
];
const setArea = id => SETTINGS.find(a => a.id === id) || SETTINGS[0];
/** Alle Einstellungen für die Suche als [Bereich, Einstellung, Wörter] */
const allSettings = () => SETTINGS.flatMap(a => a.blocks.flatMap(([head, items]) => items.filter(s => s.words && (!s.when || untrack(s.when))).map(s => [a, s, `${s.words} ${head} ${a.title}`])));
/** Treffer der Suche als [Bereich, Einstellungen], der beste Bereich zuerst */
function findSettings(q) {
  const l = allSettings(), out = new Map(); Finder.find(q, l.map(([, s, w]) => [s.title, w])).forEach(i => { const [a, s] = l[i]; out.set(a, [...out.get(a) || [], s]); }); return [...out];
}
// ------------------------------------------------------------ Seiten
const AreaRow = (ic, color, title, sub, onclick) => h('button.setlink.area', { type: 'button', onclick }, IconChip(ic, color, 36), h('span.grow', h('b', title), typeof sub === 'function' ? () => h('small', sub()) : h('small', sub)), icon('chevron_right', 22));
function SettingsPage() {
  /* Die Suche hängt am Eintrag im Verlauf: „Zurück“ zeigt die Treffer wieder, ein neuer Besuch beginnt leer */
  const q = Nav.states[Nav.i].q ??= sig(''), box = SearchBox('Einstellung suchen, z. B. Schrift', q), group = ids => Panel(ids.map(setArea).map(a => AreaRow(a.icon, a.color, a.title, a.sub, () => openSet(a.id)))); box.input.value = q.peek();
  return [box, () => {
    if (q().trim()) { const hits = findSettings(q()); return hits.length ? hits.map(([a, items]) => [Sect(a.title), Panel(items.map(s => untrack(s.row)))]) : P('Nichts gefunden. Versuch ein anderes Wort, z. B. „Mitteilungen“ oder „Uhr“.'); }
    return [Panel(AreaRow('account_circle', DEST.KONTO.color, 'Konto', () => DEMO ? 'Vorführung' : Cloud.session()?.email || 'Nicht angemeldet', () => Router.open('KONTO')), AreaRow('workspace_premium', DEST.PRO.color, 'DigiFit Pro', () => Pro.describe(), () => Router.open('PRO'))),
      group(['ICH', 'AUSSEHEN', 'BEREICHE', 'HINWEISE', 'UHR']), group(['TRAINING', 'ESSEN', 'GESUNDHEIT']), group(['PRIVAT', 'DATEN', 'APP'])];
  }];
}
const SettingsAreaPage = id => { const a = setArea(id); return [a.note ? P(a.note, 'dim') : null, a.blocks.map(([head, items, note]) => [Sect(head), Panel(items.map(s => s.row())), note ? setHint(note) : null])]; };
