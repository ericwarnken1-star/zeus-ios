import Foundation

/// Ein Platz für ein Zifferblatt auf der Uhr
struct WatchFace: Equatable, Identifiable {
    var slot, no, version, type: Int
    var id: Int { slot }
}

/// Bildschirmtyp der Uhr und wie viel KB das größte ladbare Zifferblatt haben darf (0 = kein Platz). Nur gelesen, für eigene Zifferblätter.
struct FaceRoom: Equatable { var lcd: Int, tool: String, kb: Int }

/// Was die Uhr zu ihren Zifferblättern meldet
struct FaceInfo: Equatable {
    /// Platz des Zifferblatts, das gerade an ist. -1 = nicht bekannt
    var current: Int
    /// Nummer des Zifferblatts, das gerade an ist
    var currentNo: Int
    var faces: [WatchFace]
    /// Erlaubt die Uhr das Umschalten durch eine App?
    var canSwitch: Bool
    var room: FaceRoom?
}

/// Was auf der Seite unter „Zifferblätter“ steht
enum FaceNote {
    case none, asking, noAnswer, switching, done, failed
    var text: String {
        switch self {
        case .none: return ""
        case .asking: return "Deine Uhr wird nach ihren Zifferblättern gefragt …"
        case .noAnswer: return "Deine Uhr hat auf die Frage nach den Zifferblättern nicht geantwortet. Umschalten geht dann nur direkt auf der Uhr."
        case .switching: return "Wird umgeschaltet …"
        case .done: return "✓ Zifferblatt ist an"
        case .failed: return "Die Uhr hat nicht gewechselt. Schalte das Zifferblatt bitte direkt auf der Uhr um."
        }
    }
}

struct FaceState: Equatable { var info: FaceInfo?; var note = FaceNote.none }

/// Zifferblätter der FitCloud-Uhren lesen und umschalten.
/// Gleiche Regeln wie Android (ble/WatchFaces.kt) und Web (js/faces.js), gemeinsame Fälle in tests/uhr/faces.json.
enum WatchFaces {
    /// Funktionen aus der Geräte-Info: mehrere Plätze, Umschalten per App, neue Oberfläche, lange Nummern
    static let multi = 284, canSwitch = 285, newUi = 286, longNo = 15

    /// Antwort der Uhr (Schlüssel 83) lesen. nil = zu kurz
    static func parse(_ d: [UInt8], multi: Bool, canSwitch: Bool, newUi: Bool, longNo: Bool) -> FaceInfo? {
        guard d.count >= 11 else { return nil }
        func b(_ i: Int) -> Int { Int(d[i]) }
        func w(_ i: Int) -> Int { b(i) << 8 | b(i + 1) }
        var no = w(4), x = w(6)
        if newUi || longNo { no |= b(6) << 16; x = b(7) }
        var faces: [WatchFace] = [], o = 11, kb = 0
        if multi, d.count > o {
            let n = b(o); o += 1
            for i in 0..<n {
                guard o + 6 <= d.count else { break }
                let type = b(o)
                var f = w(o + 1), version = w(o + 3), empty = f == 0xFFFF
                if newUi { empty = empty && b(o + 3) == 0xFF; f |= b(o + 3) << 16; version = b(o + 4) }
                // Letztes Byte: Größe in 32 KB. Typ 0 ist fest eingebaut, die anderen Plätze lassen sich füllen
                if type != 0 { kb = max(kb, b(o + 5) * 32) }
                o += 6
                if !empty { faces.append(WatchFace(slot: i, no: f, version: version, type: type)) }
                if canSwitch { guard o < d.count else { break }; o += 1 + b(o) * 7 }
            }
        }
        // Mit Umschalten meldet die Uhr den Platz, sonst nur die Nummer
        let same = faces.filter { $0.no == no }
        let cur = multi && canSwitch ? (faces.contains { $0.slot == x } ? x : -1) : (same.count == 1 ? same[0].slot : -1)
        return FaceInfo(current: cur, currentNo: faces.first { $0.slot == cur }?.no ?? no, faces: faces, canSwitch: multi && canSwitch && faces.count > 1,
                        room: FaceRoom(lcd: b(8), tool: "\(b(9)).\(b(10))", kb: kb))
    }

    /// Eigener Name oder „Zifferblatt 2“, gezählt wie auf der Uhr
    static func name(_ i: FaceInfo, _ f: WatchFace, _ names: [String: String]) -> String {
        if let n = names[key(f)], !n.isEmpty { return n }
        return "Zifferblatt \((i.faces.firstIndex(of: f) ?? 0) + 1)"
    }
    /// Der Name gehört zum Zifferblatt auf diesem Platz. Kommt dort ein anderes hin, gilt er nicht mehr.
    static func key(_ f: WatchFace) -> String { "\(f.slot)-\(f.no)" }
}

/// Fragt die Uhr, schaltet um und prüft danach, ob es geklappt hat
final class FaceControl {
    static let readAfter = 0.7, timeout = 8.0, pushWait = 1.5, maxTries = 3
    var later: (Double, @escaping () -> Void) -> Void = { s, step in DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: step) }
    var online: () -> Bool = { false }
    var read: () -> Void = {}
    var change: (Int) -> Void = { _ in }
    var show: (FaceState) -> Void = { _ in }

    private(set) var state = FaceState()
    private var wanted = -1, tries = 0, asked = false, gen = 0

    private func set(_ s: FaceState) { if s != state { state = s; show(s) } }
    private func plan(_ s: Double, _ step: @escaping () -> Void) {
        gen += 1
        let g = gen
        later(s) { [weak self] in if self?.gen == g { step() } }
    }

    /// Uhr angemeldet: nach den Zifferblättern fragen
    func ask() {
        guard online(), wanted < 0 else { return }
        asked = true
        if state.info == nil { set(FaceState(note: .asking)) }
        read()
        plan(Self.timeout) { [weak self] in
            guard let self else { return }
            self.asked = false
            if self.state.info == nil { self.set(FaceState(note: .noAnswer)) }
        }
    }

    /// Uhr meldet eine Änderung. Mehrere kurz nacheinander ergeben eine Frage.
    func changed() { if wanted < 0, !asked { plan(Self.pushWait) { [weak self] in self?.ask() } } }

    func offline() { gen += 1; wanted = -1; asked = false; set(FaceState()) }

    func tap(_ slot: Int) {
        guard let i = state.info, online(), i.canSwitch, wanted < 0, slot != i.current, i.faces.contains(where: { $0.slot == slot }) else { return }
        wanted = slot; tries = 0; asked = false
        set(FaceState(info: i, note: .switching))
        change(slot)
        check()
    }

    private func check() {
        plan(Self.readAfter) { [weak self] in
            guard let self else { return }
            self.tries += 1
            self.read()
            self.plan(Self.timeout) { [weak self] in
                guard let self else { return }
                self.wanted = -1; self.set(FaceState(info: self.state.info, note: .failed))
            }
        }
    }

    func fromWatch(_ info: FaceInfo) {
        asked = false; gen += 1
        if wanted < 0 { set(FaceState(info: info, note: state.note == .done && info.current == state.info?.current ? .done : .none)); return }
        if info.current == wanted { wanted = -1; set(FaceState(info: info, note: .done)) }
        // Manche Uhren brauchen einen Moment, bis sie das neue melden
        else if tries < Self.maxTries { set(FaceState(info: info, note: .switching)); check() }
        else { wanted = -1; set(FaceState(info: info, note: .failed)) }
    }
}
