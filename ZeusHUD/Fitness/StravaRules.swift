import Foundation

/// `on`: verbunden, `wait`: Beginn der Trainings, die noch rausmüssen (Millisekunden), `sent`: Beginn zu Nummer bei Strava (0 = unbekannt),
/// `bad`: Beginn zu Meldung, warum Strava es nicht nahm
struct StravaState: Codable, Equatable {
    var on = false
    var wait: [Int64] = []
    var sent: [String: Int64] = [:]
    var bad: [String: String] = [:]
}

/// Regeln für „Trainings von selbst zu Strava“. Android (fitness/StravaRules.kt) und Web (js/strava.js) rechnen genauso, Testfälle: tests/strava/testfaelle.json
enum StravaRules {
    private static let day: Int64 = 86_400_000, send = 30 * day, keep = 90 * day

    /// Von selbst geht nur, was gerade in DigiFit aufgezeichnet wurde. Nachgetragenes und Importiertes nicht, sonst stünde es bei Strava doppelt.
    static func takes(manual: Bool, secs: Double) -> Bool { !manual && secs >= 60 }

    static func add(_ s: StravaState, _ start: Int64) -> StravaState {
        guard s.sent["\(start)"] == nil, !s.wait.contains(start) else { return s }
        var n = s
        n.wait.append(start); n.bad["\(start)"] = nil
        return n
    }

    /// Strava hat das Training. Ohne Nummer, wenn Strava noch daran arbeitet.
    static func arrived(_ s: StravaState, _ start: Int64, _ activity: Int64?) -> StravaState {
        var n = s
        n.wait.removeAll { $0 == start }; n.sent["\(start)"] = activity ?? 0
        return n
    }

    /// Strava nimmt dieses Training nicht
    static func rejected(_ s: StravaState, _ start: Int64, _ why: String) -> StravaState {
        var n = s
        n.wait.removeAll { $0 == start }; n.bad["\(start)"] = why
        return n
    }

    static func forget(_ s: StravaState, _ start: Int64) -> StravaState {
        var n = s
        n.wait.removeAll { $0 == start }; n.sent["\(start)"] = nil; n.bad["\(start)"] = nil
        return n
    }

    /// Was nach 30 Tagen nicht rausging, bleibt hier. Alte Vermerke verschwinden nach 90 Tagen.
    static func tidy(_ s: StravaState, now: Int64) -> StravaState {
        func young(_ k: String) -> Bool { now - (Int64(k) ?? 0) < keep }
        var n = s
        n.wait = s.wait.filter { now - $0 < send }; n.sent = s.sent.filter { young($0.key) }; n.bad = s.bad.filter { young($0.key) }
        return n
    }

    /// Ein einzelnes älteres Training darf man selbst schicken
    static func canSend(_ s: StravaState, _ start: Int64, manual: Bool, secs: Double, now: Int64) -> Bool {
        s.on && takes(manual: manual, secs: secs) && now - start < send && s.sent["\(start)"] == nil && !s.wait.contains(start)
    }

    static func label(_ s: StravaState) -> String {
        guard s.on else { return "Nicht verbunden" }
        switch s.wait.count {
        case 0: return "Verbunden"
        case 1: return "Verbunden, 1 Training wartet"
        default: return "Verbunden, \(s.wait.count) Trainings warten"
        }
    }

    static func line(_ s: StravaState, _ start: Int64) -> String? {
        if s.sent["\(start)"] != nil { return "Ist bei Strava" }
        return s.wait.contains(start) ? "Geht zu Strava, sobald es klappt" : s.bad["\(start)"]
    }

    static func link(_ id: Int64?) -> String? { id.flatMap { $0 > 0 ? "https://www.strava.com/activities/\($0)" : nil } }
}
