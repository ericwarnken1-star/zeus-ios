import SwiftUI

// Erster Start, Körperdaten und Schutz vor versehentlichem Löschen. Gegenstück auf Android: ui/Start.kt

// MARK: - Löschen und Nachfragen

/// Kurze Meldung unten, nach dem Löschen mit „Rückgängig“
struct FlashBar: View {
    @ObservedObject private var router = Router.shared
    var body: some View {
        ZStack {
            if !router.toast.isEmpty {
                HStack(spacing: 16) {
                    Text(router.toast).font(HUDFont.body(16, bold: true)).foregroundColor(Palette.text).lineLimit(2).padding(.vertical, 12)
                    if router.undo != nil {
                        Button("Rückgängig") { router.takeBack() }
                            .font(HUDFont.body(16, bold: true)).foregroundColor(Palette.amber).lineLimit(1).fixedSize()
                            .frame(minHeight: 48).contentShape(Rectangle())
                    }
                }
                .padding(.horizontal, 20)
                .background(GlassBackground(shape: Capsule(), veil: 0.75).shadow(color: .black.opacity(0.25), radius: 12, y: 4))
                .padding(.horizontal, 20).padding(.bottom, 10)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: router.toast)
    }
}

extension View {
    /// Meldungen von `Router.flash` auf dieser Seite zeigen. Blätter liegen über der App und brauchen es deshalb selbst.
    func flashBar() -> some View { overlay(alignment: .bottom) { FlashBar() } }
    func hideKeyboard() { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
}

/// Kreuz zum Entfernen einer Zeile, groß genug für den Daumen
struct DeleteCross: View {
    let label: String
    let action: () -> Void
    init(_ label: String, action: @escaping () -> Void) { self.label = label; self.action = action }
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(PressScale()).accessibilityLabel(label)
    }
}

/// Knopf, der vor einem Schritt nachfragt, der sich nicht zurücknehmen lässt.
/// Was sich zurückholen lässt, bekommt stattdessen `Router.flash` mit „Rückgängig“.
struct AskButton<L: View>: View {
    let title: String
    let text: String
    let yes: String
    let action: () -> Void
    let label: L
    @State private var ask = false
    init(title: String, text: String, yes: String, action: @escaping () -> Void, @ViewBuilder label: () -> L) {
        self.title = title; self.text = text; self.yes = yes; self.action = action; self.label = label()
    }
    var body: some View {
        Button { ask = true } label: { label }
            .alert(title, isPresented: $ask) {
                Button("Abbrechen", role: .cancel) {}
                Button(yes, role: .destructive, action: action)
            } message: { Text(text) }
    }
}

// MARK: - Körperdaten

/// Größe, Geschlecht, Bewegung und Ziel (body.json) bleiben nur auf dem iPhone: Die Datei steht absichtlich nicht in der Sicherungsliste,
/// weil die Einwilligung sie nicht nennt.
@MainActor
final class BodyStore: ObservableObject {
    static let shared = BodyStore()
    @Published private(set) var info = Storage.load("body.json", as: BodyInfo.self) ?? BodyInfo()

    /// Rechnet DigiFit noch mit den Durchschnittswerten (30 Jahre, 75 kg)?
    var unknown: Bool { !info.asked && UserDefaults.standard.object(forKey: "zeus.age") == nil }

    /// Was schon bekannt ist, als Text für die Felder
    func input() -> BodyInput {
        let d = UserDefaults.standard, n = NutritionStore.shared
        func has(_ k: String) -> Bool { info.asked || d.object(forKey: k) != nil }
        func text(_ v: Double) -> String { let s = String(format: "%.1f", locale: german, v); return s.hasSuffix(",0") ? String(s.dropLast(2)) : s }
        var i = BodyInput()
        if has("zeus.age"), let a = WatchManager.current?.workout.age { i.age = "\(a)" }
        if let c = info.cm { i.cm = "\(c)" }
        if let k = n.latestKg { i.kg = text(k) } else if has("zeus.weight"), let k = WatchManager.current?.workout.weight { i.kg = "\(k)" }
        i.sex = info.male == true ? 1 : info.male == false ? 0 : info.asked ? 2 : -1
        i.activity = info.activity ?? -1
        i.aim = info.aim ?? 2
        return i
    }

    /// Aus den Einstellungen: nur das Geschlecht ändern
    func setMale(_ m: Bool?) {
        info.male = m
        Storage.save(info, "body.json")
    }

    /// Leere Felder ändern nichts. `take` = das ausgerechnete Kalorienziel übernehmen
    func save(_ i: BodyInput, take: Bool) {
        guard i.problem == nil else { return }
        let n = NutritionStore.shared, w = WatchManager.current?.workout
        if let a = i.ageN { w?.age = a }
        if let k = i.kgN {
            w?.weight = Int(k.rounded())
            // Als erstes Gewicht im Verlauf, damit dort nicht „--“ steht
            if n.latestKg.map({ abs($0 - k) >= 0.1 }) ?? true { n.importWeights([WeightEntry(date: Date(), kg: k, source: "Über dich")]) }
        }
        if take, let kcal = i.goal?.kcal { n.goals.kcal = Double(kcal); KcalStore.shared.answered() }
        info = BodyInfo(cm: i.cmN, male: i.male, activity: i.activity >= 0 ? i.activity : nil, aim: i.aim <= 1 ? i.aim : nil,
                        asked: info.asked || i.ageN != nil || i.kgN != nil)
        Storage.save(info, "body.json")
    }
}

/// Eingaben, solange sie noch nicht gespeichert sind
@MainActor
final class BodyDraft: ObservableObject {
    @Published var input: BodyInput
    @Published var take: Bool
    /// Bisheriges Ziel, wenn es selbst eingestellt ist: nicht ungefragt ersetzen
    let own: Int?
    init() {
        let i = BodyStore.shared.input(), before = Int(NutritionStore.shared.goals.kcal)
        input = i
        own = before != 2200 && before != i.goal?.kcal ? before : nil
        take = before == 2200 || before == i.goal?.kcal
    }
    func save() { BodyStore.shared.save(input, take: take) }
}

private func dots(_ n: Int) -> String { n.formatted(.number.locale(german)) }

private struct BodyAbout: View {
    @ObservedObject var d: BodyDraft
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                row("Alter", "Jahre", "z. B. 42", digits($d.input.age, 2), .numberPad)
                row("Größe", "cm", "z. B. 175", digits($d.input.cm, 3), .numberPad)
                row("Gewicht", "kg", "z. B. 78", $d.input.kg, .decimalPad)
                Segmented(options: [(0, "Frau"), (1, "Mann"), (2, "Keine Angabe")], selection: $d.input.sex)
                if let p = d.input.problem { Text(p).font(HUDFont.body(16)).foregroundColor(Palette.amber) }
            }
        }
    }
    private func digits(_ b: Binding<String>, _ max: Int) -> Binding<String> {
        Binding(get: { b.wrappedValue }, set: { b.wrappedValue = String($0.filter(\.isNumber).prefix(max)) })
    }
    private func row(_ label: String, _ unit: String, _ hint: String, _ text: Binding<String>, _ keys: UIKeyboardType) -> some View {
        HStack {
            Text(label).font(HUDFont.body(18)).foregroundColor(Palette.text)
            Spacer()
            TextField(hint, text: text).keyboardType(keys).textFieldStyle(HUDFieldStyle()).frame(width: 118 * TextScale.f).accessibilityLabel("\(label) in \(unit)")
            Text(unit).font(HUDFont.body(16)).foregroundColor(Palette.dim).lineLimit(1).minimumScaleFactor(0.7).frame(width: 48 * TextScale.f, alignment: .leading)
        }
    }
}

private struct BodyAim: View {
    @ObservedObject var d: BodyDraft
    @Environment(\.palette) private var pal
    private let levels = [("Wenig", "Ich sitze meistens."), ("Mittel", "Ich bin oft auf den Beinen oder treibe ab und zu Sport."), ("Viel", "Ich arbeite körperlich oder treibe fast jeden Tag Sport.")]
    var body: some View {
        VStack(spacing: 14) {
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Was möchtest du?").font(HUDFont.body(16)).foregroundColor(Palette.dim)
                    Segmented(options: [(-1, "Abnehmen"), (0, "Halten"), (1, "Zunehmen")], selection: $d.input.aim)
                    Text("Wie viel bewegst du dich?").font(HUDFont.body(16)).foregroundColor(Palette.dim).padding(.top, 6)
                    ForEach(levels.indices, id: \.self) { i in choice(i) }
                }
            }
            if let g = d.input.goal {
                Panel {
                    VStack(alignment: .leading, spacing: 8) {
                        if let kcal = g.kcal {
                            Text("Dein Kalorienziel am Tag").font(HUDFont.body(16)).foregroundColor(Palette.dim)
                            Text("\(dots(kcal)) kcal").font(HUDFont.display(30)).foregroundColor(pal.accent)
                            if g.note == .light { Text("Für deine Größe wiegst du schon wenig. Deshalb rechnet DigiFit hier ohne Abnehmen.").font(HUDFont.body(16)).foregroundColor(Palette.amber) }
                            Text("Das ist ein Richtwert und keine ärztliche Empfehlung. Du kannst ihn jederzeit unter Essen › Ziele einstellen ändern.")
                                .font(HUDFont.body(15)).foregroundColor(Palette.dim)
                            if let own = d.own {
                                Toggle("Mein bisheriges Ziel (\(dots(own)) kcal) ersetzen", isOn: $d.take).tint(pal.accent).font(HUDFont.body(16)).foregroundColor(Palette.text)
                            }
                        } else {
                            Text("Unter 18 rechnet DigiFit kein Kalorienziel aus, weil dein Körper noch wächst.").font(HUDFont.body(17)).foregroundColor(Palette.text)
                        }
                    }
                }
            }
        }
    }
    private func choice(_ i: Int) -> some View {
        let on = d.input.activity == i, shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button { hideKeyboard(); d.input.activity = i } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(levels[i].0).font(HUDFont.body(18, bold: true)).foregroundColor(Palette.text)
                    Text(levels[i].1).font(HUDFont.body(15)).foregroundColor(on ? Palette.text : Palette.dim).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 24)).foregroundColor(on ? pal.accent : Palette.dim)
            }
            .padding(.horizontal, 14).padding(.vertical, 10).frame(minHeight: 56)
            .background(shape.fill(on ? pal.accent.opacity(0.18) : Palette.fill)).contentShape(shape)
        }
        .buttonStyle(SoftPress()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

private let privateNote = "Größe, Geschlecht, Bewegung und Ziel bleiben auf deinem iPhone. Alter und Gewicht verlassen es nur, wenn du die Sicherung oder die KI-Funktionen erlaubst."

/// Körperdaten später eintragen oder ändern (aus „Ziele“ und „Training“)
struct BodyView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var d = BodyDraft()
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Über dich").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Abbrechen") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                    }
                    Text("Damit rechnet DigiFit deine Pulszonen und deinen Kalorienbedarf aus. Du kannst jedes Feld leer lassen.").font(HUDFont.body(17)).foregroundColor(Palette.text)
                    BodyAbout(d: d)
                    BodyAim(d: d)
                    Button("Speichern") { hideKeyboard(); d.save(); dismiss(); Router.shared.flash("Gespeichert") }
                        .buttonStyle(HUDButtonStyle(filled: true)).disabled(d.input.problem != nil)
                    Text(privateNote).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }
}

// MARK: - Einführung beim ersten Start

/// Seite und Eingaben liegen hier, weil die Oberfläche beim Wechsel des Designs neu aufgebaut wird
@MainActor
final class Intro: ObservableObject {
    static let shared = Intro()
    nonisolated static let pages = 6
    @Published var page = Screenshots.active ? UserDefaults.standard.integer(forKey: "intro.page") : 0
    @Published private(set) var draft = BodyDraft()
    var forward = true

    func go(_ p: Int) { forward = p > page; withAnimation(.easeOut(duration: 0.25)) { page = min(Self.pages - 1, max(0, p)) } }
    /// Noch einmal zeigen (Mehr › Anleitungen)
    func open() { page = 0; draft = BodyDraft(); UserDefaults.standard.set(false, forKey: "zeus.onboarded") }
    /// Angaben auch dann behalten, wenn jemand danach überspringt
    func close() { draft.save(); UserDefaults.standard.set(true, forKey: "zeus.onboarded") }
    func connectWatch() {
        close()
        Guides.shared.open = "uhr"
        Router.shared.scanWatch = true
        Router.shared.open(.uhr)
    }
}

struct IntroView: View {
    let style: HeartStyle
    @ObservedObject private var intro = Intro.shared
    init(style: HeartStyle) { self.style = style }
    var body: some View { IntroContent(style: style, intro: intro, d: intro.draft) }
}

private struct IntroContent: View {
    let style: HeartStyle
    @ObservedObject var intro: Intro
    @ObservedObject var d: BodyDraft
    @Environment(\.palette) private var pal
    @AppStorage("zeus.design") private var design = AppDesign.glas.rawValue
    @AppStorage("zeus.bigText") private var big = false
    @AppStorage("zeus.contrast") private var contrast = false
    @State private var move = false

    private var last: Bool { intro.page == Intro.pages - 1 }
    /// Ungültige Eingaben erst berichtigen, dann weiter
    private var ok: Bool { intro.page != 1 || d.input.problem == nil }

    var body: some View {
        ZStack {
            HUDBackground()
            VStack(spacing: 0) {
                HStack {
                    if intro.page > 0 {
                        Button { hideKeyboard(); intro.go(intro.page - 1) } label: {
                            Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44).background(GlassBackground(shape: Circle())).contentShape(Circle())
                        }
                        .buttonStyle(PressScale()).accessibilityLabel("Zurück")
                    }
                    Spacer()
                    if !last { Button("Überspringen") { hideKeyboard(); intro.close() }.font(HUDFont.body(17)).frame(minHeight: 48).padding(.horizontal, 8) }
                }
                .foregroundColor(Palette.text).frame(minHeight: 52)
                GeometryReader { g in
                    ScrollView {
                        VStack(spacing: 16) { page }.frame(maxWidth: 480).padding(.vertical, 8)
                            .frame(maxWidth: .infinity, minHeight: g.size.height)
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
                .id(intro.page)
                .transition(.asymmetric(insertion: .move(edge: intro.forward ? .trailing : .leading).combined(with: .opacity), removal: .opacity))
                HStack(spacing: 8) {
                    ForEach(0..<Intro.pages, id: \.self) { i in Circle().fill(Palette.text.opacity(i == intro.page ? 0.9 : 0.3)).frame(width: 8, height: 8) }
                }
                .padding(.vertical, 14).accessibilityHidden(true)
                Group {
                    if last {
                        VStack(spacing: 10) {
                            Button("Uhr jetzt verbinden") { intro.connectWatch() }.buttonStyle(HUDButtonStyle(filled: true))
                            Button("Später, zur Startseite") { intro.close(); Router.shared.home() }.buttonStyle(HUDButtonStyle())
                        }
                    } else {
                        Button("Weiter") { hideKeyboard(); intro.go(intro.page + 1) }.buttonStyle(HUDButtonStyle(filled: true)).disabled(!ok)
                    }
                }
                .frame(maxWidth: 480)
            }
            .padding(.horizontal, 20).padding(.bottom, 12)
        }
        .id("\(design)-\(big)-\(contrast)")   // Farben und Schrift gelten sofort
        .preferredColorScheme((AppDesign(rawValue: design) ?? .glas).light ? .light : .dark)
        .sheet(isPresented: $move) {
            ZStack {
                HUDBackground()
                ScrollView {
                    VStack(spacing: 14) {
                        TransferLoad()
                        Button("Abbrechen") { move = false }.buttonStyle(HUDButtonStyle())
                    }
                    .padding(16).padding(.top, 12)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .environment(\.palette, pal)
        }
    }

    @ViewBuilder private var page: some View {
        switch intro.page {
        case 0:
            HeartView(style: style, bpm: 72).frame(width: 230, height: 230).accessibilityHidden(true)
            title("Willkommen bei DigiFit", "Puls, Schlaf, Training und Essen an einem Ort. Ein paar kurze Fragen, dann passt die App zu dir.")
            Button("Daten vom alten iPhone holen") { move = true }.buttonStyle(HUDButtonStyle())
        case 1:
            title("Über dich", "Damit rechnet DigiFit deine Pulszonen und Kalorien richtig aus. Du kannst Felder leer lassen.")
            BodyAbout(d: d)
            Text(privateNote).font(HUDFont.body(15)).foregroundColor(Palette.dim).multilineTextAlignment(.center)
        case 2:
            title("Dein Ziel", d.input.goal == nil ? "Daraus wird dein Kalorienziel für den Tag." : "")
            BodyAim(d: d)
        case 3:
            title("So findest du dich zurecht")
            Panel {
                VStack(alignment: .leading, spacing: 16) {
                    tip("heart.fill", "Das Herz unten", "Bringt dich immer zurück zur Startseite.")
                    tip("magnifyingglass", "Die Lupe oben", "Findet jede Funktion, zum Beispiel „Blutdruck“.")
                    tip("square.grid.3x3.fill", "Symbol lange halten", "So änderst du deine Startseite: verschieben, entfernen, hinzufügen.")
                    tip("questionmark", "Mehr › Anleitungen", "Zeigt Schritt für Schritt, wie du Geräte und Apps verbindest.")
                }
            }
        case 4:
            title("Wie soll DigiFit aussehen?", "Du kannst das jederzeit unter Mehr › Aussehen ändern.")
            ForEach(AppDesign.allCases) { x in
                Button { design = x.rawValue } label: { CheckLabel(x.label, design == x.rawValue) }
                    .buttonStyle(HUDButtonStyle(active: design == x.rawValue)).accessibilityAddTraits(design == x.rawValue ? .isSelected : [])
            }
            Panel {
                VStack(spacing: 10) {
                    Toggle("Größere Schrift", isOn: $big)
                    Toggle("Mehr Kontrast", isOn: $contrast)
                }
                .tint(pal.accent).font(HUDFont.body(17)).foregroundColor(Palette.text)
            }
        default:
            Image(systemName: "applewatch").font(.system(size: 52, weight: .medium)).foregroundColor(pal.onAccent).frame(width: 112, height: 112).background(Circle().fill(pal.accent))
                .accessibilityHidden(true)
            title("Uhr verbinden", "Leg die Uhr neben das iPhone und schalte Bluetooth ein. DigiFit sucht sie dann von selbst.\n\nKeine Uhr da? DigiFit geht auch ohne: Essen, Trinken, GPS-Training und Pläne funktionieren trotzdem.")
        }
    }

    @ViewBuilder private func title(_ t: String, _ text: String = "") -> some View {
        Text(t).font(HUDFont.ui(28, .bold)).foregroundColor(Palette.text).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
        if !text.isEmpty { Text(text).font(HUDFont.body(19)).foregroundColor(Palette.text).multilineTextAlignment(.center) }
    }
    private func tip(_ symbol: String, _ t: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            IconChip(symbol: symbol, color: pal.accent, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(HUDFont.body(18, bold: true)).foregroundColor(Palette.text)
                Text(text).font(HUDFont.body(16)).foregroundColor(Palette.text)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#if targetEnvironment(simulator)
/// Prüf-Ablauf „bedienung-pruefen“: läuft nur im Simulator
@MainActor
enum StartTest {
    static func run(_ what: String?) async {
        let n = NutritionStore.shared
        func today() -> FoodEntry? { n.foods.first { Calendar.current.isDateInToday($0.date) } }
        if what == "loeschen", let f = today() {   // fürs Bild: wie ein Tipp auf das Kreuz
            n.remove(f); Router.shared.flash("\(f.name) entfernt") { n.restore(f) }
        }
        if what == "umzug" { await Transfer.simulatorTest() }
        guard what == "alles" else { return }
        // Echter erster Start: Einführung ist offen, Angaben eintragen, bis zur Uhr gehen
        var out: [String: Any] = ["einfuehrung": !UserDefaults.standard.bool(forKey: "zeus.onboarded")]
        try? await Task.sleep(nanoseconds: 12_000_000_000)
        let i = Intro.shared
        i.draft.input = BodyInput(age: "60", cm: "165", kg: "70,5", sex: 0, activity: 1, aim: -1)
        i.go(5)
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        i.connectWatch()
        try? await Task.sleep(nanoseconds: 12_000_000_000)
        out["alter"] = WatchManager.current?.workout.age; out["gewicht"] = WatchManager.current?.workout.weight
        out["kg"] = n.latestKg; out["kcal"] = n.goals.kcal; out["fertig"] = UserDefaults.standard.bool(forKey: "zeus.onboarded")
        out["seite"] = Router.shared.homePath.map(\.rawValue); out["anleitung"] = Guides.shared.open
        out["gesucht"] = !Router.shared.scanWatch
        // Löschen und zurückholen
        let f = FoodEntry(date: Date(), meal: .snack, name: "Prüf-Apfel", grams: 150, kcal100: 52, protein100: 0, carbs100: 14, fat100: 0)
        n.foods.append(f)
        n.remove(f); Router.shared.flash("Prüf-Apfel entfernt") { n.restore(f) }
        out["weg"] = !n.foods.contains(f) && Router.shared.undo != nil
        Router.shared.takeBack()
        out["zurueck"] = n.foods.filter { $0.id == f.id }.count; out["leisteWeg"] = Router.shared.toast.isEmpty && Router.shared.undo == nil
        if let d = try? JSONSerialization.data(withJSONObject: out, options: [.sortedKeys, .prettyPrinted]) { try? d.write(to: Storage.url("start-test.json")) }
    }
}
#endif
