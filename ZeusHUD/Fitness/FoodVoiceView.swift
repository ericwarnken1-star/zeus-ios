import SwiftUI

// „Essen ansagen“: Satz sprechen oder tippen, Liste prüfen, eintragen. Verstanden wird er auf dem iPhone (FoodSpeech.swift),
// zugehört wird über Dictation.swift.

private let example = "Zwei Brötchen mit Käse und ein Kaffee"

struct FoodVoiceView: View {
    /// Mahlzeit, aus der heraus geöffnet wurde; nil = passend zur Uhrzeit
    var meal: FoodEntry.Meal?
    let day: Date
    /// Satz aus der Suche, der gleich ausgewertet wird, statt zuzuhören
    var text = ""
    var onDone: () -> Void = {}
    @StateObject private var ear = Dictation()
    @ObservedObject private var service = SpeechService.shared
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var speech: FoodSpeech?
    @State private var items: [SpokenItem] = []
    @State private var unknown: [UnknownFood] = []
    @State private var said = ""
    @State private var typed = ""
    @State private var hint = ""
    @State private var edit: SpokenItem?
    @State private var search: Search?
    @State private var next: Search?

    /// Für welche Zeile gerade gesucht wird: eine auf der Liste oder etwas nicht Gefundenes
    private struct Search: Identifiable { let id: UUID; let text: String }
    private struct Slot: Hashable { let day: Date; let meal: FoodEntry.Meal }
    private var isEmpty: Bool { items.isEmpty && unknown.isEmpty }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PhotoSpace(.essen, bar: false)
                    HStack {
                        Text("Essen ansagen").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Schließen") { ear.cancel(); dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                    }
                    Panel { microphone.frame(maxWidth: .infinity).padding(.vertical, 6) }
                    HStack(spacing: 10) {
                        TextField(isEmpty ? "Oder hier eintippen" : "Noch etwas eintippen", text: $typed).textFieldStyle(HUDFieldStyle()).submitLabel(.done).onSubmit(typedDone)
                        Button("OK", action: typedDone).buttonStyle(HUDButtonStyle()).frame(width: 70).disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    if !isEmpty { list }
                    privacy
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .flashBar()
        .onAppear(perform: open)
        .onDisappear { ear.cancel() }
        .onChange(of: phase) { p in if p == .background { ear.cancel() } }
        .onChange(of: typed) { t in if !t.isEmpty { hint = ""; if ear.busy { ear.cancel() } } }
        .sheet(item: $edit, onDismiss: { if let n = next { next = nil; search = n } }) { x in
            SpokenEditView(item: x, other: { next = Search(id: x.id, text: FoodSpeech.plain(x.name)) }) { change(x, $0) }.environment(\.palette, pal)
        }
        .sheet(item: $search) { s in
            if let speech { FoodPickView(text: s.text, speech: speech) { picked($0, for: s) }.environment(\.palette, pal) }
        }
    }

    private func open() {
        guard speech == nil else { return }
        speech = .load()
        ear.onText = { add($0) }
        if !text.isEmpty { add([text]) }
        // Wer hierher tippt, will sprechen: gleich zuhören. Nicht mit VoiceOver, das redet sonst dazwischen.
        guard !Screenshots.active, !UIAccessibility.isVoiceOverRunning, service.allowed != false else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { if isEmpty, typed.isEmpty { ear.start() } }
    }

    // MARK: Satz auswerten
    private func typedDone() { hideKeyboard(); ear.cancel(); add([typed]) }

    private func add(_ texts: [String]) {
        guard let r = speech?.best(texts) else { return }
        hint = r.meal.empty ? "In „\(r.text)“ habe ich kein Lebensmittel gefunden." : ""
        if r.meal.empty { return }
        // Ohne Angabe im Satz: die Mahlzeit, die schon auf der Liste steht, sonst die geöffnete oder die passende zur Uhrzeit
        let there = Set(items.compactMap { $0.meal })
        let now = there.count == 1 ? there.first! : meal ?? .now()
        for var x in r.meal.items { x.meal = x.meal ?? now; items.append(x) }
        for var x in r.meal.unknown { x.meal = x.meal ?? now; unknown.append(x) }
        said = r.text; typed = ""
        UIAccessibility.post(notification: .announcement, argument: "Verstanden: \(r.text)")
    }

    private func change(_ x: SpokenItem, _ new: SpokenItem?) {
        guard let i = items.firstIndex(where: { $0.id == x.id }) else { return }
        if let new { items[i] = new } else { items.remove(at: i) }
    }

    private func picked(_ food: SpokenItem, for s: Search) {
        var x = food
        if let i = items.firstIndex(where: { $0.id == s.id }) {
            let old = items[i]
            x.id = old.id; x.meal = old.meal; x.daysAgo = old.daysAgo
            if food.drink == old.drink { x.grams = old.grams }
            if food.unit == old.unit { x.step = old.step } else { x.step = 0; x.unit = "" }
            items[i] = x
        } else if let u = unknown.first(where: { $0.id == s.id }) {
            x.meal = u.meal; x.daysAgo = u.daysAgo
            x.grams = u.grams > 0 ? u.grams : food.grams * (u.count > 0 ? u.count : 1)
            unknown.removeAll { $0.id == u.id }
            items.append(x)
        }
    }

    private func date(_ x: SpokenItem) -> Date { x.date(open: day) }
    private func save() { ear.cancel(); dismiss(); onDone(); items.enter(open: day) }

    // MARK: Mikrofon
    @ViewBuilder private var microphone: some View {
        VStack(spacing: 12) {
            switch ear.state {
            case .askService: askApple
            case .none: note("Auf diesem iPhone gibt es keine deutsche Spracherkennung. Tippe den Satz unten ein oder nimm das Mikrofon deiner Tastatur.", Palette.text, 16)
            default: button; status
            }
            if ear.refused {
                note("DigiFit darf das Mikrofon oder die Spracherkennung nicht benutzen. Du kannst den Satz eintippen oder beides in den Einstellungen erlauben.", Palette.amber, 15)
                Button("Einstellungen öffnen") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }.buttonStyle(HUDButtonStyle())
            }
        }
    }

    private var button: some View {
        let on = ear.state == .listening, small = !isEmpty && !ear.busy
        let size: CGFloat = small ? 64 : 96, ring = CGFloat(on ? 0.25 + ear.level * 0.75 : 0) * 22
        return Button { hint = ""; if ear.busy { ear.finish() } else { hideKeyboard(); ear.start() } } label: {
            Image(systemName: on ? "checkmark" : "mic.fill").font(.system(size: size * 0.4, weight: .semibold)).foregroundColor(pal.onAccent)
                .frame(width: size, height: size)
                .background(Circle().fill(pal.accent.opacity(ear.busy && !on ? 0.55 : 1)))
                .background {
                    ForEach([CGFloat(1), 2], id: \.self) { k in
                        Circle().fill(pal.accent.opacity(0.16)).frame(width: size + k * ring, height: size + k * ring)
                    }
                }
                .animation(.easeOut(duration: 0.12), value: ear.level)
                .contentShape(Circle())
        }
        .buttonStyle(PressScale()).padding(small ? 0 : 20).accessibilityLabel(on ? "Fertig gesprochen" : "Sprechen")
    }

    private func big(_ t: String) -> some View {
        Text(t).font(HUDFont.ui(18, .semibold)).foregroundColor(Palette.text).multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }
    private func note(_ t: String, _ color: Color = Palette.dim, _ size: CGFloat = 15) -> some View {
        Text(t).font(HUDFont.body(size)).foregroundColor(color).multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }

    @ViewBuilder private var status: some View {
        switch ear.state {
        case .starting: big("Einen Moment …")
        case .thinking: big(ear.partial.isEmpty ? "Einen Moment …" : ear.partial)
        case .listening:
            big(ear.partial.isEmpty ? "Ich höre zu …" : ear.partial)
            note(ear.partial.isEmpty ? "Zum Beispiel: \(example)" : "Tippe auf den Haken, wenn du fertig bist.")
        default:
            if !hint.isEmpty || !ear.problem.isEmpty { note(hint.isEmpty ? ear.problem : hint, Palette.amber, 16) }
            else if isEmpty { big("Sag einfach, was du gegessen hast"); note("Zum Beispiel: \(example)") }
            else { note("Verstanden: „\(said)“\nTippe auf das Mikrofon, um noch etwas dazu zu sagen.") }
        }
    }

    @ViewBuilder private var askApple: some View {
        big("Darf Apple zuhören?")
        Text("Dein iPhone kann Deutsch nicht selbst in Text umwandeln. Das übernimmt dann Apple. Dorthin geht die Aufnahme, solange das Mikrofon an ist. DigiFit speichert sie nicht.\n\nOhne Apple tippst du den Satz ein. Das kannst du später hier ändern.")
            .font(HUDFont.body(15)).foregroundColor(Palette.text).frame(maxWidth: .infinity, alignment: .leading)
        HStack(spacing: 10) {
            Button("Lieber tippen") { ear.denyService() }.buttonStyle(HUDButtonStyle())
            Button("Erlauben") { ear.allowService() }.buttonStyle(HUDButtonStyle(active: true))
        }
    }

    /// Unten: wer zuhört, was gespeichert wird und wie man das ändert
    @ViewBuilder private var privacy: some View {
        if ear.state != .askService, ear.state != .none {
            let who = service.allowed == true ? "Die Aufnahme geht an Apple, wenn dein iPhone Deutsch nicht selbst erkennt." : "Deine Stimme wird nur auf dem iPhone in Text umgewandelt."
            Text("\(who) DigiFit speichert nur, was du einträgst. Nährwerte und Portionen sind Durchschnittswerte.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
            if service.allowed == true { Button("Apple nicht mehr zuhören lassen") { ear.cancel(); service.allowed = false }.buttonStyle(HUDButtonStyle()) }
        }
    }

    // MARK: Prüfliste
    private var slots: [Slot] {
        var out: [Slot] = []
        for x in items { let s = Slot(day: date(x), meal: x.meal ?? .snack); if !out.contains(s) { out.append(s) } }
        return out
    }

    @ViewBuilder private var list: some View {
        let all = slots, dated = all.contains { !Calendar.current.isDateInToday($0.day) }
        ForEach(all, id: \.self) { s in group(s, dated: dated) }
        ForEach(unknown) { missing($0) }
        if !items.isEmpty {
            Button(items.count == 1 ? "Eintragen" : "Alle \(items.count) eintragen", action: save).buttonStyle(HUDButtonStyle(filled: true))
        }
        Button("Liste leeren") {
            let old = (items, unknown, said)
            items = []; unknown = []; said = ""
            Router.shared.flash("Liste geleert") { (items, unknown, said) = old }
        }.buttonStyle(HUDButtonStyle())
    }

    private func dayTitle(_ d: Date) -> String {
        let cal = Calendar.current
        return cal.isDateInToday(d) ? "Heute" : cal.isDateInYesterday(d) ? "Gestern" : d.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(german))
    }

    private func group(_ s: Slot, dated: Bool) -> some View {
        let here = items.filter { date($0) == s.day && ($0.meal ?? .snack) == s.meal }, eaten = here.filter { !$0.water }
        let kcal = Int(eaten.reduce(0.0) { $0 + $1.kcal }.rounded())
        return VStack(alignment: .leading, spacing: 12) {
            if dated { SectionTitle(text: dayTitle(s.day)) }
            if !eaten.isEmpty {
                Segmented(options: FoodEntry.Meal.allCases.map { ($0, $0.label) }, selection: Binding(get: { s.meal }, set: { m in
                    for i in items.indices where date(items[i]) == s.day && (items[i].meal ?? .snack) == s.meal { items[i].meal = m }
                }))
            }
            Panel {
                VStack(spacing: 0) {
                    ForEach(here) { row($0) }
                    if eaten.count > 1 {
                        HStack {
                            Text("Zusammen").font(HUDFont.body(15)).foregroundColor(Palette.dim)
                            Spacer()
                            Text("\(kcal.formatted()) kcal").font(HUDFont.display(17)).foregroundColor(Palette.text)
                        }.padding(.top, 8)
                    }
                }
            }
        }
    }

    private func row(_ x: SpokenItem) -> some View { SpokenRow(x: x, edit: { edit = x }) { change(x, $0) } }

    private func missing(_ u: UnknownFood) -> some View {
        Panel {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("„\(u.name)“").font(HUDFont.ui(17, .semibold)).foregroundColor(Palette.text)
                    Text("Kenne ich nicht, wird nicht eingetragen").font(HUDFont.body(14)).foregroundColor(Palette.amber)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button("Suchen") { search = Search(id: u.id, text: u.name) }.buttonStyle(HUDButtonStyle(active: true)).frame(width: 100)
                DeleteCross("\(u.name) weglassen") { unknown.removeAll { $0.id == u.id } }
            }
        }
    }
}

extension FoodSpeech {
    /// Mit der Liste aus der App. Schon Eingetragenes geht vor, mit seinen Nährwerten und der letzten Menge.
    static func load() -> FoodSpeech {
        let data = Bundle.main.url(forResource: "lebensmittel", withExtension: "json").flatMap { try? Data(contentsOf: $0) } ?? Data()
        return FoodSpeech(json: data, own: NutritionStore.shared.ownFoods())
    }
}

extension SpokenItem {
    /// „2 Scheiben, 100 g“; krumme Zahlen nach einer Änderung in Gramm weglassen
    var amount: String {
        let g = "\(fmtGrams(grams)) \(drink ? "ml" : "g")", n = (count * 4).rounded() / 4
        guard step > 0, !unit.isEmpty, n > 0, abs(n * step - grams) <= 0.5 else { return g }
        var s = String(format: "%.2f", locale: german, n)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(",") { s.removeLast() }
        return "\(s) \(FoodSpeech.unitName(unit, n)), \(g)"
    }

    /// Tag des Eintrags: genannt („gestern“) oder der offene Tag
    func date(open: Date) -> Date {
        let cal = Calendar.current
        guard let ago = daysAgo else { return cal.startOfDay(for: open) }
        return cal.startOfDay(for: cal.date(byAdding: .day, value: -ago, to: Date()) ?? Date())
    }
}

extension [SpokenItem] {
    /// Prüfliste eintragen, mit Hinweis und „Rückgängig“
    @MainActor func enter(open: Date) {
        let n = NutritionStore.shared
        var foods: [FoodEntry] = [], water: [Sample] = []
        for x in self {
            let d = x.date(open: open)
            if x.water { water.append(n.addWater(x.grams, on: d)) } else { foods.append(n.enter(x, meal: x.meal ?? .now(), day: d)) }
        }
        Router.shared.flash(count == 1 ? "\(FoodSpeech.plain(self[0].name)) eingetragen" : "\(count) Einträge gespeichert") {
            foods.forEach { n.remove($0) }
            water.reversed().forEach { n.removeWater($0) }
        }
    }
}

/// Zeile der Prüfliste: Name und Menge ändern, weniger, mehr oder entfernen
private struct SpokenRow: View {
    let x: SpokenItem
    let edit: () -> Void
    let change: (SpokenItem?) -> Void

    var body: some View {
        // Schrittweite: ein Stück, eine Scheibe …, sonst glatte Gramm
        let step: Double = x.step > 0 ? x.step : x.grams < 30 ? 5 : x.grams < 100 ? 10 : 50
        let last = x.grams - step < 0.5
        HStack(spacing: 8) {
            Button(action: edit) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(x.name).font(HUDFont.ui(17, .semibold)).foregroundColor(Palette.text)
                    Text(x.amount + (x.water ? ", zählt zur Trinkmenge" : " · \(Int(x.kcal.rounded()).formatted()) kcal")).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                    if !x.likeName.isEmpty { Text("Gerechnet wie \(x.likeName)").font(HUDFont.body(13)).foregroundColor(Palette.amber) }
                    if !x.heard.isEmpty { Text("Gesagt: „\(x.heard)“").font(HUDFont.body(13)).foregroundColor(Palette.amber) }
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 62, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(SoftPress()).accessibilityHint("Menge oder Lebensmittel ändern")
            round(last ? "xmark" : "minus", last ? "\(x.name) entfernen" : "\(x.name): weniger") { set(last ? nil : x.grams - step) }
            round("plus", "\(x.name): mehr") { set(min(9_999, x.grams + step)) }
        }
    }

    private func set(_ grams: Double?) { change(grams.map { var new = x; new.grams = FoodSpeech.round($0); return new }) }

    private func round(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundColor(Palette.text).frame(width: 44, height: 44)
                .background(Circle().fill(Palette.fill)).contentShape(Circle())
        }
        .buttonStyle(PressScale()).accessibilityLabel(label)
    }
}

/// Prüfliste nach einem Foto: Mahlzeit, Mengen und Lebensmittel ändern
struct FoodReview: View {
    @Binding var items: [SpokenItem]
    @Environment(\.palette) private var pal
    @State private var speech: FoodSpeech?
    @State private var edit: SpokenItem?
    @State private var search: SpokenItem?
    @State private var next: SpokenItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Segmented(options: FoodEntry.Meal.allCases.map { ($0, $0.label) }, selection: Binding(get: { items.first?.meal ?? .now() }, set: { m in for i in items.indices { items[i].meal = m } }))
            Panel {
                VStack(spacing: 0) {
                    ForEach(items) { x in SpokenRow(x: x, edit: { edit = x }) { change(x, $0) } }
                    if items.count > 1 {
                        HStack {
                            Text("Zusammen").font(HUDFont.body(15)).foregroundColor(Palette.dim)
                            Spacer()
                            Text("\(Int(items.reduce(0.0) { $0 + $1.kcal }.rounded()).formatted()) kcal").font(HUDFont.display(17)).foregroundColor(Palette.text)
                        }.padding(.top, 8)
                    }
                }
            }
        }
        .onAppear { if speech == nil { speech = .load() } }
        .sheet(item: $edit, onDismiss: { if let n = next { next = nil; search = n } }) { x in
            SpokenEditView(item: x, other: { next = x }) { change(x, $0) }.environment(\.palette, pal)
        }
        .sheet(item: $search) { old in
            if let speech {
                FoodPickView(text: FoodSpeech.plain(old.name), speech: speech) { f in var x = f; x.id = old.id; x.meal = old.meal; x.grams = old.grams; change(old, x) }.environment(\.palette, pal)
            }
        }
    }

    private func change(_ x: SpokenItem, _ new: SpokenItem?) {
        guard let i = items.firstIndex(where: { $0.id == x.id }) else { return }
        if let new { items[i] = new } else { items.remove(at: i) }
    }
}

/// Menge genau eingeben, anderes Lebensmittel nehmen oder entfernen
private struct SpokenEditView: View {
    let item: SpokenItem
    let other: () -> Void
    let done: (SpokenItem?) -> Void
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var text = ""

    var body: some View {
        let g = parseGrams(text), ml = item.drink ? "ml" : "g", ok = g > 0 && g < 10_000
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Ändern").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Abbrechen") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                    }
                    Text(item.name).font(HUDFont.body(18, bold: true)).foregroundColor(pal.accent)
                    if !item.water { Text("Pro 100 \(ml): \(Int(item.kcal100.rounded())) kcal").font(HUDFont.body(14)).foregroundColor(Palette.dim) }
                    HStack {
                        TextField(item.drink ? "Milliliter" : "Gramm", text: $text).keyboardType(.decimalPad).textFieldStyle(HUDFieldStyle()).frame(width: 110)
                        Text(item.water ? ml : "\(ml)  =  \(Int((item.kcal100 * min(g, 9_999) / 100).rounded()).formatted()) kcal").font(HUDFont.display(17)).foregroundColor(Palette.text)
                    }
                    Button { other(); dismiss() } label: { Label("Anderes Lebensmittel", systemImage: "magnifyingglass") }.buttonStyle(HUDButtonStyle())
                    Button("Entfernen") { done(nil); dismiss() }.buttonStyle(HUDButtonStyle())
                    Button("Übernehmen") { var x = item; x.grams = g; done(x); dismiss() }.buttonStyle(HUDButtonStyle(filled: true)).disabled(!ok)
                }
                .padding(16)
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { if text.isEmpty { text = fmtGrams(item.grams) } }
    }
}

/// Sucht erst in der Liste auf dem iPhone, auf Wunsch auch bei Open Food Facts
private struct FoodPickView: View {
    let text: String
    let speech: FoodSpeech
    let pick: (SpokenItem) -> Void
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var q = ""
    @State private var web: [NutritionStore.Product]?
    @State private var busy = false

    var body: some View {
        let here = speech.find(q, max: 8), word = q.trimmingCharacters(in: .whitespaces)
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Suchen").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Abbrechen") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                    }
                    TextField("Name", text: $q).textFieldStyle(HUDFieldStyle()).submitLabel(.done)
                    if !here.isEmpty {
                        Panel { VStack(spacing: 0) { ForEach(here, id: \.name) { f in line(f.name, f.kcal) { pick(speech.item(f)); dismiss() } } } }
                    } else if web == nil, !word.isEmpty {
                        Text("In der Liste auf dem iPhone steht das nicht.").font(HUDFont.body(15)).foregroundColor(Palette.dim)
                    }
                    if let web {
                        if web.isEmpty { Text("Nichts gefunden (oder keine Internetverbindung).").font(HUDFont.body(15)).foregroundColor(Palette.amber) }
                        else {
                            Label2(text: "Aus dem Internet")
                            Panel { VStack(spacing: 0) { ForEach(Array(web.enumerated()), id: \.offset) { _, p in line(p.name, p.kcal) { pick(SpokenItem(p)); dismiss() } } } }
                        }
                    }
                    Button { look(word) } label: { Label(busy ? "Suche läuft …" : "Im Internet suchen", systemImage: "magnifyingglass") }
                        .buttonStyle(HUDButtonStyle(active: here.isEmpty)).disabled(busy || word.count < 2)
                    Text("Dabei geht nur dieses Suchwort an Open Food Facts.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                }
                .padding(16)
            }
        }
        .onAppear { if q.isEmpty { q = text } }
        .onChange(of: q) { _ in web = nil }
    }

    private func look(_ word: String) {
        hideKeyboard(); busy = true
        Task { @MainActor in
            let found = await NutritionStore.shared.search(word)
            busy = false
            if word == q.trimmingCharacters(in: .whitespaces) { web = found }
        }
    }
    private func line(_ name: String, _ kcal: Double, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(name).font(HUDFont.body(16)).foregroundColor(Palette.text).multilineTextAlignment(.leading)
                Spacer()
                Text("\(Int(kcal.rounded())) kcal").font(HUDFont.body(14)).foregroundColor(Palette.dim)
            }
            .frame(minHeight: 52).contentShape(Rectangle())
        }
        .buttonStyle(SoftPress())
    }
}
