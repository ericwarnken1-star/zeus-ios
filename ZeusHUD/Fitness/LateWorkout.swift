import Foundation

/// Ein vergessenes Training von Hand nachtragen. Diese Regeln müssen auf Android (fitness/LateWorkout.kt), iPhone
/// und im Web (js/nachtragen.js) gleich bleiben. Ohne SwiftUI, damit `tests/nachtragen` sie ohne Mac prüfen kann.
enum LateWorkout {
    /// Kürzer als eine Minute oder länger als ein Tag gibt es nicht
    static let minutes = 1...1440
    static let km = 0.0...1000.0
    static let kcal = 1...20_000
    static let pulse = 30...240
    /// So alt darf ein Training sein, damit es noch in den Feed der Freunde kommt
    static let feedAge: TimeInterval = 48 * 3600
    /// Sportarten ohne GPS, bei denen eine Strecke Sinn ergibt
    static let distanceIndoors: Set<String> = ["indoorcycle", "rowing", "elliptical", "swimpool"]

    /// Uhrzeit an einem Tag, `minute` seit Mitternacht (auch bei der Zeitumstellung richtig)
    static func at(_ day: Date, _ minute: Int, _ cal: Calendar = .current) -> Date {
        cal.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day) ?? cal.startOfDay(for: day)
    }

    /// Vorschlag für den Beginn: heute gerade fertig geworden, an anderen Tagen 18 Uhr
    static func start(day: Date, minutes: Int, now: Date, _ cal: Calendar = .current) -> Date {
        guard cal.isDate(day, inSameDayAs: now) else { return at(day, 18 * 60, cal) }
        let five = ((now.timeIntervalSince1970 - Double(minutes) * 60) / 300).rounded(.down) * 300
        return max(cal.startOfDay(for: day), Date(timeIntervalSince1970: five))
    }

    /// Kalorien: mit Puls aus dem Puls, sonst über den MET-Wert der Sportart
    static func burned(met: Double, minutes: Int, kg: Double, age: Int, male: Bool?, pulse: Int?) -> Int {
        let byPulse = pulse.map { PulseMath.kcalPerMin(bpm: $0, kg: kg, age: age, male: male) * Double(minutes) } ?? 0
        return Int((byPulse > 0 ? byPulse : met * kg * Double(minutes) / 60).rounded())
    }

    /// Was noch nicht stimmt, oder nil
    static func problem(start: Date, minutes m: Int?, now: Date) -> String? {
        guard let m, minutes.contains(m) else { return "Gib eine Dauer zwischen 1 und \(minutes.upperBound) Minuten ein." }
        if start.addingTimeInterval(Double(m) * 60) > now { return "Dann wäre das Training jetzt noch nicht zu Ende. Wähl einen früheren Beginn oder eine kürzere Dauer." }
        return nil
    }

    /// Nummer des Trainings, das sich mit dieser Zeit überschneidet
    static func overlap(_ list: [(start: Date, end: Date)], _ start: Date, _ end: Date) -> Int? {
        list.firstIndex { $0.start < end && start < $0.end }
    }

    /// Zwei Trainings dürfen nicht in derselben Sekunde beginnen, daran erkennt die App sie
    static func freeStart(_ starts: [Date], _ start: Date) -> Date {
        let taken = Set(starts.map { Int($0.timeIntervalSince1970) })
        var t = start
        while taken.contains(Int(t.timeIntervalSince1970)) { t = t.addingTimeInterval(1) }
        return t
    }

    /// „1 Std. 30 Min.“
    static func length(_ m: Int) -> String {
        [m >= 60 ? "\(m / 60) Std." : nil, m % 60 > 0 || m < 60 ? "\(m % 60) Min." : nil].compactMap { $0 }.joined(separator: " ")
    }

    /// Tag in Worten: heute, gestern, sonst Wochentag mit Datum (und Jahr, wenn es ein anderes ist)
    static func dayWords(_ day: Date, now: Date, _ cal: Calendar = .current) -> String {
        if cal.isDate(day, inSameDayAs: now) { return "heute" }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(day, inSameDayAs: y) { return "gestern" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE"); f.calendar = cal; f.timeZone = cal.timeZone
        f.dateFormat = cal.component(.year, from: day) == cal.component(.year, from: now) ? "EEEE, d. MMMM" : "EEEE, d. MMMM yyyy"
        return f.string(from: day)
    }
}
