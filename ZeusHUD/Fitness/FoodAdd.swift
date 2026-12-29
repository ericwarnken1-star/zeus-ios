import SwiftUI

// Essen hinzufügen: ein Feld für alles (Android: ui/FoodAddScreen.kt, Web: AddFood in js/ui-food.js). Die Suche steht in Everyday.swift.

/// Zum Anfangen, solange noch nichts eingetragen ist
private let starters = ["Kaffee", "Brot", "Eier", "Joghurt", "Müsli", "Banane", "Apfel", "Nudeln", "Reis", "Hähnchenbrust"]

/// Plus trägt sofort mit der üblichen Menge ein, ein Tipp auf den Namen öffnet die Mengen-Auswahl
struct AddFoodView: View {
    let day: Date
    /// Aus dem Menü geöffnet: Die Mahlzeit lässt sich noch wählen
    var choose = false
    @State private var meal: FoodEntry.Meal
    @ObservedObject private var cloud = Cloud.shared
    @Environment(\.palette) private var pal
    @Environment(\.dismiss) private var dismiss
    @State private var speech: FoodSpeech?
    /// Alles, was bei der Suche vorgeht: schon Gegessenes und eigene Rezepte
    @State private var own: [OwnFood] = []
    // Reihenfolge beim Öffnen festhalten, sonst springen die Zeilen nach jedem Eintragen
    @State private var recent: [SpokenItem] = []
    @State private var added: [String: Entered] = [:]
    @State private var query = ""
    @State private var hits = FoodHits()
    @State private var web: [SpokenItem]?
    /// Allergene der Produkte aus dem Internet, nach Name
    @State private var allergy: [String: Allergy.Facts] = [:]
    @State private var picked: SpokenItem?
    @State private var busy = false
    @State private var note = ""
    @State private var all = false
    @State private var manual = false
    @State private var scanning = false
    @State private var photo = false
    @State private var sentence: Sentence?

    /// Was hier schon eingetragen wurde, mit der Menge
    private struct Entered { var item: SpokenItem; var food: FoodEntry?; var water: Sample? }
    private struct Sentence: Identifiable { let id = UUID(); var text = "" }

    init(meal: FoodEntry.Meal, day: Date, choose: Bool = false) {
        self.day = day; self.choose = choose
        _meal = State(initialValue: meal)
    }

    private var word: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PhotoSpace(.essen, bar: false)
                    HStack {
                        Text(choose ? "Essen hinzufügen" : meal.label).font(HUDFont.title).foregroundColor(Palette.text).minimumScaleFactor(0.7)
                        Spacer()
                        Button(added.isEmpty ? "Schließen" : "Fertig") { dismiss() }.buttonStyle(HUDButtonStyle(active: !added.isEmpty)).frame(width: 130)
                    }
                    if let p = picked {
                        AmountPanel(food: p, allergy: allergy[p.name], again: added[p.name] != nil, close: { picked = nil }) { g in
                            var x = p; x.grams = g
                            back(p.name); enter(x)
                            picked = nil; query = ""
                        }
                    } else { chooser }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .flashBar()
        .onAppear(perform: open)
        .onChange(of: query) { q in
            web = nil; note = ""
            hits = speech.map { Everyday.search(q, own: own, $0) } ?? FoodHits()
        }
        .fullScreenCover(isPresented: $photo) { MealPhotoView(meal: meal, day: day) { dismiss() }.clockVeil().environment(\.palette, pal) }
        .fullScreenCover(item: $sentence) { s in FoodVoiceView(meal: meal, day: day, text: s.text) { dismiss() }.clockVeil().environment(\.palette, pal) }
        .sheet(isPresented: $scanning) {
            ZStack(alignment: .top) {
                BarcodeScanner { code in scanning = false; lookup(code) }.ignoresSafeArea()
                Text("Barcode ins Bild halten").font(HUDFont.body(16)).foregroundColor(.white).padding(.horizontal, 14).padding(.vertical, 8).background(Capsule().fill(.black.opacity(0.6))).padding(.top, 20)
            }
        }
    }

    private func open() {
        guard speech == nil else { return }
        let n = NutritionStore.shared, fs = FoodSpeech.load(), last = n.recents(for: meal).map { OwnFood($0) }
        var seen = Set<String>()
        own = (last + n.ownFoods() + MealPlans.shared.recipes.filter { $0.kcal > 0 }.map { OwnFood(Everyday.portion($0)) }).filter { seen.insert($0.name).inserted }
        recent = last.map { Everyday.item($0, fs) }
        speech = fs
        #if targetEnvironment(simulator)
        if GoodStore.demo { product(.init(name: "Nuss-Nougat-Creme · Beispiel", kcal: 539, protein: 6.3, carbs: 57.5, fat: 30.9, barcode: nil, allergy: .init(has: ["lactose", "nuts", "soy"], traces: ["peanuts"], known: true), serving: 15, pack: 450)) }
        #endif
    }

    // MARK: Auswahl

    @ViewBuilder private var chooser: some View {
        let t = word, code = Everyday.code(t)
        if choose { Segmented(options: FoodEntry.Meal.allCases.map { ($0, $0.label) }, selection: $meal) }
        TextField("Suchen, z. B. Banane oder zwei Eier", text: $query).textFieldStyle(HUDFieldStyle()).submitLabel(code.isEmpty ? .done : .search).autocorrectionDisabled()
            .accessibilityLabel("Was hast du gegessen?")
            .onSubmit { if code.isEmpty { hideKeyboard() } else { search() } }
        if !added.isEmpty {
            Text("\(added.count) eingetragen · \(Int(added.values.reduce(0.0) { $0 + ($1.item.water ? 0 : $1.item.kcal) }.rounded()).formatted()) kcal").font(HUDFont.ui(17, .semibold)).foregroundColor(Palette.green)
        }
        if t.count < 2 { start }
        else if !code.isEmpty { Button(action: search) { Label("Barcode nachschlagen", systemImage: "barcode.viewfinder") }.buttonStyle(HUDButtonStyle(filled: true)).disabled(busy) }
        else {
            if hits.sentence { Button { sentence = Sentence(text: t) } label: { Label("Als Satz eintragen", systemImage: "text.quote") }.buttonStyle(HUDButtonStyle(filled: true)) }
            if !hits.rows.isEmpty { lines("Gefunden", hits.rows.map(\.item)) }
            else if !hits.sentence, web == nil { MealNote(text: "In der Liste auf dem iPhone steht das nicht. Such im Internet oder gib es selbst ein.", size: 15) }
            if let web, !web.isEmpty { lines("Aus dem Internet", web) }
        }
        if busy { HStack(spacing: 10) { ProgressView().tint(pal.accent); MealNote(text: "Suche läuft …", size: 15) } }
        if !note.isEmpty { MealNote(text: note, color: Palette.amber, size: 15) }
        if t.count > 1, code.isEmpty, web == nil {
            Button(action: search) { Label("Im Internet suchen", systemImage: "magnifyingglass") }.buttonStyle(HUDButtonStyle()).disabled(busy)
        }
        Button { withAnimation(.easeOut(duration: 0.2)) { manual.toggle() } } label: { Label("Selbst eingeben", systemImage: manual ? "chevron.up" : "pencil") }.buttonStyle(HUDButtonStyle(active: manual))
        if manual { ManualFood(name: code.isEmpty ? t : "", barcode: code.isEmpty ? nil : code) { manual = false; pick($0) } }
        MealNote(text: "Beim Tippen sucht DigiFit nur auf deinem iPhone. Erst „Im Internet suchen“ schickt das Suchwort an Open Food Facts.", size: 13)
    }

    @ViewBuilder private var start: some View {
        HStack(spacing: 8) {
            Button { sentence = Sentence() } label: { Label("Ansagen", systemImage: "mic.fill") }
            if BarcodeScanner.isAvailable { Button { scanning = true } label: { Label("Barcode", systemImage: "barcode.viewfinder") } }
            if cloud.loggedIn { Button { photo = true } label: { Label("Foto", systemImage: "camera.fill") } }
        }
        .lineLimit(1).buttonStyle(HUDButtonStyle())
        if recent.isEmpty { lines("Zum Anfangen", speech.map { fs in starters.compactMap { fs.exact($0) }.map { Everyday.slice(fs.item($0)) } } ?? []) }
        else { lines("Zuletzt gegessen", all ? recent : Array(recent.prefix(5)), more: recent.count > 5) }
    }

    private func lines(_ title: String, _ l: [SpokenItem], more: Bool = false) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(HUDFont.ui(17, .semibold)).foregroundColor(Palette.text)
                ForEach(l, id: \.name) { row($0) }
                if more { Button(all ? "Weniger anzeigen" : "Mehr anzeigen") { withAnimation { all.toggle() } }.buttonStyle(HUDButtonStyle()).padding(.top, 6) }
            }
        }
    }

    private func row(_ f: SpokenItem) -> some View {
        let done = added[f.name] != nil, x = added[f.name]?.item ?? f
        return HStack(spacing: 10) {
            Button { pick(x) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(x.name).font(HUDFont.body(16)).foregroundColor(Palette.text).lineLimit(2)
                    Text((done ? "Eingetragen · " : "") + x.amount + (x.water ? ", zählt zur Trinkmenge" : " · \(Int(x.kcal.rounded()).formatted()) kcal")).font(HUDFont.body(13)).foregroundColor(done ? Palette.green : Palette.dim)
                    if let a = warning(x.name) { Text(a.title).font(HUDFont.body(13, bold: true)).foregroundColor(a.level == .has ? Palette.red : Palette.amber) }
                    if !x.likeName.isEmpty { Text("Gerechnet wie \(x.likeName)").font(HUDFont.body(13)).foregroundColor(Palette.amber) }
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 54, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(SoftPress()).accessibilityHint("Menge wählen")
            Button { Haptic.tap(); if done { back(f.name) } else { enter(f) } } label: {
                Image(systemName: done ? "checkmark" : "plus").font(.system(size: 19, weight: .semibold)).foregroundColor(done ? .white : pal.onAccent)
                    .frame(width: 44, height: 44).background(Circle().fill(done ? Palette.green : pal.accent)).contentShape(Circle())
            }
            .buttonStyle(PressScale()).accessibilityLabel(done ? "\(x.name) ist eingetragen, wieder entfernen" : "\(x.name), \(x.amount) hinzufügen")
        }
    }

    /// Allergie-Hinweis schon in der Liste, weil das Plus ohne Umweg einträgt
    private func warning(_ name: String) -> Allergy.Hint? {
        allergy[name].flatMap { Allergy.check($0, mine: MealPlans.shared.prefs.allergies) }.flatMap { $0.level == .has || $0.level == .traces ? $0 : nil }
    }

    // MARK: Eintragen und Nachschlagen

    private func pick(_ x: SpokenItem) { hideKeyboard(); picked = x }
    private func product(_ p: NutritionStore.Product) { allergy[p.name] = p.allergy; pick(SpokenItem(p)) }
    private func enter(_ x: SpokenItem) {
        let n = NutritionStore.shared
        added[x.name] = x.water ? Entered(item: x, water: n.addWater(x.grams, on: day)) : Entered(item: x, food: n.enter(x, meal: meal, day: day))
    }
    private func back(_ name: String) {
        guard let e = added.removeValue(forKey: name) else { return }
        if let f = e.food { NutritionStore.shared.remove(f) }
        if let w = e.water { NutritionStore.shared.removeWater(w) }
    }

    private func search() {
        let t = word, code = Everyday.code(t)
        if !code.isEmpty { lookup(code); return }
        guard !busy, t.count >= 2 else { return }
        hideKeyboard(); busy = true; note = ""
        Task { @MainActor in
            let l = await NutritionStore.shared.search(t)
            busy = false
            guard t == word else { return }
            // Gleiche Namen zählen als ein Treffer
            var seen = Set<String>()
            let once = l.filter { seen.insert($0.name).inserted }
            for p in once { allergy[p.name] = p.allergy }
            web = once.map { SpokenItem($0) }
            if l.isEmpty { note = "Dazu wurde im Internet nichts gefunden, oder die Verbindung fehlt gerade." }
        }
    }

    private func lookup(_ code: String) {
        guard !busy else { return }
        hideKeyboard(); busy = true; note = ""
        Task { @MainActor in
            let p = await NutritionStore.shared.lookup(barcode: code)
            busy = false
            if let p { product(p) } else { note = "Der Barcode \(code) steht nicht in Open Food Facts, oder das Internet fehlt gerade. Du kannst das Lebensmittel unten selbst eingeben." }
        }
    }
}

/// Menge wählen: Stück, Scheibe, Portion, Packung oder genaue Gramm
private struct AmountPanel: View {
    let food: SpokenItem
    var allergy: Allergy.Facts?
    let again: Bool
    let close: () -> Void
    let done: (Double) -> Void
    @Environment(\.palette) private var pal
    @State private var text = ""

    var body: some View {
        let ml = food.drink ? "ml" : "g", g = parseGrams(text), ok = g > 0 && g < 10_000, l = Everyday.portions(food)
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                Text(food.name).font(HUDFont.body(18, bold: true)).foregroundColor(pal.accent)
                MealNote(text: food.water ? "Zählt zur Trinkmenge" : "Pro 100 \(ml): \(Int(food.kcal100.rounded())) kcal · E \(comma1(food.protein100)) g · K \(comma1(food.carbs100)) g · F \(comma1(food.fat100)) g", size: 13)
                if !food.water { MealNote(text: food.more.text(), color: food.more.all ? Palette.dim : Palette.amber, size: 13) }
                AllergyNote(facts: allergy)
                ForEach(Array(stride(from: 0, to: l.count, by: 2)), id: \.self) { i in
                    HStack(spacing: 8) {
                        ForEach(i..<min(i + 2, l.count), id: \.self) { k in
                            Button((l[k].text.isEmpty ? "" : "\(l[k].text)\n") + "\(fmtGrams(l[k].grams)) \(ml)") { Haptic.tap(); text = fmtGrams(l[k].grams) }.buttonStyle(HUDButtonStyle(active: abs(g - l[k].grams) < 0.05))
                        }
                    }
                }
                HStack {
                    TextField(food.drink ? "Milliliter" : "Gramm", text: $text).keyboardType(.decimalPad).textFieldStyle(HUDFieldStyle()).frame(width: 110)
                    Text(food.water ? ml : "\(ml)  =  \(Int((food.kcal100 * min(g, 9_999) / 100).rounded()).formatted()) kcal").font(HUDFont.display(17)).foregroundColor(Palette.text)
                }
                HStack(spacing: 10) {
                    Button("Zurück") { hideKeyboard(); close() }.buttonStyle(HUDButtonStyle())
                    Button(again ? "Übernehmen" : "Eintragen") { hideKeyboard(); Haptic.success(); done(g) }.buttonStyle(HUDButtonStyle(filled: true)).disabled(!ok)
                }
            }
        }
        .onAppear { if text.isEmpty { text = fmtGrams(food.grams) } }
    }
}

/// Selbst eingeben. `name` steht schon da, wenn vorher danach gesucht wurde.
private struct ManualFood: View {
    let name: String
    let barcode: String?
    let done: (SpokenItem) -> Void
    @State private var title = ""
    @State private var kcal = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""
    @State private var more = MoreInput()

    var body: some View {
        Panel {
            VStack(spacing: 8) {
                TextField("Name", text: $title)
                Group {
                    HStack(spacing: 6) { TextField("kcal je 100 g", text: $kcal); TextField("Eiweiß g", text: $protein) }
                    HStack(spacing: 6) { TextField("Kohlenhydrate g", text: $carbs); TextField("Fett g", text: $fat) }
                    MealNote(text: "Steht auch das auf der Packung? Sonst leer lassen.", size: 13).frame(maxWidth: .infinity, alignment: .leading)
                    TextField("Ballaststoffe g", text: $more.fiber)
                    HStack(spacing: 6) { TextField("Zucker g", text: $more.sugar); TextField("Salz g", text: $more.salt) }
                }.keyboardType(.decimalPad)
                Button("Weiter") {
                    guard let k = Double(kcal.replacingOccurrences(of: ",", with: ".")) else { Router.shared.flash("Bitte die Kalorien je 100 g eintragen"); return }
                    let n = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    var x = SpokenItem(name: n.isEmpty ? "Eigenes Lebensmittel" : String(n.prefix(80)), grams: 100, kcal100: k, protein100: parseGrams(protein), carbs100: parseGrams(carbs), fat100: parseGrams(fat), barcode: barcode)
                    x.more = more.values
                    done(x)
                }
                .buttonStyle(HUDButtonStyle(filled: true))
            }
            .textFieldStyle(HUDFieldStyle())
        }
        .onAppear { if title.isEmpty { title = FoodSpeech.capital(name) } }
    }
}
