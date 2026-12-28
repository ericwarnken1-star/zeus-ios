import Foundation

/// Wie lange die Packung noch reicht. Gleiche Regeln auf Android (fitness/MedStock.kt) und im Web (js/logic.js), gemeinsame Testfälle: tests/gesundheit/testfaelle.json
enum MedStock {
    /// `days`: volle Tage nach heute, `low`: reicht höchstens noch eine Woche
    struct Info: Hashable { let days: Int, text: String; var low: Bool { days <= 7 } }

    private static let german = Locale(identifier: "de_DE")
    static func num(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...3)).locale(german)) }

    /// `stock`: Stück in der Packung, `per`: Stück je Einnahme, `times`: Einnahmen am Tag, `open`: davon heute noch offen
    static func info(stock: Double, per: Double, times: Int, open: Int, today: Date = Date()) -> Info {
        let n = per > 0 ? Int((stock / per + 1e-6).rounded(.down)) : 0, have = "Noch \(num(stock)) Stück"
        if stock <= 0 { return Info(days: 0, text: "Packung leer") }
        if n == 0 { return Info(days: 0, text: have + ", zu wenig für die nächste Einnahme") }
        if n < open { return Info(days: -1, text: have + ", reicht heute nicht mehr") }
        let days = (n - open) / max(1, times)
        return Info(days: days, text: "\(have), reicht bis " + (days == 0 ? "heute" : days == 1 ? "morgen" : date(days, today)))
    }

    private static func date(_ days: Int, _ today: Date) -> String {
        let d = Calendar.current.date(byAdding: .day, value: days, to: today) ?? today
        let f = Date.FormatStyle(locale: german).day().month(.wide)
        return d.formatted(days > 300 ? f.year() : f)
    }
}
