import Foundation

// Rezepte mit Einkaufsliste (Android: fitness/Recipes.kt). Die Regeln zum Lesen der Zutaten müssen auf beiden gleich bleiben.

/// Zutaten gelten für `people` Personen, gekocht wird für `serves`. Mit `onList` stehen sie auf der Einkaufsliste.
struct Recipe: Codable, Equatable, Identifiable {
    var id = UUID()
    var title: String
    var people: Int
    var ingredients: [Ingredient]
    var steps = ""
    var minutes = 0
    /// Je Person, 0 = unbekannt
    var kcal = 0.0
    /// Nährwerte und Gewicht einer Portion, nil = unbekannt. Ältere gespeicherte Rezepte kennen das noch nicht.
    var protein: Double?, carbs: Double?, fat: Double?, grams: Double?
    var fiber: Double?, sugar: Double?, salt: Double?
    /// Von dieser Internetseite übernommen
    var source: String?
    var serves: Int
    var onList = true

    init(title: String, people: Int, ingredients: [Ingredient], steps: String = "", minutes: Int = 0, kcal: Double = 0, serves: Int? = nil, onList: Bool = true) {
        self.title = title; self.people = people; self.ingredients = ingredients; self.steps = steps
        self.minutes = minutes; self.kcal = kcal; self.serves = serves ?? people; self.onList = onList
    }

    /// Aus einem Gericht der KI, mit Nährwerten und Gewicht einer Portion
    init(_ m: PlanMeal, people: Int, onList: Bool) {
        self.init(title: m.title, people: people, ingredients: m.ingredients, steps: m.steps, minutes: m.minutes, kcal: m.kcal, onList: onList)
        protein = m.protein; carbs = m.carbs; fat = m.fat; grams = m.grams
    }

    var more: Nutrients {
        get { Nutrients(fiber: fiber, sugar: sugar, salt: salt) }
        set { fiber = newValue.fiber; sugar = newValue.sugar; salt = newValue.salt }
    }

    /// Zutaten umgerechnet auf die gewählte Personenzahl
    var scaled: [Ingredient] {
        serves == people ? ingredients : ingredients.map { var i = $0; i.amount = i.amount * Double(serves) / Double(max(1, people)); return i }
    }
}

enum RecipeText {
    private static let units = [
        "g": "g", "gr": "g", "gramm": "g", "kg": "kg", "kilo": "kg", "ml": "ml", "cl": "cl", "l": "l", "liter": "l",
        "el": "EL", "esslöffel": "EL", "tl": "TL", "teelöffel": "TL", "stück": "Stück", "stk": "Stück", "st": "Stück",
        "prise": "Prise", "prisen": "Prise", "dose": "Dose", "dosen": "Dose", "bund": "Bund", "packung": "Packung", "packungen": "Packung",
        "pck": "Packung", "pkg": "Packung", "päckchen": "Packung", "zehe": "Zehe", "zehen": "Zehe", "scheibe": "Scheibe", "scheiben": "Scheibe",
        "becher": "Becher", "glas": "Glas", "gläser": "Glas", "tasse": "Tasse", "tassen": "Tasse",
    ]
    static func isUnit(_ w: String) -> Bool { units[w.lowercased()] != nil }
    private static let plural = ["Prise": "Prisen", "Dose": "Dosen", "Packung": "Packungen", "Zehe": "Zehen", "Scheibe": "Scheiben", "Glas": "Gläser", "Tasse": "Tassen"]
    /// Was man nur ganz kaufen kann
    static let whole: Set<String> = ["Stück", "Dose", "Bund", "Packung", "Zehe", "Scheibe", "Becher", "Glas"]
    static func unit(_ u: String, _ v: Double) -> String { v > 1 ? plural[u] ?? u : u }

    private static let halves: [Character: Double] = ["½": 0.5, "¼": 0.25, "¾": 0.75, "⅓": 1.0 / 3, "⅔": 2.0 / 3, "⅛": 0.125]
    private static let line = try! NSRegularExpression(
        pattern: #"^(?:ca\.?\s*)?(\d+\s+\d/\d|\d+/\d+|\d*\s*[½¼¾⅓⅔⅛]|\d+(?:[.,]\d+)?)(?:\s*[-–]\s*\d+(?:[.,]\d+)?)?\s*(.*)$"#, options: .caseInsensitive)

    private static func number(_ s: String) -> Double {
        let t = s.trimmingCharacters(in: .whitespaces)
        func d(_ x: String) -> Double { Double(x.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        if let c = t.last, let h = halves[c] { return h + d(t.dropLast().trimmingCharacters(in: .whitespaces)) }
        if t.contains("/") {
            let p = t.split(whereSeparator: \.isWhitespace).map(String.init), f = p.last!.split(separator: "/").map { d(String($0)) }
            return (p.count > 1 ? d(p[0]) : 0) + (f.count == 2 && f[1] > 0 ? f[0] / f[1] : 0)
        }
        return d(t)
    }

    /// „200 g Reis“, „2 Eier“, „1 ½ TL Salz“, „½ Bund Petersilie“ oder nur „Salz“ (Menge 0 = ohne Angabe)
    static func ingredient(_ text: String) -> Ingredient? {
        let bullets: Set<Character> = ["-", "•", "*", "–", " "]
        let t = String(text.trimmingCharacters(in: .whitespacesAndNewlines).drop { bullets.contains($0) })
        guard t.contains(where: \.isLetter) else { return nil }
        var amount = 0.0, unit = "Stück", name = t
        if let m = line.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), let a = Range(m.range(at: 1), in: t), let b = Range(m.range(at: 2), in: t) {
            amount = number(String(t[a])); name = t[b].trimmingCharacters(in: .whitespaces)
            if let gap = name.firstIndex(of: " "), let u = units[name[..<gap].lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))] {
                unit = u; name = name[gap...].trimmingCharacters(in: .whitespaces)
            }
            switch unit {
            case "kg": amount *= 1000; unit = "g"
            case "l": amount *= 1000; unit = "ml"
            case "cl": amount *= 10; unit = "ml"
            default: break
            }
        }
        name = String(name.prefix(60)).trimmingCharacters(in: .whitespaces)
        while let c = name.last, c == "," || c == "." { name.removeLast() }
        guard name.contains(where: \.isLetter) else { return nil }
        return Ingredient(name: name.prefix(1).uppercased() + name.dropFirst(), amount: min(amount, 100_000), unit: unit, cat: shelf(name))
    }

    /// Eine Zutat je Zeile. Steht alles in einer Zeile, trennen Kommas.
    static func ingredients(_ text: String) -> [Ingredient] {
        var lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        // Komma nur mit Leerzeichen dahinter, sonst zerfällt „0,5 l Milch“
        if lines.count == 1 { lines = lines[0].replacingOccurrences(of: #",\s+|;"#, with: "\n", options: .regularExpression).components(separatedBy: "\n") }
        return Array(lines.compactMap(ingredient).prefix(40))
    }

    // Reihenfolge zählt: „Tomatenmark“ ist Vorrat, „Tomaten“ sind Gemüse
    private static let shelves: [(String, [String])] = [
        ("tk", "tiefkühl tk- blätterteig"),
        ("vorrat", "backpulver vanillezucker kokosmilch passierte gehackte tomatenmark lasagneplatten nudel spaghetti penne pasta reis mehl zucker linsen bohnen kichererbsen haferflocken nüsse walnuss mandel honig schokolade kakao speisestärke couscous bulgur quinoa mais thunfisch erdnuss müsli wein"),
        ("gewuerz", "pulver gewürz brühe öl essig senf ketchup salz pfeffer zimt curry kümmel oregano muskat sojasauce sojasoße chili lorbeer"),
        ("brot", "brot brötchen toast baguette wrap tortilla"),
        ("fleisch", "fleisch hähnchen huhn pute hack rind schwein speck schinken wurst würst salami lachs fisch garnele kabeljau"),
        ("kuehl", "milch sahne käse butter joghurt quark ei eier mozzarella parmesan schmand crème creme feta tofu hefe pizzateig skyr"),
        ("obst", "tomate paprika zwiebel knoblauch gurke karotte möhre kartoffel brokkoli spinat salat zucchini aubergine pilz champignon apfel äpfel banane zitrone limette beere orange lauch sellerie ingwer petersilie basilikum schnittlauch koriander kürbis kohl avocado dill rucola minze rosmarin thymian"),
    ].map { ($0.0, $0.1.components(separatedBy: " ")) }

    static func shelf(_ name: String) -> String {
        let n = name.lowercased(), words = n.split { !($0.isLetter || $0 == "-") }.map(String.init)
        func hit(_ w: String) -> Bool {
            if w.count <= 2 { return words.contains { $0 == w || (w == "öl" && $0.hasSuffix(w)) } }
            if w.count <= 4 { return words.contains { $0.hasPrefix(w) || $0.hasSuffix(w) } }
            return n.contains(w)
        }
        return shelves.first { $0.1.contains(where: hit) }?.0 ?? "sonst"
    }
}
