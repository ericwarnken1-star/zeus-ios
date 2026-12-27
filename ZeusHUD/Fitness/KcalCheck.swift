import Foundation

/// Kalorienziel, das mitdenkt: rechnet einmal in der Woche aus Gewicht und Essen nach, ob das Tagesziel noch passt. Geändert wird nur, was man annimmt.
/// Reine Regeln, Vorlage ist kalorienziel.js, gemeinsame Testfälle in tests/neues/testfaelle.json.
enum KcalCheck {
    private static let window = 28, meals = 10, weighings = 6, minSpan = 13

    /// Gegessen an einem Tag, `extra` ist der Zuschlag nach hartem Training. `d` ist eine fortlaufende Tagesnummer.
    struct Eaten { let d: Int, kcal: Double; var extra = 0.0 }
    struct Weighed { let d: Int, kg: Double }
    /// `aim` -1 abnehmen, 0 halten, 1 zunehmen. nil heißt: nicht gesagt.
    struct Person { let age: Int, cm: Int?, male: Bool?, activity: Int?, aim: Int?, target: Double? }

    /// young: unter 18, body: Angaben fehlen, wait: zu wenig Einträge, ok: Ziel passt, new: `kcal` ist der Vorschlag
    enum Kind: String { case young, body, wait, ok, new }
    struct Result: Equatable { let kind: Kind, text: String; var title: String? = nil, need: Int? = nil, kcal: Int? = nil }

    private static func round(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }
    private static func step(_ x: Double, _ n: Int) -> Int { round(x / Double(n)) * n }
    private static func times(_ n: Int, _ one: String, _ many: String) -> String { n == 1 ? one : many.replacingOccurrences(of: "#", with: "\(n)") }
    private static func num(_ n: Int) -> String { n < 1000 ? "\(n)" : "\(n / 1000)." + String(format: "%03d", n % 1000) }
    private static func avg(_ l: [Double]) -> Double { l.reduce(0, +) / Double(l.count) }

    /// Nächste Prüfung frühestens 7 Tage nach der letzten Antwort
    static func due(last: Int?, today: Int) -> Bool { last.map { today - $0 >= 7 || today < $0 } ?? true }

    /// Satz für die Tage, an denen noch keine neue Prüfung fällig ist
    static func pause(last: Int?, today: Int) -> String? {
        guard let last, !due(last: last, today: today) else { return nil }
        return times(7 - (today - last), "Morgen rechnet DigiFit wieder nach.", "In # Tagen rechnet DigiFit wieder nach.")
    }

    static func check(days: [Eaten], weights: [Weighed], today: Int, goal: Double, _ p: Person) -> Result {
        if p.age < 18 { return Result(kind: .young, text: "Unter 18 rechnet DigiFit kein Kalorienziel aus, weil dein Körper noch wächst.") }
        guard let cm = p.cm.map(Double.init), let aim = p.aim, let activity = p.activity else {
            return Result(kind: .body, text: "Trag Größe, Bewegung und Ziel ein, dann rechnet DigiFit dein Kalorienziel jede Woche nach.")
        }
        // Mehrere Wiegungen am Tag zählen als eine
        let ws = Dictionary(grouping: weights.filter { $0.d > today - window && $0.d <= today }, by: \.d).map { Weighed(d: $0.key, kg: avg($0.value.map(\.kg))) }.sorted { $0.d < $1.d }
        let from = ws.first?.d ?? today, span = (ws.last?.d ?? today) - from
        // Halb eingetragene Tage würden den Schnitt drücken
        let eaten = days.filter { $0.d >= from && $0.d > today - window && $0.d < today && $0.kcal >= max(800, goal / 2) }
        let food = max(meals - eaten.count, Int((Double(today - from) * 0.6).rounded(.up)) - eaten.count, 0)
        let scale = max(0, weighings - ws.count), wait = max(0, minSpan - span)
        if food > 0 || scale > 0 || wait > 0 {
            var l: [String] = []
            if food > 0 { l.append(times(food, "an einem weiteren Tag dein Essen eintragen", "an # weiteren Tagen dein Essen eintragen")) }
            if scale > 0 { l.append(times(scale, "dich noch an einem Tag wiegen", "dich noch an # Tagen wiegen")) }
            return Result(kind: .wait, text: l.isEmpty ? times(wait, "Noch ein Tag, dann rechnet DigiFit nach.", "Noch etwa # Tage, dann rechnet DigiFit nach.") : "Dafür musst du \(l.joined(separator: " und ")).")
        }
        // Gewichtsverlauf als Gerade, damit einzelne Tage nicht zählen
        let md = avg(ws.map { Double($0.d) }), mk = avg(ws.map(\.kg))
        let sxx = ws.reduce(0.0) { $0 + (Double($1.d) - md) * (Double($1.d) - md) }
        let slope = ws.reduce(0.0) { $0 + (Double($1.d) - md) * ($1.kg - mk) } / sxx
        let rests = ws.reduce(0.0) { s, w in let r = w.kg - mk - slope * (Double(w.d) - md); return s + r * r }
        let noise = max(0.4, (rests / Double(ws.count - 2)).squareRoot())
        let kg = mk + slope * (Double(today) - md)
        let kcal = avg(eaten.map(\.kcal)), extra = avg(eaten.map(\.extra))
        // 1 kg Körpergewicht entspricht etwa 7.700 kcal. Je unruhiger das Gewicht, desto mehr zählt die Formel aus den Körperdaten.
        let sex: Double = p.male.map { $0 ? 5 : -161 } ?? -78
        let rest = 10 * kg + 6.25 * cm - 5 * Double(p.age) + sex
        let formula = rest * [1.4, 1.6, 1.8][min(2, max(0, activity))]
        let measured = kcal - slope * 7700, e = 7700 * noise / sxx.squareRoot(), unsure = e * e + 10_000
        let need = formula + (measured - formula) * 90_000 / (90_000 + unsure)
        // Ziel erreicht, Untergewicht oder schon sehr schnelles Abnehmen: nicht weiter kürzen
        let light = kg / (cm / 100 * cm / 100) < 18.5
        let reached = p.target.map { aim < 0 ? kg <= $0 : kg >= $0 } ?? false
        let way: Double = aim < 0 ? (light || reached ? 0 : -400) : aim > 0 ? (reached ? 0 : 300) : 0
        var to = min(4500, max(need + way - extra, rest, 1200))
        let week = slope * 7
        if to < goal && (light || week < -kg * 0.01) { to = goal }
        let wish = step(to, 50), next = min(goal + 200, max(goal - 200, Double(wish))), use = step(need, 50)
        let trend = abs(week) < 0.1 ? "dein Gewicht ist gleich geblieben"
            : "du hast pro Woche etwa \(String(format: "%.1f", Double(round(abs(week) * 10)) / 10).replacingOccurrences(of: ".", with: ",")) kg \(week < 0 ? "abgenommen" : "zugenommen")"
        let why = "Du hast im Schnitt \(num(step(kcal, 10))) kcal am Tag eingetragen, und \(trend). Zusammen mit deinen Körperdaten ergibt das einen Verbrauch von etwa \(num(use)) kcal am Tag."
        if abs(Double(wish) - goal) < 100 { return Result(kind: .ok, text: "Dein Kalorienziel passt. " + why, need: use) }
        let new = step(next, 10)
        return Result(kind: .new, text: why + (next != Double(wish) ? " Geändert wird in kleinen Schritten, nächste Woche geht es weiter." : ""), title: "Neues Kalorienziel: \(num(new)) kcal", need: use, kcal: new)
    }
}
