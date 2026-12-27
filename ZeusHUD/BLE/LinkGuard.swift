import Foundation

/// Setzt die Funk-Häppchen der Uhr wieder zu ganzen Nachrichten zusammen.
/// Bestätigungen können mitten in einer Nachricht ankommen, und eine Nachricht kann abreißen. Beides darf den Empfang nicht stören.
struct FrameReader {
    enum Out: Equatable {
        case frame(seq: UInt16, [UInt8])
        case crcError(seq: UInt16, [UInt8])
        case ack
        case encrypted
        case junk
        /// Angefangene Nachricht verworfen, weil schon eine neue kommt
        case dropped(Int)
    }
    /// Kommt so lange nichts, gilt eine angefangene Nachricht als abgerissen, sobald eine neue beginnt
    static let stale = 2.0
    private var open: (len: Int, crc: UInt16, seq: UInt16, buf: [UInt8], at: Date)?

    mutating func reset() { open = nil }

    mutating func feed(_ v: [UInt8], at now: Date) -> [Out] {
        if v.count == 8, v[0] == 0xAB, v[1] & 0x10 != 0, v[2...5].allSatisfy({ $0 == 0 }) { return [.ack] }
        var out: [Out] = []
        if let o = open, Self.header(v), Self.whole(v) || now.timeIntervalSince(o.at) > Self.stale {
            out.append(.dropped(o.buf.count)); open = nil
        }
        if open == nil {
            guard v.count >= 8, v[0] == 0xAB else { return out + [.junk] }
            if v[1] & 0x10 != 0 { return out + [.ack] }
            if v[1] & 0x40 != 0 { return out + [.encrypted] }
            open = (Int(v[2]) << 8 | Int(v[3]), Self.be(v, 4), Self.be(v, 6), Array(v[8...]), now)
        } else {
            open!.buf += v; open!.at = now
        }
        guard let o = open, o.buf.count >= o.len else { return out }
        open = nil
        let p = Array(o.buf.prefix(o.len))
        return out + [FC.crc16(p) == o.crc ? .frame(seq: o.seq, p) : .crcError(seq: o.seq, p)]
    }

    private static func be(_ v: [UInt8], _ i: Int) -> UInt16 { UInt16(v[i]) << 8 | UInt16(v[i + 1]) }
    private static func header(_ v: [UInt8]) -> Bool { v.count >= 8 && v[0] == 0xAB && v[1] & 0x0F == 0 }
    /// Eine ganze Nachricht mit passender Prüfsumme in einem Stück
    private static func whole(_ v: [UInt8]) -> Bool { Int(be(v, 2)) == v.count - 8 && FC.crc16(Array(v[8...])) == be(v, 4) }
}

/// Passt auf, dass die Verbindung nicht nur besteht, sondern auch etwas ankommt. Wird alle `every` Sekunden gefragt, was zu tun ist.
struct LinkWatch {
    enum Action: Equatable {
        case none
        /// Uhr antwortet nicht auf die Anmeldung: Live-Werte ohne Anmeldung holen
        case limited
        /// Es kommt nichts mehr: nachfragen
        case probe
        /// Auch auf die Nachfrage kam nichts: Verbindung neu aufbauen
        case relink
        /// Verbunden, aber die Uhr schickt keine Live-Messung mehr. `hard`: vorher ausschalten
        case restartLive(hard: Bool)
    }
    static let every = 10.0, setup = 20.0, silence = 75.0, answer = 10.0, live = 20.0, relinkGap = 120.0

    private var began: Date?
    private var ready = false
    private var lastTick: Date?
    private var lastRx = Date.distantPast
    private var lastLive = Date.distantPast
    private var probed: Date?
    private var liveTries = 0
    private var liveTried = Date.distantPast
    private var relinks = 0
    private var relinked = Date.distantPast

    /// Verbunden, Dienste werden gesucht
    mutating func begin(_ now: Date) {
        began = now; ready = false; lastTick = now; lastRx = now; lastLive = now; probed = nil; liveTries = 0; liveTried = .distantPast
    }
    /// Live-Werte sind angefordert
    mutating func run(_ now: Date) { ready = true; lastLive = now; liveTries = 0; liveTried = .distantPast }
    mutating func stop() { began = nil; ready = false }
    mutating func received(_ now: Date) { lastRx = now; probed = nil; relinks = 0 }
    mutating func liveCame(_ now: Date) { lastLive = now; liveTries = 0 }

    /// `writable`: der Schreibkanal ist gefunden, `wantsLive`: Live-Messung soll laufen (und es läuft kein Verlaufs-Abgleich)
    mutating func tick(_ now: Date, writable: Bool, wantsLive: Bool) -> Action {
        guard let b = began else { return .none }
        // iOS hatte die App angehalten: Die Pause sagt nichts über die Uhr, also neu zählen
        if let l = lastTick, now.timeIntervalSince(l) > Self.every * 3 {
            lastTick = now; lastRx = now; lastLive = now; probed = nil
            if !ready { began = now }
            return .none
        }
        lastTick = now
        if !ready {
            guard now.timeIntervalSince(b) >= Self.setup else { return .none }
            return writable ? .limited : relink(now)
        }
        if let p = probed {
            if now.timeIntervalSince(p) >= Self.answer { return relink(now) }
            return .none
        }
        if now.timeIntervalSince(lastRx) >= Self.silence { probed = now; return .probe }
        guard wantsLive else { lastLive = now; return .none }
        // Erst nach 20 s, dann in wachsenden Abständen, damit es den Akku der Uhr nicht belastet
        let gap = min(150.0, 30.0 * Double(1 << min(liveTries, 3)))
        if now.timeIntervalSince(lastLive) >= Self.live, now.timeIntervalSince(liveTried) >= gap {
            liveTried = now; liveTries += 1
            return .restartLive(hard: liveTries > 1)
        }
        return .none
    }

    private mutating func relink(_ now: Date) -> Action {
        guard now.timeIntervalSince(relinked) >= Self.relinkGap * Double(1 << min(relinks, 3)) else { return .none }
        relinked = now; relinks += 1
        return .relink
    }
}

/// Warum die Verbindung weg war, in einfachen Worten
enum DropCause: String, Codable, CaseIterable {
    case range, watch, pairing, encryption, limit, stalled, bluetooth, app, user, failed, unknown

    /// `code`: Fehlernummer von CoreBluetooth (CBError), nil = ohne Fehler beendet
    static func from(domain: String?, code: Int?) -> DropCause {
        guard let code else { return .app }
        guard domain == "CBErrorDomain" else { return .unknown }
        switch code {
        case 6: return .range
        case 7: return .watch
        case 10: return .failed
        case 11: return .limit
        case 14: return .pairing
        case 15: return .encryption
        default: return .unknown
        }
    }

    var text: String {
        switch self {
        case .range: return "Kein Funk mehr zur Uhr"
        case .watch: return "Die Uhr hat die Verbindung beendet"
        case .pairing: return "Die Uhr kennt die Bluetooth-Kopplung mit dem iPhone nicht mehr"
        case .encryption: return "Die verschlüsselte Verbindung kam nicht zustande"
        case .limit: return "Zu viele Bluetooth-Geräte gleichzeitig"
        case .stalled: return "Die Uhr hat nicht mehr geantwortet, DigiFit hat neu verbunden"
        case .bluetooth: return "Bluetooth war aus"
        case .app: return "Vom iPhone beendet"
        case .user: return "Von dir getrennt"
        case .failed: return "Der Verbindungsaufbau ist fehlgeschlagen"
        case .unknown: return "Unbekannter Grund"
        }
    }
    var tip: String {
        switch self {
        case .range: return "Uhr und iPhone waren zu weit auseinander, oder der Akku der Uhr war leer."
        case .watch: return "Das passiert, wenn die Uhr neu startet, der Akku schwach ist oder ein anderes Gerät sie übernimmt. Schließ FitCloudPro und schau, ob es dann besser wird."
        case .pairing, .encryption: return "Öffne am iPhone Einstellungen › Bluetooth, tippe bei der Uhr auf ⓘ und dann auf „Dieses Gerät ignorieren“. Verbinde sie danach in DigiFit neu."
        case .limit: return "Trenne ein Bluetooth-Gerät, das du gerade nicht brauchst."
        case .stalled: return "Kommt das oft vor, starte die Uhr einmal neu."
        case .failed: return "Leg die Uhr neben das iPhone. DigiFit versucht es von selbst weiter."
        case .bluetooth: return "Schalte Bluetooth in den iPhone-Einstellungen ein."
        case .app, .user, .unknown: return ""
        }
    }
}

struct LinkEvent: Codable, Equatable, Identifiable {
    enum Kind: String, Codable { case start, connected, dropped, note }
    var id = UUID()
    var t: Date
    var kind: Kind
    var cause: DropCause?
    var text = ""
    /// Wie lange die Verbindung bis dahin hielt
    var seconds: Double?
    /// War DigiFit gerade offen?
    var active: Bool
    var battery: Int?

    /// Eine Zeile zum Lesen, ohne Uhrzeit
    var line: String {
        switch kind {
        case .start: return text
        case .connected: return "Verbunden"
        case .dropped: return "Getrennt: " + (cause ?? .unknown).text
        case .note: return text
        }
    }
}

/// Verbindungs-Protokoll. Bleibt auch nach einem Neustart der App erhalten und enthält keine Messwerte.
struct LinkJournal: Codable, Equatable {
    static let max = 200
    private(set) var events: [LinkEvent] = []
    /// Seit wann verbunden (nil = getrennt)
    private(set) var since: Date?

    private mutating func add(_ e: LinkEvent) { events = Array((events + [e]).suffix(Self.max)) }

    /// App gestartet. War die Uhr beim letzten Mal noch verbunden, wurde DigiFit mittendrin beendet.
    /// `launch`: Start der App. iOS kann die Verbindung schon davor in diesem Lauf übergeben haben, die zählt nicht als alte.
    mutating func started(_ now: Date, active: Bool, launch: Date? = nil) {
        let cut = since.map { $0 < launch ?? now } ?? false
        if cut { since = nil }
        let how = active ? "DigiFit geöffnet" : "DigiFit im Hintergrund gestartet"
        add(LinkEvent(t: now, kind: .start, text: cut ? how + ". Vorher wurde die App beendet, während die Uhr verbunden war" : how, active: active))
    }
    mutating func connected(_ now: Date, active: Bool, battery: Int?) {
        since = now
        add(LinkEvent(t: now, kind: .connected, active: active, battery: battery))
    }
    /// Nur eine bestehende Verbindung kann abreißen, sonst stünde jeder wartende Versuch als Abbruch da
    @discardableResult
    mutating func dropped(_ now: Date, cause: DropCause, detail: String = "", active: Bool, battery: Int?) -> Bool {
        guard let s = since else { return false }
        since = nil
        add(LinkEvent(t: now, kind: .dropped, cause: cause, text: detail, seconds: Swift.max(0, now.timeIntervalSince(s)), active: active, battery: battery))
        return true
    }
    /// Gleiche Hinweise hintereinander nur einmal
    mutating func note(_ now: Date, _ text: String, active: Bool, battery: Int? = nil) {
        if let l = events.last, l.kind == .note, l.text == text { return }
        add(LinkEvent(t: now, kind: .note, text: text, active: active, battery: battery))
    }

    /// Echte Abbrüche, also nicht von Hand oder durch ausgeschaltetes Bluetooth
    func drops(since d: Date) -> [LinkEvent] {
        events.filter { $0.kind == .dropped && $0.t >= d && $0.cause != .user && $0.cause != .bluetooth }
    }
    /// Häufigster Grund der letzten 24 Stunden
    func mainCause(_ now: Date) -> (cause: DropCause, count: Int)? {
        let c = Dictionary(grouping: drops(since: now.addingTimeInterval(-86_400)), by: { $0.cause ?? .unknown }).mapValues(\.count)
        return c.max { ($0.value, $1.key.rawValue) < ($1.value, $0.key.rawValue) }.map { (cause: $0.key, count: $0.value) }
    }
    func summary(_ now: Date) -> String {
        let n = drops(since: now.addingTimeInterval(-86_400)).count
        guard n > 0, let m = mainCause(now) else { return "Kein Abbruch in den letzten 24 Stunden" }
        return n == 1 ? "1 Abbruch in den letzten 24 Stunden" : "\(n) Abbrüche in den letzten 24 Stunden, meist: \(m.cause.text)"
    }

    static func span(_ s: Double) -> String {
        let m = Int(s) / 60
        return m < 1 ? "\(Int(s)) s" : m < 60 ? "\(m) min" : "\(m / 60) h \(m % 60) min"
    }

    /// Text zum Verschicken. `log`: Zeilen des System-Logs, Rohdaten der Uhr kommen nicht mit.
    func report(_ now: Date, head: [String], log: [String], zone: TimeZone = .current) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "de_DE"); f.timeZone = zone; f.dateFormat = "dd.MM. HH:mm:ss"
        let lines = events.map { e -> String in
            var x = ["\(f.string(from: e.t))  \(e.line)"]
            if let s = e.seconds { x.append("hielt \(Self.span(s))") }
            if e.kind == .dropped, !e.text.isEmpty { x.append(e.text) }
            if let b = e.battery { x.append("Uhr-Akku \(b) %") }
            x.append(e.active ? "App offen" : "App im Hintergrund")
            return x.joined(separator: " · ")
        }
        let tech = log.filter { !$0.contains("←") && !$0.contains("→") }.suffix(60)
        return (["DigiFit Verbindungs-Protokoll", "Erstellt " + f.string(from: now)] + head + [summary(now), "", "Ereignisse"] + lines + ["", "Technik"] + tech).joined(separator: "\n") + "\n"
    }
}

extension LinkJournal {
    /// Beispiel für Bildschirmfotos
    static func sample(_ now: Date = Date()) -> LinkJournal {
        var j = LinkJournal()
        let t = { (min: Double) in now.addingTimeInterval(-min * 60) }
        j.started(t(200), active: true)
        j.connected(t(199), active: true, battery: 86)
        j.dropped(t(120), cause: .range, active: false, battery: 84)
        j.connected(t(112), active: false, battery: 84)
        j.note(t(60), "Live-Messung stand, neu gestartet", active: false, battery: 83)
        j.dropped(t(34), cause: .range, active: false, battery: 82)
        j.connected(t(33), active: true, battery: 82)
        return j
    }
}
