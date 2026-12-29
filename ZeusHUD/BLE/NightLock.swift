import Foundation

/// Was der Nachtschutz zurückgestellt hat und wann
struct NightFix: Codable, Equatable { var t: Date; var what: String }

/// Alles, was der Nachtschutz behält, auch über einen Neustart der App. `base`: Art der Einstellung → Bytes
struct NightState: Codable, Equatable {
    var on = false
    /// Minuten seit Mitternacht. `from` bis 1440 (= Mitternacht), `to` am Morgen danach
    var from = 22 * 60, to = 7 * 60
    var base: [Int: [UInt8]] = [:]
    var face = -1
    var seen: Date?
    var seenFace: Date?
    /// Zeitraum für „Beim Anheben einschalten“, bevor der Nachtschutz ihn geändert hat
    var wristBefore: [UInt8]?
    var fixes: [NightFix] = []

    /// Was der Nachtschutz bei dieser Uhr wirklich schützt, als Sätze für die Karte. Es zählt nur, was die Uhr gemeldet hat.
    /// `canSwitch`: Zifferblatt umschalten erlaubt, nil = noch nicht gemeldet
    func cover(canSwitch: Bool?) -> [String] {
        let yes = (canSwitch == true && face >= 0 ? ["Zifferblatt"] : []) + [78, 45, 36, 39, 42, 26, 122].filter { base[$0] != nil }.compactMap { NightLock.labels[$0] }
        if yes.isEmpty { return ["Sobald deine Uhr ihre Einstellungen gemeldet hat, steht hier, was geschützt ist. Wecker gehören nicht dazu."] }
        let no = (canSwitch == false ? ["Zifferblatt"] : []) + (base.isEmpty ? [] : [78, 122].filter { base[$0] == nil }.compactMap { NightLock.labels[$0] })
        var out = ["Geschützt: \(yes.joined(separator: ", ")).",
                   "Wecker gehören nicht dazu." + (no.isEmpty ? "" : " Bei deiner Uhr geht es nicht für: \(no.joined(separator: ", ")).")]
        if let w = base[NightLock.wrist], w.count >= 5, w[0] == 0 || Array(w[1..<5]) == NightLock.span(to, min(from, 1439)) {
            out.append("In dieser Zeit geht die Anzeige beim Anheben nicht an.")
        }
        return out
    }
}

/// Nachtschutz: Was sich nachts auf der Uhr verstellt, stellt DigiFit zurück. Dazu geht die Anzeige nachts beim Anheben nicht an.
/// Eine echte Tastensperre kennt das Protokoll nicht, nur eine Code-Sperre auf manchen Uhren (`pin`).
/// Gleiche Regeln wie Android (ble/NightLock.kt), gemeinsame Fälle in tests/uhr/nachtschutz.json.
final class NightLock {
    static let wrist = 45, maxTries = 2
    /// Funktion in der Geräte-Info: Die Uhr hat eine Code-Sperre. DigiFit liest das nur.
    static let pin = 280
    static let labels = [26: "Uhrzeit-Format und Einheiten", 36: "Pulsmessung", 39: "Bewegungs-Erinnerung", 42: "Trink-Erinnerung",
                         45: "Beim Anheben einschalten", 78: "Nicht stören", 122: "Helligkeit und Vibration"]
    static let fromChoices = [20, 21, 22, 23, 24].map { $0 * 60 }, toChoices = [5, 6, 7, 8, 9, 10].map { $0 * 60 }
    static func clock(_ m: Int) -> String { String(format: "%02d:%02d", m / 60 % 24, m % 60) }

    var now: () -> Date = { Date() }
    var calendar: () -> Calendar = { Calendar.current }
    /// Einstellung an die Uhr schreiben, ohne `sent` auszulösen
    var write: (Int, [UInt8]) -> Void = { _, _ in }
    var switchFace: (Int) -> Void = { _ in }
    /// Einstellungen gleich noch einmal lesen
    var recheck: () -> Void = {}
    var save: (NightState) -> Void = { _ in }

    private(set) var state = NightState()
    /// Selbst geschriebene Einstellungen: Was die Uhr danach meldet, gilt
    private var own: Set<Int> = []
    private var tries: [Int: Int] = [:], faceTries = 0
    private var wristRefused = false, fresh = false, freshFace = false
    private var lastTick = Date.distantPast

    func load(_ s: NightState) { state = s }
    private func set(_ change: (inout NightState) -> Void) {
        var s = state
        change(&s)
        if s != state { state = s; save(s) }
    }
    private func forget() { own = []; tries = [:]; faceTries = 0; wristRefused = false }

    /// Uhr neu angemeldet
    func connected() { forget(); fresh = true; freshFace = true }

    // MARK: Bedienung
    func turn(_ on: Bool) {
        guard on != state.on else { return }
        forget()
        if !on, let b = state.base[Self.wrist], let old = state.wristBefore { write(Self.wrist, with(b, old)) }
        // wristBefore bleibt stehen, bis die Uhr den alten Zeitraum bestätigt (sie ist vielleicht gerade nicht verbunden)
        set { $0.on = on; $0.base = [:]; $0.face = -1; $0.fixes = []; $0.seen = nil; $0.seenFace = nil }
        recheck()
    }

    func times(_ from: Int, _ to: Int) {
        let w = state.base[Self.wrist]
        set { $0.from = from; $0.to = to }
        guard state.on, let w else { return }
        let v = wanted(w)
        guard v != w else { return }
        set { $0.base[Self.wrist] = v }
        own.insert(Self.wrist); write(Self.wrist, v); recheck()
    }

    /// Zeitraum, in dem Anheben die Anzeige einschaltet
    var wristWindow: (Int, Int) { state.on ? (state.to, min(state.from, 1439)) : (0, 1439) }

    /// Selbst in DigiFit geändert: gilt ab jetzt, auch nachts
    func sent(_ type: Int, _ data: [UInt8]) {
        guard state.on, Self.labels[type] != nil else { return }
        own.insert(type); tries[type] = nil
        set { $0.base[type] = data; if type == Self.wrist, $0.wristBefore == nil { $0.wristBefore = Self.span(0, 1439) } }
        recheck()
    }
    func faceChosen(_ slot: Int) { if state.on { faceTries = 0; set { $0.face = slot } } }

    // MARK: Meldungen der Uhr
    func config(_ items: [Int: [UInt8]]) {
        guard state.on else { giveBackWrist(items[Self.wrist]); return }
        let t = now(), guarding = guarded(t, state.seen, fresh)
        fresh = false
        var base = state.base, fixes: [NightFix] = [], out: [(Int, [UInt8])] = []
        for (type, v) in items.sorted(by: { $0.key < $1.key }) {
            guard let label = Self.labels[type] else { continue }
            let b = base[type], n = tries[type] ?? 0
            if own.remove(type) != nil { base[type] = v; continue }
            if b == v { tries[type] = nil; continue }
            if n >= Self.maxTries { base[type] = v; tries[type] = nil; if type == Self.wrist { wristRefused = true }; continue }
            let back = guarding ? b : nil
            let want = back ?? (type == Self.wrist ? wanted(v) : v)
            base[type] = want
            if want == v { continue }
            tries[type] = n + 1
            out.append((type, want))
            if back != nil, n == 0 { fixes.append(NightFix(t: t, what: label)) }
        }
        set { $0.base = base; $0.seen = t; $0.fixes = Array(($0.fixes + fixes).suffix(20)) }
        out.forEach { write($0.0, $0.1) }
        if !out.isEmpty { recheck() }
    }

    func faces(_ current: Int, canSwitch: Bool) {
        guard state.on, current >= 0 else { return }
        let t = now(), guarding = guarded(t, state.seenFace, freshFace)
        freshFace = false
        if current != state.face, state.face >= 0, guarding, canSwitch, faceTries < Self.maxTries {
            faceTries += 1
            let first = faceTries == 1
            set { $0.seenFace = t; if first { $0.fixes = Array(($0.fixes + [NightFix(t: t, what: "Zifferblatt")]).suffix(20)) } }
            switchFace(state.face)
            return
        }
        faceTries = 0
        set { $0.face = current; $0.seenFace = t }
    }

    /// Nicht jede Uhr meldet Änderungen von selbst: nachts alle 15 Minuten nachsehen
    func due() -> Bool {
        let t = now()
        guard state.on, inNight(t), t.timeIntervalSince(lastTick) >= 14 * 60 else { return false }
        lastTick = t
        return true
    }

    // MARK: Zeiten
    func inNight(_ t: Date) -> Bool {
        let c = calendar().dateComponents([.hour, .minute], from: t), m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return m >= state.from || m < state.to
    }
    private func lastEnd(_ t: Date) -> Date {
        let c = calendar()
        func at(_ d: Date) -> Date { c.date(bySettingHour: state.to / 60, minute: state.to % 60, second: 0, of: d) ?? d }
        let today = at(t)
        return today <= t ? today : at(c.date(byAdding: .day, value: -1, to: t) ?? t)
    }
    /// Nachts, oder morgens beim ersten Verbinden, wenn die Uhr in der Nacht nicht verbunden war
    private func guarded(_ t: Date, _ seen: Date?, _ first: Bool) -> Bool {
        if inNight(t) { return true }
        guard first, let seen else { return false }
        let end = lastEnd(t)
        return seen < end && seen >= end.addingTimeInterval(-24 * 3600) && t.timeIntervalSince(end) < 12 * 3600
    }

    /// Was in den letzten 24 Stunden zurückgestellt wurde, jedes nur einmal
    func recent() -> [String] {
        let t = now()
        var out: [String] = []
        for f in state.fixes where t.timeIntervalSince(f.t) < 24 * 3600 && !out.contains(f.what) { out.append(f.what) }
        return out
    }

    // MARK: Anheben
    static func span(_ a: Int, _ b: Int) -> [UInt8] { [UInt8(a >> 8), UInt8(a & 0xFF), UInt8(b >> 8), UInt8(b & 0xFF)] }
    private var mine: [UInt8] { Self.span(state.to, min(state.from, 1439)) }
    private func with(_ v: [UInt8], _ span: [UInt8]) -> [UInt8] { v.count < 5 || span.count != 4 ? v : [v[0]] + span + v[5...] }
    private func wanted(_ v: [UInt8]) -> [UInt8] {
        guard !wristRefused, v.count >= 5, v[0] == 1 else { return v }
        let now = Array(v[1..<5])
        guard now != mine else { return v }
        set { if $0.wristBefore == nil { $0.wristBefore = now } }
        return with(v, mine)
    }
    private func giveBackWrist(_ v: [UInt8]?) {
        guard let old = state.wristBefore, let v, v.count >= 5 else { return }
        set { $0.wristBefore = nil }
        if Array(v[1..<5]) == mine { write(Self.wrist, with(v, old)) }
    }

    // MARK: Protokoll
    /// Zu welcher Einstellung ein Schreib-Schlüssel gehört, und umgekehrt
    static func key(_ type: Int) -> Int { type == 122 ? 123 : type - 2 }
    static func type(_ key: Int) -> Int? { labels.keys.first { self.key($0) == key } }

    /// So, wie die Uhr die Einstellung auch annimmt. nil = diese Uhr kann sie nicht (dann nicht anfassen)
    static func clean(_ type: Int, _ v: [UInt8], _ feat: (Int) -> Bool) -> [UInt8]? {
        func cut(_ n: Int) -> [UInt8]? { v.count < n ? nil : Array(v[0..<n]) }
        switch type {
        case 26: return v.count < 2 ? nil : (feat(520) ? v : [0] + v[1...])
        case 36: return cut(feat(274) ? 7 : 5)
        case 39: return cut(feat(275) ? 7 : 5)
        case 42: return cut(7)
        case wrist: return cut(9)
        case 78: return feat(264) ? cut(6) : nil
        case 122: return feat(17) ? cut(38) : nil
        default: return nil
        }
    }
}
