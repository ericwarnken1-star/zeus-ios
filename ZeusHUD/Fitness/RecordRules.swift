import Foundation

// Persönliche Rekorde für jede Übung, jede Sportart und alles, was man selbst messen will. Reine Regeln ohne Speicher und Netz,
// auf Android (fitness/RecordRules.kt), im Web (js/rekorde.js) und hier gleich, gemeinsame Fälle: tests/rekorde/testfaelle.json.
// Jeder Rekord hat einen Schlüssel, der auf allen Geräten gleich heißt: lift:<Übung>:<Einheit>, sport:<Sportart>:<Was>, own:<Name>:<Einheit>.

/// Nur bei `time` gewinnt der kleinere Wert.
enum RecUnit: String, Codable, CaseIterable, Identifiable {
    case kg, reps, secs, m, time, count
    var id: String { rawValue }
    var label: String {
        switch self {
        case .kg: return "Gewicht"
        case .reps: return "Wiederholungen"
        case .secs: return "Dauer"
        case .m: return "Strecke"
        case .time: return "Zeit"
        case .count: return "Punkte oder Anzahl"
        }
    }
    var hint: String {
        switch self {
        case .secs: return "Länger ist besser"
        case .m: return "Weiter ist besser"
        case .time: return "Schneller ist besser"
        default: return "Mehr ist besser"
        }
    }
}

/// Ein Versuch, `date` in ms. `detail`: der Satz hinter einem geschätzten Maximum, „80 kg × 5“
struct RecTry: Codable, Hashable {
    let key: String
    let unit: RecUnit
    let value: Double
    let date: Int64
    var detail: String?
}

/// Ein Rekord. `steps`: wie er gewachsen ist, der letzte Schritt ist der Rekord.
struct RecEntry: Hashable, Identifiable {
    let key: String
    let unit: RecUnit
    var steps: [RecTry]
    var id: String { key }
    var last: RecTry { steps[steps.count - 1] }
    var value: Double { last.value }
    var date: Int64 { last.date }
    var detail: String? { last.detail }
}

/// Von Hand eingetragen, record-own.json (auf allen Geräten gleich)
struct OwnRecord: Codable, Hashable, Identifiable {
    let id, key, title, unit: String
    let value: Double
    let date: Int64
    var detail: String?
}

enum RecordRules {
    private static let half = 21097.5, full = 42195.0
    private static let foot: [Double] = [1000, 5000, 10000, half, full], wheel: [Double] = [10000, 20000, 50000]
    private static let swim: [Double] = [500, 1000, 1500], row: [Double] = [1000, 2000, 5000]
    /// Feste Strecken je Sportart (m)
    static let dist: [String: [Double]] = [
        "run": foot, "trail": foot, "walk": Array(foot.prefix(3)), "hike": [5000, 10000, 20000], "wheelchair": Array(foot.prefix(3)), "cycle": wheel + [100_000],
        "mtb": wheel, "ebike": wheel, "indoorcycle": wheel, "swimpool": swim, "swimopen": swim, "rowing": row, "rowboat": row,
    ]
    /// Tempo (m/s), ab dem eine Messung nicht stimmen kann
    private static let fast: [String: Double] = ["run": 7.5, "trail": 7.5, "walk": 4, "hike": 4, "wheelchair": 10, "cycle": 20, "mtb": 20, "ebike": 20,
                                                 "indoorcycle": 25, "swimpool": 2.3, "swimopen": 2.3, "rowing": 7, "rowboat": 7]

    private static func round0(_ v: Double) -> Int { Int((v + 0.5).rounded(.down)) }
    /// Deutsche Zahl mit Tausenderpunkt
    private static func num(_ v: Double, _ digits: Int) -> String {
        let s = digits == 0 ? "\(round0(v))" : String(format: "%.\(digits)f", v), p = s.split(separator: ".")
        var whole = "", n = 0
        for c in p[0].reversed() { if n > 0, n % 3 == 0, c != "-" { whole.append(".") }; whole.append(c); n += 1 }
        return String(whole.reversed()) + (p.count > 1 ? "," + p[1] : "")
    }
    private static func hms(_ s: Int) -> String { s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60) }
    /// 5000.0 wird im Schlüssel „5000“, der Halbmarathon bleibt „21097.5“
    static func distKey(_ d: Double) -> String { d == d.rounded() ? "\(Int(d))" : "\(d)" }

    static func better(_ unit: RecUnit, _ a: Double, _ b: Double) -> Bool { unit == .time ? a < b - 0.01 : a > b + 0.01 }
    static func distName(_ d: Double) -> String { d == half ? "Halbmarathon" : d == full ? "Marathon" : d < 1000 ? "\(distKey(d)) m" : "\(distKey(d / 1000)) km" }

    static func fmt(_ unit: RecUnit, _ v: Double) -> String {
        switch unit {
        case .kg: return LiftRules.kg(v)
        case .reps: return "\(round0(v)) Wdh."
        case .secs: return v < 3600 ? LiftRules.secs(round0(v)) : hms(round0(v)) + " h"
        case .m: return v < 1000 ? "\(num(v, 0)) m" : "\(num(v / 1000, 2)) km"
        case .time: return hms(round0(v)) + (v < 3600 ? " min" : " h")
        case .count: return num(v, v == v.rounded() ? 0 : 1)
        }
    }

    /// „Klimmzüge am Stück“ wird zu „klimmzuge-am-stuck“
    static func slug(_ s: String) -> String {
        let t = s.precomposedStringWithCanonicalMapping.lowercased().replacingOccurrences(of: "ä", with: "a").replacingOccurrences(of: "ö", with: "o")
            .replacingOccurrences(of: "ü", with: "u").replacingOccurrences(of: "ß", with: "ss")
        var out = ""
        for c in t.unicodeScalars {
            if (97...122).contains(c.value) || (48...57).contains(c.value) { out.unicodeScalars.append(c) } else if !out.isEmpty, !out.hasSuffix("-") { out += "-" }
        }
        out = String(out.prefix(60))
        while out.hasSuffix("-") { out.removeLast() }
        return out
    }
    static func ownKey(_ name: String, _ unit: RecUnit) -> String? { let s = slug(name); return s.isEmpty ? nil : "own:\(s):\(unit.rawValue)" }

    static func parts(_ key: String) -> [String] { key.components(separatedBy: ":") }
    /// Einheit eines Schlüssels, nil bei fremden
    static func unit(_ key: String) -> RecUnit? {
        let p = parts(key), what = p.count > 2 ? p[2] : ""
        switch p[0] {
        case "sport": return what == "far" ? .m : what == "long" ? .secs : .time
        case "route": return .time
        default: return p.count < 2 || p[1].isEmpty ? nil : RecUnit(rawValue: what)
        }
    }

    /// `own`: Titel aus dem eigenen Eintrag
    static func title(_ key: String, exercise: (String) -> String, kind: (String) -> LiftKind, sport: (String) -> String, own: String? = nil) -> String {
        let p = parts(key), id = p.count > 1 ? p[1] : "", w = p.count > 2 ? p[2] : ""
        switch p[0] {
        case "lift": return exercise(id) + (w == "kg" && kind(id) != .kg ? " mit Gewicht" : "")
        case "sport": return sport(id) + (w == "far" ? ", längste Strecke" : w == "long" ? ", längste Zeit" : ", " + (Double(w).map(distName) ?? w))
        default: return own ?? id
        }
    }

    /// Ein Satz aus dem Kraft-Logbuch als Versuch. Mit Gewicht zählt das geschätzte Maximum.
    static func lift(_ kind: LiftKind, _ exercise: String, _ s: LiftRules.Work, date: Int64) -> RecTry? {
        guard kind != .cardio, s.reps > 0 else { return nil }
        let unit: RecUnit = s.kg > 0 ? .kg : kind == .time ? .secs : .reps
        return RecTry(key: "lift:\(exercise):\(unit.rawValue)", unit: unit, value: unit == .kg ? s.rm1 : Double(s.reps), date: date, detail: unit == .kg ? LiftRules.set(kind, s) : nil)
    }

    /// Schnellste Zeit über `d` Meter irgendwo auf der Strecke, nil wenn sie zu kurz ist. Pausen zählen nicht.
    static func effort(_ track: RaceTrack, _ d: Double, meters: Double, fast: Double) -> Double? {
        let q = meters > 0 ? track.length / meters : 1, len = d * (q > 0.9 && q < 1.1 ? q : 1)
        guard track.length >= len - 1e-6 else { return nil }
        var best: Double?
        track.each { m, sec in
            guard m >= len - 1e-6 else { return }
            let s = sec - track.seconds(at: max(0, m - len))
            if s > 0, d / s <= fast, s < best ?? .infinity { best = s }
        }
        return best
    }

    static func workout(sport: String, start: Int64, secs: Double, meters: Double, route: [RacePoint]) -> [RecTry] {
        var out: [RecTry] = []
        let top = fast[sport] ?? .greatestFiniteMagnitude
        func add(_ what: String, _ unit: RecUnit, _ v: Double) { out.append(RecTry(key: "sport:\(sport):\(what)", unit: unit, value: v, date: start)) }
        guard sport != "other", secs >= 60 else { return out }
        add("long", .secs, secs)
        guard meters >= 100, meters / secs <= top else { return out }
        add("far", .m, meters)
        let l = (dist[sport] ?? []).filter { meters >= $0 - 0.5 }
        guard !l.isEmpty else { return out }
        let t = RaceTrack(id: 0, route: route)
        for d in l {
            if let t { if let s = effort(t, d, meters: meters, fast: top) { add(distKey(d), .time, s) } }
            else if meters <= d * 1.05 { add(distKey(d), .time, secs * d / meters) }
        }
        return out
    }

    /// Alle Rekorde aus allen Versuchen, die neuesten zuerst
    static func board(_ tries: [RecTry]) -> [RecEntry] {
        var m: [String: RecEntry] = [:]
        // Gleiche Zeit: die Reihenfolge bleibt, wie sie war
        for (_, t) in tries.enumerated().sorted(by: { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }) {
            guard let e = m[t.key] else { m[t.key] = RecEntry(key: t.key, unit: t.unit, steps: [t]); continue }
            if better(t.unit, t.value, e.value) { m[t.key]?.steps.append(t) }
        }
        return m.values.sorted { $0.date != $1.date ? $0.date > $1.date : $0.key < $1.key }
    }

    /// Bester Versuch für einen Schlüssel in einem Zeitraum, für Duelle
    static func best(_ tries: [RecTry], key: String, from: Int64, to: Int64) -> RecEntry? { board(tries.filter { $0.key == key && $0.date >= from && $0.date < to }).first }

    /// Ein verbesserter Rekord mit dem Wert davor
    struct Beaten: Hashable, Identifiable { let entry: RecEntry; let old: Double; var id: String { entry.key } }

    /// Was hat der neue Versuch verbessert? Der allererste ist noch kein Rekord.
    static func beaten(_ before: [RecEntry], _ tries: [RecTry]) -> [Beaten] {
        let b = Dictionary(before.map { ($0.key, $0.value) }, uniquingKeysWith: { a, _ in a })
        return board(tries).compactMap { e in b[e.key].flatMap { better(e.unit, e.value, $0) ? Beaten(entry: e, old: $0) : nil } }
    }

    /// „2,5 kg mehr“, „12 s schneller“
    static func gain(_ unit: RecUnit, _ now: Double, _ old: Double) -> String {
        let d = abs(now - old)
        switch unit {
        case .time: return (d < 60 ? "\(max(1, round0(d))) s" : fmt(unit, d)) + " schneller"
        case .secs: return fmt(unit, max(1, d)) + " länger"
        case .m: return fmt(unit, d) + " weiter"
        default: return fmt(unit, d) + " mehr"
        }
    }

    /// Eingabe „25:10“, „1:02:30“ oder „45“ (Sekunden)
    static func seconds(_ text: String) -> Int? {
        let p = text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: ":")
        let n = p.compactMap { s in (1...4).contains(s.count) && s.utf8.allSatisfy { (48...57).contains($0) } ? Int(s) : nil }
        guard p.count <= 3, n.count == p.count, n.dropFirst().allSatisfy({ $0 < 60 }) else { return nil }
        let s = n.reduce(0) { $0 * 60 + $1 }
        return s > 0 ? s : nil
    }

    /// Was bei einer Übung zählen kann, das Übliche zuerst
    static func units(for kind: LiftKind) -> [RecUnit] {
        switch kind {
        case .time: return [.secs, .kg]
        case .body: return [.reps, .kg, .secs]
        case .cardio: return [.time, .m, .secs]
        case .kg: return [.kg, .reps, .secs]
        }
    }
}
