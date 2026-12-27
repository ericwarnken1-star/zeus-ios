import Foundation

/// Öffnungszeiten lesen: „Jetzt geöffnet bis 18:00“. Was sich nicht sicher lesen lässt, bleibt ohne Hinweis.
/// Gleiche Regeln auf Android (fitness/OpenHours.kt) und im Web (js/discover.js), gemeinsame Testfälle: tests/gesundheit/testfaelle.json
enum OpenHours {
    struct Status: Hashable, Sendable { let open: Bool, text: String }
    private struct Span { let a: Int, b: Int }
    /// Je Tag die Zeiten in Minuten (0 = Montag, 7 = Feiertag). `holiday`: Steht etwas zu Feiertagen da?
    private struct Week { var days: [[Span]], holiday: Bool }

    private static let short = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So", "Feiertag"]
    private static let long = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]
    private static let day = 1440

    private static func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    private static func minute(_ s: String) -> Int? {
        let p = s.components(separatedBy: ":")
        guard p.count == 2, (1...2).contains(p[0].count), p[1].count == 2, p.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }), let h = Int(p[0]), let m = Int(p[1]) else { return nil }
        return h * 60 + m <= day ? h * 60 + m : nil
    }

    /// „Mo“, „Mo–Fr“ oder „Feiertag“ als Nummern, sonst nil
    private static func days(_ w: String) -> [Int]? {
        let p = w.components(separatedBy: "–").compactMap { short.firstIndex(of: $0) }
        guard let a = p.first, let b = p.last, p.count <= 2, p.count == w.components(separatedBy: "–").count else { return nil }
        if a == b { return [a] }
        if a > 6 || b > 6 { return nil }
        return (0...((b - a + 7) % 7)).map { (a + $0) % 7 }
    }

    /// nil = nicht sicher lesbar
    private static func parse(_ text: String) -> Week? {
        if trim(text) == "Immer offen" { return Week(days: Array(repeating: [Span(a: 0, b: day)], count: 8), holiday: true) }
        var week = Week(days: Array(repeating: [], count: 8), holiday: false), known = false
        for rule in text.components(separatedBy: ";") {
            var spans = [[Span]?](repeating: nil, count: 8), set: [Int] = [], used = false
            for raw in rule.components(separatedBy: ",") {
                var rest = trim(raw)
                let w = rest.components(separatedBy: " ")[0]
                if let d = days(w) {
                    if used { set = []; used = false }
                    set += d
                    rest = trim(String(rest.dropFirst(w.count)))
                    if rest.isEmpty { continue }
                }
                let ends = rest.components(separatedBy: "–"), p = ends.compactMap(minute), time = ends.count == 2 && p.count == 2
                let low = rest.lowercased(), wish = !time && ["vereinbarung", "absprache", "anfrage"].contains { low.contains($0) }
                if !time && !wish && rest != "zu" { return nil }
                // Ohne Tag davor gilt die Zeit für alle Tage, „nach Vereinbarung“ allein sagt nichts
                if set.isEmpty { if wish { continue }; set = Array(0..<8) }
                used = true
                if time { known = true }
                for i in set {
                    var l = spans[i] ?? []
                    if time { l.append(Span(a: p[0], b: p[1] > p[0] ? p[1] : p[1] + day)) } else if rest == "zu" { l = [] }
                    spans[i] = l
                }
            }
            if !set.isEmpty && !used { return nil }
            for (i, l) in spans.enumerated() {
                guard let l else { continue }
                week.days[i] = l.sorted { $0.a < $1.a }
                if i == 7 { week.holiday = true }
            }
        }
        return known ? week : nil
    }

    // MARK: Feiertage

    private static let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = .current; return c }()

    private static func easter(_ y: Int) -> Date {
        let a = y % 19, b = y / 100, c = y % 100
        let h = (19 * a + b - b / 4 - (b - (b + 8) / 25 + 1) / 3 + 15) % 30, l = (32 + 2 * (b % 4) + 2 * (c / 4) - h - c % 4) % 7
        let m = h + l - 7 * ((a + 11 * h + 22 * l) / 451) + 114
        return cal.date(from: DateComponents(year: y, month: m / 31, day: m % 31 + 1))!
    }

    /// 0 = gewöhnlicher Tag, 1 = Feiertag in ganz Deutschland, 2 = nur in manchen Ländern oder Heiligabend und Silvester
    private static func kind(_ d: Date) -> Int {
        let c = cal.dateComponents([.year, .month, .day, .weekday], from: d), k = "\(c.day!).\(c.month!)"
        let e = cal.dateComponents([.day], from: easter(c.year!), to: d).day!
        if ["1.1", "1.5", "3.10", "25.12", "26.12"].contains(k) || [-2, 0, 1, 39, 49, 50].contains(e) { return 1 }
        // Buß- und Bettag: der Mittwoch vom 16. bis 22. November
        let some = ["6.1", "8.3", "15.8", "20.9", "31.10", "1.11", "24.12", "31.12"].contains(k) || e == 60 || (c.month! == 11 && c.weekday! == 4 && (16...22).contains(c.day!))
        return some ? 2 : 0
    }

    // MARK: Jetzt

    private static func clock(_ m: Int) -> String { let t = m == day ? day : m % day; return "\(t / 60):" + String(format: "%02d", t % 60) }

    /// nil = Die Zeiten sind nicht sicher zu lesen
    static func status(_ text: String, now: Date = Date()) -> Status? {
        guard let x = parse(text) else { return nil }
        if x.days.prefix(7).allSatisfy({ $0.contains { $0.a == 0 && $0.b == day } }) { return Status(open: true, text: "Rund um die Uhr geöffnet") }
        let today = cal.startOfDay(for: now)
        func date(_ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: today)! }
        /// 0 = Montag
        func weekday(_ d: Date) -> Int { (cal.component(.weekday, from: d) + 5) % 7 }
        func spans(_ n: Int) -> [Span]? {
            let d = date(n)
            switch kind(d) { case 0: return x.days[weekday(d)]; case 1: return x.holiday ? x.days[7] : nil; default: return nil }
        }
        let min = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        var end = -1
        // Auch die Zeiten von gestern, die über Mitternacht gehen, und Zeiten, die aneinander anschließen
        func grow(_ n: Int, _ at: Int) { for s in spans(n) ?? [] where s.a + n * day <= at && s.b + n * day > max(at, end) { end = s.b + n * day } }
        grow(-1, min); grow(0, min)
        if end >= 0 {
            for _ in 0..<20 { let was = end, n = was / day; grow(n - 1, was); grow(n, was); if end == was { break } }
            return Status(open: true, text: end - min > day ? "Jetzt geöffnet" : "Jetzt geöffnet bis \(clock(end))")
        }
        if spans(0) == nil { return nil }
        for n in 0..<8 {
            guard let l = spans(n) else { break }
            guard let t = l.first(where: { n > 0 || $0.a > min }) else { continue }
            let name = n == 0 ? "" : n == 1 ? "morgen " : (n == 7 ? "nächsten " : "") + long[weekday(date(n))] + " "
            return Status(open: false, text: "Geschlossen, öffnet \(name)um \(clock(t.a))")
        }
        return Status(open: false, text: "Gerade geschlossen")
    }
}
