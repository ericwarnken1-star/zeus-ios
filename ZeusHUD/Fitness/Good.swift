import Foundation

/// „Was tut mir gut?“: Abends antippen, was am Tag war. Nach ein paar Wochen zeigt DigiFit, was Schlaf, Ruhepuls, Stimmung und Energie verändert.
/// Reine Regeln, Vorlage ist guttun.js, gemeinsame Testfälle in tests/neues/testfaelle.json. Bleibt nur auf dem iPhone (wie die Stimmung).
enum Good {
    /// `name` zum Antippen, `after` nach „Nach …“
    struct Tag: Identifiable { let id: String, name: String, after: String
        init(_ id: String, _ name: String, _ after: String? = nil) { self.id = id; self.name = name; self.after = after ?? name }
    }
    static let tags = [
        Tag("alcohol", "Alkohol"), Tag("coffee", "Kaffee nach 15 Uhr", "Kaffee am Nachmittag"), Tag("late", "Spät gegessen", "spätem Essen"), Tag("stress", "Stress", "einem stressigen Tag"),
        Tag("screen", "Handy im Bett"), Tag("sport", "Abends Sport", "Sport am Abend"), Tag("out", "Viel draußen", "viel Zeit draußen"), Tag("people", "Zeit mit anderen"),
    ]

    /// Ein Abend, `tags` leer bei „Nichts davon“. `d` ist eine fortlaufende Tagesnummer.
    struct Evening: Codable, Equatable { let d: Int; var tags: [String] }
    /// Werte vom Tag danach, `sleep` in Minuten
    struct Next { var sleep: Double?, pulse: Double?, mood: Double?, energy: Double? }
    struct Finding: Equatable, Identifiable { let tag: String, value: Value, good: Bool, text: String, days: String; var id: String { tag + value.rawValue } }

    enum Value: String, CaseIterable {
        case sleep, pulse, mood, energy
        /// Kleinster Unterschied, der zählt
        var least: Double { self == .sleep ? 20 : self == .pulse ? 2 : 0.4 }
        /// Mehr ist besser
        var more: Bool { self != .pulse }
        func of(_ n: Next) -> Double? { switch self { case .sleep: return n.sleep; case .pulse: return n.pulse; case .mood: return n.mood; case .energy: return n.energy } }
    }

    private static let least = 5, sure = 3.5
    private static func round(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }

    /// Bis 4 Uhr früh gehört ein Eintrag noch zum Vortag.
    static func day(_ number: Int, hour: Int) -> Int { hour < 4 ? number - 1 : number }

    /// Unterschied der Mittelwerte und wie sicher er ist, nil wenn zu wenige Tage oder zu viel Streuung
    private static func compare(_ a: [Double], _ b: [Double], _ min: Double) -> (diff: Double, sure: Double)? {
        guard a.count >= least, b.count >= least else { return nil }
        let ma = a.reduce(0, +) / Double(a.count), mb = b.reduce(0, +) / Double(b.count)
        func v(_ l: [Double], _ m: Double) -> Double { l.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(l.count - 1) }
        // Bei wenigen Tagen sieht die Streuung oft zu klein aus, darum mindestens der kleinste Unterschied, der zählt
        let err = (max(v(a, ma), min * min) / Double(a.count) + max(v(b, mb), min * min) / Double(b.count)).squareRoot(), diff = ma - mb
        return abs(diff) >= min && abs(diff) / err >= sure ? (diff, abs(diff) / err) : nil
    }

    private static func length(_ m: Int) -> String { m < 60 ? "\(m) Min." : m % 60 != 0 ? "\(m / 60) Std. \(m % 60) Min." : "\(m / 60) Std." }

    private static func sentence(_ after: String, _ v: Value, _ diff: Double) -> String {
        let x = abs(diff), up = diff > 0, points = String(format: "%.1f", Double(round(x * 10)) / 10).replacingOccurrences(of: ".", with: ",")
        switch v {
        case .sleep: return "Nach \(after) schläfst du im Schnitt \(length(round(x / 5) * 5)) \(up ? "länger" : "kürzer")."
        case .pulse: return "Nach \(after) ist dein Ruhepuls im Schnitt \(round(x)) Schläge \(up ? "höher" : "niedriger")."
        case .mood: return "Nach \(after) ist deine Stimmung am nächsten Tag im Schnitt \(points) Punkte \(up ? "besser" : "schlechter")."
        case .energy: return "Nach \(after) ist deine Energie am nächsten Tag im Schnitt \(points) Punkte \(up ? "höher" : "niedriger")."
        }
    }

    /// `next`: Tagesnummer zu den Werten dieses Tages. Das Deutlichste zuerst.
    static func findings(_ log: [Evening], _ next: [Int: Next]) -> [Finding] {
        var out: [(f: Finding, sure: Double)] = []
        for t in tags {
            for v in Value.allCases {
                func values(_ l: [Evening]) -> [Double] { l.compactMap { next[$0.d + 1].flatMap(v.of) } }
                let a = values(log.filter { $0.tags.contains(t.id) }), b = values(log.filter { !$0.tags.contains(t.id) })
                guard let c = compare(a, b, v.least) else { continue }
                let good = (c.diff > 0) == v.more
                // Für Alkohol wirbt DigiFit nicht
                if t.id == "alcohol" && good { continue }
                out.append((Finding(tag: t.id, value: v, good: good, text: sentence(t.after, v, c.diff), days: "\(a.count) Tage mit, \(b.count) Tage ohne"), c.sure))
            }
        }
        return out.sorted { $0.sure > $1.sure }.map(\.f)
    }

    /// Satz, solange es noch keine Ergebnisse gibt
    static func status(_ log: [Evening]) -> String {
        if log.isEmpty { return "Tipp abends an, was heute war. Nach ein paar Wochen siehst du hier, was deinen Schlaf, deinen Ruhepuls und deine Stimmung verändert." }
        let left = tags.map { t -> Int in let a = log.filter { $0.tags.contains(t.id) }.count; return max(0, least - a) + max(0, least - (log.count - a)) }.min() ?? 0
        switch left {
        case 0: return "Bisher gibt es keinen deutlichen Unterschied. Trag weiter ein, dann wird der Vergleich genauer."
        case 1: return "Noch mindestens ein Abend, dann kann DigiFit vergleichen."
        default: return "Noch mindestens \(left) Abende, dann kann DigiFit vergleichen."
        }
    }
}
