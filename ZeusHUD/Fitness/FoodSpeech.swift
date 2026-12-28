import Foundation

// Macht aus einem gesprochenen Satz Einträge: „zwei Brötchen mit Käse und ein Kaffee“.
// Alles passiert auf dem iPhone, ohne Server und ohne KI. Lebensmittel und Portionen stehen in Resources/lebensmittel.json
// (erzeugt mit essen-sprache/werkzeug/bauen.py). Die Regeln müssen auf iPhone, Android (fitness/FoodSpeech.kt) und
// Web (app/js/food-speech.js) gleich bleiben, gemeinsame Testfälle: tests/essen-sprache/testfaelle.json.

/// Ein Lebensmittel aus der Liste. Werte pro 100 g, `portion` in Gramm
final class SpokenFood: Decodable {
    let name: String, words: [String], kcal: Double, protein: Double, carbs: Double, fat: Double, portion: Double
    /// Wortenden, an denen man es erkennt: Erdbeerkuchen ist ein Kuchen
    let ends: [String]
    /// Trägt Belag (Brot), ist ein Getränk, bekommt Milch und Zucker (Kaffee), zählt zur Trinkmenge
    let carries: Bool, drink: Bool, hot: Bool, water: Bool
    private let nums: [String: Double]

    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        let own = try c.decode(String.self)
        name = own
        words = try c.decode(String.self).split(separator: ",").map(String.init)
        kcal = try c.decode(Double.self); protein = try c.decode(Double.self); carbs = try c.decode(Double.self); fat = try c.decode(Double.self)
        portion = try c.decode(Double.self)
        let list = try c.decode(String.self).split(separator: " ").map(String.init)
        var n: [String: Double] = [:]
        for t in list {
            let k = t.prefix { $0 >= "a" && $0 <= "z" }
            if !k.isEmpty, let v = Double(t.dropFirst(k.count)) { n[String(k)] = v }
        }
        nums = n
        // Ballaststoffe, Zucker und Salz stehen am Ende der Zeile
        func last() -> Double? { c.isAtEnd ? nil : (try? c.decodeIfPresent(Double.self)) ?? nil }
        more = Nutrients(fiber: last(), sugar: last(), salt: last())
        ends = list.filter { $0.hasPrefix("X") }.map { $0.count > 1 ? String($0.dropFirst()) : own }
        carries = list.contains("B"); drink = list.contains("G"); hot = list.contains("H"); water = list.contains("W")
    }
    let more: Nutrients
    func n(_ k: String) -> Double? { nums[k] }
    /// Ein Stück davon; ohne Angabe eine Portion
    var piece: Double { n("st") ?? portion }
}

/// Schon einmal gegessen: So ein Eintrag geht vor, mit seinen Nährwerten und der letzten Menge.
/// `step` und `unit` wie bei SpokenItem, wenn bekannt.
struct OwnFood {
    var name: String; var grams: Double; var kcal: Double; var protein: Double; var carbs: Double; var fat: Double; var barcode: String?
    var step: Double = 0; var unit = ""
    var more = Nutrients()

    /// Älteren Einträgen aus der Liste fehlen Ballaststoffe, Zucker und Salz. Stimmen Name und Kalorien noch, gelten die Werte der Liste.
    func filled(_ f: SpokenFood?) -> OwnFood {
        guard let f, more.none, f.name == name, f.kcal == kcal else { return self }
        var x = self; x.more = f.more
        return x
    }
}

/// Ein verstandener Eintrag, noch nicht gespeichert
struct SpokenItem: Identifiable, Equatable {
    var id = UUID()
    var name: String
    var grams: Double
    var kcal100: Double
    var protein100: Double
    var carbs100: Double
    var fat100: Double
    var barcode: String?
    var drink = false
    /// Wasser zählt zur Trinkmenge, nicht zum Essen
    var water = false
    /// Gramm je Stück, Scheibe, Tasse …; 0 = nur nach Gewicht
    var step: Double = 0
    /// Schlüssel der Einheit („st“, „sc“, „ta“ …)
    var unit = ""
    /// Kein genauer Treffer: gerechnet wie …
    var likeName = ""
    /// So wurde es gesagt, wenn ein Teil davon nicht berücksichtigt ist
    var heard = ""
    /// Portion und Packung von Open Food Facts; 0 = unbekannt
    var serving: Double = 0, pack: Double = 0
    /// Nur wenn im Satz genannt
    var meal: FoodEntry.Meal?
    /// Tage zurück: gestern = 1; nil = nicht genannt
    var daysAgo: Int?
    var more = Nutrients()
    var kcal: Double { kcal100 * grams / 100 }
    var count: Double { step > 0 ? grams / step : 0 }
}

/// Was gesagt, aber nicht gefunden wurde. `grams` ist die genannte Menge oder 0.
struct UnknownFood: Identifiable, Equatable {
    var id = UUID()
    var name: String
    var grams: Double = 0
    var count: Double = 0
    var meal: FoodEntry.Meal?
    var daysAgo: Int?
}

struct SpokenMeal {
    var items: [SpokenItem]
    var unknown: [UnknownFood]
    var empty: Bool { items.isEmpty && unknown.isEmpty }
}

final class FoodSpeech {
    let foods: [SpokenFood]
    private var index: [String: SpokenFood] = [:]
    private var endings: [(end: String, food: SpokenFood)] = []
    private var mine: [String: OwnFood] = [:]

    init(json: Data, own: [OwnFood] = []) {
        foods = (try? JSONDecoder().decode([SpokenFood].self, from: json)) ?? []
        for f in foods { for w in [f.name] + f.words { let k = Self.key(w); if index[k] == nil { index[k] = f } } }
        let all = foods.flatMap { f in f.ends.map { (end: Self.key($0), food: f) } }
        endings = all.enumerated().sorted { $0.element.end.count != $1.element.end.count ? $0.element.end.count > $1.element.end.count : $0.offset < $1.offset }.map { $0.element }
        for x in own {
            let o = x.filled(index[Self.key(x.name)])
            for n in [o.name, o.name.components(separatedBy: " · ")[0]] {
                let k = Self.key(n.replacingOccurrences(of: "[0-9.,]+\\s*%", with: " ", options: .regularExpression))
                if k.count > 2, mine[k] == nil { mine[k] = o }
            }
        }
    }

    /// Das Lebensmittel, das genau so heißt, auch in der Mehrzahl
    func exact(_ text: String) -> SpokenFood? { index[Self.key(text)] }

    /// Suche in der Liste, für „anderes Lebensmittel“
    func find(_ text: String, max: Int = 12) -> [SpokenFood] {
        let q = Self.letters(text)
        guard q.count >= 2 else { return [] }
        func rank(_ f: SpokenFood) -> Int {
            let w = ([f.name] + f.words).map(Self.letters)
            if w[0].hasPrefix(q) { return 0 }
            if w.contains(where: { $0.hasPrefix(q) }) { return 1 }
            return q.count > 2 && w.contains(where: { $0.contains(q) }) ? 2 : 9
        }
        let ranked = foods.enumerated().map { (at: $0.offset, food: $0.element, rank: rank($0.element)) }.filter { $0.rank < 9 }
        return ranked.sorted { $0.rank != $1.rank ? $0.rank < $1.rank : $0.at < $1.at }.prefix(max).map { $0.food }
    }

    /// Ein Lebensmittel aus der Liste mit seiner üblichen Portion
    func item(_ f: SpokenFood) -> SpokenItem {
        var i = resolve(f, nil, Amount(), many: false, add: "", heads: 1)
        i.name = f.name
        return i
    }

    /// Die Spracherkennung liefert oft mehrere Fassungen: Es gilt die, in der am meisten verstanden wird.
    func best(_ texts: [String]) -> (text: String, meal: SpokenMeal)? {
        var out: (text: String, meal: SpokenMeal, score: Int)?
        for t in texts where !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let m = parse(t), s = score(m)
            if out == nil || s > out!.score { out = (t, m, s) }
        }
        return out.map { ($0.text, $0.meal) }
    }
    private func score(_ r: SpokenMeal) -> Int {
        r.items.count - 5 * r.unknown.count - 3 * r.items.filter { !$0.likeName.isEmpty || !$0.heard.isEmpty }.count
    }

    // MARK: - Der Satz
    private struct Token { var raw: String; var t: String; var num: Double? = nil; var sep = false }

    /// Menge, die vor einem Lebensmittel gesammelt wird
    private struct Amount {
        var num: Double?
        var times = 1.0
        var part = 1.0
        var unit = ""
        var size = 0
        var vague = 1.0
        var each = false
        var pair = false
        var given: Bool { num != nil || !unit.isEmpty || times != 1 }
        var blank: Bool { !given && part == 1 && size == 0 && vague == 1 }
        var heads: Double { times * (num ?? 1) }
    }

    /// Gerade verstandener Eintrag samt dem, was für „mit …“ danach wichtig ist
    private final class Hit {
        var item: SpokenItem
        let food: SpokenFood?
        let topping: Bool, counted: Bool, weighed: Bool, sized: Bool, segment: Int
        init(_ item: SpokenItem, _ food: SpokenFood?, topping: Bool, counted: Bool, weighed: Bool, sized: Bool, segment: Int) {
            self.item = item; self.food = food; self.topping = topping; self.counted = counted; self.weighed = weighed; self.sized = sized; self.segment = segment
        }
    }

    /// „zum Frühstück“ oder „gestern“: Wer damit anfängt, nennt es immer zuerst („Frühstück Müsli Mittagessen Schnitzel“).
    /// Sonst gilt es für das, was davor steht („zwei Brötchen zum Frühstück und einen Salat zum Mittagessen“).
    private struct Mark<T> {
        let put: (inout SpokenItem, T) -> Void
        var now: T?
        private var from = 0
        private var late: T?
        init(_ put: @escaping (inout SpokenItem, T) -> Void) { self.put = put }
        mutating func set(_ v: T, _ hits: [Hit], fresh: Bool) {
            if hits.isEmpty || now != nil || fresh && late != nil { now = v; from = hits.count; return }
            for h in hits[from...] { put(&h.item, v) }
            late = v; from = hits.count
        }
        /// Was nach dem letzten nachgestellten „zum Frühstück“ noch kam, gehört dazu
        func finish(_ hits: [Hit]) {
            guard let v = late, now == nil else { return }
            for h in hits[from...] { put(&h.item, v) }
        }
    }

    func parse(_ text: String) -> SpokenMeal {
        let tk = tokens(text)
        let cased = text.trimmingCharacters(in: .whitespacesAndNewlines).dropFirst().contains { $0.isUppercase }
        var hits: [Hit] = [], unknown: [UnknownFood] = []
        var a = Amount()
        var head: Hit?, heads = 1.0
        var with = false, joined = false, without = false
        var segment = 0
        var odd: [String] = []     // Wörter ohne Treffer im laufenden Abschnitt
        var meal = Mark<FoodEntry.Meal> { $0.meal = $1 }, ago = Mark<Int> { $0.daysAgo = $1 }
        // „Haferflocken 50 Gramm Milch 200 Milliliter“: Mengen stehen immer dahinter
        var behind = false
        if tk.count > 2, Self.units[tk[tk.count - 1].t]?.key == "g", tk[tk.count - 2].num != nil {
            let first = tk.indices.first { tk[$0].num != nil || match(tk, $0) != nil }
            behind = first == nil || tk[first!].num == nil
        }

        func cut() {
            // Groß geschrieben sind es Namen, klein nur Füllwörter
            let names = cased ? odd.filter { $0.first?.isUppercase == true } : odd
            if !names.isEmpty, hits.last?.segment != segment {
                let weighed = a.unit == "g"
                unknown.append(UnknownFood(name: Self.capital(names.joined(separator: " ")), grams: weighed ? a.heads * a.part : 0,
                                           count: weighed ? 0 : a.num.map { $0 * a.times } ?? 0, meal: meal.now, daysAgo: ago.now))
            }
            if !names.isEmpty { a = Amount() }
            odd = []; segment += 1
        }

        var i = 0
        while i < tk.count {
            let x = tk[i], next: Token? = i + 1 < tk.count ? tk[i + 1] : nil
            if x.sep {
                if late(hits, a, segment) { a = Amount() }
                cut(); joined = true
                if x.t == "." { with = false; without = false }
                i += 1; continue
            }
            let m = mealWord(tk, i), d = Self.days[x.t]
            if m != nil || d != nil {
                // „Müsli zum Frühstück, mittags Schnitzel“: Steht nach dem Komma eine neue Mahlzeit und dahinter Essen, gilt sie dafür
                var food = false, j = i + 1
                while j < tk.count, !tk[j].sep, !food { food = match(tk, j) != nil; j += 1 }
                let fresh = hits.last?.segment != segment && food
                if let m { meal.set(m, hits, fresh: fresh) } else if let d { ago.set(d, hits, fresh: fresh) }
                // „gestern Abend“ steht zusammen: der zweite Teil gilt für dasselbe
                if next == nil || next!.sep || mealWord(tk, i + 1) == nil && Self.days[next!.t] == nil { cut(); with = false; without = false }
                i += 1; continue
            }
            // „200 Gramm Nudeln mit Pesto“, „drei Kartoffeln mit Quark“: Die Menge gilt nur für das erste
            let alone = a.num != nil && (a.unit == "g" || a.heads > 1 && index[Self.stem(x.t)]?.n("st") != nil)
            let asUnit = Self.units[x.t]
            if let hit = match(tk, i, noWith: alone), !(asUnit != nil && hit.size == 1 && unitHere(tk, i)) {
                let food = hit.food, own = hit.own
                if without, !(joined && (a.given || food?.n("b") == nil && food?.n("k") == nil)) {
                    a = Amount(); joined = false; odd = []; segment += 1; i += hit.size; continue   // „ohne Zucker und Milch“
                }
                without = false
                // „Rührei aus drei Eiern“ ist kein zweiter Eintrag, sagt aber, wie viel es ist
                if prev(tk, i - 1) == "aus" && a.num != nil || prev(tk, i) == "aus" {
                    if let last = hits.last, last.segment == segment {
                        if a.given {
                            let r = resolve(food, own, a, many: hit.many, add: "", heads: 1)
                            last.item.grams = r.grams; last.item.step = r.step; last.item.unit = r.unit
                        }
                        a = Amount(); i += hit.size; continue
                    }
                }
                // „mit …“: Belag und Zucker gelten je Brötchen und je Tasse, eine Beilage gibt es einmal
                var add = ""
                if with, let h = head {
                    let kind = h.food?.carries == true ? "b" : h.food?.hot == true ? "k" : ""
                    let fits = kind.isEmpty || food?.n(kind) != nil
                    if joined && (!fits || a.given) { with = false } else if fits { add = kind }
                }
                let spoken = tk[i..<(i + hit.size)].map { $0.raw }.joined(separator: " ")
                let said = cased ? odd.filter { $0.first?.isUppercase == true || $0.first?.isNumber == true } : odd
                var item = resolve(food, own, a, many: hit.many, add: add, heads: heads)
                item.name = own?.name ?? display(food!, spoken, hit)
                item.likeName = hit.guess ? Self.plain(food!.name) : ""
                item.heard = said.isEmpty ? "" : (odd + [spoken]).joined(separator: " ")
                item.meal = meal.now; item.daysAgo = ago.now
                odd = []
                if segment == hits.last?.segment { segment += 1 }   // „Banane Apfel“ ohne „und“
                let new = Hit(item, food, topping: !add.isEmpty, counted: a.given, weighed: !a.unit.isEmpty || hit.bread, sized: a.size != 0, segment: segment)
                hits.append(new)
                if add.isEmpty { head = new; heads = self.heads(a) }
                for t in hit.tops {
                    var top = resolve(t, nil, Amount(), many: false, add: "b", heads: heads)
                    top.name = Self.plain(t.name); top.meal = meal.now; top.daysAgo = ago.now
                    hits.append(Hit(top, t, topping: true, counted: true, weighed: true, sized: false, segment: segment))
                }
                a = Amount(); joined = false; i += hit.size; continue
            }
            if let n = x.num { a = number(a, n, tk, i) }
            else if x.t == "mit" {
                if late(hits, a, segment) { a = Amount() }
                if head != nil, a.num != nil { heads = self.heads(a); a = Amount() }      // „zwei Brötchen, eins mit Käse, das andere mit Marmelade“
                cut(); with = head != nil; joined = false; without = false
            }
            else if Self.other.contains(x.t), next?.t == "mit" { a.num = 1 }
            else if Self.withoutWords.contains(x.t) { without = true; joined = false; a = Amount() }
            else if Self.eachWords.contains(x.t) { a.each = true }
            else if x.t == "mal" || x.t == "x" { a.times *= a.num ?? 1; a.num = nil }
            else if x.t.hasSuffix("mal"), let n = Self.word(String(x.t.dropLast(3))) { a.times = n }
            else if Self.half.contains(x.t) { a.part *= 0.5 }
            else if x.t == "viertel" { a.part *= 0.25 }
            else if x.t == "achtel" { a.part *= 0.125 }
            else if x.t == "dreiviertel" { a.part *= 0.75 }
            else if let u = asUnit { a = unit(a, u); if behind, late(hits, a, segment) { a = Amount() } }
            else if let size = Self.sizes[x.t] {
                // „eine Cola groß“
                if let last = hits.last, last.segment == segment, !last.sized, a.blank, next == nil || next!.sep || next!.t == "mit" {
                    last.item.grams = Self.round(last.item.grams * sizeFactor(last.food, size)); last.item.step = 0; last.item.unit = ""
                } else { a.size = size }
            }
            else if Self.little.contains(x.t) { a.num = nil; a.vague = 0.5 }
            else if Self.much.contains(x.t) { a.vague = 1.5 }
            else if x.t == "paar" || Self.several.contains(x.t) { a.num = 3; a.pair = true }
            else if x.t.hasPrefix("doppelt") { a.times *= 2 }
            else if Self.reset.contains(x.t) { a = Amount() }
            else if Self.filler.contains(x.t) { }
            else if !without { odd.append(x.raw) }
            i += 1
        }
        if late(hits, a, segment) { a = Amount() }
        cut(); meal.finish(hits); ago.finish(hits)
        return SpokenMeal(items: hits.map { $0.item }.filter { $0.grams > 0 }, unknown: unknown)
    }

    // MARK: - Wörter und Zahlen
    private func tokens(_ spoken: String) -> [Token] {
        let text = spoken.precomposedStringWithCanonicalMapping
        var out: [Token] = []
        /// „1 ½“ und „1 1/2“ sind eine Zahl
        func fraction(_ s: String, _ v: Double, mixed: Bool) {
            if mixed, let p = out.last?.num, p == p.rounded(.down) { out.removeLast(); out.append(Token(raw: s, t: s, num: p + v)) } else { out.append(Token(raw: s, t: s, num: v)) }
        }
        let all = NSRange(text.startIndex..., in: text)
        for m in Self.pieces.matches(in: text, range: all) {
            guard let r = Range(m.range, in: text) else { continue }
            let s = String(text[r])
            guard let c = s.first else { continue }
            if s.contains(":") { continue }
            else if let v = Self.vulgar[c] { fraction(s, v, mixed: true) }
            else if s.contains("/") {
                let p = s.split(separator: "/").map { Double($0.trimmingCharacters(in: .whitespaces)) ?? 0 }
                if p.count == 2, p[1] > 0 { fraction(s, p[0] / p[1], mixed: p[0] < p[1]) }
            }
            else if c.isNumber {
                let thousand = s.range(of: "^[0-9]{1,3}(\\.[0-9]{3})+$", options: .regularExpression) != nil
                out.append(Token(raw: s, t: s, num: Double(thousand ? s.replacingOccurrences(of: ".", with: "") : s.replacingOccurrences(of: ",", with: ".")) ?? 0))
            }
            else if c.isLetter {
                let t = Self.fold(s).replacingOccurrences(of: "-", with: "")
                out.append(Self.and.contains(t) ? Token(raw: s, t: t, sep: true) : Token(raw: s, t: t, num: Self.word(t)))
            }
            else if s == "%" { out.append(Token(raw: s, t: "prozent")) }
            else { out.append(Token(raw: s, t: s == "." || s == "!" || s == "?" ? "." : ",", sep: true)) }
        }
        // „Brötchenhälften“, „Käsescheiben“, „Apfelstücke“: Einheit nach vorn
        for j in out.indices.reversed() {
            let t = out[j].t
            if index[Self.stem(t)] != nil { continue }
            guard let u = Self.tails.first(where: { t.hasSuffix($0) && t.count > $0.count + 1 }) else { continue }
            let rest = String(t.dropLast(u.count))
            if u == "liter" {
                if ["viertel", "halb", "halbe", "dreiviertel"].contains(rest) { out[j] = Token(raw: "Liter", t: "liter"); out.insert(Token(raw: rest, t: rest), at: j) }
                continue
            }
            if index[Self.stem(rest)] != nil { out[j] = Token(raw: String(out[j].raw.prefix(rest.count)), t: rest); out.insert(Token(raw: u, t: u), at: j) }
        }
        // „1,5 Prozent Fett“ gehört zum Lebensmittel, nicht zur Menge
        var i = 0
        while i < out.count {
            if out[i].t == "prozent", i > 0, out[i - 1].num != nil {
                out.remove(at: i); out.remove(at: i - 1)
                if i - 1 < out.count, out[i - 1].t == "fett" { out.remove(at: i - 1) }
                i -= 1
            } else { i += 1 }
        }
        return out
    }

    /// So viele Brötchen oder Tassen bekommen Belag oder Zucker; ein halbes Brötchen nur halb so viel
    private func heads(_ a: Amount) -> Double { a.unit == "g" ? 1 : a.heads * a.part * (a.unit == "hf" ? 0.5 : 1) }
    private func prev(_ tk: [Token], _ i: Int) -> String { i > 0 ? tk[i - 1].t : "" }

    private func number(_ before: Amount, _ n: Double, _ tk: [Token], _ i: Int) -> Amount {
        var a = before
        // „zwei 200 Gramm Steaks“, „2 mal 3“; sonst gilt die letzte Zahl („zwei, drei Eier“)
        if let b = a.num, a.unit.isEmpty, !Self.article.contains(tk[i].t), i + 1 < tk.count, Self.units[tk[i + 1].t]?.key == "g" { a.times *= b; a.num = n; return a }
        if !a.unit.isEmpty, a.num != nil { a = Amount() }
        a.num = n
        return a
    }

    private func unit(_ before: Amount, _ u: Unit) -> Amount {
        var a = before
        if a.unit.isEmpty { a.unit = u.key; if u.key == "g" { a.num = (a.num ?? 1) * u.factor } }
        return a
    }

    /// Einheit oder Lebensmittel? „Riegel Schokolade“ ist eine Einheit, „ein Riegel“ ein Lebensmittel.
    private func unitHere(_ tk: [Token], _ i: Int) -> Bool {
        var j = i + 1
        while j < tk.count, Self.filler.contains(tk[j].t) || Self.sizes[tk[j].t] != nil { j += 1 }
        return j < tk.count && !tk[j].sep && tk[j].num == nil && match(tk, j) != nil
    }

    /// „Haferflocken 50 Gramm“: trägt die Menge beim letzten Lebensmittel nach
    private func late(_ hits: [Hit], _ a: Amount, _ segment: Int) -> Bool {
        guard let h = hits.last, let food = h.food else { return false }
        if h.weighed || h.segment != segment || a.num == nil && a.unit.isEmpty || h.topping && a.unit != "g" { return false }
        // „ein Bier 0,33“ sind Liter
        if a.unit.isEmpty, food.drink, a.heads < 1 {
            let one = a.heads * 1000
            h.item.grams = Self.round(one * max(1, h.item.count)); h.item.step = one; h.item.unit = ""
            return true
        }
        if h.counted { return false }
        let r = resolve(food, nil, a, many: false, add: "", heads: 1)
        h.item.grams = r.grams; h.item.step = r.step; h.item.unit = r.unit
        return true
    }

    private func mealWord(_ tk: [Token], _ i: Int) -> FoodEntry.Meal? {
        let t = tk[i].t
        if let m = Self.meals[t] { return m }
        return Self.morning.contains(t) && Self.beforeMorning.contains(prev(tk, i)) ? FoodEntry.Meal.breakfast : nil
    }

    // MARK: - Lebensmittel erkennen
    private struct Match { var food: SpokenFood?; var own: OwnFood?; var size: Int; var guess = false; var many = false; var tops: [SpokenFood] = []; var bread = false }

    private func match(_ tk: [Token], _ from: Int, noWith: Bool = false) -> Match? {
        let x = tk[from]
        if x.sep || x.num != nil && Self.article.contains(x.t) || x.t == "mit" { return nil }
        var end = from
        while end < tk.count, end - from < 5, !tk[end].sep { end += 1 }
        for n in stride(from: end - from, through: 1, by: -1) {
            let part = tk[from..<(from + n)], last = tk[from + n - 1].t
            if noWith && part.contains(where: { $0.t == "mit" }) || Self.link.contains(last) { continue }
            if n == 1, x.num != nil || Self.filler.contains(x.t) || Self.little.contains(x.t) { continue }
            let k = Self.stem(part.map { t in t.t.filter { $0.isLetter || $0.isNumber } }.joined())
            let f = index[k], o = mine[k]
            if o == nil, f == nil { continue }
            // Gleicher Name wie in der Liste: dann gilt die Liste
            let own = f == nil || o.map { Self.key($0.name) } != f.map { Self.key($0.name) } ? o : nil
            return Match(food: f, own: own, size: n, many: ["eier", "en", "kse", "ies"].contains { last.hasSuffix($0) })
        }
        // Zusammengesetzte Wörter, auch wenn die Spracherkennung sie trennt („Käse Brot“)
        for n in stride(from: min(2, end - from), through: 1, by: -1) {
            let part = tk[from..<(from + n)]
            let no = part.contains { p in
                p.num != nil || p.t.count < 2 || Self.filler.contains(p.t) || Self.link.contains(p.t) || Self.sizes[p.t] != nil || Self.half.contains(p.t)
            }
            if !no, let c = compound(part.map { $0.t }.joined(), n) { return c }
        }
        return x.num == nil && !Self.known.contains(x.t) ? fuzzy(x.t) : nil
    }

    private func compound(_ w: String, _ n: Int) -> Match? {
        let s = Self.stem(w)
        for (e, f) in endings {
            guard s.hasSuffix(e), s.count - e.count >= 2 else { continue }
            let rest = String(s.dropLast(e.count))
            if e == "eis", let c = rest.last, "rpmw".contains(c) { continue }            // Reis, Speis, Mais, Beweis
            if f.carries, let t = tops(rest) { return Match(food: f, own: nil, size: n, tops: t, bread: true) }
            if n == 1, rest.count >= 3 { return Match(food: f, own: nil, size: 1, guess: true) }
        }
        return nil
    }

    /// „kaseschinken“ → Käse, Schinken; nil, wenn etwas übrig bleibt
    private func tops(_ rest: String) -> [SpokenFood]? {
        if rest.isEmpty { return [] }
        guard rest.count >= 2 else { return nil }
        for len in stride(from: rest.count, through: 2, by: -1) {
            guard let f = index[Self.stem(String(rest.prefix(len)))], f.n("b") != nil else { continue }
            if let more = tops(String(rest.dropFirst(len))) { return [f] + more }
        }
        return nil
    }

    /// Verhörer und Tippfehler: ein falscher Buchstabe, bei langen Wörtern zwei
    private func fuzzy(_ w: String) -> Match? {
        let k = Self.stem(w)
        guard k.count >= 5 else { return nil }
        let allowed = k.count > 8 ? 2 : 1, b = Array(k.utf8)
        var best = allowed + 1, found: [String: SpokenFood] = [:]
        for (key, f) in index {
            let a = Array(key.utf8)
            guard a.first == b.first, abs(a.count - b.count) <= allowed else { continue }
            let d = Self.distance(a, b)
            if d > allowed || d > best { continue }
            if d < best { best = d; found = [:] }
            found[f.name] = f
        }
        return found.count == 1 ? Match(food: found.values.first, own: nil, size: 1, guess: true) : nil
    }

    private static func distance(_ a: [UInt8], _ b: [UInt8]) -> Int {
        var row = Array(0...b.count)
        for i in 1...a.count {
            var next = [Int](repeating: 0, count: b.count + 1)
            next[0] = i
            for j in 1...b.count { next[j] = min(row[j] + 1, next[j - 1] + 1, row[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)) }
            row = next
        }
        return row[b.count]
    }

    // MARK: - Menge in Gramm
    /// `add`: "b" = Belag auf einem Brot, "k" = in einer Tasse Kaffee, "" = für sich
    private func resolve(_ f: SpokenFood?, _ own: OwnFood?, _ a: Amount, many: Bool, add: String, heads: Double) -> SpokenItem {
        let drink = f?.drink == true
        let portion = f?.portion ?? own!.grams, piece = f?.piece ?? portion
        let n = a.heads
        let mult = a.each ? heads : 1
        // „große Portion“ wird geschätzt, also auf glatte Zehner
        func tens(_ v: Double) -> Double { a.size != 0 && v >= 100 ? (v / 10).rounded() * 10 : v }
        func size(_ container: Bool) -> Double { a.size == 0 ? 1 : a.unit == "fl" && a.size > 0 ? 2 : sizeFactor(container ? nil : f, a.size) }
        var step = 0.0, unit = "", grams = 0.0
        if a.unit == "g" { grams = n * a.part * mult }
        else if !a.unit.isEmpty {
            let g = tens(weight(f, own, a.unit) * size(a.unit != "po" && a.unit != "st"))
            if a.unit != "pr" { step = g; unit = a.unit }
            grams = g * n * a.part * mult
        }
        // „ein Viertel Rotwein“, „ein Achtel Weißwein“
        else if drink, a.part == 0.25 || a.part == 0.125 { grams = n * a.part * 1000 }
        // „ein paar Mandeln“ sind eine Handvoll
        else if a.pair, let f, f.piece < 10 { grams = f.n("hv") ?? portion }
        else if a.num != nil || a.times != 1 {
            let small = a.pair && f != nil && Self.paired.contains(f!.name)
            let one = tens((small ? piece * 2 / 3 : piece) * size(false))
            // „200 Nudeln“, „250 Milch“: so viele Stück isst niemand, gemeint sind Gramm
            if n >= 20, n * one > 1500 { grams = n * mult }
            else {
                if f?.n("st") != nil || n != 1 { step = one; unit = drink ? "" : "st" }
                grams = one * n * a.part * mult
            }
        }
        else if !add.isEmpty, let v = f?.n(add) { grams = v * heads * a.vague * a.part }
        else {
            let plural = many && a.blank ? f?.n("pl") : nil
            if let f, f.n("st") == f.portion { step = f.piece * size(false); unit = drink ? "" : "st" }
            grams = (plural ?? tens(portion * size(false))) * a.vague * a.part
        }
        return SpokenItem(name: "", grams: Self.round(min(9_999, grams)), kcal100: own?.kcal ?? f!.kcal, protein100: own?.protein ?? f!.protein, carbs100: own?.carbs ?? f!.carbs,
                          fat100: own?.fat ?? f!.fat, barcode: own?.barcode, drink: drink, water: f?.water == true && own == nil, step: step, unit: unit, more: own?.more ?? f!.more)
    }

    private func sizeFactor(_ f: SpokenFood?, _ size: Int) -> Double {
        if let f, let to = f.n(size > 0 ? "gr" : "kl") { return to / f.piece }
        return size > 0 ? 1.35 : 0.7
    }

    private func weight(_ f: SpokenFood?, _ own: OwnFood?, _ u: String) -> Double {
        if let v = f?.n(u) { return v }
        let p = f?.portion ?? own!.grams, drink = f?.drink == true
        switch u {
        case "st": return f?.n("xs") ?? f?.piece ?? p
        case "sc": return f?.n("st") ?? 30
        case "hf": return (f?.piece ?? p) / 2
        case "ta": return drink ? 200 : 150
        case "gl", "be": return 200
        case "do": return drink ? 330 : 240
        case "fl": return 500
        case "te": return 300
        case "sl": return 250
        case "el": return 15
        case "tl": return 5
        case "hv", "sk": return 30
        case "ri": return 40
        case "ku": return 50
        case "tf": return 100
        case "pk": return max(p, 150)
        case "pr": return 1
        case "sh": return 20
        default: return p
        }
    }

    /// So steht es im Tagebuch: wie gesagt, bei bloßer Mehrzahl wie in der Liste
    private func display(_ f: SpokenFood, _ spoken: String, _ m: Match) -> String {
        if m.bread { return Self.plain(f.name) }
        let words = spoken.components(separatedBy: " ")
        if Self.key(spoken) == Self.key(f.name) || Self.units[Self.fold(words[0])] != nil { return f.name }
        let lower = !spoken.contains { $0.isUppercase }
        return words.enumerated().map { $0.offset == 0 || lower && !Self.link.contains(Self.fold($0.element)) ? Self.capital($0.element) : $0.element }.joined(separator: " ")
    }

    // MARK: - Wortlisten
    private static let unitNames: [String: (one: String, more: String)] = [
        "st": ("Stück", "Stück"), "sc": ("Scheibe", "Scheiben"), "ta": ("Tasse", "Tassen"), "gl": ("Glas", "Gläser"), "be": ("Becher", "Becher"),
        "el": ("Esslöffel", "Esslöffel"), "tl": ("Teelöffel", "Teelöffel"), "do": ("Dose", "Dosen"), "fl": ("Flasche", "Flaschen"), "te": ("Teller", "Teller"),
        "sl": ("Schüssel", "Schüsseln"), "hv": ("Handvoll", "Handvoll"), "ri": ("Riegel", "Riegel"), "ku": ("Kugel", "Kugeln"), "tf": ("Tafel", "Tafeln"),
        "pk": ("Packung", "Packungen"), "hf": ("Hälfte", "Hälften"), "po": ("Portion", "Portionen"), "sk": ("Schluck", "Schluck"), "sh": ("Schuss", "Schuss"),
    ]
    /// „Scheiben“ zu 2 und „sc“
    static func unitName(_ unit: String, _ count: Double) -> String { unitNames[unit].map { count <= 1 ? $0.one : $0.more } ?? "" }

    private static let accents: [Character: String] = ["ä": "a", "ö": "o", "ü": "u", "ß": "ss", "é": "e", "è": "e", "ê": "e", "à": "a", "â": "a", "ç": "c", "î": "i", "ô": "o"]
    static func fold(_ s: String) -> String {
        var out = ""
        // Umlaute können aus zwei Zeichen bestehen (a und ¨), deshalb erst zusammensetzen
        for c in s.precomposedStringWithCanonicalMapping.lowercased() { if let a = accents[c] { out += a } else { out.append(c) } }
        return out
    }
    private static func letters(_ s: String) -> String { fold(s).filter { $0.isLetter || $0.isNumber } }
    /// Grundform: „Tomaten“ und „Tomate“ werden gleich (genauso in werkzeug/bauen.py)
    static func stem(_ w: String) -> String {
        if w.count <= 4 { return w }
        for e in ["en", "er", "es", "em", "e", "n", "s"] where w.hasSuffix(e) && w.count - e.count >= 3 { return String(w.dropLast(e.count)) }
        return w
    }
    static func key(_ s: String) -> String {
        stem(fold(s.replacingOccurrences(of: "\\(.*?\\)", with: "", options: .regularExpression)).filter { $0 >= "a" && $0 <= "z" || $0 >= "0" && $0 <= "9" })
    }
    /// „Reis (gekocht)“ → „Reis“
    static func plain(_ s: String) -> String { s.components(separatedBy: " (")[0] }
    static func capital(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
    /// Auf ganze Gramm, unter 10 g auf Zehntel
    static func round(_ v: Double) -> Double { v < 10 ? (v * 10).rounded() / 10 : v.rounded() }

    private static let pieces = try! NSRegularExpression(pattern: "[0-9]{1,2}:[0-9]{2}|[0-9]+\\s*/\\s*[0-9]+|[0-9]{1,3}(?:\\.[0-9]{3})+(?![0-9])|[0-9]+(?:[.,][0-9]+)?|[½¼¾⅓⅔⅛]|[A-Za-zÄÖÜäöüßéèêçàâîôÉÈ]+(?:-[A-Za-zÄÖÜäöüßéèêçàâîôÉÈ]+)*|[.,;!?+\\&%]")
    private static let tails = ["halften", "halfte", "scheiben", "scheibe", "stucke", "stuck", "kugeln", "kugel", "tafel", "liter"]
    private static let vulgar: [Character: Double] = ["½": 0.5, "¼": 0.25, "¾": 0.75, "⅓": 1 / 3, "⅔": 2 / 3, "⅛": 0.125]

    private static func set(_ s: String) -> Set<String> { Set(s.split(separator: " ").map(String.init)) }
    private static let article = set("ein eine einen einem einer eines ne nen n")
    private static let ones: [String: Int] = ["null": 0, "ein": 1, "eins": 1, "zwei": 2, "zwo": 2, "drei": 3, "vier": 4, "funf": 5, "sechs": 6, "sieben": 7, "acht": 8, "neun": 9,
        "zehn": 10, "elf": 11, "zwolf": 12, "dreizehn": 13, "vierzehn": 14, "funfzehn": 15, "sechzehn": 16, "siebzehn": 17, "achtzehn": 18, "neunzehn": 19]
    private static let tensWords: [String: Int] = ["zwanzig": 20, "dreissig": 30, "vierzig": 40, "funfzig": 50, "sechzig": 60, "siebzig": 70, "achtzig": 80, "neunzig": 90]

    /// Zahlwort bis 9999: „zwei“, „zweihundertfünfzig“, „anderthalb“, „zweieinhalb“
    static func word(_ w: String) -> Double? {
        if article.contains(w) || w == "eins" { return 1 }
        if ["anderthalb", "anderthalbe", "eineinhalb", "einundhalb"].contains(w) { return 1.5 }
        if w == "dutzend" { return 12 }
        if w.hasSuffix("einhalb") { return ones[String(w.dropLast(7))].map { Double($0) + 0.5 } }
        return whole(w).map(Double.init)
    }
    private static func whole(_ w: String) -> Int? {
        if let v = ones[w] ?? tensWords[w] { return v }
        for (name, v) in [("tausend", 1000), ("hundert", 100)] {
            guard let r = w.range(of: name) else { continue }
            guard let before = r.lowerBound == w.startIndex ? 1 : whole(String(w[..<r.lowerBound])) else { return nil }
            var rest = String(w[r.upperBound...])
            if rest.hasPrefix("und") { rest.removeFirst(3) }
            if rest.isEmpty { return before * v }
            return whole(rest).map { before * v + $0 }
        }
        for (t, v) in tensWords where w.hasSuffix("und" + t) { return ones[String(w.dropLast(t.count + 3))].map { $0 + v } }
        return nil
    }

    private struct Unit { let key: String; let factor: Double }
    private static let units: [String: Unit] = {
        var m: [String: Unit] = [:]
        func u(_ words: String, _ k: String, _ f: Double = 1) { for w in words.split(separator: " ") { m[String(w)] = Unit(key: k, factor: f) } }
        u("g gr gramm ml milliliter", "g"); u("kg kilo kilogramm l liter mass", "g", 1000); u("pfund", "g", 500); u("cl zentiliter", "g", 10); u("dl deziliter", "g", 100)
        u("stuck stucke stucken stuckchen stk wurfel", "st"); u("scheibe scheiben scheibchen", "sc"); u("tasse tassen tasschen", "ta"); u("glas glaser glasern glaschen", "gl")
        u("becher bechern pott potte", "be"); u("el essloffel loffel", "el"); u("tl teeloffel kaffeeloffel", "tl"); u("dose dosen buchse", "do"); u("flasche flaschen flaschchen", "fl")
        u("teller tellern", "te"); u("schussel schusseln schale schalchen schalen", "sl"); u("handvoll hand handevoll", "hv"); u("riegel rippe rippen", "ri"); u("kugel kugeln", "ku")
        u("tafel tafeln", "tf"); u("packung packungen packchen tute tuten beutel paket box", "pk"); u("halfte halften", "hf"); u("portion portionen", "po")
        u("prise prisen messerspitze spritzer", "pr"); u("schluck schlucke", "sk"); u("schuss bissen", "sh")
        return m
    }()
    private static let sizes: [String: Int] = {
        var m: [String: Int] = [:]
        for w in "gross grosse grosser grosses grossen grossem riesig riesige riesiger riesiges riesigen xxl xl".split(separator: " ") { m[String(w)] = 1 }
        for w in "klein kleine kleiner kleines kleinen kleinem mini winzige winziges".split(separator: " ") { m[String(w)] = -1 }
        return m
    }()
    private static let half = set("halb halbe halber halbes halben halbem")
    private static let little = set("etwas bisschen bissel bissl wenig")
    private static let much = set("viel viele extra reichlich")
    private static let several = set("einige mehrere mehreren")
    private static let withoutWords = set("ohne kein keine keinen keinem keiner statt")
    private static let eachWords = set("je jeweils jedes")
    private static let and = set("und sowie plus oder dann danach dazu ausserdem anschliessend spater")
    private static let link = set("mit im in ohne und con al a")
    private static let other = set("andere anderes anderen eins eine einen zweite")
    /// Zahlen davor meinen keine Lebensmittel: „um 8 Uhr“, „vor zwei Stunden“
    private static let reset = set("uhr stunde stunden minute minuten tag tage tagen woche wochen kalorien kcal euro")
    private static let paired: Set<String> = ["Wiener Würstchen", "Weißwurst", "Bratwurst"]
    private static let days = ["heute": 0, "gestern": 1, "vorgestern": 2]
    private static let morning = set("morgen fruh fruhe")
    private static let beforeMorning = set("heute gestern vorgestern am der")
    private static let meals: [String: FoodEntry.Meal] = {
        var m: [String: FoodEntry.Meal] = [:]
        func add(_ words: String, _ k: FoodEntry.Meal) { for w in words.split(separator: " ") { m[String(w)] = k } }
        add("fruhstuck gefruhstuckt morgens fruhmorgens", .breakfast); add("mittag mittags mittagessen mittagspause", .lunch)
        add("abend abends abendessen abendbrot nachts", .dinner); add("snack snacks zwischendurch zwischenmahlzeit nachmittag nachmittags vormittag vormittags", .snack)
        return m
    }()
    private static let filler = set("ich hab habe hatte haben gegessen getrunken gehabt esse trinke trank ass gonnt gegonnt mir uns wir noch auch nur so da das der die den dem des es war waren gab gabs gibt ist bitte "
        + "trag trage eintragen eingetragen hinzufugen fuge fug hinzu schreib schreibe auf zum zur zu am im in von vom bei beim aus an als nach vor nachtisch dessert essen trinken frisch frische frischer frisches frischen "
        + "lecker leckere leckerer leckeres warm warme warmer warmes warmen kalt kalte kalter kaltes kalten normal normale normales normaler normalen selbstgemachte selbstgemachter selbstgemachtes "
        + "nichts nix ahm ahh aeh oh ja also na okay ok digifit hallo hey hi guten nun jetzt gerade eben vorhin erst zuerst zuletzt schon mein meine meinen meiner meinem sein ihr mal wieder circa ca ungefahr etwa fast rund knapp uber "
        + "insgesamt gut gute guter gutes schnell schnelle danke stopp fertig voll volle volles voller bestrichen belegt belegtes belegte belegten beide beiden dabei davon darauf drauf drin darin damit weil wie was "
        + "gebraten gebratene gebratener gebratenes gekocht gekochte gekochten gebacken gebackene gegrillt gegrillte gegrilltes gegrillter gedunstet gedunstete roh rohe rohes prozent fett kuche morgen fruh fruhe nacht")
    private static let known: Set<String> = {
        var k = filler
        for s in [article, link, and, half, little, much, several, withoutWords, eachWords, other, reset, morning, set("mal x paar viertel achtel dreiviertel doppelt doppelte doppelter doppeltes doppelten")] { k.formUnion(s) }
        k.formUnion(sizes.keys); k.formUnion(units.keys); k.formUnion(meals.keys); k.formUnion(days.keys)
        return k
    }()
}

/// Setzt zusammen, was die Spracherkennung nach und nach meldet. Nach einer Sprechpause fängt sie auf dem iPhone oft
/// von vorn an und lässt das Gesagte davor weg. Dann bleibt der alte Teil stehen und der neue kommt dahinter.
struct HeardText {
    private var before = ""
    private var part = ""
    private var at: Double = 0
    var text: String { [before, part].filter { !$0.isEmpty }.joined(separator: " ") }

    /// `at` in Sekunden
    mutating func hear(_ new: String, at now: Double) {
        let t = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let next = whole(t, gap: now - at)
        before = next.before; part = t; at = now
    }
    /// Das Endergebnis, samt dem, was vor der letzten Pause kam
    func finished(_ new: String) -> String {
        let t = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return text }
        let b = whole(t, gap: .infinity).before
        return b.isEmpty ? t : b + " " + t
    }

    private func whole(_ t: String, gap: Double) -> (before: String, part: String) {
        // Doch wieder alles von Anfang an
        if !before.isEmpty, Self.same(before, t), Double(t.count) > Double(text.count) * 0.8 { return ("", t) }
        if part.isEmpty || gap < 0.7 || Self.same(part, t) { return (before, t) }
        let old = Self.words(part), new = Self.words(t)
        let kept = old.filter { new.contains($0) }.count
        if new.count >= old.count, kept * 2 > old.count { return (before, t) }
        return (text, t)
    }
    private static func words(_ s: String) -> [String] { FoodSpeech.fold(s).split { !$0.isLetter && !$0.isNumber }.map(String.init) }
    /// Fängt `new` so an wie `old`? „Käse Brot“ und „Käsebrot“ sind gleich.
    private static func same(_ old: String, _ new: String) -> Bool {
        let a = Array(words(old).joined()), b = Array(words(new).joined())
        var n = 0
        while n < a.count, n < b.count, a[n] == b[n] { n += 1 }
        return Double(n) > Double(a.count) * 0.6
    }
}
