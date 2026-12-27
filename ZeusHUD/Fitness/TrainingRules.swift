import Foundation

// Rechenregeln rund ums Training: einzelnes Training (Kilometerzeiten, Anstieg, Pulskurve, Vergleich mit früher), Kraft-Logbuch und Wecker.
// Müssen auf iPhone, Android (fitness/TrainingRules.kt) und Web (js/training-regeln.js) gleich bleiben, Testfälle: tests/training/testfaelle.json.

/// Runden wie im Web: die Hälfte immer nach oben
private func round0(_ v: Double) -> Int { Int((v + 0.5).rounded(.down)) }
private let de = Locale(identifier: "de_DE")
private func one(_ v: Double) -> String { String(format: "%.1f", locale: de, v) }

/// GPS-Punkt einer Strecke. `t`: Uhrzeit in ms, `s`: Sekunden in Bewegung seit dem Start (ohne Pausen)
struct TrackPoint: Codable, Equatable {
    var lat, lon: Double
    var t: Int64
    var alt: Double?
    var s: Double?
    var race: RacePoint { RacePoint(lat: lat, lon: lon, t: t, s: s) }
}

enum WorkoutDetail {
    /// `km`: Zeit für jeden vollen Kilometer in Sekunden, `rest`: Meter und Sekunden danach, ab 100 m
    struct Splits { let km: [Double]; let rest: (m: Double, s: Double)? }

    /// `meters`: gespeicherte Strecke, damit 5,00 km auch fünf Zeiten ergeben. nil, wenn die Strecke zu kurz ist oder keine Zeiten hat.
    static func splits(_ route: [TrackPoint], meters: Double) -> Splits? {
        guard let t = RaceTrack(id: 0, route: route.map(\.race)) else { return nil }
        let q = meters > 0 ? t.length / meters : 1, f = q > 0.9 && q < 1.1 ? q : 1
        let all = t.length / f, n = Int((all / 1000 + 1e-6).rounded(.down))
        func at(_ m: Double) -> Double { t.seconds(at: min(t.length, m * f)) }
        var km: [Double] = []
        for i in 0..<n { km.append(at(Double(i + 1) * 1000) - at(Double(i) * 1000)) }
        let left = all - Double(n) * 1000
        return Splits(km: km, rest: left >= 100 ? (left, t.seconds - at(Double(n) * 1000)) : nil)
    }

    /// Ein Abschnitt für die Anzeige, `s` ist der Schnitt pro km
    struct SplitRow: Identifiable { let from, to: Int; let s: Double; var id: Int { from } }

    /// Ab 16 km je 5 km zusammen, ab 61 km je 10 km. Dazu die Stelle des schnellsten vollen Abschnitts, -1 ohne Vergleich.
    static func rows(_ km: [Double]) -> (rows: [SplitRow], best: Int) {
        let n = km.count > 60 ? 10 : km.count > 15 ? 5 : 1
        let rows = stride(from: 0, to: km.count, by: n).map { i -> SplitRow in
            let l = km[i..<min(km.count, i + n)]
            return SplitRow(from: i + 1, to: i + l.count, s: l.reduce(0, +) / Double(l.count))
        }
        let full = rows.filter { $0.to - $0.from + 1 == n }
        guard full.count > 1, let best = full.map(\.s).min() else { return (rows, -1) }
        return (rows, rows.firstIndex { $0.s == best && $0.to - $0.from + 1 == n } ?? -1)
    }

    /// Höhenmeter bergauf. GPS-Höhen schwanken: erst über 9 Punkte mitteln, dann zählt nur, was mindestens 3 m steigt.
    static func climb(_ route: [TrackPoint]) -> Double {
        let a = route.compactMap(\.alt)
        guard a.count >= 9 else { return 0 }
        var up = 0.0, ref: Double?
        for i in 4..<(a.count - 4) {
            var sum = 0.0
            for k in (i - 4)...(i + 4) { sum += a[k] }
            let v = sum / 9
            guard let r = ref else { ref = v; continue }
            if v - r >= 3 { up += v - r; ref = v } else if r - v >= 3 { ref = v }
        }
        return up
    }

    /// Puls in `n` gleich langen Abschnitten: Mittelwert, nil ohne Messung. `t` in ms
    static func curve(_ hr: [(t: Int64, v: Double)], start: Int64, end: Int64, n: Int = 60) -> [Double?] {
        let len = end - start
        guard len > 0 else { return [] }
        var sum = [Double](repeating: 0, count: n), cnt = [Int](repeating: 0, count: n)
        for x in hr where x.t >= start && x.t <= end && x.v > 0 {
            let i = min(n - 1, Int((Double(x.t - start) / Double(len) * Double(n)).rounded(.down)))
            sum[i] += x.v; cnt[i] += 1
        }
        return (0..<n).map { cnt[$0] > 0 ? sum[$0] / Double(cnt[$0]) : nil }
    }

    private static func dist(_ a: TrackPoint, _ b: TrackPoint) -> Double {
        hypot((b.lon - a.lon) * 111_320 * cos(a.lat * .pi / 180), (b.lat - a.lat) * 110_574)
    }

    /// Tempo jetzt: Sekunden pro km über die letzten 30 Sekunden in Bewegung. nil im Stehen, kurz nach dem Start und nach einer Pause.
    static func now(_ route: [TrackPoint], sec: Double) -> Double? {
        guard route.count >= 2, let end = route.last?.s, sec - end <= 10 else { return nil }
        var m = 0.0, i = route.count - 1
        while i > 0 {
            let a = route[i - 1], b = route[i]
            guard let s0 = a.s, let s1 = b.s, end - s0 <= 30, Double(b.t - a.t) / 1000 - (s1 - s0) <= 5 else { break }
            m += dist(a, b); i -= 1
        }
        guard let from = route[i].s else { return nil }
        let t = end - from
        return t >= 10 && m >= 10 ? t / m * 1000 : nil
    }

    /// Was für den Vergleich zählt: Trainingszeit in Sekunden, Strecke in Metern und Ø Puls (0 = keiner)
    struct Effort { let secs, meters, hr: Double; var pace: Double { secs / meters * 1000 } }

    /// Ein Satz zum Vergleich mit früher, nil ohne Aussage. `old`: dieselbe Sportart, ältestes zuerst. `pace`: Tempo in Minuten pro km, sonst km/h
    static func compare(_ w: Effort, _ old: [Effort], pace: Bool) -> String? {
        guard old.count >= 3 else { return nil }
        func mean(_ l: [Double]) -> Double { l.reduce(0, +) / Double(l.count) }
        if w.meters >= 500 {
            let d = old.filter { $0.meters >= 500 && $0.secs > 0 }
            guard d.count >= 3, w.secs > 0 else { return nil }
            if w.meters > d.map(\.meters).max()! * 1.01 { return "Deine bisher längste Strecke in dieser Sportart." }
            let like = d.filter { $0.meters >= w.meters * 0.7 && $0.meters <= w.meters * 1.4 }
            guard like.count >= 3 else { return nil }
            let last = like.suffix(5), m = mean(last.map(\.pace)), q = (m - w.pace) / m
            let beats = last.map(\.hr).filter { $0 > 0 }
            let h = w.hr > 0 && beats.count >= 3 ? round0(w.hr - mean(beats)) : 0
            if abs(q) < 0.02 {
                return "Gleiches Tempo wie bei deinen letzten ähnlich langen Trainings"
                    + (h <= -4 ? ", dabei \(-h) Schläge weniger Puls. Das spricht für bessere Ausdauer." : h >= 4 ? ", heute mit \(h) Schlägen mehr Puls." : ".")
            }
            let gap = pace ? "\(max(1, round0(abs(m - w.pace)))) s pro km" : one(max(0.1, abs(3600 / w.pace - 3600 / m))) + " km/h"
            if q > 0, w.pace < like.map(\.pace).min()! { return "So schnell warst du auf dieser Länge noch nie: \(gap) schneller als zuletzt im Schnitt." }
            return "\(gap) \(q > 0 ? "schneller" : "langsamer") als bei deinen letzten ähnlich langen Trainings"
                + (h <= -4 ? ", \(q > 0 ? "und das" : "dafür") mit \(-h) Schlägen weniger Puls." : ".")
        }
        if w.secs > old.map(\.secs).max()! + 60 { return "Dein bisher längstes Training in dieser Sportart." }
        let last = old.suffix(5).map(\.secs), gap = w.secs - mean(last), m = round0(abs(gap) / 60)
        return m >= 2 && abs(gap) >= mean(last) * 0.1 ? "\(m) Minuten \(gap > 0 ? "länger" : "kürzer") als im Schnitt deiner letzten \(last.count) Trainings." : nil
    }
}

/// Übungen mit dem eigenen Körper zählen nach Wiederholungen, gehaltene nach Sekunden (stehen in reps), Ausdauergeräte gehören nicht ins Kraft-Logbuch.
enum LiftKind: String { case kg, body, time, cardio }

enum LiftRules {
    private static let timed: Set<String> = ["plank", "wallsit", "neckroll"]
    private static let body: Set<String> = ["squat", "pushup", "lunge", "jumpingjack", "highknees", "glutebridge", "chairdip", "calfraise", "catcow", "mountain", "burpee",
                                            "bench_dip", "bench_step", "pu_pull", "pu_hang", "dip_dip", "band_pull", "band_walk", "mat_crunch", "mat_superman", "hy_ext"]
    private static let cardio: Set<String> = ["tm_walk", "tm_interval", "bike_steady", "bike_hiit", "row_steady", "ct_steady", "st_climb"]

    static func kind(_ exercise: String) -> LiftKind {
        timed.contains(exercise) ? .time : body.contains(exercise) ? .body : cardio.contains(exercise) ? .cardio : .kg
    }

    /// Ein Satz ohne Datum: Gewicht und Wiederholungen oder Sekunden
    struct Work: Equatable { let kg: Double; let reps: Int; var rm1: Double { reps <= 1 ? kg : kg * (1 + Double(reps) / 30) } }

    static func kg(_ v: Double) -> String { let x = Double(round0(v * 10)) / 10; return (x == x.rounded() ? "\(Int(x))" : one(x)) + " kg" }
    static func secs(_ s: Int) -> String { s < 60 ? "\(s) s" : String(format: "%d:%02d min", s / 60, s % 60) }

    /// „60 kg × 8“, „+10 kg × 8“, „12 Wdh.“ oder „45 s“
    static func set(_ kind: LiftKind, _ s: Work) -> String {
        s.kg > 0 ? "\(kind == .body ? "+" : "")\(kg(s.kg)) × \(s.reps)" : kind == .time ? secs(s.reps) : "\(s.reps) Wdh."
    }

    /// Zählen die Wiederholungen (oder Sekunden) statt des Gewichts?
    static func byReps(_ kind: LiftKind, _ l: [Work]) -> Bool {
        kind == .kg || kind == .cardio ? !l.isEmpty && l.allSatisfy { $0.kg <= 0 } : l.contains { $0.kg <= 0 }
    }

    /// Bestwert: Wiederholungen, Sekunden oder geschätztes Maximum in kg. nil ohne Sätze
    static func best(_ kind: LiftKind, _ l: [Work]) -> Double? {
        byReps(kind, l) ? l.filter { $0.kg <= 0 }.map(\.reps).max().map(Double.init) : l.map(\.rm1).max()
    }

    static func short(_ kind: LiftKind, _ l: [Work]) -> String? {
        guard let b = best(kind, l) else { return nil }
        return !byReps(kind, l) ? "\(round0(b)) kg" : kind == .time ? secs(Int(b)) : "\(Int(b)) Wdh."
    }

    static func record(_ kind: LiftKind, _ l: [Work]) -> String? {
        guard let b = best(kind, l) else { return nil }
        if !byReps(kind, l) { return "Rekord (geschätztes Maximum): " + kg(b) }
        return "Rekord: " + (kind == .time ? secs(Int(b)) : b == 1 ? "1 Wiederholung" : "\(Int(b)) Wiederholungen")
    }

    /// Schlägt der neue Satz alle früheren derselben Art? Der allererste ist noch kein Rekord.
    static func beats(_ kind: LiftKind, _ old: [Work], _ s: Work) -> Bool {
        let l = old.filter { ($0.kg > 0) == (s.kg > 0) }
        guard !l.isEmpty else { return false }
        return s.kg > 0 ? s.rm1 > l.map(\.rm1).max()! + 0.01 : s.reps > l.map(\.reps).max()!
    }

    /// `last`: Sätze der letzten Einheit. Doppelte Progression: erst mehr Wiederholungen, dann mehr Gewicht.
    static func suggestion(_ kind: LiftKind, _ last: [Work]) -> String {
        guard let top = last.map(\.kg).max() else {
            switch kind {
            case .time: return "Erstes Mal: halte, solange deine Haltung sauber bleibt."
            case .body: return "Erstes Mal: mach so viele saubere Wiederholungen, wie du schaffst."
            default: return "Erstes Mal: wähle ein Gewicht, mit dem du 10 saubere Wiederholungen schaffst."
            }
        }
        let a = last.filter { $0.kg == top }.map(\.reps), lo = a.min()!, hi = a.max()!, two = a.count >= 2
        if top > 0 {
            return two && lo >= 12 ? "Steigern: \(kg(top + 2.5)) × 8–10 (letztes Mal \(kg(top)) × 12+)" : "Heute: \(kg(top)), versuche \(min(12, lo + 1))+ Wiederholungen pro Satz"
        }
        if kind == .time {
            return two && lo >= 120 ? "Zwei Minuten sitzen. Nimm heute eine schwerere Variante."
                : "Letztes Mal bis \(secs(hi)). Versuche heute in jedem Satz \(secs(max(lo, min(120, lo + 5))))."
        }
        return two && lo >= 20 ? "20 Wiederholungen sitzen. Nimm Zusatzgewicht oder mach die Bewegung langsamer."
            : "Letztes Mal bis \(hi). Versuche heute in jedem Satz \(max(lo, min(20, lo + 1)))+ Wiederholungen."
    }

    /// Womit die Eingabe anfängt: wie beim letzten Satz
    static func start(_ kind: LiftKind, _ last: Work?) -> Work { last ?? (kind == .time ? Work(kg: 0, reps: 30) : kind == .body ? Work(kg: 0, reps: 10) : Work(kg: 20, reps: 10)) }

    /// Zuletzt gemachte Übungen, die neueste zuerst
    static func recent(_ sets: [(exercise: String, t: Double)], n: Int = 5) -> [String] {
        var last: [String: Double] = [:]
        for s in sets { last[s.exercise] = max(last[s.exercise] ?? s.t, s.t) }
        return last.sorted { $0.value > $1.value }.prefix(n).map(\.key)
    }
}

/// Wecker der Uhr: wann klingelt es das nächste Mal? Tage: Bit 0 = Montag, 0 = einmal
enum AlarmTime {
    struct Ring: Equatable {
        var hour, minute: Int
        var enabled: Bool
        var days: Int
        func same(_ o: Ring) -> Bool { hour == o.hour && minute == o.minute && days == o.days }
    }

    private static let names = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
    static let presets: [(Int, String)] = [(0, "Einmal"), (31, "Mo–Fr"), (96, "Sa, So"), (127, "Täglich")]

    static func days(_ mask: Int) -> String {
        switch mask {
        case 0: return "einmal"
        case 31: return "Mo–Fr"
        case 96: return "Sa, So"
        case 127: return "täglich"
        default: return names.indices.filter { mask >> $0 & 1 != 0 }.map { names[$0] }.joined(separator: " ")
        }
    }

    static func next(_ a: Ring, now: Date, cal: Calendar = .current) -> Date? {
        let today = cal.startOfDay(for: now)
        for i in 0...7 {
            guard let d = cal.date(byAdding: .day, value: i, to: today), let t = cal.date(bySettingHour: a.hour, minute: a.minute, second: 0, of: d) else { continue }
            // Calendar zählt ab Sonntag = 1, hier ist Montag 0
            if t > now, a.days == 0 || a.days >> ((cal.component(.weekday, from: d) + 5) % 7) & 1 != 0 { return t }
        }
        return nil
    }

    /// Neuer oder geänderter Wecker (`i`: Stelle des alten, -1 = neu). Denselben gibt es nur einmal. nil, wenn die Uhr voll ist.
    static func put(_ list: [Ring], _ i: Int, _ a: Ring, max: Int = 8) -> [Ring]? {
        var new = a
        new.enabled = true
        if i >= 0 { return list.enumerated().compactMap { k, x in k == i ? new : x.same(a) ? nil : x } }
        if list.contains(where: { $0.same(a) }) { return list.map { $0.same(a) ? new : $0 } }
        return list.count >= max ? nil : list + [new]
    }

    /// „Klingelt in 7 h 20 min“ bis zum nächsten eingeschalteten Wecker, nil ohne
    static func text(_ list: [Ring], now: Date, cal: Calendar = .current) -> String? {
        guard let t = list.filter(\.enabled).compactMap({ next($0, now: now, cal: cal) }).min() else { return nil }
        let m = Int((t.timeIntervalSince(now) / 60).rounded(.up)), d = m / 1440, h = m % 1440 / 60, r = m % 60
        if d > 0 { return "Klingelt in \(d) \(d == 1 ? "Tag" : "Tagen")" + (h > 0 ? " \(h) h" : "") }
        return "Klingelt in " + (h > 0 ? "\(h) h" + (r > 0 ? " \(r) min" : "") : "\(r) min")
    }
}
