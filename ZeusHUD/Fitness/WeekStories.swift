import Foundation

/// Welche Woche als Story gezeigt wird und woher ihre Werte kommen. Die Regeln für die Bilder stehen in WeekStory.swift.
/// Auch diese Datei kommt ohne SwiftUI aus und wird in tests/wochenstory geprüft. Muss auf Android (fitness/WeekStories.kt) gleich bleiben.
enum WeekStories {
    /// Sonntags ab dieser Stunde gibt es die neue Story, zusammen mit der Mitteilung
    static let hour = 19
    /// So viele frühere Wochen stehen auf der Seite
    static let earlier = 4

    private static var cal: Calendar { Calendar.current }
    private static func plus(_ d: Date, _ days: Int) -> Date { cal.date(byAdding: .day, value: days, to: d) ?? d.addingTimeInterval(Double(days) * 86_400) }

    static func monday(_ d: Date) -> Date { plus(cal.startOfDay(for: d), -((cal.component(.weekday, from: d) + 5) % 7)) }
    /// „2026-12-21“
    static func key(_ d: Date) -> String { let c = cal.dateComponents([.year, .month, .day], from: d); return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!) }

    /// Montag der neuesten Woche mit Story: am Sonntag ab 19 Uhr die laufende, sonst die letzte ganze
    static func latest(_ now: Date = Date()) -> Date { let m = monday(now); return now >= release(m) ? m : plus(m, -7) }
    /// Montage der gezeigten Wochen, die neueste zuerst
    static func shown(_ now: Date = Date()) -> [Date] { let m = latest(now); return (0...earlier).map { plus(m, -7 * $0) } }
    /// Sonntag 19 Uhr der Woche ab `monday`
    static func release(_ monday: Date) -> Date { let s = plus(monday, 6); return cal.date(bySettingHour: hour, minute: 0, second: 0, of: s) ?? s }
    /// Hinweis auf der Startseite: von Sonntag 19 Uhr bis Dienstagabend, bis die Story angesehen oder weggetippt ist
    static func fresh(seen: String, _ now: Date = Date()) -> Bool { let m = latest(now); return seen < key(m) && now < plus(m, 9) }

    /// Tageswerte aus Apple Health
    struct Health { var steps: [Date: Double] = [:], sleep: [Date: Double] = [:], resting: [Date: Double] = [:], pulse: [Date: Double] = [:] }
    struct Source {
        var history: HistoryData, live: LiveLog, pulse: [Sample] = [], workouts: [LoggedWorkout], sets: [LiftSet], water: [Sample]
        var waterGoal: Double, stepGoal: Int
        var routes: [String: [[Double]]] = [:], health: Health?
    }

    /// Alle Werte der Woche ab `first`. Rechnet nur, liest nichts nach. `sport` und `exercise` machen aus Kürzeln Namen.
    static func data(_ first: Date, _ s: Source, now: Date = Date(), sport: (String) -> String, exercise: (String) -> String) -> WeekData {
        let days = (-7...6).map { plus(first, $0) }, before = days[0], end = plus(first, 7), h = s.health
        func week<T>(_ m: [Date: T], _ zero: T, _ offset: Int) -> [T] { days[offset..<(offset + 7)].map { m[$0] ?? zero } }
        func index(_ t: Date) -> Int { (days.firstIndex(of: cal.startOfDay(for: t)) ?? 7) - 7 }
        func mean(_ l: [Double]) -> Double { l.isEmpty ? 0 : l.reduce(0, +) / Double(l.count) }

        // Apple Health ergänzt, wo die Uhr nichts hat, wie im Bericht
        var steps: [Date: Int] = [:]
        for b in s.history.steps { steps[cal.startOfDay(for: b.t), default: 0] += b.steps }
        for (d, v) in h?.steps ?? [:] { steps[d] = max(steps[d] ?? 0, Int(v)) }
        let sleep = s.history.sleepHours().merging(h?.sleep ?? [:]) { watch, _ in watch }
        var drunk: [Date: Double] = [:]
        for w in s.water where w.t >= before && w.t < end { drunk[cal.startOfDay(for: w.t), default: 0] += w.v }
        func resting(_ from: Date, _ to: Date) -> Double {
            let own = s.live.restingHR.filter { $0.t >= from && $0.t < to }.map(\.v)
            return mean(own.isEmpty ? (h?.resting ?? [:]).filter { $0.key >= from && $0.key < to }.map(\.value) : own)
        }
        // Puls je Stunde mitteln, damit ein Training mit vielen Messungen nicht mehr zählt. Unter einem Tag Messzeit wäre es geraten.
        var byHour: [Int: [Double]] = [:]
        for x in s.history.hr + s.pulse where x.t >= first && x.t < end && x.v > 0 { byHour[Int(x.t.timeIntervalSince1970 / 3600), default: []].append(x.v) }
        let hours = byHour.values.map { mean($0) }
        let daily = (h?.pulse ?? [:]).filter { $0.key >= first && $0.key < end }.map(\.value)
        let pulse = hours.count >= 24 ? mean(hours) : daily.count >= 3 ? mean(daily) : 0

        let done = s.workouts.filter { $0.start >= first && $0.start < end }.sorted { $0.start < $1.start }, minutes = { (w: LoggedWorkout) in Int(w.seconds / 60) }
        var far = -1
        for (i, w) in done.enumerated() where far < 0 || (w.meters ?? 0) > (done[far].meters ?? 0) { far = i }
        let route = far < 0 ? [] : s.routes[routeKey(done[far].start)] ?? []
        // Rekord wie im Kraft-Logbuch: besser als alles davor bei dieser Übung
        var best: [String: Double] = [:], lifts: [WeekLift] = []
        for x in s.sets.sorted(by: { $0.date < $1.date }) {
            let old = best[x.exercise]
            if x.date >= first && x.date < end { lifts.append(WeekLift(day: index(x.date), name: exercise(x.exercise), kg: x.kg, reps: x.reps, record: old.map { x.oneRM > $0 + 0.01 } ?? false)) }
            best[x.exercise] = max(old ?? 0, x.oneRM)
        }
        return WeekData(
            monday: key(first), minutes: max(0, Int(min(now, end).timeIntervalSince(first) / 60)),
            stepGoal: s.stepGoal, steps: week(steps, 0, 7), stepsBefore: week(steps, 0, 0), stepsBest: steps.filter { $0.key < first }.values.max() ?? 0,
            sleep: week(sleep, 0, 7), sleepBefore: week(sleep, 0, 0), waterGoal: s.waterGoal, water: week(drunk, 0, 7), waterBefore: week(drunk, 0, 0),
            pulse: pulse, resting: resting(first, end), restingBefore: resting(before, first),
            trainings: done.map { WeekTraining(day: index($0.start), minute: cal.component(.hour, from: $0.start) * 60 + cal.component(.minute, from: $0.start), sport: sport($0.kind), min: minutes($0), meters: $0.meters ?? 0) },
            trainMinBefore: s.workouts.filter { $0.start >= before && $0.start < first }.reduce(0) { $0 + minutes($1) },
            farBefore: s.workouts.filter { $0.start < first }.compactMap(\.meters).max() ?? 0,
            lifts: lifts, routeOf: route.count >= 8 ? far : -1, route: route)
    }

    // MARK: Strecken

    static let routeFile = "weekroutes.json"
    static func routeKey(_ start: Date) -> String { String(Int(start.timeIntervalSince1970)) }
    /// Form einer Strecke ohne ihren Ort: verschoben zum Punkt 0/0 und auf 200 Punkte ausgedünnt. `points`: Breite und Länge in Grad
    static func shape(_ points: [(lat: Double, lon: Double)]) -> [[Double]] {
        guard let a = points.first, points.count >= 8 else { return [] }
        let step = max(1, Int((Double(points.count) / 200).rounded(.up))), k = cos(a.lat * .pi / 180)
        func r(_ v: Double) -> Double { (v * 1e6).rounded() / 1e6 }
        return points.enumerated().filter { $0.offset % step == 0 || $0.offset == points.count - 1 }.map { [r($0.element.lat - a.lat), r(($0.element.lon - a.lon) * k)] }
    }
    /// Die Strecke selbst liegt nur in Apple Health. Für die Story reicht ihre Form, und die nur so lange, wie Wochen gezeigt werden.
    static func keep(_ points: [(lat: Double, lon: Double)], of start: Date) {
        let form = shape(points)
        guard !form.isEmpty else { return }
        let old = Date().addingTimeInterval(-Double(earlier + 2) * 7 * 86_400).timeIntervalSince1970
        var all = (Storage.load(routeFile, as: [String: [[Double]]].self) ?? [:]).filter { (Double($0.key) ?? 0) >= old }
        all[routeKey(start)] = form
        Storage.save(all, routeFile)
    }
}
