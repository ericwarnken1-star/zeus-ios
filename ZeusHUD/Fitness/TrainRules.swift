import Foundation

// KI-Trainingsplan: Daten und Regeln, ohne iOS (Android: fitness/TrainPlan.kt, Web: app/js/train.js). Alle drei prüfen dieselben Fälle aus tests/trainingsplan/trainingsplan.json.

/// Was jemand will und kann. Leere Listen heißen: passend zu den Zielen.
struct TrainPrefs: Codable, Equatable {
    /// Erstes Ziel oder „fit“. Ältere Fassungen kennen nur dieses, gelesen wird über `TrainPlans.goals`.
    var goal = "fit"
    /// Fehlt in Dateien aus älteren Fassungen, deshalb freiwillig: Sonst ließen sich die Vorlieben nicht mehr lesen.
    var goals: [String]?
    var areas: Set<String> = []
    var focus: Set<String> = []
    var split = "auto"
    var methods: Set<String> = []
    var place = "zuhause"
    var gear: Set<String> = []
    var sports: Set<String> = []
    var level = 1
    /// 0 = Montag
    var days = [0, 2, 4]
    var minutes = 30
    var weeks = 4
    var avoid: Set<String> = []
    var note = ""
}

struct TrainItem: Codable, Hashable { var ex: String; var reps: Int; var secs: Int; var side: Bool; var kg: Bool }
struct TrainBlock: Codable, Hashable { var method: String; var phase: String; var rounds: Int; var rest: Int; var items: [TrainItem] }
struct TrainInterval: Codable, Hashable { var label: String; var secs: Int; var zone: Int }

/// Eine Einheit der Woche. `ab`: 0 = Woche A, 1 = Woche B
struct TrainSession: Codable, Hashable {
    var ab: Int; var day: Int; var title: String; var area: String; var sport: String; var cardio: String; var hard: String
    var minutes: Int; var why: String; var blocks: [TrainBlock]; var iv: [TrainInterval]

    /// Draußen mit GPS statt geführt in der App
    var gps: Bool { ["run", "walk", "bike"].contains(sport) }
    var methods: [String] {
        var out: [String] = []
        for m in [cardio] + blocks.filter({ $0.phase == "main" }).map(\.method) where !m.isEmpty && !out.contains(m) { out.append(m) }
        return out
    }
}

struct TrainPlan: Codable, Equatable {
    var id: Int; var start: Date; var weeks: Int; var note: String; var sessions: [TrainSession]
    /// Rückmeldung je Bereich: -3 viel leichter bis 3 viel schwerer
    var adj: [String: Int] = [:]
}

/// Ein Schritt im geführten Training. secs = 0: nach Wiederholungen, weiter mit einem Tipp.
struct TrainStep: Hashable {
    enum Kind: String { case work, rest, cardio }
    var kind: Kind
    var ex = "", label = "", secs = 0, reps = 0, side = 0, method = "", block = 0, round = 0, rounds = 0, kg = false, hint = "", zone = 0
}

enum TrainRules {
    private static let pyramid = [12, 10, 8, 6]
    static let setMethods: Set<String> = ["sets", "heavy", "pyramid", "superset", "dropset", "slow", "iso"]

    /// Woche 0, 1, 2 steigern, jede vierte Woche entlastet
    static func phase(_ week: Int, _ weeks: Int) -> Int { weeks < 2 ? 0 : week % 4 }
    static func easy(_ week: Int, _ weeks: Int, _ light: Bool) -> Bool { light || phase(week, weeks) == 3 }
    /// Woche A oder B; ohne B läuft A jede Woche
    static func ab(_ p: TrainPlan, _ week: Int) -> Int { p.sessions.contains { $0.ab == 1 } ? week % 2 : 0 }
    /// Kaufmännisch runden wie Android und Web
    private static func whole(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }
    private static func round5(_ x: Double) -> Int { max(5, whole(x / 5) * 5) }

    static func intervals(_ s: TrainSession, week: Int, weeks: Int, adj: Int, light: Bool) -> [TrainInterval] {
        let p = Double(phase(week, weeks)), easy = easy(week, weeks, light)
        return s.iv.enumerated().map { i, x in
            var y = x
            if s.iv.count < 3 || i == 0 || i == s.iv.count - 1 { return x }
            if easy { y.secs = round5(Double(x.secs) * 0.7) }
            else if x.zone >= 2 { y.secs = round5(Double(x.secs) * (1 + 0.1 * p) * (1 + 0.07 * Double(adj))) }
            return y
        }
    }

    static func block(_ b: TrainBlock, week: Int, weeks: Int, adj: Int, light: Bool) -> TrainBlock {
        guard b.phase == "main" else { return b }
        let easy = easy(week, weeks, light), up = easy ? 0 : phase(week, weeks)
        let a = 1 + 0.07 * Double(light ? min(0, adj) : adj)
        var out = b
        switch b.method {
        case "emom", "amrap": out.rounds = easy ? max(4, whole(Double(b.rounds) * 0.7)) : b.rounds + up
        case "hiit": out.rounds = easy ? max(1, b.rounds - 1) : b.rounds + (up == 2 ? 1 : 0)
        case "tabata": break
        default: if easy { out.rounds = max(1, b.rounds - 1) }
        }
        let fixedReps = ["heavy", "pyramid", "dropset"].contains(b.method), grows = ["iso", "circuit", "pilates", "balance"].contains(b.method)
        out.items = b.items.map { i in
            var j = i
            if i.reps > 0 && !fixedReps { j.reps = max(1, whole(Double(i.reps) * (1 + 0.08 * Double(up)) * a)) }
            if i.secs > 0 && grows { j.secs = round5(Double(i.secs) * (1 + 0.1 * Double(up)) * a) }
            return j
        }
        return out
    }

    static func steps(_ s: TrainSession, week: Int, weeks: Int, adj: Int = 0, light: Bool = false) -> [TrainStep] {
        var out: [TrainStep] = []
        let iv = intervals(s, week: week, weeks: weeks, adj: adj, light: light)
        for (i, x) in iv.enumerated() {
            out.append(TrainStep(kind: .cardio, label: x.label, secs: x.secs, method: s.cardio, block: -1, round: i + 1, rounds: iv.count, zone: x.zone))
        }
        for (bi, raw) in s.blocks.enumerated() where !raw.items.isEmpty {
            let b = block(raw, week: week, weeks: weeks, adj: adj, light: light), m = b.method, n = b.items.count, from = out.count
            let sides = !["circuit", "hiit", "tabata", "emom", "amrap"].contains(m)
            func work(_ i: TrainItem, _ round: Int, _ rounds: Int, secs: Int? = nil, reps: Int? = nil, kg: Bool? = nil, hint: String = "") {
                for side in i.side && sides ? [1, 2] : [0] {
                    out.append(TrainStep(kind: .work, ex: i.ex, secs: secs ?? i.secs, reps: reps ?? i.reps, side: side, method: m, block: bi, round: round, rounds: rounds, kg: kg ?? i.kg, hint: hint))
                }
            }
            func rest(_ secs: Int, _ label: String = "Pause") { if secs > 0 { out.append(TrainStep(kind: .rest, label: label, secs: secs, method: m, block: bi)) } }
            let all = Array(0..<max(0, b.rounds)).map { $0 + 1 }
            switch m {
            case "superset":
                for k in stride(from: 0, to: n, by: 2) {
                    for r in all { for i in b.items[k..<min(k + 2, n)] { work(i, r, b.rounds) }; rest(b.rest) }
                }
            case "sets", "heavy", "pyramid", "dropset", "slow", "iso":
                for i in b.items {
                    for r in all {
                        work(i, r, b.rounds, reps: m == "pyramid" ? pyramid[min(r, 4) - 1] : i.reps)
                        if m == "dropset" && r == b.rounds { work(i, r, b.rounds, hint: "drop") }
                        rest(b.rest)
                    }
                }
            case "tabata": for r in all { work(b.items[(r - 1) % n], r, b.rounds); rest(b.rest) }
            case "emom": for r in all { work(b.items[(r - 1) % n], r, b.rounds, secs: 60) }
            case "amrap": work(b.items[0], 1, 1, secs: b.rounds * 60, reps: 0, kg: false, hint: "amrap")
            default:
                for r in all {
                    for i in b.items { work(i, r, b.rounds); if b.rest > 0 { rest(b.rest) } else { rest(5, "Wechsel") } }
                    if r < b.rounds && (m == "circuit" || m == "hiit") { out.removeLast(); rest(60, "Rundenpause") }
                }
            }
            // Nach dem letzten Satz eines Blocks nur kurz verschnaufen, am Ende gar nicht mehr
            if out.count > from, var l = out.last, l.kind == .rest {
                out.removeLast()
                if bi < s.blocks.count - 1 { l.secs = min(l.secs, 30); l.label = "Gleich geht’s weiter"; out.append(l) }
            }
        }
        return out
    }

    static func secs(_ l: [TrainStep]) -> Double { l.reduce(0) { $0 + ($1.secs > 0 ? Double($1.secs) : Double($1.reps) * ($1.method == "slow" ? 6 : 3.2)) } }
    static func minutes(_ l: [TrainStep]) -> Int { max(1, whole(secs(l) / 60)) }

    /// Vorschlag fürs Gewicht aus dem geschätzten Maximum, etwas darunter, auf 2,5 kg
    static func weight(_ best: Double, _ reps: Int) -> Double {
        best > 0 && reps > 0 ? max(2.5, Double(whole(best / (1 + Double(reps) / 30) * 0.93 / 2.5)) * 2.5) : 0
    }

    // MARK: Kalender

    private static func add(_ d: Date, _ n: Int, _ cal: Calendar) -> Date { cal.date(byAdding: .day, value: n, to: d) ?? d }
    /// Montag = 0
    static func weekday(_ d: Date, _ cal: Calendar = .current) -> Int { (cal.component(.weekday, from: d) + 5) % 7 }
    /// Tag einer Einheit. Woche 1 beginnt am Starttag, egal an welchem Wochentag.
    static func date(_ p: TrainPlan, _ week: Int, _ day: Int, _ cal: Calendar = .current) -> Date { add(p.start, week * 7 + (day - weekday(p.start, cal) + 7) % 7, cal) }
    static func end(_ p: TrainPlan, _ cal: Calendar = .current) -> Date { add(p.start, p.weeks * 7 - 1, cal) }
    static func over(_ p: TrainPlan, now: Date = Date(), _ cal: Calendar = .current) -> Bool { cal.startOfDay(for: now) > end(p, cal) }
    /// Laufende Woche, vor dem Start die erste, danach die letzte
    static func weekNow(_ p: TrainPlan, now: Date = Date(), _ cal: Calendar = .current) -> Int { (0..<p.weeks).last { add(p.start, $0 * 7, cal) <= now } ?? 0 }
    static func sessions(_ p: TrainPlan, _ week: Int, _ cal: Calendar = .current) -> [TrainSession] {
        let ab = ab(p, week)
        return p.sessions.filter { $0.ab == ab }.sorted { date(p, week, $0.day, cal) < date(p, week, $1.day, cal) }
    }
    static func session(_ p: TrainPlan, _ week: Int, _ day: Int) -> TrainSession? { let ab = ab(p, week); return p.sessions.first { $0.ab == ab && $0.day == day } }
}
