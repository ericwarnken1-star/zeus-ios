import Combine
import Foundation

extension Date {
    /// Millisekunden seit 1970, wie in den gemeinsamen Regeln
    var ms: Int64 { Int64((timeIntervalSince1970 * 1000).rounded()) }
    init(ms: Int64) { self.init(timeIntervalSince1970: Double(ms) / 1000) }
}

/// Alle Rekorde: aus dem Kraft-Logbuch, aus den Trainings und von Hand eingetragen. Regeln in `RecordRules`.
@MainActor
final class Rec: ObservableObject {
    static let shared = Rec()
    private static let file = "record-own.json", cacheFile = "record-tries.json"

    @Published private(set) var own: [OwnRecord] = Storage.load(file, as: [OwnRecord].self) ?? []
    /// Rekorde, die neuesten zuerst. nil, solange noch gerechnet wird.
    @Published private(set) var board: [RecEntry]?
    /// Reiter der Seite „Rekorde“: Meine, Freunde, Duelle
    @Published var tab = 0
    private(set) var tries: [RecTry] = []

    /// Die Strecke eines Trainings ändert sich nie: nur einmal rechnen und aufheben, auch wenn die Aufzeichnung später gelöscht ist
    private struct Done: Codable { var end: Date; var meters: Double; var full: Bool; var tries: [RecTry] }
    private var done: [String: Done] = Storage.load(cacheFile, as: [String: Done].self) ?? [:]
    /// In diesem Lauf der App schon nach einer Strecke gesucht
    private var looked = Set<String>()
    private var busy = false, again = false
    private var fresh: [LoggedWorkout] = []
    private var bag = Set<AnyCancellable>()

    private init() {
        StrengthLog.shared.$sets.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.refresh() }.store(in: &bag)
        NotificationCenter.default.publisher(for: WorkoutLog.changed).receive(on: DispatchQueue.main).sink { [weak self] _ in self?.refresh() }.store(in: &bag)
        refresh()
    }

    nonisolated private static func ofWorkout(_ w: LoggedWorkout, _ route: [RacePoint]) -> [RecTry] {
        RecordRules.workout(sport: w.kind, start: w.start.ms, secs: w.seconds, meters: w.meters ?? 0, route: route)
    }
    private func ofOwn(_ o: OwnRecord) -> RecTry? { RecUnit(rawValue: o.unit).map { RecTry(key: o.key, unit: $0, value: o.value, date: o.date, detail: o.detail) } }

    /// Neu rechnen, im Hintergrund. Kommt währenddessen etwas dazu, danach noch einmal.
    func refresh() {
        again = true
        guard !busy else { return }
        busy = true
        Task {
            while again { again = false; await compute() }
            busy = false
        }
    }

    private func compute() async {
        let sets = StrengthLog.shared.sets, known = done, seen = looked
        let r = await Task.detached(priority: .utility) { () -> (lifts: [RecTry], runs: [RecTry], done: [String: Done], new: Bool, looked: Set<String>) in
            let lifts = sets.compactMap { RecordRules.lift(LiftRules.kind($0.exercise), $0.exercise, $0.work, date: $0.date.ms) }
            var out: [String: Done] = [:], runs: [RecTry] = [], new = false, open: [LoggedWorkout] = []
            for w in WorkoutLog.all() {
                if let d = known[w.id], d.end == w.end, d.meters == w.meters ?? 0, d.full || seen.contains(w.id) { out[w.id] = d; runs += d.tries } else { open.append(w) }
            }
            // Nur wo eine Strecke etwas ändert, die Aufzeichnung lesen
            let old = open.contains { ($0.meters ?? 0) >= 500 } ? await WorkoutTraces.races() : [:]
            for w in open {
                let far = (w.meters ?? 0) >= 500, route = far ? await WorkoutTraces.route(w, races: old) : []
                var d = Done(end: w.end, meters: w.meters ?? 0, full: !far || route.count > 1, tries: Rec.ofWorkout(w, route))
                // Die Aufzeichnung fehlt inzwischen: was früher gerechnet wurde, bleibt
                if !d.full, let k = known[w.id], k.end == w.end, k.meters == d.meters { d = k }
                out[w.id] = d; runs += d.tries; new = true
            }
            return (lifts, runs, out, new || out.count != known.count, Set(open.map(\.id)))
        }.value
        // Eben Gespeichertes kennt die ganze Strecke und geht vor
        done = r.done.merging(done.filter { d in fresh.contains { $0.id == d.key } }) { _, mine in mine }
        looked.formUnion(r.looked)
        if r.new { let d = done; Task.detached(priority: .utility) { Storage.save(d, Rec.cacheFile) } }
        tries = r.lifts + r.runs + own.compactMap(ofOwn)
        board = RecordRules.board(tries)
        guard !again else { return }
        let l = fresh
        fresh = []
        for w in l { cheer(beaten(by: w).filter { b in board?.first { $0.key == b.entry.key }?.date == w.start.ms }) }
    }

    /// Nach dem Speichern eines neuen Trainings, `route` mit allen Punkten. Nachgetragenes von früher zählt nur, wenn es noch der aktuelle Rekord ist.
    func saved(kind: String, start: Date, route: [RacePoint] = []) {
        let id = "\(kind)-\(Int(start.timeIntervalSince1970))"
        guard let w = WorkoutLog.all().last(where: { $0.id == id }) else { return }
        done[id] = Done(end: w.end, meters: w.meters ?? 0, full: true, tries: Self.ofWorkout(w, route))
        fresh.append(w)
        refresh()
    }

    /// Welche Rekorde hat dieses Training gebracht? Feste Strecken zuerst, dann Weite, dann Dauer.
    func beaten(by w: LoggedWorkout) -> [RecordRules.Beaten] {
        let mine = Set(done[w.id]?.tries ?? []), keys = Set(mine.map(\.key)), t = w.start.ms, order: [RecUnit] = [.time, .m, .secs]
        let rel = tries.filter { keys.contains($0.key) && $0.date <= t }
        func rank(_ b: RecordRules.Beaten) -> Int { order.firstIndex(of: b.entry.unit) ?? order.count }
        return RecordRules.beaten(RecordRules.board(rel.filter { !mine.contains($0) }), rel).enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
    }

    func title(_ key: String) -> String {
        RecordRules.title(key, exercise: { Catalog.exercise($0).name }, kind: LiftRules.kind, sport: { Sports.by($0).name }, own: own.first { $0.key == key }?.title)
    }
    /// Was groß dasteht: beim Gewicht der Satz selbst, sonst der Wert
    func value(_ t: RecTry) -> String { t.detail ?? RecordRules.fmt(t.unit, t.value) }
    func value(_ e: RecEntry) -> String { value(e.last) }
    func sub(_ e: RecEntry) -> String? { e.unit == .kg && e.detail != nil ? "Geschätztes Maximum " + RecordRules.fmt(.kg, e.value) : nil }

    private func save(_ l: [OwnRecord]) {
        let gone = Set(own.compactMap(ofOwn))
        tries = tries.filter { !gone.contains($0) } + l.compactMap(ofOwn)
        own = l
        Storage.save(l, Self.file)
        if board != nil { board = RecordRules.board(tries) }
    }

    /// Speichert den Versuch und sagt, was dabei herauskam
    func add(_ o: OwnRecord) -> String {
        guard let new = ofOwn(o) else { return "Das hat nicht geklappt. Bitte versuch es noch einmal." }
        let old = tries.filter { $0.key == o.key }
        save(own + [o])
        if let b = RecordRules.beaten(RecordRules.board(old), old + [new]).first {
            cheer([b])
            return "🏆 Neuer Rekord, \(RecordRules.gain(new.unit, b.entry.value, b.old))."
        }
        return old.isEmpty ? "Eingetragen. Das ist jetzt dein Rekord." : "Eingetragen. Dein Rekord steht noch."
    }
    func remove(_ o: OwnRecord) { save(own.filter { $0.id != o.id }) }
    func restore(_ o: OwnRecord) { if !own.contains(where: { $0.id == o.id }) { save(own + [o]) } }

    private func cheer(_ l: [RecordRules.Beaten]) {
        guard let b = l.first else { return }
        let more = l.count == 1 ? "" : l.count == 2 ? ". Dazu ein weiterer Rekord." : ". Dazu \(l.count - 1) weitere Rekorde."
        Notifier.shared.post("🏆 Neuer Rekord: \(title(b.entry.key))", "\(value(b.entry)), \(RecordRules.gain(b.entry.unit, b.entry.value, b.old))" + more, id: "pr")
    }
}
