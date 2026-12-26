import Foundation

/// Was unter den Weckern steht: Sind sie schon auf der Uhr?
enum AlarmNote {
    case none, waiting, sending, saved, unconfirmed, different
    var text: String {
        switch self {
        case .none: return ""
        case .waiting: return "Noch nicht auf der Uhr. DigiFit überträgt die Änderung, sobald die Uhr verbunden ist."
        case .sending: return "Wird an die Uhr übertragen …"
        case .saved: return "✓ Auf der Uhr gespeichert"
        case .unconfirmed: return "Die Uhr hat die Änderung nicht bestätigt. Bitte sieh auf der Uhr nach, ob der Wecker stimmt."
        case .different: return "Die Uhr hat die Änderung nicht übernommen. Hier stehen die Wecker, die jetzt auf der Uhr sind."
        }
    }
}

/// Gespeicherter Stand: `mine` zeigt die App, `base` meldete die Uhr zuletzt.
struct AlarmStore: Codable, Equatable {
    var mine: [WatchAlarm] = []
    var base: [WatchAlarm] = []
    /// `mine` enthält Änderungen, die die Uhr noch nicht bestätigt hat
    var dirty = false
    var changedAt = Date(timeIntervalSince1970: 0)
}

/// Hält die Wecker in App und Uhr gleich: Jede Änderung geht von selbst an die Uhr und wird danach zurückgelesen.
/// Ohne Verbindung wartet sie. Was inzwischen auf der Uhr geändert wurde, bleibt dabei erhalten.
/// Gleiche Regeln wie Android (ble/AlarmSync.kt) und Web (js/alarms.js).
final class AlarmSync {
    /// So viele Wecker nimmt die Uhr
    static let max = 8
    static let debounce = 0.8, readAfter = 0.7, timeout = 8.0, maxTries = 3

    var now: () -> Date = { Date() }
    var later: (Double, @escaping () -> Void) -> Void = { s, step in DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: step) }
    /// Uhr verbunden und angemeldet?
    var online: () -> Bool = { false }
    var send: ([WatchAlarm]) -> Void = { _ in }
    var read: () -> Void = {}
    var save: (AlarmStore) -> Void = { _ in }
    var show: ([WatchAlarm], AlarmNote) -> Void = { _, _ in }

    private(set) var store = AlarmStore()
    private var note = AlarmNote.none
    /// Gesendet, Antwort steht aus
    private var awaiting: [WatchAlarm]?
    private var tries = 0
    /// Wecker der Uhr seit dem Verbinden gelesen? Vorher wird nichts gesendet, sonst gingen Änderungen auf der Uhr verloren.
    private var fresh = false
    /// Macht geplante Schritte ungültig, sobald etwas Neueres ansteht
    private var gen = 0

    func load(_ s: AlarmStore) { store = s; note = s.dirty ? .waiting : .none; publish() }
    func publish() { show(store.mine, note) }

    private func set(_ s: AlarmStore, _ n: AlarmNote) {
        if s != store { store = s; save(s) }
        note = n; publish()
    }
    private func plan(_ s: Double, _ step: @escaping () -> Void) {
        let g = gen
        later(s) { [weak self] in if self?.gen == g { step() } }
    }

    /// Änderung aus der Oberfläche
    func edit(_ list: [WatchAlarm]) {
        let on = online()
        var s = store; s.mine = Array(list.prefix(Self.max)); s.dirty = true; s.changedAt = now()
        set(s, on ? .sending : .waiting)
        tries = 0
        // Kurz warten, damit mehrere Tipps zusammen übertragen werden. Steht noch eine Antwort aus, geht es nach ihr weiter.
        if on && awaiting == nil { gen += 1; plan(Self.debounce) { [weak self] in self?.push() } }
    }

    /// Uhr verbunden und angemeldet: erst lesen, dann übertragen, was gewartet hat
    func connected() {
        gen += 1; awaiting = nil; tries = 0; fresh = false
        if store.dirty { push() } else { read() }
    }

    /// Verbindung weg
    func offline() {
        gen += 1; awaiting = nil; tries = 0; fresh = false
        let n: AlarmNote = store.dirty ? .waiting : .none
        if n != note { set(store, n) }
    }

    private func push() {
        guard online(), store.dirty else { return }
        gen += 1; tries += 1
        guard fresh else {
            set(store, .sending)
            read()
            plan(Self.timeout) { [weak self] in self?.retry() }
            return
        }
        var s = store; s.mine = Self.expire(s.mine, since: s.changedAt, now: now())
        set(s, .sending)
        awaiting = s.mine
        send(s.mine)
        plan(Self.readAfter) { [weak self] in self?.read() }
        plan(Self.timeout) { [weak self] in self?.awaiting = nil; self?.retry() }
    }

    private func retry() { if tries < Self.maxTries { push() } else { tries = 0; set(store, .unconfirmed) } }

    /// Die Uhr meldet ihre Wecker (nach dem Verbinden, nach dem Senden oder weil dort etwas geändert wurde)
    func fromWatch(_ list: [WatchAlarm]) {
        fresh = true
        guard store.dirty else {
            // Gleicher Inhalt: Einträge behalten, damit die Liste nicht springt
            let same = Self.same(store.mine, list)
            return set(AlarmStore(mine: same ? store.mine : list, base: list), same ? note : .none)
        }
        if let sent = awaiting {
            gen += 1; awaiting = nil
            if Self.same(list, sent) {
                tries = 0
                if Self.same(store.mine, sent) { return set(AlarmStore(mine: store.mine, base: list), .saved) }
                store.base = list; save(store); push() // inzwischen weiter geändert
            } else if tries < Self.maxTries { push() } else { tries = 0; set(AlarmStore(mine: list, base: list), .different) }
            return
        }
        let merged = Self.merge(base: store.base, mine: Self.expire(store.mine, since: store.changedAt, now: now()), theirs: list)
        gen += 1; tries = 0
        if Self.same(merged, list) { return set(AlarmStore(mine: merged, base: list), .saved) }
        var s = store; s.mine = merged; s.base = list
        set(s, .sending)
        plan(Self.debounce) { [weak self] in self?.push() }
    }

    // MARK: Regeln
    static func key(_ a: WatchAlarm) -> Int { a.hour * 100_000 + a.minute * 1000 + Int(a.repeatMask) }

    /// Gleiche Wecker, Reihenfolge egal
    static func same(_ a: [WatchAlarm], _ b: [WatchAlarm]) -> Bool {
        func s(_ l: [WatchAlarm]) -> [Int] { l.map { key($0) * 2 + ($0.enabled ? 1 : 0) }.sorted() }
        return s(a) == s(b)
    }

    /// Eigene Änderungen gegenüber `base` auf den Stand der Uhr übertragen
    static func merge(base: [WatchAlarm], mine: [WatchAlarm], theirs: [WatchAlarm]) -> [WatchAlarm] {
        func map(_ l: [WatchAlarm]) -> [Int: WatchAlarm] { Dictionary(l.map { (key($0), $0) }, uniquingKeysWith: { $1 }) }
        let b = map(base), m = map(mine), t = map(theirs)
        let kept: [WatchAlarm] = theirs.compactMap { a in
            let old = b[key(a)]
            guard var my = m[key(a)] else { return old == nil ? a : nil }   // auf der Uhr neu / hier gelöscht
            if let old, my.enabled == old.enabled { my.enabled = a.enabled } // hier nicht umgeschaltet: Stand der Uhr
            return my
        }
        return Array((kept + mine.filter { b[key($0)] == nil && t[key($0)] == nil }).prefix(max))
    }

    /// Einmalige Wecker, deren Zeit seit der Änderung verstrichen ist, nicht am nächsten Tag klingeln lassen
    static func expire(_ list: [WatchAlarm], since: Date, now: Date) -> [WatchAlarm] {
        list.map { a in
            guard a.enabled, a.repeatMask == 0,
                  let next = Calendar.current.nextDate(after: since, matching: DateComponents(hour: a.hour, minute: a.minute, second: 0), matchingPolicy: .nextTime),
                  next <= now else { return a }
            var off = a; off.enabled = false; return off
        }
    }
}
