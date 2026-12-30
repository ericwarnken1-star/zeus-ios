import SwiftUI
import UserNotifications

// Alle Einstellungen der App an einem Ort. Jede Einstellung steht genau einmal in `SettingsArea.blocks`: Daraus entstehen
// die Seiten je Bereich und die Suche. Eine neue Einstellung bitte dort eintragen, auch wenn ihr Schalter zusätzlich
// auf einer anderen Seite steht. Bereiche und Reihenfolge sind auf Android (ui/SettingsHub.kt), iPhone und
// im Web (js/ui-einstellungen.js) gleich.

/// Die Bereiche der Einstellungen. Der Name ist gleich dem in `Dest`, damit jede Seite normal geöffnet werden kann.
enum SettingsArea: String, CaseIterable, Identifiable {
    case setIch, setAussehen, setBereiche, setHinweise, setUhr
    case setTraining, setEssen, setGesundheit
    case setPrivat, setDaten, setApp

    var id: String { rawValue }
    var dest: Dest { Dest(rawValue: rawValue) ?? .einstellungen }

    static let groups: [[SettingsArea]] = [[.setIch, .setAussehen, .setBereiche, .setHinweise, .setUhr], [.setTraining, .setEssen, .setGesundheit], [.setPrivat, .setDaten, .setApp]]

    var title: String {
        switch self {
        case .setIch: return "Körper und Ziele"
        case .setAussehen: return "Aussehen"
        case .setBereiche: return "Meine Bereiche"
        case .setHinweise: return "Mitteilungen und Erinnerungen"
        case .setUhr: return "Uhr und Geräte"
        case .setTraining: return "Training"
        case .setEssen: return "Essen und Einkauf"
        case .setGesundheit: return "Gesundheit"
        case .setPrivat: return "Datenschutz und Freunde"
        case .setDaten: return "Sichern und Umziehen"
        case .setApp: return "App und Hilfe"
        }
    }
    /// Überschrift der Seite
    var head: String {
        switch self {
        case .setHinweise: return "Mitteilungen"
        case .setPrivat: return "Datenschutz"
        default: return title
        }
    }
    var sub: String {
        switch self {
        case .setIch: return "Alter, Gewicht, Schritte, Kalorien, Wasser"
        case .setAussehen: return "Design, Schrift, Farben, Startseite"
        case .setBereiche: return "Ausblenden, was du nicht brauchst"
        case .setHinweise: return "Puls, Schlaf, Schrittziel, Blutdruck, Vorrat"
        case .setUhr: return "Verbinden, Wecker, Erinnerungen, Sensoren"
        case .setTraining: return "Sprach-Coach, Rennen, Regenradar, Plan"
        case .setEssen: return "Vorlieben, Märkte, Vorrat, Zutaten teilen"
        case .setGesundheit: return "Apple Health, Zyklus, Blutzucker"
        case .setPrivat: return "Einwilligungen, KI, Feed, Live"
        case .setDaten: return "Sicherung, neues iPhone, Import, Export"
        case .setApp: return "Anleitungen, Kontakt, Rechtliches"
        }
    }
    var symbol: String {
        switch self {
        case .setIch: return "target"
        case .setAussehen: return "paintbrush.fill"
        case .setBereiche: return "square.grid.2x2.fill"
        case .setHinweise: return "bell.fill"
        case .setUhr: return "applewatch"
        case .setTraining: return "figure.run"
        case .setEssen: return "fork.knife"
        case .setGesundheit: return "heart.fill"
        case .setPrivat: return "lock.fill"
        case .setDaten: return "icloud.fill"
        case .setApp: return "questionmark"
        }
    }
    var color: Color {
        switch self {
        case .setIch, .setEssen: return Hue.food
        case .setAussehen: return Hue.stress
        case .setBereiche: return Color(hex: 0x8e6bff)
        case .setHinweise: return Hue.pulse
        case .setUhr: return Hue.weight
        case .setTraining: return Hue.steps
        case .setGesundheit: return Hue.pressure
        case .setPrivat: return Hue.oxygen
        case .setDaten: return Hue.water
        case .setApp: return Color(hex: 0x7c7f8a)
        }
    }
}

/// Eine Einstellung: `title` und `words` sind für die Suche, `view` ist die Zeile
struct Setting: Identifiable {
    let title: String
    let words: String
    let view: () -> AnyView
    var id: String { title }
}

struct SettingsBlock: Identifiable {
    let title: String
    var note = ""
    let items: [Setting]
    var id: String { title }
}

// MARK: - Zeilen

/// Zeile, die eine Seite öffnet; darunter steht der aktuelle Stand
private struct SmartWakeLink: View {
    @ObservedObject private var s = SmartAlarm.shared
    var body: some View {
        SetLink("Smart-Wecker", s.plan.on ? "Spätestens \(SmartWake.clock(s.plan.minute))" : "Aus") { Guides.shared.jump = "smartwecker"; Router.shared.open(.uhr) }
    }
}

private struct SetLink: View {
    let title: String
    let value: String
    let action: () -> Void
    init(_ title: String, _ value: String = "", action: @escaping () -> Void) { self.title = title; self.value = value; self.action = action }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                SetText(title: title, hint: value)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct SetText: View {
    let title: String
    var hint = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(HUDFont.body(17)).foregroundColor(Palette.text)
            if !hint.isEmpty { Text(hint).font(HUDFont.body(14)).foregroundColor(Palette.dim) }
        }
        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
    }
}

/// Schalter, auf Wunsch mit einer Zeile Erklärung darunter
private struct SetSwitch: View {
    let title: String
    let hint: String
    @Binding var on: Bool
    @Environment(\.palette) private var pal
    init(_ title: String, _ hint: String = "", on: Binding<Bool>) { self.title = title; self.hint = hint; _on = on }
    var body: some View { Toggle(isOn: $on) { SetText(title: title, hint: hint) }.tint(pal.accent) }
}

/// Schalter für einen Wert in den UserDefaults
private struct StoredSwitch: View {
    let title: String
    let hint: String
    @AppStorage private var on: Bool
    init(_ title: String, _ hint: String = "", key: String, standard: Bool) {
        self.title = title; self.hint = hint
        _on = AppStorage(wrappedValue: standard, key)
    }
    var body: some View { SetSwitch(title, hint, on: $on) }
}

/// Zahl mit − und +
private struct SetStep: View {
    let text: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    init(_ text: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ step: Double) { self.text = text; _value = value; self.range = range; self.step = step }
    var body: some View { Stepper(value: $value, in: range, step: step) { SetText(title: text) } }
}
private func asDouble(_ b: Binding<Int>) -> Binding<Double> { Binding(get: { Double(b.wrappedValue) }, set: { b.wrappedValue = Int($0.rounded()) }) }

/// Zeichnet den Inhalt neu, sobald sich `store` ändert
private struct Following<O: ObservableObject, V: View>: View {
    @ObservedObject private var store: O
    private let content: (O) -> V
    init(_ store: O, @ViewBuilder _ content: @escaping (O) -> V) { _store = ObservedObject(wrappedValue: store); self.content = content }
    var body: some View { content(store) }
}

/// Wie `Following`, für die Uhr
private struct WithWatch<V: View>: View {
    @EnvironmentObject private var w: WatchManager
    private let content: (WatchManager) -> V
    init(@ViewBuilder _ content: @escaping (WatchManager) -> V) { self.content = content }
    var body: some View { content(w) }
}

private struct WithBody<V: View>: View {
    @EnvironmentObject private var w: WatchManager
    private let content: (WorkoutSession) -> V
    init(@ViewBuilder _ content: @escaping (WorkoutSession) -> V) { self.content = content }
    var body: some View { Following(w.workout) { content($0) } }
}

/// Zeile, die ein Blatt öffnet
private struct SetSheet<V: View>: View {
    let title: String
    let sheet: () -> V
    @State private var open = false
    @Environment(\.palette) private var pal
    init(_ title: String, @ViewBuilder sheet: @escaping () -> V) { self.title = title; self.sheet = sheet }
    var body: some View { SetLink(title) { open = true }.sheet(isPresented: $open) { sheet().environment(\.palette, pal) } }
}

/// Zeile, die eine Datei zum Teilen erstellt
private struct SetShare: View {
    let title: String
    let hint: String
    let make: (WatchManager) -> URL?
    @EnvironmentObject private var w: WatchManager
    @State private var url: URL?
    init(_ title: String, _ hint: String, make: @escaping (WatchManager) -> URL?) { self.title = title; self.hint = hint; self.make = make }
    var body: some View { SetLink(title, hint) { url = make(w) }.sheet(item: $url) { ShareSheet(items: [$0]) } }
}

/// Erinnerung, die auf der Uhr läuft
private struct WatchReminderRow: View {
    let title: String
    @Binding var on: Bool
    @Binding var interval: Int
    let options: [Int]
    let send: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SetSwitch(title, on: Binding(get: { on }, set: { on = $0; send() }))
            if on {
                HStack {
                    Text("Alle").font(HUDFont.body(15)).foregroundColor(Palette.dim)
                    Picker("Alle", selection: Binding(get: { nearest }, set: { interval = $0; send() })) {
                        ForEach(options, id: \.self) { Text("\($0) Minuten").tag($0) }
                    }.pickerStyle(.menu)
                }
            }
        }
    }
    private var nearest: Int { options.min { abs($0 - interval) < abs($1 - interval) } ?? options[0] }
}

/// Hinweis, wenn iOS die Mitteilungen von DigiFit sperrt
struct NotesOff: View {
    @State private var denied = false
    @Environment(\.scenePhase) private var phase
    var body: some View {
        VStack(spacing: 0) {
            if denied {
                Panel {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Mitteilungen von DigiFit sind auf deinem iPhone ausgeschaltet. So kommt keine davon an.").font(HUDFont.body(16)).foregroundColor(Palette.amber)
                        Button("Mitteilungen erlauben") { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) } }.buttonStyle(HUDButtonStyle(filled: true))
                    }
                }
            }
        }
        .task(id: phase) { denied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied }
    }
}

private struct StravaRow: View {
    @State private var open = false
    @Environment(\.palette) private var pal
    var body: some View {
        Following(Strava.shared) { s in SetLink("Trainings von selbst zu Strava", StravaRules.label(s.state)) { open = true } }
            .sheet(isPresented: $open) { StravaView().environment(\.palette, pal) }
    }
}

// MARK: - Alle Einstellungen

@MainActor
private func row<V: View>(_ title: String, _ words: String, @ViewBuilder _ view: @escaping () -> V) -> Setting {
    Setting(title: title, words: words, view: { AnyView(view()) })
}
@MainActor
private func link(_ title: String, _ words: String, _ to: Dest, _ value: String = "") -> Setting {
    row(title, words) { SetLink(title, value) { Router.shared.open(to) } }
}
private func clock(_ m: Int) -> String { String(format: "%02d:%02d", m / 60, m % 60) }

@MainActor
extension SettingsArea {
    var blocks: [SettingsBlock] {
        switch self {
        case .setIch: return Self.ich()
        case .setAussehen: return Self.aussehen()
        case .setBereiche: return Self.bereiche()
        case .setHinweise: return Self.hinweise()
        case .setUhr: return Self.uhr()
        case .setTraining: return Self.training()
        case .setEssen: return Self.essen()
        case .setGesundheit: return Self.gesundheit()
        case .setPrivat: return Self.privat()
        case .setDaten: return Self.daten()
        case .setApp: return Self.app()
        }
    }

    private static func ich() -> [SettingsBlock] {
        let alter = row("Alter", "geburtstag jahre pulszonen maximalpuls") {
            WithBody { s in SetStep("Alter: \(s.age) Jahre", asDouble(Binding(get: { s.age }, set: { s.age = $0 })), 10...99, 1) }
        }
        let gewicht = row("Gewicht", "kg kilo körpergewicht") {
            WithBody { s in SetStep("Gewicht: \(s.weight) kg", asDouble(Binding(get: { s.weight }, set: { s.weight = $0 })), 30...250, 1) }
        }
        let sex = row("Geschlecht", "mann frau") {
            Following(BodyStore.shared) { b in
                Segmented(options: [(1, "Mann"), (0, "Frau"), (2, "Keine Angabe")], selection: Binding(get: { b.info.male.map { $0 ? 1 : 0 } ?? 2 }, set: { b.setMale($0 == 2 ? nil : $0 == 1) }))
            }
        }
        let bedarf = row("Größe, Bewegung und Kalorienziel ausrechnen", "grundumsatz bedarf abnehmen zunehmen cm") {
            SetSheet("Größe, Bewegung und Kalorienziel ausrechnen") { BodyView() }
        }
        let schritte = row("Schritte", "schrittziel ziel") {
            Following(NutritionStore.shared) { n in SetStep("Schritte: \(whole(n.goals.steps))", goal(\.steps), 2000...25000, 500) }
        }
        let kcal = row("Kalorien", "kalorienziel kcal ziel essen") {
            Following(NutritionStore.shared) { n in SetStep("Kalorien: \(whole(n.goals.kcal)) kcal", goal(\.kcal), 1200...4500, 50) }
        }
        let wasser = row("Wasser", "wasserziel trinken ml ziel") {
            Following(NutritionStore.shared) { n in SetStep("Wasser: \(whole(n.goals.waterMl)) ml", goal(\.waterMl), 1000...5000, 250) }
        }
        let mehr = row("Eiweiß und Wunschgewicht", "protein zielgewicht abnehmen") {
            Following(NutritionStore.shared) { n in
                SetLink("Eiweiß und Wunschgewicht", String(format: "%.1f g je kg", locale: german, n.goals.proteinPerKg) + (n.goals.targetKg.map { String(format: ", Ziel %.1f kg", locale: german, $0) } ?? "")) { Router.shared.open(.ziele) }
            }
        }
        return [SettingsBlock(title: "Dein Körper", note: "Daraus rechnet die App Pulszonen und Kalorien.", items: [alter, gewicht, sex, bedarf]),
                SettingsBlock(title: "Ziele am Tag", items: [schritte, kcal, wasser, mehr])]
    }
    private static func goal(_ k: WritableKeyPath<NutritionStore.Goals, Double>) -> Binding<Double> {
        Binding(get: { NutritionStore.shared.goals[keyPath: k] }, set: { NutritionStore.shared.goals[keyPath: k] = $0 })
    }
    private static func whole(_ v: Double) -> String { Int(v).formatted(.number.locale(german)) }

    private static func aussehen() -> [SettingsBlock] {
        let design = link("Design", "glas warm cyber schlicht dunkel hell dunkelmodus hellmodus theme", .aussehen, AppDesign.current.label)
        let herz = link("Herz und Farbe", "herzstil akzentfarbe", .aussehen)
        let gross = row("Größere Schrift", "schriftgröße text lesen groß") { StoredSwitch("Größere Schrift", "Alle Texte und Zahlen etwas größer", key: "zeus.bigText", standard: false) }
        let kontrast = row("Mehr Kontrast", "lesen hell deutlich sehen") { StoredSwitch("Mehr Kontrast", "Nebentexte heller, Flächen deckend statt gläsern", key: "zeus.contrast", standard: false) }
        let bauen = row("Startseite bearbeiten", "widgets kacheln anordnen verschieben") { SetLink("Startseite bearbeiten") { Router.shared.editHomePage() } }
        let figur = row("Fluselo auf der Startseite", "figur maskottchen herz") {
            Following(FluseloBuddy.shared) { b in SetSwitch("Fluselo neben dem Herz zeigen", on: Binding(get: { b.saved.home }, set: { b.showOnHome($0) })) }
        }
        let liste = row("Menü als Liste", "mehr scheibe drehen rad") { StoredSwitch("Menü „Mehr“ als Liste", "Aus: als Scheibe zum Drehen", key: "menu.list", standard: false) }
        let zurueck = row("Startseite zurücksetzen", "standard widgets kacheln") {
            SetLink("Startseite zurücksetzen") { HomeStore.shared.undoable("Startseite zurückgesetzt") { HomeStore.shared.resetToDefault() } }
        }
        let tour = row("Einführung noch einmal ansehen", "tour hilfe erster start") { SetLink("Einführung noch einmal ansehen") { Intro.shared.open() } }
        return [SettingsBlock(title: "Design", items: [design, herz]),
                SettingsBlock(title: "Lesbarkeit", items: [gross, kontrast]),
                SettingsBlock(title: "Startseite und Menü", items: [bauen, figur, liste, zurueck, tour])]
    }

    private static func bereiche() -> [SettingsBlock] {
        let wahl = row("Meine Bereiche", "ausblenden einblenden verstecken menü aufräumen weniger übersichtlich anpassen training essen coach freunde zyklus medikamente fluselo") { AreaSwitches() }
        return [SettingsBlock(title: "Das brauche ich", note: "Was du ausschaltest, verschwindet aus dem Menü und von der Startseite. Deine Daten bleiben, Erinnerungen laufen weiter, und über die Suche findest du alles wieder.", items: [wahl])]
    }

    private static func note(_ title: String, _ words: String, _ key: ReferenceWritableKeyPath<Notifier, Bool>) -> Setting {
        row(title, words) {
            Following(Notifier.shared) { n in SetSwitch(title, on: Binding(get: { n[keyPath: key] }, set: { n[keyPath: key] = $0 })) }
        }
    }

    private static func hinweise() -> [SettingsBlock] {
        let hoch = row("Hoher Puls", "warnung herz grenze bpm") { Following(Notifier.shared) { n in HighPulse(n: n) } }
        let ruhe = row("Ruhepuls-Warnung", "auffällig hoch niedrig grenze herz bpm") { Following(Notifier.shared) { n in RestPulse(n: n) } }
        let ziel = note("Schrittziel erreicht", "schritte", \.stepGoal)
        let schlaf = note("Schlafbericht am Morgen", "schlaf nacht", \.sleepReport)
        let bett = row("Schlafenszeit", "bett müde schlaf erinnerung") {
            WithWatch { w in
                Following(Notifier.shared) { n in
                    SetSwitch("30 Minuten vor der Schlafenszeit", on: Binding(get: { n.bedtime }, set: { n.bedtime = $0; n.scheduleBedtime(Recovery.today(w).bedtime) }))
                }
            }
        }
        let woche = note("Wochenrückblick am Sonntag", "woche rückblick wochenbericht story bilder", \.weeklyReport)
        let stups = row("Fluselo stupst dich an", "anstupser schritte trinken bewegen motivation maskottchen uhrzeit") { NudgeSwitch() }
        let druck = row("Blutdruck messen", "messgerät erinnerung uhrzeit") {
            Following(BPReminder.shared) { r in
                VStack(alignment: .leading, spacing: 8) {
                    SetSwitch("Blutdruck messen", on: Binding(get: { r.on }, set: { r.set(on: $0, minutes: r.minutes) }))
                    if r.on { SetLink("Uhrzeiten", r.minutes.map(clock).joined(separator: ", ")) { Router.shared.open(.blutdruck) } }
                }
            }
        }
        let medis = row("Medikamente", "tabletten pillen einnahme erinnerung") {
            Following(Wellness.shared) { s in
                let n = s.meds.filter(\.on).count
                SetLink("Medikamente", n == 0 ? "Keine Erinnerung" : n == 1 ? "1 Medikament mit Erinnerung" : "\(n) Medikamente mit Erinnerung") { Router.shared.open(.medis) }
            }
        }
        let vorrat = row("Vorrat läuft ab", "mhd haltbarkeit lebensmittel erinnerung") { Following(Pantry.shared) { p in PantryNote(p: p) } }
        let trinken = link("Bewegen und Trinken", "erinnerung pause wasser aufstehen vibrieren", .setUhr, "Kommt direkt von der Uhr")
        let akku = note("Uhr-Akku unter 20 %", "batterie laden", \.lowBattery)
        let weg = note("Uhr getrennt", "verbindung abbruch", \.disconnect)
        let health = note("Apple Health aktualisiert", "gesundheit", \.healthDone)
        let test = row("Test-Mitteilung", "ausprobieren probe") { Button("Test-Mitteilung") { Notifier.shared.test() }.buttonStyle(HUDButtonStyle()) }
        return [SettingsBlock(title: "Puls", items: [hoch, ruhe]),
                SettingsBlock(title: "Tag und Schlaf", items: [ziel, schlaf, bett, woche]),
                SettingsBlock(title: "Erinnerungen", items: [stups, druck, medis, vorrat, trinken]),
                SettingsBlock(title: "Uhr und App", note: "Die Mitteilungen erscheinen auf dem iPhone und, wenn die Uhr iPhone-Mitteilungen anzeigen darf, auch auf der Uhr. WhatsApp, Anrufe und andere Apps zeigt die Uhr direkt über iOS an, dafür braucht es DigiFit nicht.",
                              items: [akku, weg, health, test])]
    }

    private static func uhr() -> [SettingsBlock] {
        let verbinden = row("Uhr", "verbinden koppeln trennen bluetooth zeus") {
            WithWatch { w in SetLink("Uhr", w.demo ? "Vorführung ohne Uhr" : w.status.text) { Router.shared.open(.uhr) } }
        }
        let gurte = link("Waagen und Gurte", "brustgurt waage sensoren bluetooth", .waagen)
        let live = row("Live-Messung", "puls dauerhaft messen") {
            WithWatch { w in SetSwitch("Live-Messung", on: Binding(get: { w.liveOn }, set: { _ in w.toggleLive() })).disabled(!w.hasLink) }
        }
        let heben = row("Beim Anheben einschalten", "display handgelenk aufwecken") {
            WithWatch { w in SetSwitch("Beim Anheben einschalten", on: Binding(get: { w.wristOn }, set: { _ in w.toggleWrist() })).disabled(!w.isConnected) }
        }
        let ruhe = row("Nicht stören", "ruhe stumm nacht") {
            WithWatch { w in SetSwitch("Nicht stören", on: Binding(get: { w.dndOn }, set: { _ in w.toggleDND() })).disabled(!w.isConnected) }
        }
        let bewegen = row("Bewegungs-Erinnerung", "aufstehen sitzen") {
            WithWatch { w in
                WatchReminderRow(title: "Bewegungs-Erinnerung", on: Binding(get: { w.moveOn }, set: { w.moveOn = $0 }), interval: Binding(get: { w.moveInterval }, set: { w.moveInterval = $0 }), options: [30, 60, 90, 120]) { w.sendSedentary() }
                    .disabled(!w.isConnected)
            }
        }
        let trinken = row("Trink-Erinnerung", "wasser trinken") {
            WithWatch { w in
                WatchReminderRow(title: "Trink-Erinnerung", on: Binding(get: { w.drinkOn }, set: { w.drinkOn = $0 }), interval: Binding(get: { w.drinkInterval }, set: { w.drinkInterval = $0 }), options: [30, 60, 90, 120]) { w.sendDrink() }
                    .disabled(!w.isConnected)
            }
        }
        let puls = row("Automatische Pulsmessung", "herz intervall messen") {
            WithWatch { w in
                WatchReminderRow(title: "Automatische Pulsmessung", on: Binding(get: { w.hrMonOn }, set: { w.hrMonOn = $0 }), interval: Binding(get: { w.hrMonInterval }, set: { w.hrMonInterval = $0 }), options: [5, 10, 30, 60]) { w.sendHrMon() }
                    .disabled(!w.isConnected)
            }
        }
        // Ohne Suchwörter: gehört nur auf die Seite, nicht in die Suche
        let ohne = row("Uhr nicht verbunden", "") {
            WithWatch { w in
                if !w.isConnected { Text(w.linked ? "Kopple DigiFit zuerst mit der Uhr, dann kannst du diese Schalter ändern. Das geht auf der Seite „Uhr“." : "Verbinde zuerst deine Uhr, dann kannst du diese Schalter ändern.").font(HUDFont.body(15)).foregroundColor(Palette.amber) }
            }
        }
        let wecker = row("Wecker", "alarm aufwachen klingeln") {
            WithWatch { w in
                let n = w.alarms.filter(\.enabled).count
                SetLink("Wecker", n == 0 ? "Keiner an" : n == 1 ? "1 Wecker an" : "\(n) Wecker an") { Guides.shared.jump = "wecker"; Router.shared.open(.uhr) }
            }
        }
        let smart = row("Smart-Wecker", "schlafphase leichter schlaf aufwachen sanft wecken") { SmartWakeLink() }
        let nacht = row("Nachtschutz", "einstellungen sperren verstellen nacht schlaf tastensperre uhr") {
            WithWatch { w in
                SetLink("Nachtschutz", w.night.on ? "\(NightLock.clock(w.night.from)) bis \(NightLock.clock(w.night.to))" : "Aus") { Guides.shared.jump = "nachtschutz"; Router.shared.open(.uhr) }
            }
        }
        let blatt = row("Zifferblätter", "zifferblatt watchface aussehen der uhr wechseln") {
            SetLink("Zifferblätter") { Guides.shared.jump = "zifferblatt"; Router.shared.open(.uhr) }
        }
        let texte = row("Nachrichten und Anrufe auf der Uhr", "whatsapp mitteilungen weiterleiten apps") {
            SetLink("Nachrichten und Anrufe auf der Uhr", "Schickt das iPhone selbst. So schaltest du es ein.") { Guides.shared.open = "mitteilungen"; Guides.shared.jump = "mitteilungen"; Router.shared.open(.uhr) }
        }
        return [SettingsBlock(title: "Verbindung", items: [verbinden, gurte]),
                SettingsBlock(title: "Auf der Uhr", note: "Die Erinnerungen laufen von 8 bis 20 Uhr, die Pulsmessung rund um die Uhr.", items: [live, heben, ruhe, bewegen, trinken, puls, ohne, wecker, smart, nacht, blatt]),
                SettingsBlock(title: "Vom iPhone zur Uhr", items: [texte])]
    }

    private static func training() -> [SettingsBlock] {
        let stimme = row("Sprach-Coach", "ansage stimme vorlesen kilometer pulszonen") {
            Following(RunSession.shared) { r in
                SetSwitch("Sprach-Coach", "Sagt Pulszonen, Kilometer und alle 10 Minuten einen Zwischenstand an", on: Binding(get: { r.voiceZones }, set: { r.voiceZones = $0 }))
            }
        }
        let kurz = row("Ansagen im Kurz-Training", "ansage stimme töne mini workout büro pause dehnen") {
            StoredSwitch("Ansagen im Kurz-Training", "Sagt im Kurz-Training die nächste Übung an und zählt mit Tönen herunter", key: "mini.voice", standard: true)
        }
        let radar = row("Regenradar auf der Karte", "wetter regen karte") { StoredSwitch("Regenradar auf der Karte", key: RadarStatus.key, standard: true) }
        let rennen = row("Rennen gegen dich selbst", "bestzeit letztes mal strecke vergleich schneller") {
            Following(RunSession.shared) { r in
                VStack(alignment: .leading, spacing: 8) {
                    SetText(title: "Rennen gegen dich selbst")
                    Segmented(options: RaceMode.allCases.map { ($0, $0.label) }, selection: Binding(get: { r.raceMode }, set: { r.raceMode = $0 }))
                }
            }
        }
        let sperre = row("Training auf dem Sperrbildschirm", "live aktivität dynamic island anzeige") { StoredSwitch("Training auf dem Sperrbildschirm", "Zeit, Puls und Strecke, ohne das iPhone zu entsperren", key: LiveWorkout.key, standard: true) }
        let plan = row("Vorlieben für den Trainingsplan", "ziel ziele kombinieren tage geräte schonen ki") {
            WithBody { s in
                Following(TrainPlans.shared) { t in SetLink("Vorlieben für den Trainingsplan", TrainPlans.summary(t.prefs, age: s.age)) { Router.shared.open(.trainVorlieben) } }
            }
        }
        let zonen = row("Alter und Gewicht für Pulszonen", "körperdaten maximalpuls") {
            WithBody { s in SetLink("Alter und Gewicht für Pulszonen", "\(s.age) Jahre, \(s.weight) kg") { Router.shared.open(.setIch) } }
        }
        let schlaf = row("Nach schlechter Nacht leichter trainieren", "schlaf tagesform müde erholung leichte fassung") {
            Following(TuneStore.shared) { t in
                SetSwitch("Nach schlechter Nacht leichter trainieren", "Stellt die Einheit nach wenig Schlaf oder bei niedriger Tagesform leichter ein. Umschalten geht immer.", on: Binding(get: { t.trainingOn }, set: { t.trainingOn = $0 }))
            }
        }
        let nach = link("Training nachtragen", "vergessen eintragen manuell", .nachtragen)
        return [SettingsBlock(title: "Beim Training", items: [stimme, kurz, radar, rennen, sperre]), SettingsBlock(title: "Planen", items: [plan, schlaf, zonen, nach])]
    }

    private static func essen() -> [SettingsBlock] {
        let mag = link("Vorlieben und Unverträglichkeiten", "allergie vegan vegetarisch laktose gluten mag ich nicht ernährungsweise", .essensVorlieben)
        let billig = row("Günstig einkaufen", "sparen preis") {
            Following(MealPlans.shared) { p in SetSwitch("Günstig einkaufen", on: Binding(get: { p.prefs.cheap }, set: { p.prefs.cheap = $0 })) }
        }
        let vor = row("Vorkochen für zwei Tage", "meal prep reste") {
            Following(MealPlans.shared) { p in SetSwitch("Vorkochen für zwei Tage", on: Binding(get: { p.prefs.repeat }, set: { p.prefs.repeat = $0 })) }
        }
        let sport = row("Nach hartem Training mehr essen", "sport kalorien eiweiß kohlenhydrate snack verbrauch") {
            Following(TuneStore.shared) { t in
                SetSwitch("Nach hartem Training mehr essen", "Erhöht das Kalorienziel für diesen Tag und schlägt dir etwas Passendes vor.", on: Binding(get: { t.foodOn }, set: { t.foodOn = $0 }))
            }
        }
        let ziel = row("Kalorienziel jede Woche prüfen", "kcal anpassen gewicht abnehmen verbrauch vorschlag") {
            Following(KcalStore.shared) { k in
                SetSwitch("Kalorienziel jede Woche prüfen", "Rechnet aus Essen und Gewicht nach und schlägt dir ein neues Ziel vor. Geändert wird nur, was du annimmst.", on: Binding(get: { k.on }, set: { k.on = $0 }))
            }
        }
        let plz = link("Postleitzahl und Märkte", "plz supermarkt angebote prospekt rewe edeka lidl aldi", .angebote)
        let familie = row("Gemeinsame Einkaufsliste", "familie teilen einladen code zusammen einkaufen partner wg") {
            Following(FamilyList.shared) { f in
                SetLink("Gemeinsame Einkaufsliste", !f.state.on ? "Mit der Familie einkaufen, alle sehen dieselbe Liste" : f.state.others.isEmpty ? "Noch ist niemand dabei" : "Mit \(FamilyRules.names(f.state.others.map(\.name)))") { Router.shared.open(.familie) }
            }
        }
        let teilen = row("Zutaten an die Zentrale", "einkaufsliste teilen fluselo") {
            Following(Cloud.shared) { c in
                Following(MealShare.shared) { s in
                    SetSwitch("Zutaten an die Einkaufsliste der Zentrale geben", c.loggedIn ? "Zutat, Menge und Tag liegen dann auf dem DigiFit-Server." : "Dafür musst du angemeldet sein.", on: Binding(get: { s.on }, set: { s.on = $0 }))
                        .disabled(!c.loggedIn)
                }
            }
        }
        let hinein = row(Pantry.autoTitle, "abhaken vorrat automatisch einkaufsliste") {
            Following(Pantry.shared) { p in SetSwitch(Pantry.autoTitle, Pantry.autoHint, on: Binding(get: { p.auto }, set: { p.setAuto($0) })) }
        }
        let ab = row("Erinnerung, bevor etwas abläuft", "vorrat mhd haltbarkeit") {
            Following(Pantry.shared) { p in SetLink("Erinnerung, bevor etwas abläuft", p.remindOn ? "An, um \(clock(p.remindMinute)) Uhr" : "Aus") { Router.shared.open(.setHinweise) } }
        }
        return [SettingsBlock(title: "Essensplan", items: [mag, billig, vor, sport, ziel]), SettingsBlock(title: "Einkaufen", items: [plz, familie, teilen, hinein, ab])]
    }

    private static func gesundheit() -> [SettingsBlock] {
        let auto = row("Automatisch in Apple Health speichern", "sync uhr") {
            WithWatch { w in SetSwitch("Nach jedem Sync automatisch speichern", on: Binding(get: { w.autoHealth }, set: { w.autoHealth = $0 })) }
        }
        let druck = row("Blutdruck in Apple Health speichern", "messung") { StoredSwitch("Blutdruck auch dort speichern", key: "bp.toHealth", standard: true) }
        let zugriff = row("Zugriff auf Apple Health", "erlauben berechtigung health daten") {
            SetLink("Zugriff auf Apple Health", "In der App Health: dein Bild antippen, dann „Apps“ und „DigiFit“") { if let u = URL(string: "x-apple-health://") { UIApplication.shared.open(u) } }
        }
        let holen = link("Verlauf holen und exportieren", "statistik csv alles neu", .statistik)
        let zyklus = row("Zyklus-Tracking nutzen", "periode regel eisprung") {
            Following(Wellness.shared) { s in SetSwitch("Zyklus-Tracking nutzen", "Bleibt nur auf deinem iPhone", on: Binding(get: { s.cycleOn }, set: { s.cycleOn = $0 })) }
        }
        let zucker = row("Blutzucker-Einheit", "mg/dl mmol/l diabetes glukose zielbereich") {
            Following(GlucoseStore.shared) { g in
                VStack(alignment: .leading, spacing: 8) {
                    SetText(title: "Blutzucker-Einheit")
                    Segmented(options: [(false, "mg/dl"), (true, "mmol/l")], selection: Binding(get: { g.mmol }, set: { g.mmol = $0 }))
                    SetLink("Zielbereich") { Router.shared.open(.werte) }
                }
            }
        }
        return [SettingsBlock(title: "Apple Health", items: [auto, druck, zugriff, holen]), SettingsBlock(title: "Wohlbefinden", items: [zyklus, zucker])]
    }

    private static func privat() -> [SettingsBlock] {
        let server = row("Gesundheitsdaten auf dem Server", "einwilligung dsgvo widerrufen hochladen sicherung") {
            Following(Consent.shared) { c in SetSwitch("Gesundheitsdaten auf dem DigiFit-Server speichern", "Sicherung, Freunde, Ranglisten, Feed, Fluselo. Aus: Es wird nichts mehr hochgeladen.", on: Binding(get: { c.health }, set: { c.health = $0 })) }
        }
        let ki = row("KI-Funktionen", "einwilligung coach claude anthropic foto widerrufen") {
            Following(Consent.shared) { c in SetSwitch("KI-Funktionen (Coach, Pläne, Fotos)", "Läuft über Anthropic (USA). Daten können dort bis zu 30 Tage gespeichert werden.", on: Binding(get: { c.ai }, set: { c.ai = $0 })) }
        }
        let stimme = row("Apple-Spracherkennung für „Essen ansagen“", "mikrofon sprache spracherkennung aufnahme stimme einwilligung diktieren") {
            Following(SpeechService.shared) { s in SetSwitch("Apple bei „Essen ansagen“ zuhören lassen", "Nur wenn dein iPhone Deutsch nicht selbst erkennt. Die Aufnahme geht dann an Apple.", on: Binding(get: { s.allowed == true }, set: { s.allowed = $0 })) }
        }
        let wort = link("Wortlaut lesen und Daten löschen", "einwilligung server löschen datenschutz", .datenschutz)
        let feed = row("Trainings im Feed teilen", "freunde beitrag") {
            StoredSwitch("Meine Trainings im Feed zeigen", "Nur deine Freunde sehen Sportart, Dauer, Distanz, Kalorien und deinen Durchschnittspuls. Keine Karte, kein Standort.", key: "feed.share", standard: false)
        }
        let live = row("Live-Standort beim Training", "freunde sehen karte") {
            SetLink("Live-Standort beim Training", "Schaltest du vor jedem Training neu ein, danach ist er wieder aus") { Router.shared.open(.gps) }
        }
        let name = link("Name und Freunde verwalten", "benutzername profil anzeigename blockieren", .konto)
        return [SettingsBlock(title: "Deine Einwilligungen", items: [server, ki, stimme, wort]), SettingsBlock(title: "Freunde", items: [feed, live, name])]
    }

    private static func daten() -> [SettingsBlock] {
        let auto = row("Automatisch sichern", "backup cloud täglich") {
            Following(Backup.shared) { b in SetSwitch("Automatisch sichern", "Einmal am Tag auf den DigiFit-Server, wenn du angemeldet bist", on: Binding(get: { b.auto }, set: { b.auto = $0 })) }
        }
        let sicherung = row("Sicherung auf dem Server", "backup cloud zurückholen wiederherstellen") {
            Following(Backup.shared) { b in
                SetLink("Sicherung auf dem Server", b.last.map { "Zuletzt " + $0.formatted(.dateTime.day().month(.wide).hour().minute().locale(german)) + " Uhr" } ?? "Noch keine") { Router.shared.open(.backup) }
            }
        }
        let umzug = link("Umzug aufs neue iPhone", "handywechsel datei passwort übertragen backup", .umzug, "Alles in einer Datei, ohne Server")
        let holen = link("Import", "gpx tcx csv strava garmin komoot myfitnesspal", .importieren, "Strava, Garmin, Komoot, MyFitnessPal")
        let selbst = row("Trainings und Gewicht aus anderen Apps", "apple health watch garmin withings waage automatisch import von selbst") { AutoImportSwitch() }
        // Erst zu sehen, wenn der Server Strava freigegeben hat
        let strava = Strava.shared.visible ? [row("Trainings von selbst zu Strava", "strava automatisch hochladen verbinden synchronisieren") { StravaRow() }] : []
        let tabelle = row("Messwerte als Tabelle speichern", "export csv excel") { SetShare("Messwerte als Tabelle speichern", "CSV-Datei für Excel und andere Programme") { $0.exportCSV() } }
        return [SettingsBlock(title: "Behalten", items: [auto, sicherung, umzug]), SettingsBlock(title: "Holen und weitergeben", items: [holen] + strava + [selbst, tabelle])]
    }

    private static func app() -> [SettingsBlock] {
        let i = Bundle.main.infoDictionary
        let version = "DigiFit \(i?["CFBundleShortVersionString"] as? String ?? "") (Build \(i?["CFBundleVersion"] as? String ?? ""))"
        let stand = row("Version", "update neu aktualisieren build digifit") { SetText(title: version, hint: "Neue Versionen kommen über Apple auf dein iPhone.") }
        let hilfe = link("Anleitungen", "hilfe verbinden schritt für schritt", .anleitung)
        let alle = link("Alle Funktionen", "übersicht liste seiten", .alle)
        let mail = link("Support", "hilfe kontakt ticket e-mail fragen problem fehler melden", .support, "KI-Hilfe und Tickets ans Team")
        let log = row("System-Log teilen", "fehler protokoll support") {
            SetShare("System-Log teilen", "Hilft beim Finden von Fehlern mit der Uhr") { w in
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("zeus-log.txt")
                try? w.log.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
                return url
            }
        }
        let verbindung = row("Verbindungs-Protokoll senden", "uhr trennt getrennt abbruch verbindung bluetooth log") {
            SetShare("Verbindungs-Protokoll senden", "Zeigt, wann und warum die Uhr getrennt war. Ohne Messwerte.") { $0.linkReport() }
        }
        let recht = link("Impressum, Datenschutz und AGB", "rechtliches abo kündigen widerruf", .datenschutz)
        return [SettingsBlock(title: "Version", items: [stand]), SettingsBlock(title: "Hilfe", items: [hilfe, alle, mail, verbindung, log]), SettingsBlock(title: "Rechtliches", items: [recht])]
    }

    /// Alle Einstellungen für die Suche: Bereich, Einstellung und die Wörter, die auch zählen
    static var searchable: [(area: SettingsArea, item: Setting, words: String)] {
        allCases.flatMap { a in a.blocks.flatMap { b in b.items.filter { !$0.words.isEmpty }.map { (area: a, item: $0, words: "\($0.words) \(b.title) \(a.title)") } } }
    }

    /// Treffer der Suche nach Bereichen, der beste zuerst
    static func find(_ q: String) -> [(area: SettingsArea, items: [Setting])] {
        let all = searchable
        var out: [(area: SettingsArea, items: [Setting])] = []
        for i in Finder.find(q, in: all.map { (title: $0.item.title, words: $0.words) }) {
            if let n = out.firstIndex(where: { $0.area == all[i].area }) { out[n].items.append(all[i].item) } else { out.append((area: all[i].area, items: [all[i].item])) }
        }
        return out
    }
}

// MARK: - Schalter mit Grenzen

private struct HighPulse: View {
    @ObservedObject var n: Notifier
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SetSwitch("Hoher Puls", on: $n.highHR)
            if n.highHR { SetStep("Grenze: \(n.highHRLimit) BPM", asDouble($n.highHRLimit), 90...200, 5) }
        }
    }
}

private struct RestPulse: View {
    @ObservedObject var n: Notifier
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SetSwitch("Ruhepuls-Warnung (auffällig hoch oder niedrig)", on: $n.restingWarn)
            if n.restingWarn {
                SetStep("Obergrenze: \(n.restHigh) BPM", asDouble($n.restHigh), 70...150, 5)
                SetStep("Untergrenze: \(n.restLow) BPM", asDouble($n.restLow), 30...60, 5)
                Text("Meldet einen Ruhepuls außerhalb der Grenzen und einen Puls, der 10 Minuten lang ohne Training darüber oder darunter liegt. Ersetzt keine ärztliche Untersuchung.")
                    .font(HUDFont.body(14)).foregroundColor(Palette.dim)
            }
        }
    }
}

private struct PantryNote: View {
    @ObservedObject var p: Pantry
    @Environment(\.palette) private var pal
    private var time: Binding<Date> {
        Binding(get: { Calendar.current.date(bySettingHour: p.remindMinute / 60, minute: p.remindMinute % 60, second: 0, of: Date()) ?? Date() },
                set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); p.setRemind(true, minute: (c.hour ?? 17) * 60 + (c.minute ?? 0)) })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SetSwitch("Bevor im Vorrat etwas abläuft", on: Binding(get: { p.remindOn }, set: { p.setRemind($0) }))
            if p.remindOn {
                DatePicker(selection: time, displayedComponents: .hourAndMinute) { SetText(title: "Uhrzeit", hint: "Nur wenn heute oder morgen etwas weg muss") }
                    .environment(\.locale, german).tint(pal.accent)
            }
        }
    }
}

// MARK: - Seiten

private struct SettingsRows: View {
    let items: [Setting]
    var body: some View {
        Panel { VStack(alignment: .leading, spacing: 12) { ForEach(items) { $0.view() } } }
    }
}

private struct AreaRow: View {
    let symbol: String
    let color: Color
    let title: String
    let sub: String
    let action: () -> Void
    @Environment(\.palette) private var pal
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconChip(symbol: symbol, color: Hue.of(color, pal), size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(HUDFont.body(18, bold: true)).foregroundColor(Palette.text)
                    Text(sub).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim)
            }
            .frame(minHeight: 52).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Mehr › Einstellungen: Suche und die Bereiche
struct SettingsView: View {
    @ObservedObject private var cloud = Cloud.shared
    @State private var q = Screenshots.active ? UserDefaults.standard.string(forKey: "einstellungen.suche") ?? "" : ""
    init() {}

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PhotoSpace(.mehr)
                    SearchField("Einstellung suchen, z. B. Schrift", text: $q)
                    if q.trimmingCharacters(in: .whitespaces).isEmpty { areas } else { hits }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle("Einstellungen")
    }

    @ViewBuilder private var areas: some View {
        Panel {
            VStack(spacing: 4) {
                AreaRow(symbol: Dest.konto.symbol, color: Dest.konto.color, title: "Konto", sub: cloud.session?.email ?? "Nicht angemeldet") { Router.shared.open(.konto) }
                if Pro.salesEnabled { AreaRow(symbol: Dest.pro.symbol, color: Dest.pro.color, title: "DigiFit Pro", sub: "Abo ansehen und verwalten") { Router.shared.open(.pro) } }
            }
        }
        ForEach(SettingsArea.groups, id: \.self) { group in
            Panel {
                VStack(spacing: 4) {
                    ForEach(group) { a in AreaRow(symbol: a.symbol, color: a.color, title: a.title, sub: a.sub) { Router.shared.open(a.dest) } }
                }
            }
        }
    }

    @ViewBuilder private var hits: some View {
        let found = SettingsArea.find(q)
        if found.isEmpty { Text("Nichts gefunden. Versuch ein anderes Wort, z. B. „Mitteilungen“ oder „Uhr“.").font(HUDFont.body(16)).foregroundColor(Palette.dim).padding(4) }
        ForEach(found, id: \.area) { f in
            SectionTitle(text: f.area.title)
            SettingsRows(items: f.items)
        }
    }
}

/// Ein Bereich mit seinen Einstellungen
struct SettingsAreaView: View {
    let area: SettingsArea
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PhotoSpace(.mehr)
                    if area == .setHinweise { NotesOff() }
                    ForEach(area.blocks) { b in
                        SectionTitle(text: b.title)
                        SettingsRows(items: b.items)
                        if !b.note.isEmpty { Text(b.note).font(HUDFont.body(14)).foregroundColor(Palette.dim).padding(.horizontal, 4) }
                    }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .navigationTitle(area.head)
    }
}
