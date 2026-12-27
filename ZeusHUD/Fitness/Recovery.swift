import Foundation
import HealthKit
import SwiftUI

/// Tagesform (0–100), Belastung (0–21), Schlaf-Score (0–100) und Schlafenszeit-Empfehlung.
/// Lokal berechnet aus den Daten der Uhr und Apple Health, im Vergleich zu deinem eigenen Durchschnitt.
struct DayScores {
    var readiness: Int?
    var readinessText = ""
    var strain: Double = 0
    var strainTarget: ClosedRange<Double> = 8...14
    var sleepScore: Int?
    var sleepHours: Double?
    var sleepDebt: Double = 0
    var bedtime: Date?
    var hrv: Double?
    var hrvBase: Double?
    var restingHR: Double?
    var restingBase: Double?
    var sick = false
}

enum Recovery {
    private static let cal = Calendar.current

    /// Schlaf-Score einer Nacht: Dauer (50), Tief+REM-Anteil (25), wenig Wachphasen (15), Regelmäßigkeit (10)
    static func sleepScore(segments: [SleepSegment], usualBed: Double?) -> (Int, Double)? {
        let asleep = segments.filter { $0.stage != .awake }
        guard !asleep.isEmpty else { return nil }
        let h = asleep.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) } / 3600
        guard h > 1 else { return nil }
        let deepRem = asleep.filter { $0.stage == .deep || $0.stage == .rem }.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) } / 3600
        let awake = segments.filter { $0.stage == .awake }.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) } / 3600
        var s = min(1, h / 8) * 50
        s += min(1, (deepRem / h) / 0.4) * 25
        s += max(0, 1 - awake / 1.0) * 15
        if let usual = usualBed, let first = asleep.map(\.start).min() {
            let m = minutes(first)
            s += max(0, 1 - abs(m - usual) / 90) * 10
        } else { s += 7 }
        return (Int(s.rounded()), h)
    }

    /// Minuten seit 12 Uhr mittags (damit 23:00 und 01:00 nah beieinander liegen)
    static func minutes(_ d: Date) -> Double {
        var m = Double(cal.component(.hour, from: d) * 60 + cal.component(.minute, from: d))
        if m < 12 * 60 { m += 24 * 60 }
        return m
    }

    /// Belastung nach TRIMP: Minuten pro Pulszone gewichtet, auf 0–21 skaliert (wie bei Whoop)
    static func strain(hr: [Sample], on day: Date, maxHR: Int) -> Double {
        // Mit festen Grenzen statt Kalender je Wert: der Verlauf kann Hunderttausende Werte haben
        let from = cal.startOfDay(for: day), to = cal.date(byAdding: .day, value: 1, to: from)!
        let pts = hr.filter { $0.t >= from && $0.t < to }.sorted { $0.t < $1.t }
        guard pts.count > 1 else { return 0 }
        var trimp = 0.0
        for i in 1..<pts.count {
            let dt = min(10, pts[i].t.timeIntervalSince(pts[i - 1].t) / 60)
            let p = pts[i].v / Double(maxHR)
            let w: Double = p < 0.5 ? 0 : p < 0.6 ? 1 : p < 0.7 ? 2 : p < 0.8 ? 3 : p < 0.9 ? 4 : 5
            trimp += w * dt
        }
        return min(21, 21 * (1 - exp(-trimp / 220)))
    }

    static func compute(history h: HistoryData, live: LiveLog, liveHR: [Sample], age: Int, hrv: (today: Double?, base: Double?), healthResting: [Date: Double]) -> DayScores {
        var d = DayScores()
        let today = cal.startOfDay(for: Date())
        // Schlaf: Nacht, die heute endet
        let nights = Dictionary(grouping: h.sleep.filter { $0.end > today.addingTimeInterval(-20 * 86_400) }, by: \.night)
        let beds = nights.filter { $0.key < today && $0.key > today.addingTimeInterval(-14 * 86_400) }
            .compactMap { $0.value.filter { $0.stage != .awake }.map(\.start).min() }.map(minutes)
        let usualBed = beds.count >= 3 ? beds.reduce(0, +) / Double(beds.count) : nil
        if let last = nights[today], let (score, hours) = sleepScore(segments: last, usualBed: usualBed) {
            d.sleepScore = score; d.sleepHours = hours
        }
        // Schlafschuld der letzten 7 Nächte (Bedarf 8 h)
        var debt = 0.0
        for i in 0..<7 {
            let n = cal.date(byAdding: .day, value: -i, to: today)!
            if let segs = nights[n] {
                let hrs = segs.filter { $0.stage != .awake }.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) } / 3600
                debt += max(0, 8 - hrs)
            }
        }
        d.sleepDebt = debt
        // Schlafenszeit-Empfehlung: übliche Aufwachzeit minus (8 h + 1/7 der Schuld) minus 15 min Einschlafen
        let wakes = nights.filter { $0.key > today.addingTimeInterval(-8 * 86_400) }.compactMap { $0.value.map(\.end).max() }
        if !wakes.isEmpty {
            let wm = wakes.map { Double(cal.component(.hour, from: $0) * 60 + cal.component(.minute, from: $0)) }.reduce(0, +) / Double(wakes.count)
            let need = 8 * 60 + min(90, debt * 60 / 7) + 15
            var bedMin = wm - need
            while bedMin < 0 { bedMin += 24 * 60 }
            d.bedtime = cal.date(bySettingHour: Int(bedMin) / 60, minute: Int(bedMin) % 60, second: 0, of: Date())
        }
        // Ruhepuls: Uhr, sonst Health
        var rhr: [Date: Double] = healthResting
        for r in live.restingHR { rhr[cal.startOfDay(for: r.t)] = r.v }
        d.restingHR = rhr[today] ?? rhr[cal.date(byAdding: .day, value: -1, to: today)!]
        let base = rhr.filter { $0.key < today && $0.key > today.addingTimeInterval(-30 * 86_400) }.map(\.value)
        d.restingBase = base.count >= 3 ? base.reduce(0, +) / Double(base.count) : nil
        d.hrv = hrv.today; d.hrvBase = hrv.base

        // Belastung heute und gestern
        let maxHR = 220 - age
        let allHR = h.hr + liveHR
        d.strain = strain(hr: allHR, on: Date(), maxHR: maxHR)
        let yesterdayStrain = strain(hr: allHR, on: cal.date(byAdding: .day, value: -1, to: Date())!, maxHR: maxHR)

        // Tagesform
        var score = 60.0, parts = 0
        if let s = d.sleepScore { score += (Double(s) - 70) * 0.5; parts += 1 }
        if let r = d.restingHR, let b = d.restingBase { score -= (r - b) * 3; parts += 1 }
        if let v = d.hrv, let b = d.hrvBase, b > 0 { score += (v / b - 1) * 80; parts += 1 }
        score -= max(0, yesterdayStrain - 14) * 3
        score -= min(15, debt * 2)
        if parts > 0 {
            let r = Int(max(1, min(100, score)).rounded())
            d.readiness = r
            switch r {
            case 67...: d.readinessText = "Top erholt. Heute darfst du Gas geben."; d.strainTarget = 14...18
            case 34..<67: d.readinessText = "Mittel erholt. Normales Training ist okay, höre auf deinen Körper."; d.strainTarget = 9...14
            default: d.readinessText = "Wenig erholt. Heute lieber locker: Spaziergang, Mobility, früh schlafen."; d.strainTarget = 0...8
            }
        }
        // Krankheits-Frühwarnung: Ruhepuls deutlich hoch UND HRV deutlich niedrig (oder Atmung hoch)
        let respRecent = live.resp.filter { $0.t > Date().addingTimeInterval(-86_400) }.map(\.v)
        let respBase = live.resp.filter { $0.t < Date().addingTimeInterval(-86_400) }.map(\.v)
        let respHigh = !respRecent.isEmpty && respBase.count >= 5 && (respRecent.reduce(0, +) / Double(respRecent.count)) > (respBase.reduce(0, +) / Double(respBase.count)) + 2
        if let r = d.restingHR, let b = d.restingBase, r > b + 6 {
            if let v = d.hrv, let hb = d.hrvBase, v < hb * 0.8 { d.sick = true }
            if respHigh { d.sick = true }
        }
        return d
    }

    /// Tagesform von heute mit HRV und Ruhepuls aus Apple Health, auf jeder Seite gleich gerechnet
    @MainActor static func today(_ w: WatchManager) -> DayScores {
        let h = RecoveryHealth.shared
        return compute(history: w.history, live: w.live, liveHR: w.liveHR, age: w.workout.age, hrv: h.hrv, healthResting: h.resting)
    }

    // MARK: HRV aus Apple Health (falls vorhanden, z. B. von anderen Geräten)
    static func hrv() async -> (Double?, Double?) {
        let store = HealthExporter.shared.store
        let type = HKQuantityType(.heartRateVariabilitySDNN)
        func avg(from: Date, to: Date) async -> Double? {
            await withCheckedContinuation { c in
                let q = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: HKQuery.predicateForSamples(withStart: from, end: to), options: .discreteAverage) { _, s, _ in
                    c.resume(returning: s?.averageQuantity()?.doubleValue(for: .secondUnit(with: .milli)))
                }
                store.execute(q)
            }
        }
        let now = Date(), day = now.addingTimeInterval(-86_400)
        return (await avg(from: day, to: now), await avg(from: now.addingTimeInterval(-30 * 86_400), to: day))
    }

    /// nil: Apple Health ließ sich gerade nicht lesen
    static func healthResting() async -> [Date: Double]? {
        let r = HealthReader()
        await r.load(days: 30)
        guard r.complete else { return nil }
        var out: [Date: Double] = [:]
        for x in r.resting { out[x.day] = x.value }
        return out
    }
}

/// HRV und Ruhepuls aus Apple Health, einmal geladen für alle Seiten.
/// Sonst zeigt „Fortschritt“ eine andere Tagesform als die Startseite und das Widget.
@MainActor
final class RecoveryHealth: ObservableObject {
    static let shared = RecoveryHealth()
    @Published private(set) var loaded: Date?
    private(set) var hrv: (today: Double?, base: Double?) = (today: nil, base: nil)
    private(set) var resting: [Date: Double] = [:]
    private var busy = false

    /// `ask`: darf das Fenster für die Erlaubnis öffnen. Ohne wird nur geladen, wenn die Frage schon beantwortet ist.
    func load(ask: Bool = false) async {
        if let l = loaded, Date().timeIntervalSince(l) < 1800, Calendar.current.isDateInToday(l) { return }
        guard !busy, HealthExporter.shared.isAvailable else { return }
        busy = true; defer { busy = false }
        if !ask { guard await HealthExporter.shared.permissionSettled else { return } }
        // Zuerst der Ruhepuls: dabei fragt iOS nach der Erlaubnis
        // Ging das Lesen nicht (Siri bei gesperrtem iPhone), bleiben die alten Werte, und der nächste Aufruf versucht es wieder
        guard let r = await Recovery.healthResting() else { return }
        let v = await Recovery.hrv()
        resting = r; hrv = (today: v.0, base: v.1)
        loaded = Date()
    }
}

/// Hält Tagesform und Schlaf einer Seite aktuell: beim Öffnen, nach dem Abgleich mit der Uhr und wenn die App am nächsten Morgen wieder aufgeht
struct LiveScores: ViewModifier {
    @EnvironmentObject private var w: WatchManager
    @Binding var scores: DayScores
    @MainActor private func load() { scores = Recovery.today(w) }
    func body(content: Content) -> some View {
        content
            .onAppear(perform: load)
            .onChange(of: w.history.sleep.last?.end) { _ in load() }
            .onReceive(RecoveryHealth.shared.$loaded.dropFirst()) { _ in load() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in load() }
    }
}

/// Serien und Abzeichen – rein lokal
final class Badges: ObservableObject {
    static let shared = Badges()
    enum Kind: String, Codable, CaseIterable { case steps, water, workout, sleep }

    @Published private(set) var days: [String: Set<String>] = Storage.load("badges.json", as: [String: Set<String>].self) ?? [:]

    private func key(_ d: Date) -> String { let c = Calendar.current.dateComponents([.year, .month, .day], from: d); return "\(c.year!)-\(c.month!)-\(c.day!)" }

    func record(_ k: Kind, on d: Date = Date()) {
        var s = days[k.rawValue] ?? []
        guard !s.contains(key(d)) else { return }
        s.insert(key(d)); days[k.rawValue] = s
        Storage.save(days, "badges.json")
        let st = streak(k)
        if [3, 7, 14, 30, 60, 100, 365].contains(st) {
            Notifier.shared.post("🏅 Neues Abzeichen: \(st) Tage \(label(k))", "Starke Serie! Mach weiter.", id: "badge.\(k.rawValue)")
        }
    }

    func streak(_ k: Kind) -> Int {
        let s = days[k.rawValue] ?? []
        var n = 0, d = Date()
        if !s.contains(key(d)) { d = Calendar.current.date(byAdding: .day, value: -1, to: d)! }  // heute zählt noch nicht als Bruch
        while s.contains(key(d)) { n += 1; d = Calendar.current.date(byAdding: .day, value: -1, to: d)! }
        return n
    }
    func has(_ k: Kind, on d: Date) -> Bool { days[k.rawValue]?.contains(key(d)) ?? false }
    func total(_ k: Kind) -> Int { days[k.rawValue]?.count ?? 0 }

    func label(_ k: Kind) -> String { [.steps: "Schrittziel", .water: "Wasserziel", .workout: "Training", .sleep: "7 h+ Schlaf"][k]! }
    func icon(_ k: Kind) -> String { [.steps: "👟", .water: "💧", .workout: "🔥", .sleep: "🌙"][k]! }

    static let levels = [3, 7, 14, 30, 60, 100, 365]
    func earned(_ k: Kind) -> [Int] { Self.levels.filter { $0 <= max(streak(k), best(k)) } }
    func best(_ k: Kind) -> Int {
        let s = (days[k.rawValue] ?? []).compactMap { str -> Date? in
            let p = str.split(separator: "-").compactMap { Int($0) }
            return p.count == 3 ? Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) : nil
        }.sorted()
        var best = 0, cur = 0; var prev: Date?
        for d in s { cur = (prev.map { Calendar.current.dateComponents([.day], from: $0, to: d).day == 1 } ?? false) ? cur + 1 : 1; best = max(best, cur); prev = d }
        return best
    }
}
