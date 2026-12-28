import Foundation

// Essen eintragen und Einkaufen im Alltag: eine Suche für alles, übliche Portionen, Regale, doppelte Einträge, was man oft kauft.
// Die Regeln müssen in der Web-App (js/alltag.js), auf Android (fitness/Everyday.kt) und hier gleich bleiben,
// gemeinsame Testfälle: tests/essen-einkauf/testfaelle.json.

/// Was oft von Hand auf die Liste kommt. `last`: Zeitpunkt
struct OftenBought: Codable, Equatable { var name: String; var n: Int; var last: Date }

/// Zeile einer Einkaufsliste. `own`: von Hand geschrieben, der Rest kommt aus Plan und Rezepten.
struct ShopRow: Identifiable, Equatable {
    var id: String; var name: String; var amount: String; var done: Bool; var cat = "sonst"; var own = false
}

/// Wie der getippte Text auf die Liste kommt. `add`: neu dazu, `open`: war abgehakt und wird wieder gebraucht, `drop`: alte Zeile mit anderer Menge, `have`: steht schon da
struct ShopTake: Equatable {
    var add: [String] = [], open: [String] = [], drop: [String] = [], have: [String] = []
    /// Kurze Antwort, wenn etwas schon draufstand, sonst leer
    var said: String { have.isEmpty ? "" : "Schon auf der Liste: \(FamilyRules.names(have.once()))" }
}

/// Treffer beim Suchen. `sentence`: Der Text nennt mehrere Sachen, zum Beispiel „Käsebrot und Kaffee“.
struct FoodHits { var rows: [(item: SpokenItem, own: Bool)] = []; var sentence = false }

enum Everyday {
    private static let day: TimeInterval = 86_400
    private static func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
    private static func words(_ s: String) -> [String] { s.components(separatedBy: " ") }

    // MARK: Einkaufsliste: schreiben

    /// „Milch, Brot, 2 Eier“ sind drei Einträge. Ein „und“ trennt nur einfache Wörter: „Brot und Butter“, aber nicht „Eis mit Sahne und Soße“. „Reis, 80 g“ ist einer.
    static func split(_ text: String) -> [String] {
        var out: [String] = []
        let lines = text.replacingOccurrences(of: #"[;\n]|,(?!\d)"#, with: "\u{1}", options: .regularExpression)
        for raw in lines.components(separatedBy: "\u{1}") {
            let t = trim(raw.replacingOccurrences(of: #"^[-•*–\s]+"#, with: "", options: .regularExpression))
            if t.isEmpty { continue }
            let p = t.replacingOccurrences(of: #"\s+und\s+"#, with: "\u{1}", options: [.regularExpression, .caseInsensitive]).components(separatedBy: "\u{1}").filter { !$0.isEmpty }
            if let last = out.last, isAmount(t) { out[out.count - 1] = "\(t) \(last)" }
            else if p.count > 1, p.allSatisfy({ !(RecipeText.ingredient($0)?.name ?? $0).contains(" ") }) { out += p }
            else { out.append(t) }
        }
        return Array(out.map { FoodSpeech.capital(trim(String($0.prefix(80)))) }.filter { $0.contains { $0.isLetter || $0.isNumber } }.prefix(30))
    }

    /// Nur eine Menge, zum Beispiel „80 g“ oder „2“
    static func isAmount(_ t: String) -> Bool {
        guard t.range(of: #"^[0-9.,½¼¾]+\s*\p{L}*\.?$"#, options: .regularExpression) != nil else { return false }
        let u = t.filter(\.isLetter)
        return u.isEmpty || RecipeText.isUnit(u)
    }

    /// Name und Menge: „2 l Milch“ und „Milch, 2 l“ werden zu Milch und „2 l“, „Milch“ zu Milch und nichts
    static func entry(_ text: String) -> (name: String, amount: String) {
        var t = text
        if let c = text.range(of: ", ", options: .backwards), c.lowerBound > text.startIndex {
            let a = trim(String(text[c.upperBound...]))
            if isAmount(a) { t = "\(a) \(text[..<c.lowerBound])" }
        }
        guard let i = RecipeText.ingredient(t) else { return (trim(text), "") }
        return (i.name, MealPlans.amount(i.amount, i.unit))
    }

    /// Was mit dem getippten Text passiert: Doppeltes kommt nicht noch einmal dazu, eine andere Menge ersetzt die alte
    static func take(_ text: String, _ rows: [ShopRow]) -> ShopTake {
        struct Known { var id: String, stem: String, amount: String, own: Bool, done: Bool, fresh: String? }
        var out = ShopTake()
        var all: [Known] = rows.map { r in
            let e = r.own ? entry(r.name) : (name: r.name, amount: r.amount)
            return Known(id: r.id, stem: MealPlans.stem(e.name), amount: e.amount, own: r.own, done: r.done, fresh: nil)
        }
        for t in split(text) {
            let e = entry(t), stem = MealPlans.stem(e.name)
            let same = all.indices.filter { all[$0].stem == stem }, own = same.filter { all[$0].own }, live = own.first { !all[$0].done }
            if live.map({ e.amount.isEmpty || all[$0].amount == e.amount }) == true || (e.amount.isEmpty && same.contains { !all[$0].done }) {
                if !out.add.contains(t) { out.have.append(e.name) }
                continue
            }
            if live == nil, let old = own.first(where: { all[$0].done && all[$0].amount == e.amount }) { all[old].done = false; out.open.append(all[old].id); continue }
            if let live {
                let k = all.remove(at: live)
                if let f = k.fresh { out.add.removeAll { $0 == f } } else { out.drop.append(k.id) }
            }
            out.add.append(t)
            all.append(Known(id: "", stem: stem, amount: e.amount, own: true, done: false, fresh: t))
        }
        return out
    }

    // MARK: Einkaufsliste: Regale

    /// Reihenfolge wie beim Gang durch den Markt
    static let aisles = [("obst", "Obst und Gemüse"), ("brot", "Brot"), ("kuehl", "Kühlregal"), ("fleisch", "Fleisch und Fisch"), ("vorrat", "Nudeln, Reis, Vorrat"), ("gewuerz", "Öl, Gewürze, Soßen"),
                         ("tk", "Tiefkühl"), ("getr", "Getränke"), ("haus", "Haushalt und Drogerie"), ("sonst", "Sonstiges")]
    private static let house = words("klopapier toilettenpapier küchenrolle küchenpapier küchentücher haushaltsrolle taschentuch taschentücher serviette spülmittel spülmaschine spültab spülung geschirrspül waschmittel weichspüler müllbeutel müllsack müllsäcke mülltüte gefrierbeutel frischhaltefolie alufolie backpapier schwamm schwämme shampoo duschgel seife zahnpasta zahncreme zahnbürste zahnseide mundwasser deoroller deospray rasierer rasierklingen rasierschaum windel feuchttücher tampon slipeinlage wattepad wattestäbchen batterie glühbirne kerze teelicht streichhölzer putzmittel putzlappen reiniger entkalker katzenfutter hundefutter tierfutter katzenstreu pflaster sonnencreme handcreme bodylotion haargel haarspray blumenerde geschenkpapier")
    private static let houseWords = Set(words("deo binden damenbinden watte tempos zewa kaffeefilter"))
    private static let drinks = Set(words("wasser sprudel selters mineralwasser saft limo limonade cola fanta sprite spezi bier biere radler wein weine sekt prosecco champagner schorle tee kaffee espresso cappuccino smoothie smoothies eistee kakaogetränk energydrink tonic ale rum gin wodka whisky likör säfte getränke teebeutel kaffeebohnen kaffeepulver kaffeepads kaffeekapseln"))
    private static let drinkEnds = words("wasser saft säfte schorle limonade limo cola bier wein sekt tee kaffee nektar drink drinks smoothie likör espresso")
    /// Enden so, stehen aber nicht bei den Getränken
    private static let noDrink = Set(words("zitronensaft limettensaft rosenwasser schwein kochwein kokoswasser"))
    /// Hier führt das Regal der Zutat in die Irre: „Weintrauben“ sind kein Wein, „Fischstäbchen“ liegen im Tiefkühler
    private static let first = [("obst", "weintraube"), ("tk", "fischstäbchen tiefkühl tk-"), ("vorrat", "chips kartoffelpüree marmelade konfitüre"), ("fleisch", "schwein")].map { ($0.0, words($0.1)) }
    /// Was in den Zutaten-Regalen fehlt, weil es kaum in Rezepten steht: Wortanfänge
    private static let more = [
        ("tk", "eiscreme speiseeis vanilleeis schokoeis pommes pizza"),
        ("vorrat", "keks cornflakes nutella gummibär bonbon kaugummi zwieback cracker popcorn salzstangen süßigkeit dose puddingpulver"),
        ("obst", "birne traube kiwi mango ananas melone wassermelone pfirsich nektarine aprikose pflaume kirsche mandarine clementine radieschen fenchel rote gemüse obst kresse rosenkohl mangold rettich feige granatapfel papaya"),
        ("kuehl", "pudding hummus aufstrich margarine"),
        ("fleisch", "aufschnitt frikadelle bratwürst mett steak schnitzel"),
        ("brot", "croissant kuchen brezel laugen semmel"),
    ].map { ($0.0, words($0.1)) }
    private static let letters = Set("abcdefghijklmnopqrstuvwxyzäöüßéè")

    /// Regal zum Anzeigen. `cat` ist das Regal der Zutat, wie es Plan, Rezepte und die Familienliste kennen.
    static func aisle(_ name: String, _ cat: String) -> String {
        let n = name.lowercased()
        func parts(_ s: String) -> [String] { s.split { !letters.contains($0) }.map(String.init) }
        let w = parts(n), cut = n.range(of: #"\s(?:in|im|mit|aus|ohne|zum|zur|für|von|vom)\s"#, options: .regularExpression)
        let head = parts(String(n[..<(cut?.lowerBound ?? n.endIndex)]))
        if house.contains(where: { n.contains($0) }) || w.contains(where: { houseWords.contains($0) }) { return "haus" }
        if head.contains(where: { x in !noDrink.contains(x) && (drinks.contains(x) || drinkEnds.contains { x.hasSuffix($0) }) }) { return "getr" }
        if let f = first.first(where: { $0.1.contains { n.contains($0) } }) { return f.0 }
        if cat != "sonst", aisles.contains(where: { $0.0 == cat }) { return cat }
        if w.contains("eis") { return "tk" }
        return more.first { $0.1.contains { p in w.contains { $0.hasPrefix(p) } } }?.0 ?? "sonst"
    }

    /// In Regale sortiert, leere fallen weg
    static func shelves(_ rows: [ShopRow]) -> [(title: String, rows: [ShopRow])] {
        let l = rows.map { r -> (row: ShopRow, aisle: String, key: String) in
            let n = r.amount.isEmpty ? entry(r.name).name : r.name
            return (r, aisle(n, r.cat), n.abcKey)
        }
        return aisles.compactMap { id, title in
            let g = l.filter { $0.aisle == id }.sorted { ($0.key, $0.row.id) < ($1.key, $1.row.id) }.map(\.row)
            return g.isEmpty ? nil : (title, g)
        }
    }

    // MARK: Kaufst du oft

    /// `names`: was gerade von Hand auf die Liste kam
    static func bought(_ often: [OftenBought], _ names: [String], _ now: Date) -> [OftenBought] {
        var l = often
        for t in names {
            let name = entry(t).name, k = MealPlans.stem(name)
            if let i = l.firstIndex(where: { MealPlans.stem($0.name) == k }) { l[i].n += 1; l[i].last = now } else { l.append(OftenBought(name: name, n: 1, last: now)) }
        }
        return l.count > 200 ? Array(l.sorted { $0.last > $1.last }.prefix(200)) : l
    }

    /// Doch nicht gebraucht, zum Beispiel vertippt: zählt nicht
    static func unbought(_ often: [OftenBought], _ text: String) -> [OftenBought] {
        let k = MealPlans.stem(entry(text).name)
        return often.map { var x = $0; if MealPlans.stem(x.name) == k { x.n -= 1 }; return x }.filter { $0.n > 0 }
    }

    /// Mindestens zweimal gekauft, in den letzten vier Monaten, steht nicht auf der Liste und ist nicht mehr im Vorrat
    static func suggest(_ often: [OftenBought], onList: [String], atHome: [String], now: Date, max: Int = 8) -> [String] {
        let no = Set((onList + atHome).map { MealPlans.stem(entry($0).name) })
        let l = often.filter { $0.n >= 2 && now.timeIntervalSince($0.last) < 120 * day && !no.contains(MealPlans.stem($0.name)) }
        return l.enumerated().sorted { a, b in
            a.element.n != b.element.n ? a.element.n > b.element.n : a.element.last != b.element.last ? a.element.last > b.element.last : a.offset < b.offset
        }.prefix(max).map(\.element.name)
    }

    // MARK: Essen: eine Suche für alles

    private static func flat(_ s: String) -> String { FoodSpeech.fold(s).filter { $0.isLetter || $0.isNumber } }

    /// Wie gut ein Name passt: 0 fängt so an, 1 ein Wort fängt so an, 2 steckt drin, 9 gar nicht
    private static func rank(_ name: String, _ q: String) -> Int {
        let f = flat(name)
        if f.hasPrefix(q) { return 0 }
        if FoodSpeech.fold(name).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(q) }) { return 1 }
        return q.count > 2 && f.contains(q) ? 2 : 9
    }

    /// Barcode, wenn nur Ziffern dastehen: 8 bis 14 Stück, sonst leer
    static func code(_ q: String) -> String {
        let c = q.filter { !$0.isWhitespace && $0 != "-" }
        return (8...14).contains(c.count) && c.allSatisfy { $0 >= "0" && $0 <= "9" } ? c : ""
    }

    /// Treffer beim Tippen: erst was man schon gegessen hat, dann die Liste, das genaue Wort zuerst.
    /// Steht nichts davon da, aber der Text nennt ein Lebensmittel mit Menge („zwei Eier“), kommt das.
    static func search(_ text: String, own: [OwnFood], _ fs: FoodSpeech, max: Int = 12) -> FoodHits {
        let q = flat(text)
        guard q.count >= 2, code(text).isEmpty else { return FoodHits() }
        var known: [(food: OwnFood, rank: Int, at: Int)] = []
        for (i, f) in own.enumerated() { let r = rank(f.name, q); if r < 9 { known.append((f, r, i)) } }
        known.sort { a, b in a.rank != b.rank ? a.rank < b.rank : a.at < b.at }
        let mine: [SpokenItem] = known.prefix(5).map { item($0.food, fs) }
        let have = Set(mine.map { FoodSpeech.key($0.name) }), exact = fs.exact(text)
        var list = fs.find(text, max: max).filter { $0 !== exact }
        if let exact { list.insert(exact, at: 0) }
        var rows: [(item: SpokenItem, own: Bool)] = mine.map { ($0, true) }
        for f in list where !have.contains(FoodSpeech.key(f.name)) { rows.append((slice(fs.item(f)), false)) }
        rows = Array(rows.prefix(max))
        let said = fs.parse(text).items
        if said.count > 1 { return FoodHits(rows: rows, sentence: true) }
        return FoodHits(rows: rows.isEmpty ? said.map { (item: $0, own: false) } : rows)
    }

    /// Von Brot isst man Scheiben, keine Stücke
    static func slice(_ x: SpokenItem) -> SpokenItem {
        let n = FoodSpeech.fold(FoodSpeech.plain(x.name))
        guard x.unit == "st", n.hasSuffix("brot") || n.hasSuffix("toast"), !n.hasSuffix("fladenbrot"), !n.hasSuffix("franzbrot") else { return x }
        var y = x; y.unit = "sc"
        return y
    }

    /// Schon Gegessenes mit der letzten Menge; steht es in der Liste, kennt die App auch Stück und Scheibe
    static func item(_ f: OwnFood, _ fs: FoodSpeech?) -> SpokenItem {
        let k = FoodSpeech.key(f.name), listed = fs?.foods.first { FoodSpeech.key($0.name) == k }
        let i = listed.flatMap { fs?.item($0) }
        var x = SpokenItem(name: f.name, grams: f.grams, kcal100: f.kcal, protein100: f.protein, carbs100: f.carbs, fat100: f.fat, barcode: f.barcode)
        x.drink = i?.drink ?? false; x.step = f.step > 0 ? f.step : i?.step ?? 0; x.unit = f.unit.isEmpty ? i?.unit ?? "" : f.unit
        x.more = f.filled(listed).more
        return slice(x)
    }

    // MARK: Essen: übliche Mengen

    /// Vorschläge zum Antippen: Text und Menge, höchstens vier. Stück und Scheibe aus der Liste, sonst Portion und Packung vom Produkt, sonst glatte Mengen ohne Text
    static func portions(_ f: SpokenItem) -> [(text: String, grams: Double)] {
        var out: [(text: String, grams: Double)] = []
        func put(_ t: String, _ x: Double) { let v = FoodSpeech.round(x); if v > 0, v < 5000, out.count < 4, !out.contains(where: { $0.grams == v }) { out.append((t, v)) } }
        if f.step > 0, !f.unit.isEmpty {
            let counts: [Double] = f.step < 100 ? [1, 2, 3, 4] : [0.5, 1, 2, 3]
            for n in counts { put((n == 0.5 ? "½" : "\(Int(n))") + " " + FoodSpeech.unitName(f.unit, n), f.step * n) }
        } else if f.step > 0 { put("", f.step); put("", f.step * 2) }
        if f.serving > 0 { put("1 Portion", f.serving); put("2 Portionen", f.serving * 2) }
        if f.pack > f.serving, f.pack <= 1500 { put("Ganze Packung", f.pack); put("Halbe Packung", f.pack / 2) }
        let plain: [Double] = f.drink ? [200, 250, 330, 500] : [50, 100, 150, 250]
        for v in plain { put("", v) }
        return out
    }

    /// Portion und Packung von Open Food Facts, in Gramm oder Milliliter; Unsinn zählt als unbekannt
    static func size(_ v: Double, _ min: Double, _ max: Double) -> Double { v >= min && v <= max ? v : 0 }

    // MARK: Essen: wie beim letzten Mal

    /// Der letzte Tag vor `day` mit dieser Mahlzeit, höchstens eine Woche her
    static func lastMeal(_ foods: [FoodEntry], _ meal: FoodEntry.Meal, before day: Date) -> (day: Date, items: [FoodEntry])? {
        let cal = Calendar.current, start = cal.startOfDay(for: day)
        guard let week = cal.date(byAdding: .day, value: -7, to: start) else { return nil }
        let l = foods.filter { $0.meal == meal && $0.date >= week && $0.date < start }
        guard let last = l.map(\.date).max() else { return nil }
        let d = cal.startOfDay(for: last)
        return (d, l.filter { $0.date >= d })
    }

    /// „Wie gestern“ oder „Wie Freitag“
    static func like(_ d: Date) -> String {
        if Calendar.current.isDateInYesterday(d) { return "Wie gestern" }
        let f = DateFormatter(); f.locale = Locale(identifier: "de_DE"); f.dateFormat = "EEEE"
        return "Wie \(f.string(from: d))"
    }

    /// Trinkmengen, für die es schon einen Knopf gibt
    static let glasses: [Double] = [150, 250, 330, 500]
    /// Eigene Trinkmenge vom letzten Mal, die nicht schon als Knopf da ist; 0 = keine
    static func ownWater(_ water: [Sample], now: Date) -> Double {
        water.filter { now.timeIntervalSince($0.t) < 30 * day && !glasses.contains($0.v) && $0.v >= 50 && $0.v <= 2000 }.max { $0.t < $1.t }?.v ?? 0
    }

    // MARK: Rezepte

    /// Grob in Gramm, damit eine Portion ein glaubhaftes Gewicht hat
    private static let weights: [String: Double] = ["g": 1, "ml": 1, "Stück": 80, "Dose": 300, "Packung": 250, "Becher": 200, "Glas": 200, "Tasse": 150, "Bund": 30, "Scheibe": 30, "EL": 12, "TL": 4, "Zehe": 3]
    /// Gramm einer Portion: aus dem Rezept oder aus den Zutaten geschätzt, auf Zehner, zwischen 150 und 800
    static func portionGrams(_ r: Recipe) -> Double {
        if let g = r.grams, g > 0 { return g }
        let all = r.ingredients.reduce(0) { $0 + $1.amount * (weights[$1.unit] ?? 0) }
        return min(800, max(150, (all / Double(max(1, r.people)) / 10).rounded() * 10))
    }
    /// Eine Portion als Eintrag fürs Tagebuch
    static func portion(_ r: Recipe) -> SpokenItem {
        let g = portionGrams(r), f = 100 / g
        var x = SpokenItem(name: r.title, grams: g, kcal100: r.kcal * f, protein100: (r.protein ?? 0) * f, carbs100: (r.carbs ?? 0) * f, fat100: (r.fat ?? 0) * f)
        x.step = g; x.unit = "po"; x.more = r.more.times(f)
        return x
    }
}
