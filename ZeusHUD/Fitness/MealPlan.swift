import SwiftUI

// Essens-Wochenplan mit Vorlieben und Einkaufsliste (Android: fitness/MealPlan.kt).
// Alles liegt auf dem iPhone. An den Server gehen die Vorlieben erst, wenn man planen lässt (coach-essen),
// und die Zutaten nur mit eingeschaltetem Schalter für die Zentrale (Cloud/MealShare.swift).

struct MealPrefs: Codable, Equatable {
    var diet = "all"
    var allergies: [String] = []
    var likes: [String] = []
    var dislikes: [String] = []
    var people = 1
    var minutes = 30
    var meals: [FoodEntry.Meal] = [.breakfast, .lunch, .dinner]
    var cheap = false
    var `repeat` = false
    var note = ""
}

struct Ingredient: Codable, Hashable { var name: String; var amount: Double; var unit: String; var cat: String }

/// Nährwerte und `grams` gelten für eine Person, die Zutaten für alle zusammen.
struct PlanMeal: Codable, Hashable, Identifiable {
    var day: Int; var meal: String; var title: String; var minutes: Int; var grams: Double
    var kcal: Double; var protein: Double; var carbs: Double; var fat: Double
    var ingredients: [Ingredient]; var steps: String
    /// Eintrag im Ernährungstagebuch, wenn als gegessen markiert
    var eaten: UUID?
    var slot: String { "\(day).\(meal)" }
    var id: String { "\(slot).\(title)" }
    var kind: FoodEntry.Meal { FoodEntry.Meal(rawValue: meal) ?? .snack }
}

struct MealWeek: Codable, Equatable { var start: Date; var people: Int; var note: String; var meals: [PlanMeal] }

struct OwnItem: Codable, Hashable, Identifiable { var id = UUID(); var name: String; var done = false }
struct ShoppingState: Codable, Equatable { var checked: Set<String> = []; var own: [OwnItem] = [] }

/// Zeile der Einkaufsliste. Der Schlüssel enthält die Menge: Ändert sie sich, ist der Haken wieder weg.
struct ShopItem: Hashable, Identifiable {
    var name: String; var amount: String; var cat: String
    var id: String { "\(name.lowercased())|\(amount)" }
}

@MainActor
final class MealPlans: ObservableObject {
    static let shared = MealPlans()

    static let diets = [("all", "Alles"), ("vegetarian", "Vegetarisch"), ("vegan", "Vegan"), ("pescetarian", "Fisch, kein Fleisch")]
    static let allergies = [("gluten", "Gluten"), ("lactose", "Laktose"), ("nuts", "Nüsse"), ("peanuts", "Erdnüsse"), ("egg", "Ei"), ("fish", "Fisch"),
                            ("shellfish", "Meeresfrüchte"), ("soy", "Soja"), ("celery", "Sellerie"), ("mustard", "Senf"), ("sesame", "Sesam")]
    static let foods: [(String, [String])] = [
        ("Gemüse", ["Brokkoli", "Tomaten", "Paprika", "Karotten", "Spinat", "Zucchini", "Pilze", "Zwiebeln", "Gurke", "Blumenkohl", "Avocado", "Süßkartoffeln"]),
        ("Fleisch und Fisch", ["Hähnchen", "Pute", "Rind", "Schwein", "Lachs", "Thunfisch", "Garnelen"]),
        ("Beilagen", ["Reis", "Nudeln", "Kartoffeln", "Vollkornbrot", "Haferflocken", "Linsen", "Kichererbsen", "Bohnen", "Quinoa"]),
        ("Milch, Ei und Tofu", ["Eier", "Quark", "Joghurt", "Käse", "Feta", "Mozzarella", "Tofu"]),
        ("Obst und Nüsse", ["Bananen", "Äpfel", "Beeren", "Orangen", "Nüsse", "Erdnussbutter"]),
        ("Geschmack", ["Curry", "Knoblauch", "Koriander", "Oliven", "Chili", "Honig"]),
    ]
    static let cats = [("obst", "Obst und Gemüse"), ("kuehl", "Kühlregal"), ("fleisch", "Fleisch und Fisch"), ("brot", "Brot"), ("vorrat", "Nudeln, Reis, Vorrat"),
                       ("tk", "Tiefkühl"), ("gewuerz", "Öl, Gewürze, Soßen"), ("sonst", "Sonstiges")]
    private static let known = foods.flatMap(\.1)

    @Published var prefs: MealPrefs = Storage.load("meal-prefs.json", as: MealPrefs.self) ?? MealPrefs() { didSet { Storage.save(prefs, "meal-prefs.json") } }
    @Published var week: MealWeek? = Storage.load("meal-plan.json", as: MealWeek.self) { didSet { Storage.save(week, "meal-plan.json") } }
    @Published var shop: ShoppingState = Storage.load("shopping.json", as: ShoppingState.self) ?? ShoppingState() { didSet { Storage.save(shop, "shopping.json"); Pantry.shared.forget(shop) } }
    @Published var recipes: [Recipe] = Storage.load("recipes.json", as: [Recipe].self) ?? [] { didSet { Storage.save(recipes, "recipes.json") } }
    /// Was oft von Hand auf die Liste kommt (Everyday.swift)
    @Published var often: [OftenBought] = Storage.load("shop-often.json", as: [OftenBought].self) ?? [] { didSet { if often != oldValue { Storage.save(often, "shop-often.json") } } }
    /// Was gerade geplant wird: "" nichts, "week" die Woche, "recipe" ein Rezept, sonst „Tag.Mahlzeit“
    @Published private(set) var busy = ""
    @Published private(set) var error = ""

    // MARK: Vorlieben

    /// 1 mag ich, -1 mag ich nicht, 0 egal
    func taste(_ food: String) -> Int { prefs.likes.contains(food) ? 1 : prefs.dislikes.contains(food) ? -1 : 0 }
    /// Antippen wechselt: egal, mag ich, mag ich nicht, egal
    func nextTaste(_ food: String) { setTaste(food, taste(food) == 0 ? 1 : taste(food) == 1 ? -1 : 0) }
    func setTaste(_ food: String, _ t: Int) {
        var p = prefs
        p.likes.removeAll { $0 == food }; p.dislikes.removeAll { $0 == food }
        if t > 0 { p.likes.append(food) }
        if t < 0 { p.dislikes.append(food) }
        prefs = p
    }
    /// Selbst eingetragene Lebensmittel, die nicht in der Auswahl stehen
    var ownFoods: [String] { (prefs.likes + prefs.dislikes).filter { !Self.known.contains($0) } }
    /// Eigenes Lebensmittel; steht es schon in der Auswahl, wird dieses markiert
    func addFood(_ text: String, _ t: Int) {
        let s = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard s.count > 1 else { return }
        let old = (Self.known + ownFoods).first { $0.lowercased() == s.lowercased() }
        setTaste(old ?? String(s.prefix(1)).uppercased() + String(s.dropFirst()), t)
    }

    // MARK: KI

    private func ask(_ extra: [String: Any], people: Int? = nil, note: String? = nil) async throws -> Data {
        guard Cloud.shared.loggedIn else { throw Cloud.CloudError(message: "Für die KI-Vorschläge bitte zuerst anmelden.") }
        let p = prefs, n = NutritionStore.shared
        let wishes: [String: Any] = ["diet": p.diet, "people": people ?? p.people, "minutes": p.minutes, "cheap": p.cheap, "repeat": p.repeat, "note": note ?? p.note,
                                     "allergies": p.allergies, "likes": p.likes, "dislikes": p.dislikes, "meals": p.meals.map(\.rawValue)]
        let body = extra.merging(["prefs": wishes, "kcal": Int(n.goals.kcal), "protein": Int(n.proteinGoal)]) { a, _ in a }
        return try await Cloud.shared.raw("/functions/v1/coach-essen", method: "POST", body: body)
    }

    private func run(_ what: String, _ block: @escaping () async throws -> Void) {
        guard busy.isEmpty else { return }
        busy = what; error = ""
        // Wer kurz die App wechselt, soll den Plan trotzdem bekommen
        var task = UIBackgroundTaskIdentifier.invalid
        let end = { if task != .invalid { UIApplication.shared.endBackgroundTask(task); task = .invalid } }
        task = UIApplication.shared.beginBackgroundTask(expirationHandler: end)
        Task {
            do { try await block() }
            catch let e as Cloud.CloudError { error = e.message }
            catch is DecodingError { error = "Der Plan ließ sich nicht lesen. Bitte noch einmal versuchen." }
            catch { self.error = "Keine Verbindung. Bitte noch einmal versuchen." }
            busy = ""
            end()
        }
    }

    /// Was im Vorrat bald weg muss, soll zuerst auf den Tisch. Der Server liest höchstens 300 Zeichen.
    static func withPantry(_ note: String, _ items: [PantryItem]) -> String {
        let l = Pantry.useUp(items).map(\.name).once().prefix(8)
        return l.isEmpty ? note : String((String("Bald aufbrauchen, am besten in den ersten Tagen: \(l.joined(separator: ", ")). ".prefix(150)) + note).prefix(300))
    }

    /// Neue Woche ab `start`. Der alte Plan bleibt stehen, bis der neue da ist.
    func planWeek(from start: Date, done: @escaping () -> Void = {}) {
        run("week") { [self] in
            struct R: Decodable { var note: String?; var meals: [PlanMeal] }
            let people = prefs.people
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
            let titles = (week?.meals ?? []).map(\.title).once().prefix(40)
            let data = try await ask(["mode": "plan", "start": f.string(from: start), "avoid": Array(titles)], note: Self.withPantry(prefs.note, Pantry.shared.state.items))
            let r = try JSONDecoder().decode(R.self, from: data)
            week = MealWeek(start: start, people: people, note: r.note ?? "", meals: r.meals)
            // Gleiche Mengen in der neuen Woche sollen nicht schon abgehakt sein
            shop.checked = []
            done()
        }
    }

    /// Eine Mahlzeit gegen einen anderen Vorschlag tauschen oder eine Lücke im Plan füllen
    func swap(day: Int, meal: FoodEntry.Meal, kcal: Double? = nil) {
        run("\(day).\(meal.rawValue)") { [self] in
            struct R: Decodable { var meal: PlanMeal }
            guard let w = week else { return }
            var body: [String: Any] = ["mode": "swap", "day": day, "meal": meal.rawValue, "have": w.meals.map(\.title).once(), "pantry": Self.items(w, recipes).map(\.name)]
            if let kcal { body["target"] = Int(kcal) }
            let data = try await ask(body, people: w.people)
            let new = try JSONDecoder().decode(R.self, from: data).meal
            guard var now = week, now.start == w.start else { return }
            now.meals.removeAll { $0.slot == new.slot }
            now.meals.append(new)
            let order = FoodEntry.Meal.allCases
            now.meals.sort { ($0.day, order.firstIndex(of: $0.kind)!) < ($1.day, order.firstIndex(of: $1.kind)!) }
            week = now
        }
    }

    // MARK: Rezepte

    /// Neues Rezept: Die Zutaten stehen gleich auf der Einkaufsliste
    func addRecipe(_ r: Recipe) { recipes.insert(r, at: 0); if r.onList { uncheck(r) } }
    func setRecipe(_ r: Recipe) {
        guard let i = recipes.firstIndex(where: { $0.id == r.id }) else { return }
        let was = recipes[i].onList
        recipes[i] = r
        if r.onList && !was { uncheck(r) }
    }
    /// Kommt ein Rezept auf die Liste, braucht man seine Zutaten wieder, auch wenn sie schon einmal abgehakt waren
    private func uncheck(_ r: Recipe) {
        let names = Set(r.ingredients.map { Self.stem($0.name) })
        shop.checked = shop.checked.filter { !names.contains(Self.stem($0.components(separatedBy: "|")[0])) }
    }
    /// Rezept aus dem Wochenplan behalten. Auf der Liste stehen die Zutaten dort schon.
    func keep(_ m: PlanMeal, people: Int) {
        addRecipe(Recipe(m, people: people, onList: false))
    }

    /// Ein einzelnes Rezept nach Wunsch von der KI, mit den eingestellten Vorlieben
    func askRecipe(_ wish: String, _ kind: FoodEntry.Meal, people: Int, done: @escaping (Recipe) -> Void = { _ in }) {
        run("recipe") { [self] in
            struct R: Decodable { var meal: PlanMeal }
            let w = wish.trimmingCharacters(in: .whitespacesAndNewlines)
            let body: [String: Any] = ["mode": "swap", "day": 0, "meal": kind.rawValue, "have": Array(recipes.map(\.title).once().prefix(40)), "pantry": Array(items.map(\.name).prefix(80))]
            let data = try await ask(body, people: people, note: String((w.isEmpty ? prefs.note : w).prefix(300)))
            let m = try JSONDecoder().decode(R.self, from: data).meal
            let new = Recipe(m, people: people, onList: true)
            addRecipe(new)
            done(new)
        }
    }

    // MARK: Tagebuch

    static func date(_ w: MealWeek, _ i: Int) -> Date { Calendar.current.date(byAdding: .day, value: i, to: w.start) ?? w.start }
    /// Heutiger Tag im Plan oder nil, wenn der Plan heute nicht gilt
    static func todayIndex(_ w: MealWeek) -> Int? { (0..<7).first { Calendar.current.isDateInToday(date(w, $0)) } }

    /// Ist die Woche vorbei, kauft niemand mehr dafür ein
    static func current(_ w: MealWeek?, now: Date = Date()) -> MealWeek? { w.flatMap { Calendar.current.startOfDay(for: now) <= date($0, 6) ? $0 : nil } }

    /// Gericht auf einen anderen Tag legen; steht dort schon eins zur selben Mahlzeit, tauschen beide. Die Einkaufsliste bleibt gleich.
    func move(_ m: PlanMeal, to day: Int) { if m.day != day, var w = week { w.meals = Self.moved(w.meals, m, to: day); week = w } }
    static func moved(_ l: [PlanMeal], _ m: PlanMeal, to day: Int) -> [PlanMeal] {
        let order = FoodEntry.Meal.allCases
        return l.map { x in
            var x = x
            if x.kind == m.kind { if x.day == m.day { x.day = day } else if x.day == day { x.day = m.day } }
            return x
        }
        .sorted { ($0.day, order.firstIndex(of: $0.kind)!) < ($1.day, order.firstIndex(of: $1.kind)!) }
    }

    /// Im Tagebuch gelöscht zählt nicht mehr als gegessen
    func isEaten(_ m: PlanMeal) -> Bool { m.eaten != nil && NutritionStore.shared.foods.contains { $0.id == m.eaten } }

    /// Als gegessen ins Ernährungstagebuch eintragen oder wieder herausnehmen
    func toggleEaten(_ m: PlanMeal) {
        guard var w = week, let i = w.meals.firstIndex(where: { $0.slot == m.slot }) else { return }
        let n = NutritionStore.shared
        if let old = n.foods.first(where: { $0.id == m.eaten }) {
            n.remove(old); w.meals[i].eaten = nil
        } else {
            let d = Self.date(w, m.day), f = 100 / max(1, m.grams)
            let hour = [.breakfast: 8, .lunch: 12, .dinner: 19, .snack: 16][m.kind] ?? 12
            let when = Calendar.current.isDateInToday(d) ? Date() : Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: d) ?? d
            let e = FoodEntry(date: when, meal: m.kind, name: m.title, grams: m.grams, kcal100: m.kcal * f, protein100: m.protein * f, carbs100: m.carbs * f, fat100: m.fat * f, barcode: nil)
            n.add(e); w.meals[i].eaten = e.id
        }
        week = w
    }

    // MARK: Einkaufsliste

    nonisolated private static func num(_ v: Double) -> String {
        let r = (v * 10).rounded() / 10
        return r == r.rounded() ? "\(Int(r))" : String(format: "%.1f", locale: german, r)
    }
    nonisolated static func amount(_ v: Double, _ unit: String) -> String {
        if v <= 0 { return "" } // ohne Angabe, z. B. Salz
        if unit == "g" && v >= 1000 { return "\(num(v / 1000)) kg" }
        if unit == "ml" && v >= 1000 { return "\(num(v / 1000)) l" }
        return unit == "g" || unit == "ml" ? "\(max(1, Int(v.rounded()))) \(unit)" : "\(num(v)) \(RecipeText.unit(unit, v))"
    }

    /// „Zwiebeln“ und „Zwiebel“ gehören in eine Zeile
    nonisolated static func stem(_ name: String) -> String {
        let s = name.trimmingCharacters(in: .whitespaces).lowercased()
        return s == "eier" ? "ei" : s.count > 4 && s.hasSuffix("n") ? String(s.dropLast()) : s
    }

    /// Alle Zutaten des Plans und der Rezepte auf der Liste zusammengezählt, sortiert nach Regal
    static func items(_ w: MealWeek?, _ r: [Recipe] = []) -> [ShopItem] {
        var names: [String: Ingredient] = [:], sums: [String: [(unit: String, sum: Double)]] = [:]
        for i in (w?.meals ?? []).flatMap(\.ingredients) + r.filter(\.onList).flatMap(\.scaled) {
            let k = stem(i.name)
            if names[k] == nil { names[k] = i }
            if let u = sums[k]?.firstIndex(where: { $0.unit == i.unit }) { sums[k]![u].sum += i.amount } else { sums[k, default: []].append((i.unit, i.amount)) }
        }
        func rank(_ c: String) -> Int { cats.firstIndex { $0.0 == c } ?? cats.count }
        return names.map { k, i in
            let text = sums[k]!.map { amount(RecipeText.whole.contains($0.unit) ? ($0.sum - 0.01).rounded(.up) : $0.sum, $0.unit) }.filter { !$0.isEmpty }.joined(separator: " + ")
            return ShopItem(name: i.name.trimmingCharacters(in: .whitespaces), amount: text, cat: cats.contains { $0.0 == i.cat } ? i.cat : "sonst")
        }
        .sorted { (rank($0.cat), $0.name.abcKey) < (rank($1.cat), $1.name.abcKey) }
    }

    /// Was gerade auf der Einkaufsliste steht, ohne die eigenen Einträge
    var items: [ShopItem] { Self.items(Self.current(week), recipes) }
    /// Eigene Liste als Zeilen: erst die Zutaten aus Plan und Rezepten, dann von Hand Geschriebenes
    var rows: [ShopRow] {
        items.map { ShopRow(id: $0.id, name: $0.name, amount: $0.amount, done: shop.checked.contains($0.id), cat: $0.cat) }
            + shop.own.map { ShopRow(id: $0.id.uuidString, name: $0.name, amount: "", done: $0.done, cat: RecipeText.shelf(Everyday.entry($0.name).name), own: true) }
    }
    /// Was offen auf der Liste steht, Name ohne Menge
    var openNames: [String] { rows.filter { !$0.done }.map { $0.own ? Everyday.entry($0.name).name : $0.name }.once() }
    var open: Int { items.filter { !shop.checked.contains($0.id) }.count + shop.own.filter { !$0.done }.count }

    private func check(key: String) { if shop.checked.contains(key) { shop.checked.remove(key) } else { shop.checked.insert(key) } }
    private func check(own: String) { if let i = shop.own.firstIndex(where: { $0.id.uuidString == own }) { shop.own[i].done.toggle() } }
    func check(_ i: ShopItem) { check(key: i.id) }
    func check(_ o: OwnItem) { check(own: o.id.uuidString) }
    func check(_ r: ShopRow) { if r.own { check(own: r.id) } else { check(key: r.id) } }
    /// Getipptes auf die Liste, auch mehreres auf einmal. Doppeltes kommt nicht dazu, Abgehaktes ist wieder offen. Liefert, was passiert ist.
    @discardableResult func add(_ text: String) -> ShopTake {
        let t = Everyday.take(text, rows)
        if !t.add.isEmpty || !t.open.isEmpty {
            var s = shop
            s.own.removeAll { t.drop.contains($0.id.uuidString) }
            for i in s.own.indices where t.open.contains(s.own[i].id.uuidString) { s.own[i].done = false }
            s.own += t.add.map { OwnItem(name: $0) }
            shop = s
        }
        if !t.add.isEmpty { often = Everyday.bought(often, t.add, Date()) }
        return t
    }
    /// Genau so auf die Liste, ohne nach Doppeltem zu schauen
    func addOwn(_ t: String) {
        let s = String(t.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        if !s.isEmpty { shop.own.append(OwnItem(name: s)) }
    }

    /// Was noch offen ist, als Text zum Verschicken, nach Regalen wie auf der Seite
    var shareText: String {
        (["Einkaufsliste"] + Everyday.shelves(rows.filter { !$0.done }).flatMap { title, l in ["\n\(title)"] + l.map { $0.amount.isEmpty ? "- \($0.name)" : "- \($0.name), \($0.amount)" } }).joined(separator: "\n")
    }

    // MARK: Einkaufsliste der Zentrale

    /// Eine Zeile je Zutat und Mahlzeit. Was auf der Einkaufsliste abgehakt ist, fehlt.
    static func shareRow(_ w: MealWeek, _ s: ShoppingState, _ r: [Recipe]) -> [String: Any] {
        let units: Set<String> = ["g", "ml", "Stück", "EL", "TL"]
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let done = Set(items(w, r).filter { s.checked.contains($0.id) }.map { stem($0.name) })
        var list: [[String: Any]] = []
        for m in w.meals {
            let day = f.string(from: date(w, m.day))
            for i in m.ingredients where i.amount > 0 && units.contains(i.unit) && !done.contains(stem(i.name)) {
                let amount = (i.amount * 100).rounded() / 100
                list.append(["tag": day, "name": i.name.trimmingCharacters(in: .whitespaces), "amount": amount, "unit": i.unit])
            }
        }
        return ["von": f.string(from: w.start), "tage": 7, "items": Array(list.prefix(600))]
    }

    #if targetEnvironment(simulator)
    /// Beispielwoche für die Bildschirmfotos
    func demo() {
        func m(_ d: Int, _ k: String, _ t: String, _ min: Int, _ kcal: Double, _ p: Double, _ c: Double, _ f: Double, _ i: [Ingredient], _ s: String) -> PlanMeal {
            PlanMeal(day: d, meal: k, title: t, minutes: min, grams: 450, kcal: kcal, protein: p, carbs: c, fat: f, ingredients: i, steps: s)
        }
        func z(_ n: String, _ a: Double, _ u: String, _ c: String) -> Ingredient { Ingredient(name: n, amount: a, unit: u, cat: c) }
        prefs = MealPrefs(allergies: ["lactose"], likes: ["Hähnchen", "Reis", "Brokkoli", "Eier", "Bananen"], dislikes: ["Pilze", "Thunfisch", "Koriander", "Rosenkohl"], people: 2)
        let days = (0..<7).flatMap { d in [
            m(d, "breakfast", "Haferbrei mit Banane und Zimt", 10, 540, 18, 84, 14, [z("Haferflocken", 160, "g", "vorrat"), z("Haferdrink", 500, "ml", "kuehl"), z("Bananen", 2, "Stück", "obst")], "Haferflocken im Haferdrink aufkochen. Banane in Scheiben dazugeben."),
            m(d, "lunch", "Hähnchen-Reis-Pfanne mit Brokkoli", 25, 780, 56, 92, 18, [z("Hähnchenbrust", 340, "g", "fleisch"), z("Reis", 180, "g", "vorrat"), z("Brokkoli", 300, "g", "obst"), z("Olivenöl", 1, "EL", "gewuerz")], "Reis garen. Hähnchen würfeln und anbraten. Brokkoli dazugeben und alles mischen."),
            m(d, "dinner", "Rührei auf Vollkornbrot mit Gurke", 10, 560, 32, 48, 25, [z("Eier", 4, "Stück", "kuehl"), z("Vollkornbrot", 160, "g", "brot"), z("Gurke", 0.5, "Stück", "obst")], "Eier verquirlen und stocken lassen. Mit Gurke auf dem Brot anrichten."),
        ] }
        week = MealWeek(start: Calendar.current.startOfDay(for: Date()), people: 2, note: "Viel Hähnchen, Eier und Haferflocken.", meals: days)
        shop = ShoppingState(checked: Set(Self.items(week).prefix(2).map(\.id)), own: [OwnItem(name: "Kaffee")])
        often = ["Hafermilch", "Klopapier", "Toast"].map { OftenBought(name: $0, n: 3, last: Date()) }
        recipes = [Recipe(title: "Omas Lasagne", people: 4, ingredients: RecipeText.ingredients("500 g Hackfleisch\n1 Packung Lasagneplatten\n2 Zwiebeln\n1 Dose gehackte Tomaten\n500 ml Milch\n200 g Käse\nSalz"),
                          steps: "Hackfleisch mit Zwiebeln anbraten, Tomaten dazugeben. Im Wechsel schichten und 40 Minuten backen.")]
        keep(week!.meals[0], people: 2)
        recipes.reverse()
    }
    #endif
}

extension String {
    /// Zum Sortieren nach dem Alphabet wie im Deutschen: „Äpfel“ steht bei A und nicht hinter „Zwiebeln“
    var abcKey: String { folding(options: [.caseInsensitive, .diacriticInsensitive], locale: german) }
}
