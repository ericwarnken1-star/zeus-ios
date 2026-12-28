import Foundation
import HealthKit

/// Ein gegessenes Lebensmittel / eine Mahlzeit.
struct FoodEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var meal: Meal
    var name: String
    var grams: Double
    // Werte pro 100 g
    var kcal100: Double
    var protein100: Double
    var carbs100: Double
    var fat100: Double
    var barcode: String?
    // nil = unbekannt, auch bei allen älteren Einträgen
    var fiber100: Double?
    var sugar100: Double?
    var salt100: Double?

    var more: Nutrients {
        get { Nutrients(fiber: fiber100, sugar: sugar100, salt: salt100) }
        set { fiber100 = newValue.fiber; sugar100 = newValue.sugar; salt100 = newValue.salt }
    }
    var kcal: Double { kcal100 * grams / 100 }
    var protein: Double { protein100 * grams / 100 }
    var carbs: Double { carbs100 * grams / 100 }
    var fat: Double { fat100 * grams / 100 }

    enum Meal: String, Codable, CaseIterable, Identifiable {
        case breakfast, lunch, dinner, snack
        var id: String { rawValue }
        var label: String { [.breakfast: "Frühstück", .lunch: "Mittag", .dinner: "Abend", .snack: "Snack"][self]! }
        static func now() -> Meal {
            let h = Calendar.current.component(.hour, from: Date())
            return h < 11 ? .breakfast : h < 15 ? .lunch : h < 21 ? .dinner : .snack
        }
    }
}

struct WeightEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var kg: Double
    var fatPercent: Double?
    var source: String
}

/// Ernährung, Wasser, Gewicht und Ziele. Speichert lokal und schreibt nach Apple Health.
final class NutritionStore: ObservableObject {
    static let shared = NutritionStore()

    @Published var foods: [FoodEntry] = Storage.load("foods.json", as: [FoodEntry].self) ?? [] { didSet { Storage.save(foods, "foods.json") } }
    @Published var water: [Sample] = Storage.load("water.json", as: [Sample].self) ?? [] { didSet { Storage.save(water, "water.json"); Task { @MainActor in Nudges.shared.refresh(force: true) } } }
    @Published var weights: [WeightEntry] = Storage.load("weights.json", as: [WeightEntry].self) ?? [] { didSet { Storage.save(weights, "weights.json") } }
    @Published var goals: Goals = Storage.load("goals.json", as: Goals.self) ?? Goals() { didSet { Storage.save(goals, "goals.json"); UserDefaults.standard.set(Int(goals.steps), forKey: "goal.steps"); Task { @MainActor in Nudges.shared.refresh(force: true) } } }
    @Published var message = ""

    struct Goals: Codable {
        var kcal: Double = 2200
        var proteinPerKg: Double = 1.6
        var waterMl: Double = 2500
        var targetKg: Double?
        var steps: Double = 10000
    }

    private let cal = Calendar.current
    var latestKg: Double? { weights.max(by: { $0.date < $1.date })?.kg }
    var proteinGoal: Double { (latestKg ?? 75) * goals.proteinPerKg }

    /// Grenzen einmal ausrechnen: die Startseite fragt bei jedem Pulswert, und das Tagebuch hat irgendwann Tausende Einträge
    private func span(_ day: Date) -> (from: Date, to: Date) {
        let from = cal.startOfDay(for: day)
        return (from, cal.date(byAdding: .day, value: 1, to: from) ?? from.addingTimeInterval(86_400))
    }
    func foods(on day: Date) -> [FoodEntry] { let s = span(day); return foods.filter { $0.date >= s.from && $0.date < s.to } }
    func waterMl(on day: Date) -> Double { let s = span(day); return water.reduce(0) { $1.t >= s.from && $1.t < s.to ? $0 + $1.v : $0 } }
    func totals(on day: Date) -> (kcal: Double, protein: Double, carbs: Double, fat: Double) {
        let f = foods(on: day)
        return (f.reduce(0) { $0 + $1.kcal }, f.reduce(0) { $0 + $1.protein }, f.reduce(0) { $0 + $1.carbs }, f.reduce(0) { $0 + $1.fat })
    }
    /// Ballaststoffe, Zucker und Salz des Tages
    func more(on day: Date) -> NutrientDay { NutrientDay(foods(on: day).map { NutrientDay.Item(name: $0.name, grams: $0.grams, more: $0.more) }) }
    /// Zuletzt gegessene Lebensmittel zum schnellen Wiederholen. Was es bei dieser Mahlzeit schon gab, steht zuerst.
    func recents(for meal: FoodEntry.Meal) -> [FoodEntry] {
        var seen = Set<String>(); var out: [FoodEntry] = []
        let sorted = foods.sorted { ($0.meal == meal) != ($1.meal == meal) ? $0.meal == meal : $0.date > $1.date }
        for f in sorted where !seen.contains(f.name) { seen.insert(f.name); out.append(f); if out.count >= 12 { break } }
        return out
    }

    /// Alles schon einmal Eingetragene, das Letzte zuerst: geht beim Suchen und Ansagen vor, mit seinen Nährwerten und der letzten Menge
    func ownFoods() -> [OwnFood] {
        var seen = Set<String>(), out: [OwnFood] = []
        for f in foods.sorted(by: { $0.date > $1.date }) where seen.insert(f.name).inserted { out.append(OwnFood(f)); if out.count >= 300 { break } }
        return out
    }

    // MARK: Hinzufügen
    func add(_ e: FoodEntry) { foods.append(e); health { await self.writeFood(e) } }
    /// Heute jetzt, an einem anderen Tag mittags
    private func time(_ day: Date) -> Date { cal.isDateInToday(day) ? Date() : cal.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day }
    /// Etwas aus der Suche, von der Prüfliste oder ein Rezept eintragen
    @discardableResult func enter(_ x: SpokenItem, meal: FoodEntry.Meal, day: Date) -> FoodEntry {
        var e = FoodEntry(date: time(day), meal: meal, name: x.name, grams: x.grams, kcal100: x.kcal100, protein100: x.protein100, carbs100: x.carbs100, fat100: x.fat100, barcode: x.barcode)
        e.more = x.more
        add(e)
        return e
    }
    /// Menge eines Eintrags ändern, auch in Apple Health
    func setGrams(_ e: FoodEntry, _ grams: Double) {
        guard let i = foods.firstIndex(where: { $0.id == e.id }) else { return }
        foods[i].grams = grams
        let new = foods[i]
        health { await self.removeFromHealth(new.id); await self.writeFood(new) }
    }
    /// Fehlende Angaben nachtragen, bei allen Einträgen desselben Lebensmittels. Was schon da ist, bleibt. Liefert, wie es wieder zurückgeht.
    func setMore(_ e: FoodEntry, _ x: Nutrients) -> () -> Void {
        let old = foods.filter { $0.name == e.name && $0.kcal100 == e.kcal100 && !$0.more.all }
        change(old.map { var n = $0; n.more = n.more.filled(x); return n })
        return { [weak self] in self?.change(old) }
    }
    private func change(_ list: [FoodEntry]) {
        let new = Dictionary(list.map { ($0.id, $0.more) }, uniquingKeysWith: { a, _ in a })
        var all = foods, touched: [FoodEntry] = []
        for i in all.indices { if let m = new[all[i].id] { all[i].more = m; touched.append(all[i]) } }
        foods = all
        health { for e in touched { await self.removeFromHealth(e.id); await self.writeFood(e) } }
    }
    private var lastHealth: Task<Void, Never>?
    /// Apple Health der Reihe nach, damit schnelles Eintragen, Ändern und Löschen keine doppelten Einträge hinterlässt
    private func health(_ work: @escaping () async -> Void) {
        let before = lastHealth
        lastHealth = Task { await before?.value; await work() }
    }
    /// Dieselben Einträge an einem anderen Tag noch einmal; liefert, wie sie wieder verschwinden
    func again(_ items: [FoodEntry], on day: Date) -> () -> Void {
        let new = items.map { var e = $0; e.id = UUID(); e.date = time(day); return e }
        new.forEach { add($0) }
        return { [weak self] in new.forEach { self?.remove($0) } }
    }
    /// Import aus Apple Health oder Dateien (ohne Dubletten am selben Zeitpunkt)
    func importWeights(_ list: [WeightEntry]) {
        let have = Set(weights.map { Int($0.date.timeIntervalSince1970 / 60) })
        let new = list.filter { !have.contains(Int($0.date.timeIntervalSince1970 / 60)) }
        if !new.isEmpty { weights = (weights + new).sorted { $0.date < $1.date }; useLatestKg() }
    }
    func importFoods(_ list: [FoodEntry]) {
        let have = Set(foods.map { "\(Int($0.date.timeIntervalSince1970 / 60))\($0.name)\(Int($0.kcal))" })
        let new = list.filter { !have.contains("\(Int($0.date.timeIntervalSince1970 / 60))\($0.name)\(Int($0.kcal))") }
        guard !new.isEmpty else { return }
        foods = (foods + new).sorted { $0.date < $1.date }
        Task { for e in new { await writeFood(e) } }
    }
    func remove(_ e: FoodEntry) {
        foods.removeAll { $0.id == e.id }
        health { await self.removeFromHealth(e.id) }
    }
    /// Gerade Gelöschtes zurückholen, auch in Apple Health
    func restore(_ e: FoodEntry) {
        guard !foods.contains(where: { $0.id == e.id }) else { return }
        foods = (foods + [e]).sorted { $0.date < $1.date }
        health { await self.writeFood(e) }
    }
    /// Aus Apple Health entfernen (Einträge, die DigiFit mit dieser ID geschrieben hat)
    private func removeFromHealth(_ id: UUID) async {
        let pred = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: ["\(id)"])
        let types: [HKObjectType] = [HKCorrelationType(.food), HKQuantityType(.dietaryEnergyConsumed), HKQuantityType(.dietaryProtein),
                                     HKQuantityType(.dietaryCarbohydrates), HKQuantityType(.dietaryFatTotal),
                                     HKQuantityType(.dietaryFiber), HKQuantityType(.dietarySugar), HKQuantityType(.dietarySodium)]
        for t in types { _ = try? await HealthExporter.shared.store.deleteObjects(of: t, predicate: pred) }
    }
    /// Wasser für den gewählten Tag (heute: jetzt, sonst mittags an dem Tag)
    @discardableResult func addWater(_ ml: Double, on day: Date = Date()) -> Sample {
        var t = time(day)
        // Jeder Eintrag braucht seine eigene Sekunde, sonst löscht „Rückgängig“ in Apple Health alle vom selben Mittag
        if !cal.isDateInToday(day) { while water.contains(where: { abs($0.t.timeIntervalSince(t)) < 1 }) { t += 1 } }
        let s = Sample(t: t, v: ml); water.append(s)
        health { await self.save([HKQuantitySample(type: HKQuantityType(.dietaryWater), quantity: HKQuantity(unit: .literUnit(with: .milli), doubleValue: ml), start: s.t, end: s.t)]) }
        if waterMl(on: Date()) >= goals.waterMl { Badges.shared.record(.water) }
        if waterMl(on: Date()) >= goals.waterMl, waterMl(on: Date()) - ml < goals.waterMl {
            Notifier.shared.postOncePerDay("Wasserziel erreicht 💧", "\(Int(goals.waterMl).formatted()) ml heute getrunken.", id: "water")
        }
        return s
    }
    /// Letzten Wasser-Eintrag des Tages wieder entfernen, auch aus Apple Health
    func undoWater(on day: Date = Date()) { if let last = water.filter({ cal.isDate($0.t, inSameDayAs: day) }).max(by: { $0.t < $1.t }) { removeWater(last) } }
    func removeWater(_ s: Sample) {
        guard let i = water.lastIndex(of: s) else { return }
        let t = water.remove(at: i).t
        // iOS löscht damit nur, was DigiFit selbst geschrieben hat
        let pred = HKQuery.predicateForSamples(withStart: t.addingTimeInterval(-0.5), end: t.addingTimeInterval(0.5))
        health { _ = try? await HealthExporter.shared.store.deleteObjects(of: HKQuantityType(.dietaryWater), predicate: pred) }
    }
    @discardableResult func addWeight(_ kg: Double, fat: Double? = nil, source: String = "Manuell") -> WeightEntry {
        let w = WeightEntry(date: Date(), kg: kg, fatPercent: fat, source: source)
        weights.append(w); useLatestKg()
        var s: [HKSample] = [HKQuantitySample(type: HKQuantityType(.bodyMass), quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg), start: w.date, end: w.date)]
        if let fat { s.append(HKQuantitySample(type: HKQuantityType(.bodyFatPercentage), quantity: HKQuantity(unit: .percent(), doubleValue: fat / 100), start: w.date, end: w.date)) }
        let samples = s
        health { await self.save(samples) }
        return w
    }
    /// Vertippt: Eintrag wieder weg, auch aus Apple Health. Danach gilt das Gewicht davor.
    func removeWeight(_ w: WeightEntry) {
        weights.removeAll { $0.id == w.id }; useLatestKg()
        let pred = HKQuery.predicateForSamples(withStart: w.date.addingTimeInterval(-0.5), end: w.date.addingTimeInterval(0.5))
        health { for t in [HKQuantityType(.bodyMass), HKQuantityType(.bodyFatPercentage)] { _ = try? await HealthExporter.shared.store.deleteObjects(of: t, predicate: pred) } }
    }
    /// Das neueste Gewicht gilt auch für den Kalorienverbrauch im Training
    private func useLatestKg() {
        guard let kg = latestKg else { return }
        let v = min(250, max(30, Int(kg.rounded())))
        guard let w = WatchManager.current?.workout else { UserDefaults.standard.set(v, forKey: "zeus.weight"); return }
        if w.weight != v { w.weight = v }
    }

    private func writeFood(_ e: FoodEntry) async {
        let meta: [String: Any] = [HKMetadataKeyFoodType: e.name, HKMetadataKeyExternalUUID: "\(e.id)"]
        func q(_ t: HKQuantityTypeIdentifier, _ u: HKUnit, _ v: Double) -> HKQuantitySample {
            HKQuantitySample(type: HKQuantityType(t), quantity: HKQuantity(unit: u, doubleValue: v), start: e.date, end: e.date, metadata: meta)
        }
        var items: Set<HKSample> = [q(.dietaryEnergyConsumed, .kilocalorie(), e.kcal), q(.dietaryProtein, .gram(), e.protein),
                                    q(.dietaryCarbohydrates, .gram(), e.carbs), q(.dietaryFatTotal, .gram(), e.fat)]
        // Nur was bekannt ist. Apple Health kennt Natrium statt Salz.
        let more = e.more.times(e.grams / 100)
        if let v = more.fiber { items.insert(q(.dietaryFiber, .gram(), v)) }
        if let v = more.sugar { items.insert(q(.dietarySugar, .gram(), v)) }
        if let v = more.salt { items.insert(q(.dietarySodium, .gram(), v / 2.5)) }
        let food = HKCorrelation(type: HKCorrelationType(.food), start: e.date, end: e.date, objects: items, metadata: meta)
        await save([food])
    }

    @MainActor private func setMessage(_ s: String) { message = s }
    private func save(_ s: [HKSample]) async {
        do { try await HealthExporter.shared.save(s) }
        catch {
            // Wer Apple Health nicht erlaubt hat, will das nicht nach jedem Eintrag lesen
            if !HealthExporter.denied(error) { await setMessage("Apple Health: \(HealthExporter.text(error))") }
        }
    }

    // MARK: Open Food Facts (kostenlose, offene Lebensmittel-Datenbank, kein Konto nötig)
    struct Product {
        let name: String; let kcal: Double; let protein: Double; let carbs: Double; let fat: Double; let barcode: String?
        /// Nur bei Produkten aus der Datenbank
        var allergy: Allergy.Facts?
        /// Portion und Packung in Gramm oder Milliliter, 0 = unbekannt
        var serving = 0.0, pack = 0.0
        var more = Nutrients()
    }
    private static let fields = "product_name,product_name_de,brands,nutriments,serving_quantity,product_quantity,\(Allergy.fields)"

    func lookup(barcode: String) async -> Product? {
        guard let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(barcode).json?fields=\(Self.fields)") else { return nil }
        var r = URLRequest(url: url); r.setValue("ZeusHUD-iOS/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: r),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let p = json["product"] as? [String: Any] else { return nil }
        return Self.product(p, barcode: barcode)
    }

    func search(_ text: String) async -> [Product] {
        var c = URLComponents(string: "https://world.openfoodfacts.org/cgi/search.pl")!
        c.queryItems = [.init(name: "search_terms", value: text), .init(name: "search_simple", value: "1"), .init(name: "json", value: "1"),
                        .init(name: "page_size", value: "25"), .init(name: "fields", value: "code,\(Self.fields)"), .init(name: "lc", value: "de")]
        guard let url = c.url else { return [] }
        var r = URLRequest(url: url); r.setValue("ZeusHUD-iOS/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: r),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["products"] as? [[String: Any]] else { return [] }
        return list.compactMap { Self.product($0, barcode: $0["code"] as? String) }
    }

    private static func num(_ d: [String: Any], _ k: String) -> Double {
        if let v = d[k] as? Double { return v }
        if let v = d[k] as? Int { return Double(v) }
        if let v = d[k] as? String { return Double(v.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        return 0
    }
    private static func product(_ p: [String: Any], barcode: String?) -> Product? {
        let n = p["nutriments"] as? [String: Any] ?? [:]
        var name = (p["product_name_de"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (p["product_name"] as? String) ?? ""
        if let b = p["brands"] as? String, !b.isEmpty { name += " · " + (b.components(separatedBy: ",").first ?? b) }
        guard !name.isEmpty else { return nil }
        var kcal = num(n, "energy-kcal_100g")
        if kcal == 0 { kcal = num(n, "energy_100g") / 4.184 }
        return Product(name: name, kcal: kcal, protein: num(n, "proteins_100g"), carbs: num(n, "carbohydrates_100g"), fat: num(n, "fat_100g"), barcode: barcode, allergy: Allergy.facts(p),
                       serving: Everyday.size(num(p, "serving_quantity"), 1, 2000), pack: Everyday.size(num(p, "product_quantity"), 10, 5000), more: Nutrients.product(n))
    }
}

extension OwnFood {
    init(_ f: FoodEntry) { self.init(name: f.name, grams: f.grams, kcal: f.kcal100, protein: f.protein100, carbs: f.carbs100, fat: f.fat100, barcode: f.barcode, more: f.more) }
    init(_ x: SpokenItem) { self.init(name: x.name, grams: x.grams, kcal: x.kcal100, protein: x.protein100, carbs: x.carbs100, fat: x.fat100, barcode: x.barcode, step: x.step, unit: x.unit, more: x.more) }
}

extension SpokenItem {
    /// Ein Produkt von Open Food Facts mit seiner Portion, sonst 100 Gramm
    init(_ p: NutritionStore.Product) {
        self = Everyday.item(OwnFood(name: p.name, grams: p.serving > 0 ? p.serving : 100, kcal: p.kcal, protein: p.protein, carbs: p.carbs, fat: p.fat, barcode: p.barcode, more: p.more), nil)
        serving = p.serving; pack = p.pack
    }
}

/// Schrittziel überall gleich (aus den Zielen; ohne Hauptthread-Zugriff lesbar)
enum StepGoal {
    static var value: Int {
        let v = UserDefaults.standard.integer(forKey: "goal.steps")
        if v > 0 { return v }
        return Int((Storage.load("goals.json", as: NutritionStore.Goals.self) ?? NutritionStore.Goals()).steps)
    }
}
