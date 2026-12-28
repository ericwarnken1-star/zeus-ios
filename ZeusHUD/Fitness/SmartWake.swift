import Foundation

/// Einstellung des Smart-Weckers und wie weit die aktuelle Nacht ist
struct WakePlan: Codable, Equatable {
    var on = false
    /// Spätestens um diese Uhrzeit, Minuten seit Mitternacht
    var minute = 7 * 60
    /// Bit 0 = Montag … Bit 6 = Sonntag, 0 = einmalig
    var days = 0
    /// So viele Minuten vorher darf er schon wecken
    var window = 30
    /// Einmalig: dieser Zeitpunkt
    var once = Date(timeIntervalSince1970: 0)
    /// Bis hierhin ist alles erledigt
    var done = Date(timeIntervalSince1970: 0)
    /// Für diese Weckzeit hat er schon früh geweckt. Ohne „Ich bin wach“ klingelt es zur vollen Zeit noch einmal.
    var early = Date(timeIntervalSince1970: 0)
    /// Uhrzeit der Sicherung, die DigiFit auf die Uhr gelegt hat. -1 = keine
    var backup = -1
}

/// Smart-Wecker: weckt im Zeitraum vor der Weckzeit, sobald Puls, Bewegung oder die Schlafphase der Uhr für leichten Schlaf sprechen.
/// Das ist eine Schätzung, kein Schlaflabor. Spätestens zur Weckzeit klingelt es immer.
/// Gleiche Regeln wie Android (fitness/SmartWake.kt), gemeinsame Fälle in tests/uhr/smartwake.json.
enum SmartWake {
    /// Wert zu einem Zeitpunkt
    struct Point: Equatable { var t: Date, v: Double }

    enum Reason: String {
        case end = "END", move = "MOVE", stage = "STAGE", pulse = "PULSE"
        var text: String {
            switch self {
            case .end: return "Es ist Zeit aufzustehen."
            case .move: return "Du bewegst dich schon. Ein guter Moment zum Aufstehen."
            case .stage: return "Deine Uhr meldet leichten Schlaf. Ein guter Moment zum Aufstehen."
            case .pulse: return "Dein Puls steigt, du schläfst wohl nur noch leicht. Ein guter Moment zum Aufstehen."
            }
        }
    }

    static let windows = [15, 30, 45]
    /// So lange nach der Weckzeit holt er ein verpasstes Klingeln noch nach
    static let grace = 600.0
    /// So früh vor dem Zeitraum wird der Puls gesammelt
    static let observe = 5400.0
    /// Früher kommt die Sicherung nicht auf die Uhr, sie kennt nur die Uhrzeit und würde sonst heute klingeln
    static let backupAhead = 23.5 * 3600

    /// Einschalten oder ändern
    static func save(_ p: WakePlan, now: Date, cal: Calendar = .current) -> WakePlan {
        var x = p
        x.on = true; x.done = now; x.early = Date(timeIntervalSince1970: 0)
        x.once = p.days == 0 ? AlarmTime.next(ring(p), now: now, cal: cal) ?? Date(timeIntervalSince1970: 0) : Date(timeIntervalSince1970: 0)
        return x
    }

    private static func ring(_ p: WakePlan) -> AlarmTime.Ring { .init(hour: p.minute / 60, minute: p.minute % 60, enabled: true, days: p.days) }

    /// Nächste Weckzeit, nil = keine mehr
    static func end(_ p: WakePlan, now: Date, cal: Calendar = .current) -> Date? {
        guard p.on else { return nil }
        if p.days == 0 { return p.once > p.done && now <= p.once.addingTimeInterval(grace) ? p.once : nil }
        return AlarmTime.next(ring(p), now: max(p.done, now.addingTimeInterval(-grace)), cal: cal)
    }

    static func start(_ p: WakePlan, _ end: Date) -> Date { end.addingTimeInterval(-Double(p.window) * 60) }

    /// Wach oder zur Weckzeit fertig geklingelt: Einmalig geht aus, sonst gilt der nächste Tag
    static func finish(_ p: WakePlan, _ end: Date) -> WakePlan {
        var x = p
        x.on = p.days != 0; x.done = max(p.done, end); x.early = Date(timeIntervalSince1970: 0)
        return x
    }

    /// Soll es jetzt klingeln? `pulse` und `steps` nach Zeit sortiert, `steps` ist der Tagesstand der Uhr.
    static func decide(now: Date, start: Date, end: Date, pulse: [Point], steps: [Point], sleep: [SleepSegment]) -> Reason? {
        if now >= end { return .end }
        if now < start { return nil }
        let moved = steps.filter { $0.t > now.addingTimeInterval(-300) && $0.t <= now }
        if moved.count > 1, moved.last!.v - moved.first!.v >= 3 { return .move }
        if let s = sleep.max(by: { $0.end < $1.end }), s.end > now.addingTimeInterval(-600) { return s.stage == .light || s.stage == .awake ? .stage : nil }
        return rising(minutes(pulse, now), now) ? .pulse : nil
    }

    private static func index(_ t: Date) -> Int { Int((t.timeIntervalSince1970 / 60).rounded(.down)) }

    /// Mittelwert je Minute, die laufende Minute zählt noch nicht
    static func minutes(_ pulse: [Point], _ now: Date) -> [Point] {
        let own = pulse.filter { $0.t > now.addingTimeInterval(-observe) && index($0.t) < index(now) }
        let groups: [Int: [Point]] = Dictionary(grouping: own) { index($0.t) }
        return groups.keys.sorted().map { m in
            let l = groups[m] ?? []
            let sum = l.reduce(0.0) { $0 + $1.v }
            return Point(t: Date(timeIntervalSince1970: Double(m) * 60), v: sum / Double(l.count))
        }
    }

    /// Die letzten drei Minutenwerte liegen klar über dem üblichen Schlafpuls dieser Nacht
    private static func rising(_ m: [Point], _ now: Date) -> Bool {
        guard m.count >= 23 else { return false }
        let last = m.suffix(3), rest = m.dropLast(3).map(\.v).sorted()
        guard last.first!.t >= now.addingTimeInterval(-360) else { return false }
        let k = rest.count / 2, base = rest.count % 2 == 1 ? rest[k] : (rest[k - 1] + rest[k]) / 2
        return last.allSatisfy { $0.v >= base * 1.06 && $0.v >= base + 4 }
    }

    /// Uhrzeit der Sicherung, die jetzt auf der Uhr stehen soll. -1 = keine
    static func wanted(_ end: Date?, now: Date, cal: Calendar = .current) -> Int {
        guard let end, end.timeIntervalSince(now) <= backupAhead else { return -1 }
        return cal.component(.hour, from: end) * 60 + cal.component(.minute, from: end)
    }

    /// Wecker der Uhr nach dem Anpassen, `own` ist die Uhrzeit der eigenen Sicherung danach, `full` = kein Platz mehr frei
    struct Backup { var alarms: [WatchAlarm], own: Int, full: Bool }

    /// Sicherung auf der Uhr anlegen, ändern oder wegnehmen. Eigene Wecker bleiben, wie sie sind.
    static func backup(_ list: [WatchAlarm], own: Int, want: Int, max: Int = 8) -> Backup {
        func at(_ m: Int, _ a: WatchAlarm) -> Bool { a.repeatMask == 0 && a.hour * 60 + a.minute == m }
        var l = own >= 0 && own != want ? list.filter { !at(own, $0) } : list
        if want < 0 { return Backup(alarms: l, own: -1, full: false) }
        if let i = l.firstIndex(where: { at(want, $0) }) {
            if l[i].enabled { return Backup(alarms: l, own: own == want ? own : -1, full: false) }
            l[i].enabled = true
            return Backup(alarms: l, own: want, full: false)
        }
        if l.count >= max { return Backup(alarms: l, own: -1, full: true) }
        return Backup(alarms: l + [WatchAlarm(hour: want / 60, minute: want % 60, enabled: true, repeatMask: 0)], own: want, full: false)
    }

    static func clock(_ minute: Int) -> String { String(format: "%02d:%02d", minute / 60, minute % 60) }

    /// „Weckt dich zwischen 06:30 und 07:00 Uhr“
    static func text(_ p: WakePlan) -> String { "Weckt dich zwischen \(clock((p.minute - p.window + 1440) % 1440)) und \(clock(p.minute)) Uhr" }
}

/// Ablauf einer Nacht: beobachten, früh oder zur vollen Zeit klingeln, Sicherung auf der Uhr pflegen.
/// Bekommt alle paar Sekunden `tick` und meldet nach außen, was zu tun ist.
final class WakeCore {
    static let ringEarly = 180.0, ringEndFor = 300.0, buzzEvery = 25.0, fetchEvery = 300.0

    var cal: () -> Calendar = { .current }
    var sleep: () -> [SleepSegment] = { [] }
    var save: (WakePlan) -> Void = { _ in }
    /// Klingeln an (mit Grund) oder aus (nil)
    var ring: (SmartWake.Reason?) -> Void = { _ in }
    /// Uhr einmal vibrieren lassen (true) oder damit aufhören
    var buzz: (Bool) -> Void = { _ in }
    /// Puls auch dann messen, wenn die Live-Messung aus ist
    var observe: (Bool) -> Void = { _ in }
    var fetchSleep: () -> Void = {}
    /// Sicherung auf der Uhr: diese Uhrzeit soll dort stehen, -1 = keine
    var backup: (Int) -> Void = { _ in }

    private(set) var plan = WakePlan()
    private(set) var ringing: SmartWake.Reason?
    private var ringEnd = Date.distantPast, ringSince = Date.distantPast, lastBuzz = Date.distantPast, lastFetch = Date.distantPast
    private var observing = false
    private var pulse: [SmartWake.Point] = [], steps: [SmartWake.Point] = []

    func load(_ p: WakePlan) { plan = p }
    private func set(_ p: WakePlan) { if p != plan { plan = p; save(p) } }

    func edit(_ p: WakePlan, now: Date) {
        stopRing()
        var x = p
        x.early = Date(timeIntervalSince1970: 0)
        set(p.on ? SmartWake.save(p, now: now, cal: cal()) : x)
        tick(now)
    }

    /// Welche Uhrzeit die eigene Sicherung hat
    func owns(_ minute: Int) { var p = plan; p.backup = minute; set(p) }

    func bpm(_ t: Date, _ v: Double) {
        guard observing else { return }
        pulse.append(.init(t: t, v: v)); pulse.removeAll { $0.t < t.addingTimeInterval(-SmartWake.observe) }
    }
    func steps(_ t: Date, _ v: Double) {
        guard observing else { return }
        steps.append(.init(t: t, v: v)); steps.removeAll { $0.t < t.addingTimeInterval(-600) }
    }

    private func look(_ on: Bool) {
        guard on != observing else { return }
        observing = on
        if !on { pulse = []; steps = [] }
        observe(on)
    }
    /// Uhr neu verbunden: Sie hat die Messung vergessen
    func resume() { if observing { observe(true) } }

    private func start(_ r: SmartWake.Reason, _ end: Date, _ now: Date) {
        ringing = r; ringEnd = end; ringSince = now; lastBuzz = now
        ring(r); buzz(true)
    }

    private func stopRing() { if ringing != nil { ringing = nil; ring(nil); buzz(false) } }

    /// „Ich bin wach“
    func awake(_ now: Date) { if ringing != nil { finish(now) } }

    private func finish(_ now: Date) { let e = ringEnd; stopRing(); look(false); set(SmartWake.finish(plan, e)); tick(now) }

    func tick(_ now: Date) {
        if let r = ringing {
            if r != .end, now >= ringEnd { start(.end, ringEnd, now) }
            else if now.timeIntervalSince(ringSince) >= (r == .end ? Self.ringEndFor : Self.ringEarly) { if r == .end { finish(now) } else { stopRing() } }
            else if now.timeIntervalSince(lastBuzz) >= Self.buzzEvery { lastBuzz = now; buzz(true) }
            return
        }
        guard let end = SmartWake.end(plan, now: now, cal: cal()) else {
            look(false); backup(-1)
            // Einmaliger Wecker ist vorbei
            if plan.on { var p = plan; p.on = false; p.early = Date(timeIntervalSince1970: 0); set(p) }
            return
        }
        let start = SmartWake.start(plan, end)
        look(now >= start.addingTimeInterval(-SmartWake.observe))
        if now >= start, now < end, now.timeIntervalSince(lastFetch) >= Self.fetchEvery { lastFetch = now; fetchSleep() }
        if now >= end || plan.early != end, let r = SmartWake.decide(now: now, start: start, end: end, pulse: pulse, steps: steps, sleep: sleep()) {
            if r != .end { var p = plan; p.early = end; set(p) }
            self.start(r, end, now)
            return
        }
        backup(SmartWake.wanted(end, now: now, cal: cal()))
    }
}
