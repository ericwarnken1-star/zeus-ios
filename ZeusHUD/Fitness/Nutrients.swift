import Foundation

// Ballaststoffe, Zucker und Salz beim Lebensmittel und in der Tagessumme. Fehlt eine Angabe, ist sie nil und das steht auch so da, nie als 0.
// Die Regeln müssen auf Android (fitness/Nutrients.kt), im Web (js/naehrwerte.js) und hier gleich bleiben, Testfälle: tests/rezeptlink/testfaelle.json

/// Gramm je 100 g, nil = unbekannt
struct Nutrients: Equatable, Hashable {
    var fiber: Double?
    var sugar: Double?
    var salt: Double?

    /// Richtwerte am Tag für Erwachsene: mindestens 30 g Ballaststoffe (DGE), höchstens 6 g Salz (gesund.bund.de).
    /// Für Zucker gibt es keinen, weil auf der Packung auch der aus Obst und Milch mitzählt.
    static let fiberGoal = 30.0, saltLimit = 6.0

    enum Key: String, CaseIterable {
        case fiber, sugar, salt
        var label: String {
            switch self {
            case .fiber: return "Ballaststoffe"
            case .sugar: return "Zucker"
            case .salt: return "Salz"
            }
        }
    }

    subscript(_ k: Key) -> Double? {
        get {
            switch k {
            case .fiber: return fiber
            case .sugar: return sugar
            case .salt: return salt
            }
        }
        set {
            switch k {
            case .fiber: fiber = newValue
            case .sugar: sugar = newValue
            case .salt: salt = newValue
            }
        }
    }

    var none: Bool { fiber == nil && sugar == nil && salt == nil }
    var all: Bool { fiber != nil && sugar != nil && salt != nil }

    /// Unsinn zählt als unbekannt
    static func value(_ v: Any?) -> Double? {
        var n: Double?
        if let s = v as? String { n = Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) }
        else if let x = v as? NSNumber { n = x.doubleValue }
        guard let n, n >= 0, n <= 100 else { return nil }
        return n
    }

    /// Aus Open Food Facts. Steht dort nur Natrium, wird es in Salz umgerechnet.
    static func product(_ n: [String: Any]) -> Nutrients {
        let sodium = value(n["sodium_100g"]).flatMap { value(NSNumber(value: $0 * 2.5)) }
        return Nutrients(fiber: value(n["fiber_100g"]), sugar: value(n["sugars_100g"]), salt: value(n["salt_100g"]) ?? sodium)
    }

    func times(_ f: Double) -> Nutrients { Nutrients(fiber: fiber.map { $0 * f }, sugar: sugar.map { $0 * f }, salt: salt.map { $0 * f }) }
    /// Was hier fehlt, kommt aus `other`
    func filled(_ other: Nutrients) -> Nutrients { Nutrients(fiber: fiber ?? other.fiber, sugar: sugar ?? other.sugar, salt: salt ?? other.salt) }

    /// Gramm zum Lesen: „0,4“, „3,2“, „18“
    static func shown(_ v: Double) -> String {
        let tenths = Int((v * 10).rounded())
        if v >= 9.95 || tenths % 10 == 0 { return String(Int(v.rounded())) }
        return "\(tenths / 10),\(tenths % 10)"
    }

    /// „Ballaststoffe 3,2 g · Zucker 4 g · Salz fehlt“
    func text(_ f: Double = 1) -> String {
        if none { return "Ballaststoffe, Zucker, Salz: keine Angabe" }
        return Key.allCases.map { k -> String in
            guard let v = self[k] else { return k.label + (k == .fiber ? " fehlen" : " fehlt") }
            return "\(k.label) \(Self.shown(v * f)) g"
        }.joined(separator: " · ")
    }
}

/// Summe eines Tages
struct NutrientDay {
    struct Item { var name: String; var grams: Double; var more: Nutrients }
    enum Level: String { case good, warn, over, plain = "" }
    struct Tile: Equatable { var value: String; var note: String; var level: Level }

    let count: Int
    private var sums: [Nutrients.Key: Double] = [:]
    /// Bei so vielen Einträgen fehlt der Wert
    private var missing: [Nutrients.Key: Int] = [:]
    /// Was unvollständig ist, jedes nur einmal
    private(set) var names: [String] = []

    init(_ items: [Item]) {
        count = items.count
        for x in items {
            for k in Nutrients.Key.allCases {
                if let v = x.more[k] { sums[k, default: 0] += v * x.grams / 100 } else { missing[k, default: 0] += 1 }
            }
            let short = x.name.components(separatedBy: " · ")[0]
            if !x.more.all, !names.contains(short) { names.append(short) }
        }
    }

    /// Kachel. „2 ohne Angabe“ heißt, die Summe ist zu niedrig.
    func tile(_ k: Nutrients.Key) -> Tile {
        let sum = sums[k] ?? 0, gone = missing[k] ?? 0, nothing = count > 0 && gone == count
        let value = nothing ? "–" : Nutrients.shown(sum) + " g"
        if k == .fiber, sum >= Nutrients.fiberGoal { return Tile(value: value, note: "Ziel erreicht", level: .good) }
        if k == .salt, sum > Nutrients.saltLimit { return Tile(value: value, note: "über 6 g", level: .over) }
        if gone > 0 { return Tile(value: value, note: nothing ? "keine Angabe" : "\(gone) ohne Angabe", level: .warn) }
        switch k {
        case .fiber: return Tile(value: value, note: "Ziel: ab 30 g", level: .plain)
        case .sugar: return Tile(value: value, note: "auch aus Obst", level: .plain)
        case .salt: return Tile(value: value, note: "höchstens 6 g", level: .plain)
        }
    }

    /// Satz unter den Kacheln, leer wenn alles bekannt ist
    var gap: String {
        if names.isEmpty { return "" }
        let more = names.count > 3 ? " und \(names.count - 3) mehr" : ""
        return "Unvollständig: \(names.prefix(3).joined(separator: ", "))\(more). Die Summen sind deshalb zu niedrig."
    }
}
