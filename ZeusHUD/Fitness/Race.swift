import Foundation

// Rennen gegen sich selbst: findet beim Laufen die Strecke von früher wieder und misst, wie weit man vorn oder zurück liegt.
// Alles bleibt auf dem iPhone. Die Regeln müssen auf Android (fitness/Race.kt), iPhone und Web (js/race.js) gleich bleiben,
// Testfälle: tests/rennen/testfaelle.json.

enum RaceMode: String, CaseIterable {
    case off, last, best
    var label: String { switch self { case .off: return "Aus"; case .last: return "Letztes Mal"; case .best: return "Bestzeit" } }
}

enum RaceState: String { case search, none, race, off, lost, done }

/// GPS-Punkt. `t`: Uhrzeit in ms, `s`: Sekunden in Bewegung seit dem Start (ohne Pausen), fehlt bei eingelesenen Trainings
struct RacePoint { var lat, lon: Double; var t: Int64 = 0; var s: Double? }

private enum Rule {
    static let minLength = 500.0, step = 8.0
    /// So weit darf man neben der Strecke sein (GPS ist auf beiden Seiten ungenau)
    static let reach = 45.0
    /// Einsteigen geht auf den ersten 500 m der Strecke und auf den ersten 1000 m des Laufs
    static let joinTrack = 500.0, joinLive = 1000.0
    static let roll = 20.0, lock = 250.0, giveUp = 150.0, off = 60.0, goal = 25.0
    static let near = 1600.0, most = 40
    static let latM = 110_574.0
    static func lonM(_ lat: Double) -> Double { 111_320 * cos(lat * .pi / 180) }
}

/// Eine frühere Strecke: Punkte mit Weg (m) und bewegter Zeit (s) ab dem Start
final class RaceTrack {
    private struct P { let x, y, m, s: Double }
    let id: Int64
    private let lat0, lon0, kx: Double
    private var pts: [P] = []
    private(set) var length = 0.0
    private(set) var seconds = 0.0
    /// Für die Karte
    private(set) lazy var line: [RacePoint] = pts.map { place($0.x, $0.y) }
    /// Zum Speichern: Punkte mit mindestens 8 m Abstand
    var saved: [RacePoint] { zip(line, pts).map { RacePoint(lat: $0.lat, lon: $0.lon, s: $1.s) } }

    /// nil, wenn die Strecke zu kurz ist oder keine Zeiten hat
    init?(id: Int64, route: [RacePoint]) {
        guard let a0 = route.first, route.count > 1 else { return nil }
        self.id = id; lat0 = a0.lat; lon0 = a0.lon; kx = Rule.lonM(a0.lat)
        var out = [P(x: 0, y: 0, m: 0, s: 0)], sec = 0.0, m = 0.0, px = 0.0, py = 0.0
        out.reserveCapacity(route.count)
        for i in 1..<route.count {
            let a = route[i - 1], b = route[i], x = (b.lon - lon0) * kx, y = (b.lat - lat0) * Rule.latM
            let raw = hypot(x - px, y - py); px = x; py = y
            var dt: Double
            if let s = a.s, let e = b.s { dt = e - s } else {
                // Ältere Läufe kennen ihre Pausen nicht: langes Stehen ist eine Pause
                dt = Double(b.t - a.t) / 1000
                if dt > 60, raw / dt < 0.5 { dt = 0 }
            }
            sec += max(0, dt)
            let l = out[out.count - 1], d = hypot(x - l.x, y - l.y)
            if d >= Rule.step || i == route.count - 1 { m += d; out.append(P(x: x, y: y, m: m, s: sec)) }
        }
        guard m >= Rule.minLength, sec > 0 else { return nil }
        pts = out; length = m; seconds = sec
    }

    private func place(_ x: Double, _ y: Double) -> RacePoint { RacePoint(lat: lat0 + y / Rule.latM, lon: lon0 + x / kx) }

    /// Erstes Teilstück, das bis zur Stelle `v` reicht
    private func seg(_ v: Double, _ key: KeyPath<P, Double>) -> Int {
        var lo = 1, hi = pts.count - 1
        while lo < hi { let k = (lo + hi) / 2; if pts[k][keyPath: key] < v { lo = k + 1 } else { hi = k } }
        return lo
    }
    private func mix(_ v: Double, _ key: KeyPath<P, Double>, _ out: KeyPath<P, Double>) -> Double {
        let i = seg(v, key), a = pts[i - 1], b = pts[i], w = b[keyPath: key] - a[keyPath: key]
        let f = w > 0 ? min(1, max(0, (v - a[keyPath: key]) / w)) : 1
        return a[keyPath: out] + (b[keyPath: out] - a[keyPath: out]) * f
    }
    func seconds(at m: Double) -> Double { mix(m, \.m, \.s) }
    func meters(at s: Double) -> Double { mix(s, \.s, \.m) }
    /// Alle Punkte der Strecke: Weg (m) und bewegte Zeit (s)
    func each(_ f: (Double, Double) -> Void) { for p in pts { f(p.m, p.s) } }
    func point(at m: Double) -> RacePoint { place(mix(m, \.m, \.x), mix(m, \.m, \.y)) }

    /// Beste Stelle zwischen `lo` und `hi` Metern, höchstens 45 m neben der Strecke; `cost` bewertet Abstand und Stelle
    func find(_ p: RacePoint, _ lo: Double, _ hi: Double, cost: (Double, Double) -> Double) -> Double? {
        let x = (p.lon - lon0) * kx, y = (p.lat - lat0) * Rule.latM
        var best: Double?, bc = Double.infinity
        for i in seg(lo, \.m)..<pts.count {
            let a = pts[i - 1], b = pts[i]
            if a.m > hi { break }
            let dx = b.x - a.x, dy = b.y - a.y, w = dx * dx + dy * dy
            let f = w > 0 ? min(1, max(0, ((x - a.x) * dx + (y - a.y) * dy) / w)) : 0
            let m = a.m + (b.m - a.m) * f, d = hypot(x - a.x - dx * f, y - a.y - dy * f)
            if d > Rule.reach || m < lo || m > hi { continue }
            let c = cost(d, m)
            if c < bc { bc = c; best = m }
        }
        return best
    }
}

/// Verfolgt eine frühere Strecke mit: warten, dabei, verloren, im Ziel
private final class RaceFollower {
    enum S { case wait, on, lost, done }
    let track: RaceTrack
    private(set) var state = S.wait
    private(set) var pos = 0.0, away = 0.0, raw = 0.0
    private(set) var hit = false
    private var first = 0.0, from = 0.0, sec0 = 0.0
    var done: Double { pos - from }
    init(_ t: RaceTrack) { track = t }

    func step(_ p: RacePoint, moved: Double, total: Double, sec: Double) {
        hit = false
        if state == .wait {
            if total > Rule.joinLive { state = .lost; return }
            guard let m = track.find(p, 0, min(Rule.joinTrack, track.length / 2), cost: { $0 + 0.1 * $1 }) else { return }
            state = .on; pos = m; first = m; from = m; sec0 = sec; away = 0; raw = 0; hit = true
            return
        }
        guard state == .on else { return }
        away += moved
        let want = pos + away
        guard let m = track.find(p, pos - 30, pos + 40 + 2 * away, cost: { $0 + 0.25 * abs($1 - want) }) else {
            if away > Rule.giveUp { state = done < Rule.lock ? .wait : .lost; away = 0 }
            return
        }
        pos = max(pos, m); away = 0; hit = true
        // Fliegender Start: Stehen auf den ersten Metern zählt bei beiden nicht
        if pos - first < Rule.roll { from = pos; sec0 = sec }
        raw = (sec - sec0) - (track.seconds(at: pos) - track.seconds(at: from))
        if pos >= track.length - Rule.goal { state = .done }
    }
}

/// Stand für die Anzeige. `gap` in Sekunden, `meters` in Metern: über 0 heißt zurück, unter 0 vorn.
struct RaceStatus {
    var state: RaceState, mode: RaceMode
    var gap = 0.0, meters = 0.0, day: Int64 = 0, pos = 0.0, length = 0.0
    var track: RaceTrack?, ghost: RacePoint?
}

/// Ein Rennen. `tracks`: neueste zuerst. Zeiten immer in bewegten Sekunden (ohne Pausen).
final class RaceEngine {
    private let all: [RaceFollower], mode: RaceMode
    private var rival: RaceFollower?
    private(set) var state: RaceState
    private var total = 0.0, last: RacePoint?, gap = 0.0, fix = 0.0, lead = 0, saidAt = -1e9, half = 0, final = false

    init(_ tracks: [RaceTrack], _ mode: RaceMode) { all = tracks.map(RaceFollower.init); self.mode = mode; state = tracks.isEmpty ? .none : .search }

    private var side: Int { gap <= -5 ? -1 : gap >= 5 ? 1 : 0 }

    /// Neuer GPS-Punkt. Gibt den Satz zurück, der jetzt angesagt werden soll, sonst nil
    func point(_ p: RacePoint, sec: Double, meters: Double) -> String? {
        let moved = last.map { hypot((p.lon - $0.lon) * Rule.lonM(p.lat), (p.lat - $0.lat) * Rule.latM) } ?? 0
        last = p; total += moved
        if state == .done { return nil }
        for f in all { f.step(p, moved: moved, total: total, sec: sec) }
        var say: String?
        if let r = rival, r.state == .lost {
            if let n = pick() { take(n, sec); say = "Andere Strecke. Du trittst jetzt gegen dich selbst vom \(RaceText.day(n.track.id)) an." }
            else { rival = nil; state = .lost; say = "Andere Strecke. Das Rennen ist zu Ende." }
        } else if let r = rival {
            if r.hit { gap += 0.25 * (r.raw - gap); fix = sec }
            if r.state == .done { state = .done; saidAt = sec; return "Ziel erreicht. \(status())" + (gap <= -3 ? " Stark!" : "") }
            state = r.away > Rule.off ? .off : .race
            let side = self.side, h = Int(meters / 500), left = r.track.length - r.pos
            if state == .race {
                if !final, left <= 200, r.track.length >= 1000 { final = true; say = "Noch \(max(50, Int((left / 50).rounded()) * 50)) Meter. \(status())" }
                else if !final, h > half, h % 2 == 1 { say = status() }
                else if side != 0, lead != 0, side != lead, sec - saidAt >= 60 {
                    say = side < 0 ? "Du liegst jetzt vorn." : mode == .best ? "Deine Bestzeit zieht vorbei." : "Dein letztes Mal zieht vorbei."
                }
            }
            if side != 0 { lead = side }
            half = max(half, h)
        } else if let n = pick() {
            take(n, sec); half = Int(meters / 500)
            say = "Strecke erkannt. Du trittst gegen dich selbst vom \(RaceText.day(n.track.id)) an. \(status())"
        } else if state == .search, !all.contains(where: { $0.state == .wait || $0.state == .on }) { state = .none }
        if say != nil { saidAt = sec }
        return say
    }

    private func take(_ f: RaceFollower, _ sec: Double) { rival = f; state = .race; gap = f.raw; fix = sec; lead = side; final = false }

    /// Gegner: der jüngste passende Lauf. Bei „Bestzeit“ der schnellste, der ähnlich lang ist wie der jüngste
    private func pick() -> RaceFollower? {
        let on = all.filter { $0.state == .on && $0.done >= Rule.lock }
        guard let a = on.first, mode == .best else { return on.first }
        func pace(_ f: RaceFollower) -> Double { f.track.seconds / f.track.length }
        return on.filter { $0.track.length >= 0.8 * a.track.length && $0.track.length <= 1.25 * a.track.length }.min { pace($0) < pace($1) }
    }

    /// Abstand in Sekunden, auch wenn man gerade steht und keine Punkte mehr kommen
    private func gap(at sec: Double) -> Double { gap + (state == .race ? max(0, sec - fix - 4) : 0) }

    func view(_ sec: Double) -> RaceStatus {
        guard let r = rival else { return RaceStatus(state: state, mode: mode) }
        let t = r.track, g = gap(at: sec), at = t.meters(at: max(0, t.seconds(at: r.pos) + g))
        return RaceStatus(state: state, mode: mode, gap: g, meters: at - r.pos, day: t.id, pos: r.pos, length: t.length, track: t, ghost: t.point(at: at))
    }

    private func status(_ sec: Double? = nil) -> String { RaceText.spoken(sec.map(gap(at:)) ?? gap, mode) }

    /// Für die Kilometer-Ansage: der Stand, wenn gerade ein Rennen läuft
    func extra(_ sec: Double) -> String { guard state == .race else { return "" }; saidAt = sec; return " " + status(sec) }

    /// Zeile fürs Ergebnis nach dem Training
    var summary: String? {
        guard let r = rival, state == .done || r.done >= Rule.minLength else { return nil }
        let goal = state == .done, n = Int(abs(gap).rounded()), day = RaceText.short(r.track.id)
        let km = String(format: "%.2f km", ((goal ? r.track.length : r.pos) / 10).rounded() / 100).replacingOccurrences(of: ".", with: ",")
        let how = n == 0 ? "genauso schnell wie" : RaceText.time(n) + (gap < 0 ? " schneller" : " langsamer") + " als"
        return goal ? "Rennen: \(how) am \(day) (\(km))" : "Rennen: nach \(km) \(how) am \(day)"
    }
}

enum RaceText {
    private static let months = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]
    private static func date(_ ms: Int64) -> (Int, Int) {
        let c = Calendar(identifier: .gregorian).dateComponents([.day, .month], from: Date(timeIntervalSince1970: Double(ms) / 1000))
        return (c.day ?? 1, c.month ?? 1)
    }
    /// „20. Dezember“
    static func day(_ ms: Int64) -> String { let d = date(ms); return "\(d.0). \(months[d.1 - 1])" }
    /// „20.12.“
    static func short(_ ms: Int64) -> String { let d = date(ms); return String(format: "%02d.%02d.", d.0, d.1) }
    /// „12 s“ oder „1:05 min“
    static func time(_ n: Int) -> String { n < 60 ? "\(n) s" : String(format: "%d:%02d min", n / 60, n % 60) }
    /// Wenige Sekunden Unterschied sind GPS-Rauschen
    static func even(_ gap: Double) -> Bool { abs(gap) < 3 }

    /// Zum Vorlesen
    static func spoken(_ gap: Double, _ mode: RaceMode) -> String {
        let than = mode == .best ? "bei deiner Bestzeit" : "beim letzten Mal"
        if even(gap) { return "Du bist genauso schnell wie \(than)." }
        let n = Int(abs(gap).rounded()), m = n / 60, s = n % 60
        let t = [m == 1 ? "1 Minute" : m > 1 ? "\(m) Minuten" : nil, s == 1 ? "1 Sekunde" : s > 1 ? "\(s) Sekunden" : nil].compactMap { $0 }.joined(separator: " ")
        return "\(t) \(gap < 0 ? "schneller" : "langsamer") als \(than)."
    }
}

/// Eine gespeicherte Strecke in `races.json`. Sie bleibt auf dem iPhone und zieht nur mit der Umzugs-Datei um.
struct RacePast: Codable {
    var id: Int64
    var sport: String
    /// Breite, Länge und bewegte Sekunden je Punkt
    var p: [[Double]]

    init?(start: Date, sport: String, route: [RacePoint]) {
        let ms = Int64((start.timeIntervalSince1970 * 1000).rounded())
        guard let t = RaceTrack(id: ms, route: route) else { return nil }
        id = ms; self.sport = sport
        p = t.saved.map { [($0.lat * 1e6).rounded() / 1e6, ($0.lon * 1e6).rounded() / 1e6, (($0.s ?? 0) * 10).rounded() / 10] }
    }
    var points: [RacePoint] { p.compactMap { $0.count == 3 ? RacePoint(lat: $0[0], lon: $0[1], s: $0[2]) : nil } }

    /// Neue Strecken einsortieren: neueste zuerst, höchstens 150
    static func merge(_ list: [RacePast], _ new: [RacePast]) -> [RacePast] {
        let have = Set(list.map(\.id))
        return Array((list + new.filter { !have.contains($0.id) }).sorted { $0.id > $1.id }.prefix(150))
    }

    /// Passende frühere Trainings: gleiche Sportart, Start in der Nähe, neueste zuerst
    static func near(_ list: [RacePast], sport: String, _ at: RacePoint) -> [RaceTrack] {
        let k = Rule.lonM(at.lat)
        return Array(list.filter { r in
            guard r.sport == sport, let a = r.p.first, a.count == 3 else { return false }
            return hypot((a[1] - at.lon) * k, (a[0] - at.lat) * Rule.latM) <= Rule.near
        }.sorted { $0.id > $1.id }.lazy.compactMap { RaceTrack(id: $0.id, route: $0.points) }.prefix(Rule.most))
    }
}
