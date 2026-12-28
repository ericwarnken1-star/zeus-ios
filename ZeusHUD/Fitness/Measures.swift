import Foundation

/// Körpermaße: Umfang von Bauch, Hüfte, Brust, Oberarm und Oberschenkel in cm, höchstens ein Wert je Stelle und Tag.
/// Reine Regeln, Vorlage ist koerpermasse.js, gemeinsame Testfälle in tests/koerper/testfaelle.json. Bleibt nur auf dem iPhone (wie die Stimmung).
enum Measures {
    /// `how`: so misst man richtig
    struct Part: Identifiable, Equatable { let id: String, name: String, how: String }
    static let parts = [
        Part(id: "waist", name: "Bauch", how: "auf Höhe des Bauchnabels, locker ausgeatmet"), Part(id: "hip", name: "Hüfte", how: "an der breitesten Stelle"),
        Part(id: "chest", name: "Brust", how: "an der breitesten Stelle, Arme hängen lassen"), Part(id: "arm", name: "Oberarm", how: "an der dicksten Stelle, Arm locker"),
        Part(id: "thigh", name: "Oberschenkel", how: "an der dicksten Stelle, im Stehen"),
    ]

    /// Alle Maße eines Tages. `d` ist eine fortlaufende Tagesnummer.
    struct Entry: Codable, Equatable { let d: Int; var v: [String: Double] }
    struct Point: Equatable { let d: Int, v: Double }

    private static let months = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]
    private static func round(_ x: Double) -> Double { (x * 10 + 0.5).rounded(.down) / 10 }
    static func one(_ x: Double) -> String {
        let s = String(format: "%.1f", round(x)).replacingOccurrences(of: ".", with: ",")
        return s.hasSuffix(",0") ? String(s.dropLast(2)) : s
    }

    /// Eingabe in cm mit einer Nachkommastelle, nil wenn das kein glaubhafter Umfang ist
    static func parse(_ text: String) -> Double? {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard s.range(of: "^[0-9]{1,3}(\\.[0-9]*)?$", options: .regularExpression) != nil, let x = Double(s.hasSuffix(".") ? s + "0" : s) else { return nil }
        let v = round(x)
        return (10...250).contains(v) ? v : nil
    }

    /// Neue Werte ersetzen die vom selben Tag, die übrigen Stellen bleiben.
    static func put(_ log: [Entry], _ d: Int, _ values: [String: Double]) -> [Entry] {
        let old = log.first { $0.d == d }?.v ?? [:]
        return (log.filter { $0.d != d } + [Entry(d: d, v: old.merging(values) { $1 })]).sorted { $0.d < $1.d }
    }
    /// Einen Wert löschen, leere Tage verschwinden
    static func remove(_ log: [Entry], _ d: Int, _ part: String) -> [Entry] {
        log.map { e in var n = e; if e.d == d { n.v[part] = nil }; return n }.filter { !$0.v.isEmpty }
    }
    static func series(_ log: [Entry], _ part: String) -> [Point] { log.compactMap { e in e.v[part].map { Point(d: e.d, v: $0) } } }
    static func last(_ log: [Entry], _ part: String) -> Point? { series(log, part).last }

    private static let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0) ?? .current; return c }()
    /// Fortlaufende Tagesnummer als „1. November 2026“
    static func date(_ d: Int) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(d) * 86_400))
        return "\(c.day ?? 1). \(months[(c.month ?? 1) - 1]) \(c.year ?? 1970)"
    }

    /// „3,5 cm weniger seit dem 1. November 2026“, nil solange es nur einen Wert gibt
    static func change(_ log: [Entry], _ part: String) -> String? {
        let s = series(log, part)
        guard s.count > 1, let a = s.first, let b = s.last else { return nil }
        let x = round(abs(b.v - a.v))
        return x < 0.1 ? "Unverändert seit dem \(date(a.d))" : "\(one(x)) cm \(b.v < a.v ? "weniger" : "mehr") seit dem \(date(a.d))"
    }
    /// Zeile unter dem Gewicht: der Bauch zuerst, sonst die erste gemessene Stelle. nil ohne Werte
    static func summary(_ log: [Entry]) -> String? {
        for p in parts { if let l = last(log, p.id) { return "\(p.name) \(one(l.v)) cm" + (change(log, p.id).map { ", " + $0.replacingOccurrences(of: "Unverändert", with: "unverändert") } ?? "") } }
        return nil
    }
}
