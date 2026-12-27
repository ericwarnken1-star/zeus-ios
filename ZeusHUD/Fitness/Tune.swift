import Foundation

/// Schlaf, Training und Essen gehören zusammen: Nach einer schlechten Nacht wird das Training leichter, nach einem harten Training steht mehr Essen im Plan.
/// Reine Rechenregeln, gleich in allen Apps (Vorlage: js/zusammenspiel.js der Web-Fassung). Ohne SwiftUI, damit tests/zusammenspiel sie ohne Mac prüfen kann.
enum Tune {
    /// Warum heute leichter trainiert wird. `rest`: Pause ist auch gut
    struct Hint: Equatable { var kind: String; var title: String; var why: String; var rest = false }
    /// Ein beendetes Training. `minutes` ohne Pausen, `met` aus der Sportart, `avgHR` 0 ohne Puls
    struct Session { var start: Date; var end: Date; var minutes: Int; var kcal: Double; var avgHR: Double; var met: Double }
    /// Was nach hartem Training am selben Tag dazukommt: Kalorien, davon Eiweiß und Kohlenhydrate in Gramm, Wasser in ml
    struct Extra: Equatable { var minutes: Int; var kcal: Int; var protein: Int; var carbs: Int; var water: Int }
    /// Vorschlag für nach dem Training, für eine Person
    struct Snack: Codable, Equatable {
        var id: String, title: String, diet: String, has: [String], foods: [String], grams: Int
        var kcal: Int, protein: Int, carbs: Int, fat: Int, items: [Ingredient], steps: String
    }

    private static func round(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }
    private static func step(_ x: Double, _ n: Int) -> Int { round(x / Double(n)) * n }

    /// 310 wird zu „5 Std. 10 Min.“
    static func length(_ min: Int) -> String { min < 60 ? "\(min) Min." : min % 60 == 0 ? "\(min / 60) Std." : "\(min / 60) Std. \(min % 60) Min." }

    // MARK: Schlaf und Training

    /// Übliche Schlafdauer aus den Nächten der letzten zwei Wochen, ohne die letzte. Unter drei Nächten ist noch nichts üblich.
    static func usual(_ nights: [Double]) -> Double? {
        let l = nights.filter { $0 >= 1 }
        return l.count < 3 ? nil : l.reduce(0, +) / Double(l.count)
    }

    /// Soll das Training heute leichter sein? `hours`: Schlaf der letzten Nacht, `score`: Schlafnote, `readiness`: Tagesform
    static func training(hours: Double?, usual: Double?, score: Int?, readiness: Int?, sick: Bool) -> Hint? {
        if sick { return Hint(kind: "sick", title: "Zeit für Ruhe", why: "Ruhepuls und Atmung sind höher als sonst.", rest: true) }
        // Bis 6 Stunden sinkt die Leistung im Schnitt spürbar. Wer immer so schläft, bekommt nicht jeden Tag die leichte Fassung.
        if let h = hours, h < 5 || (h <= 6 && (usual.map { $0 - h >= 1 } ?? true)) {
            return Hint(kind: "short", title: "Kurze Nacht", why: "Du hast nur \(length(round(h * 60))) geschlafen.", rest: h < 4)
        }
        if let s = score, s < 50 { return Hint(kind: "restless", title: "Unruhige Nacht", why: "Du hast heute Nacht unruhig geschlafen.") }
        if let r = readiness, r < 34 { return Hint(kind: "form", title: "Niedrige Tagesform", why: "Deine Tagesform ist heute niedrig (\(r)).") }
        return nil
    }

    private static func rest(_ t: Hint) -> String { t.rest ? " Pause machen ist auch gut." : "" }

    /// Satz über der Einheit im Trainingsplan. `easy`: Die Einheit ist ohnehin leicht
    static func planHint(_ t: Hint, easy: Bool) -> String {
        t.why + (easy ? " Die Einheit heute ist ohnehin locker, das passt gut." : " Die leichte Fassung ist schon eingestellt.") + rest(t)
    }

    /// Kurz auf der Karte im Training-Reiter
    static func cardHint(_ t: Hint, easy: Bool) -> String { "\(t.title): " + (easy ? "Die Einheit heute ist ohnehin locker." : "heute in der leichten Fassung.") }

    /// Satz bei den fertigen Plänen und beim freien Training
    static func fixedHint(_ t: Hint, _ kind: PlanSession.Kind) -> String {
        let how: String
        switch kind {
        case .run: how = " Leichter heißt heute: kürzer laufen, gleich lange gehen."
        case .mini: how = " Mach heute nur so viele Übungen, wie sich gut anfühlt."
        case .gym: how = " Mach heute einen Satz weniger je Übung und nimm etwa 10 % weniger Gewicht."
        default: how = " Mach es heute ruhiger."
        }
        return t.why + how + rest(t)
    }

    /// Lauf-Intervalle (Gehen, Laufen, Gehen …) mit kürzeren Laufstücken
    static func easier(_ iv: [Int]) -> [Int] { iv.enumerated().map { $0.offset % 2 == 1 ? min($0.element, max(20, step(Double($0.element) * 0.7, 5))) : $0.element } }

    // MARK: Training und Essen

    /// Trainings eines Tages ohne doppelte: Überschneiden sich zwei (Uhr und Handy), zählt das mit mehr Kalorien.
    private static func single(_ list: [Session]) -> [Session] {
        var out: [Session] = []
        for w in list.sorted(by: { $0.kcal != $1.kcal ? $0.kcal > $1.kcal : $0.start < $1.start }) where !out.contains(where: { w.start < $0.end && $0.start < w.end }) { out.append(w) }
        return out
    }

    /// Was ein hartes Training am selben Tag mehr braucht, sonst nil. `activity` 2 heißt, das Tagesziel rechnet schon mit viel Sport.
    static func food(_ list: [Session], kg: Double, perKg: Double, activity: Int?, age: Int) -> Extra? {
        let l = single(list), minutes = l.reduce(0) { $0 + $1.minutes }, kcal = l.reduce(0.0) { $0 + $1.kcal }
        let strong = l.filter { $0.met >= 5 }.reduce(0.0) { $0 + $1.kcal }
        let pulse = l.contains { $0.minutes >= 15 && $0.avgHR >= 0.8 * Double(220 - age) }
        guard pulse || (minutes >= 20 && (strong >= 5 * kg || kcal >= 8 * kg)) else { return nil }
        let more = min(800, max(100, step(kcal * (activity == 2 ? 0.3 : 0.5), 50)))
        // Höchstens 30 % der Kalorien als Eiweiß, der Rest sind Kohlenhydrate
        let protein = min(30, step(min(0.25, max(0, 2 - perKg)) * kg, 5), Int((Double(more) * 0.075 / 5).rounded(.down)) * 5)
        return Extra(minutes: minutes, kcal: more, protein: protein, carbs: step(Double(more - 4 * protein) / 4, 5), water: min(1000, max(250, step(Double(minutes) / 60 * 500, 250))))
    }

    static func foodText(_ f: Extra) -> String {
        "Du hast heute \(length(f.minutes)) trainiert. Dafür sind heute etwa \(f.kcal) kcal mehr eingeplant, "
            + (f.protein > 0 ? "das sind \(f.carbs) g Kohlenhydrate und \(f.protein) g Eiweiß" : "am besten als Kohlenhydrate") + ". Trink auch etwa \(f.water) ml mehr als sonst."
    }

    // MARK: Vorschlag für nach dem Training

    private static let diets: [String: Set<String>] = ["pescetarian": ["pescetarian", "vegetarian", "vegan"], "vegetarian": ["vegetarian", "vegan"], "vegan": ["vegan"]]
    private static func same(_ s: Snack, _ food: String) -> Bool {
        let t = MealPlans.stem(food)
        return (s.foods + s.items.map(\.name)).map { MealPlans.stem($0) }.contains { $0 == t || (t.count > 3 && $0.contains(t)) }
    }
    private static func liked(_ s: Snack, _ p: MealPrefs) -> Bool { p.likes.contains { same(s, $0) } }

    /// Passende Vorschläge. Was man mag, kommt zuerst.
    static func snacks(_ list: [Snack], _ p: MealPrefs) -> [Snack] {
        let l = list.filter { s in (diets[p.diet]?.contains(s.diet) ?? true) && !s.has.contains { p.allergies.contains($0) } && !p.dislikes.contains { same(s, $0) } }
        return l.filter { liked($0, p) } + l.filter { !liked($0, p) }
    }

    /// Vorschlag des Tages in passender Menge. `day`: Tage seit 1970, `turn`: wie oft „Anderer Vorschlag“ getippt wurde
    static func snack(_ list: [Snack], _ p: MealPrefs, day: Int, turn: Int, kcal: Int) -> Snack? {
        let l = snacks(list, p)
        guard !l.isEmpty else { return nil }
        let first = l.filter { liked($0, p) }.count
        var s = l[(day % (first > 0 ? first : l.count) + turn) % l.count]
        let f = min(1.75, max(0.75, Double(round(Double(kcal) / Double(s.kcal) / 0.25)) * 0.25))
        func part(_ v: Int) -> Int { round(Double(v) * f) }
        s.grams = part(s.grams); s.kcal = part(s.kcal); s.protein = part(s.protein); s.carbs = part(s.carbs); s.fat = part(s.fat)
        s.items = s.items.map { i in var i = i; i.amount = Double(i.unit == "g" ? max(5, step(i.amount * f, 5)) : max(1, round(i.amount * f))); return i }
        return s
    }
}
