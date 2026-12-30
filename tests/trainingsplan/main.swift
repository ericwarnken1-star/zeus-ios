// Prüft TrainRules.swift und TrainPlan.swift ohne iPhone: tests/trainingsplan/pruefen.sh
// trainingsplan.json gilt für Android, iPhone und Web gleich.
import Foundation

func check(_ ok: Bool, _ what: String) { print(ok ? "ok    \(what)" : "FEHLT \(what)"); if !ok { exit(1) } }

struct Cases: Decodable {
    struct Case: Decodable { let session: Int, week: Int, weeks: Int, adj: Int, light: Bool, steps: String, minutes: Int }
    let sessions: [TrainSession], cases: [Case], weights: [[Double]]
}
/// auswahl.json: Auswahl mehrerer Ziele, erzeugt aus der Web-App
struct Picks: Decodable {
    struct State: Decodable { let goals: [String], auto: [String], open: [Int] }
    struct Pick: Decodable { let name: String, start: State, taps: [String], steps: [State?] }
    struct Read: Decodable { let name: String, goal: String, goals: [String]?, age: Int, want: [String] }
    struct Name: Decodable { let goals: [String], want: String }
    let max: Int, picks: [Pick], reads: [Read], names: [Name]
}
func signature(_ l: [TrainStep]) -> String {
    l.map { x in
        let parts = [String(x.kind.rawValue.prefix(1)), x.ex.isEmpty ? x.label : x.ex, "\(x.secs)", "\(x.reps)", "\(x.side)", x.method, "\(x.block)", "\(x.round)", "\(x.rounds)", x.kg ? "1" : "0", x.hint, "\(x.zone)"]
        return parts.joined(separator: "|")
    }.joined(separator: ";")
}

@MainActor func pruefen() async throws {
    let f = try JSONDecoder().decode(Cases.self, from: Data(contentsOf: URL(fileURLWithPath: "tests/trainingsplan/trainingsplan.json")))
    for c in f.cases {
        let st = TrainRules.steps(f.sessions[c.session], week: c.week, weeks: c.weeks, adj: c.adj, light: c.light)
        if signature(st) != c.steps || TrainRules.minutes(st) != c.minutes { check(false, "Einheit \(c.session) Woche \(c.week):\n\(signature(st))\n\(c.steps)") }
    }
    check(f.cases.count > 50, "\(f.cases.count) gemeinsame Fälle, gleich wie Android und Web")
    check(f.weights.allSatisfy { TrainRules.weight($0[0], Int($0[1])) == $0[2] }, "Vorschlag fürs Gewicht")

    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    func day(_ y: Int, _ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d))! }
    func s(_ d: Int, _ ab: Int = 0) -> TrainSession { TrainSession(ab: ab, day: d, title: "T\(d)", area: "kraft", sport: "", cardio: "", hard: "", minutes: 0, why: "", blocks: [], iv: []) }
    // Start Mittwoch: Woche 1 läuft Mi bis Di, auch über die Zeitumstellung am 28. März 2027
    var p = TrainPlan(id: 1, start: day(2027, 3, 24), weeks: 4, note: "", sessions: [s(0), s(2), s(6)])
    check(TrainRules.sessions(p, 0, cal).map(\.day) == [2, 6, 0], "Woche beginnt am Starttag")
    check(TrainRules.date(p, 0, 6, cal) == day(2027, 3, 28) && TrainRules.date(p, 0, 0, cal) == day(2027, 3, 29) && TrainRules.date(p, 1, 2, cal) == day(2027, 3, 31), "Tage auch über die Zeitumstellung")
    check(TrainRules.end(p, cal) == day(2027, 4, 20) && !TrainRules.over(p, now: day(2027, 4, 20).addingTimeInterval(80_000), cal) && TrainRules.over(p, now: day(2027, 4, 21), cal), "Ende des Plans")
    check([day(2027, 3, 30), day(2027, 3, 31), day(2027, 3, 1), day(2028, 1, 1)].map { TrainRules.weekNow(p, now: $0, cal) } == [0, 1, 0, 3], "Laufende Woche")
    p.sessions.append(s(4, 1))
    check(TrainRules.sessions(p, 1, cal).map(\.day) == [4] && TrainRules.sessions(p, 2, cal).count == 3, "Woche A und B im Wechsel")

    // Speicher und Anfrage an die KI, mit Ersatz für Cloud und Plans
    let t = TrainPlans.shared, w = WatchManager()
    for m in TrainPlans.methods { check(TrainPlans.areas.contains { $0.0 == m.area }, "Methode \(m.name)") }
    let ids = TrainPlans.goalGroups.flatMap(\.goals).map(\.id)
    check(ids.count == 58 && Set(ids).count == 58 && TrainPlans.goal("bodybuilding").name == "Bodybuilding", "58 Ziele")
    // Mehrere Ziele antippen, gespeicherte Stände lesen, Kurzfassung
    let a = try JSONDecoder().decode(Picks.self, from: Data(contentsOf: URL(fileURLWithPath: "tests/trainingsplan/auswahl.json")))
    func pick(_ s: Picks.State) -> GoalPick { GoalPick(goals: s.goals, auto: s.auto, open: s.open.sorted()) }
    for c in a.picks {
        var now = pick(c.start)
        for (tap, want) in zip(c.taps, c.steps) {
            var got = TrainPlans.goalGroups.firstIndex { $0.name == tap }.map { now.theme($0) } ?? now.goal(tap)
            got?.open.sort()
            if got != want.map(pick) { check(false, "\(c.name), \(tap): \(String(describing: got)) statt \(String(describing: want))") }
            now = got ?? now
        }
    }
    check(a.max == GoalPick.limit && a.picks.count >= 12, "\(a.picks.count) Abläufe beim Antippen, gleich wie Android und Web")
    for r in a.reads {
        var p = TrainPrefs(); p.goal = r.goal; p.goals = r.goals
        if TrainPlans.goals(p, age: r.age) != r.want { check(false, "\(r.name): \(TrainPlans.goals(p, age: r.age)) statt \(r.want)") }
    }
    check(a.reads.count >= 12, "\(a.reads.count) gespeicherte Stände")
    for n in a.names { t.setGoals(n.goals); check(TrainPlans.goalNames(t.prefs, age: 30) == n.want, n.want) }
    let before = try JSONDecoder().decode(TrainPrefs.self, from: Data(#"{"goal":"bodybuilding","areas":[],"focus":[],"split":"auto","methods":[],"place":"studio","gear":[],"sports":[],"level":2,"days":[0,4],"minutes":45,"weeks":8,"avoid":[],"note":""}"#.utf8))
    check(TrainPlans.goals(before, age: 30) == ["bodybuilding"] && before.minutes == 45 && TrainPlans.summary(before, age: 30) == "Bodybuilding, 2 Tage, 45 min", "Vorlieben aus einer älteren Fassung bleiben erhalten")

    let exercises = f.sessions.flatMap(\.blocks).flatMap(\.items).map(\.ex)
    check(exercises.allSatisfy { Catalog.exercise($0).id == $0 }, "Alle Übungen im Katalog")

    t.setGoals(["muskeln", "staerker", "ausdauer"]); t.prefs.avoid = ["knie"]; t.prefs.weeks = 8
    struct Answer: Encodable { let note: String; let sessions: [TrainSession] }
    Cloud.shared.answer = String(decoding: try JSONEncoder().encode(Answer(note: "Los", sessions: [s(1), s(3)])), as: UTF8.self)
    func wait() async throws { while !t.busy.isEmpty { try await Task.sleep(nanoseconds: 5_000_000) } }
    var done = false
    t.create(w, from: Date()) { done = true }; try await wait()
    let sent = Cloud.shared.body["prefs"] as? [String: Any]
    check(done && t.error.isEmpty && t.plan?.sessions.count == 2 && t.plan?.weeks == 8, "Plan von der KI übernommen")
    check(sent?["goal"] as? String == "muskeln" && sent?["goals"] as? [String] == ["muskeln", "staerker", "ausdauer"], "Alle Ziele mitgeschickt, das erste auch für ältere Server")
    check(sent?["avoid"] as? [String] == ["knie"] && sent?["age"] as? Int == 30 && Cloud.shared.body["mode"] as? String == "plan" && Cloud.shared.path == "/functions/v1/coach-training", "Wünsche mitgeschickt")
    let plans = Plans.shared
    check(plans.activeID == "kt" && plans.active?.sessions.count == 16 && plans.next?.date.map { $0 >= Calendar.current.startOfDay(for: Date()) } == true, "Als laufender Plan gestartet")
    let first = plans.next!
    plans.complete(first); check(plans.next?.id != first.id, "Erledigt, die nächste ist dran")
    plans.reopen(first.id); check(plans.next?.id == first.id, "Erledigt zurückgenommen")

    struct Swap: Encodable { let session: TrainSession }
    var other = s(5); other.title = "Neu"
    Cloud.shared.answer = String(decoding: try JSONEncoder().encode(Swap(session: other)), as: UTF8.self)
    t.swap(t.plan!.sessions[0], w); try await wait()
    check(t.plan?.sessions.map(\.title) == ["Neu", "T3"] && t.plan?.sessions[0].day == 1 && Cloud.shared.body["have"] as? [String] == ["T3"], "Einheit getauscht, der Tag bleibt")
    check(plans.active?.sessions.first { $0.title == "Neu" } != nil, "Auch im laufenden Plan getauscht")
    for _ in 0..<5 { t.rate(other, 1) }; check(t.plan?.adj["kraft"] == 3, "Rückmeldung höchstens 3")
    for _ in 0..<9 { t.rate(other, -1) }; check(t.plan?.adj["kraft"] == -3, "und mindestens -3")
    let old = t.plan
    Cloud.shared.answer = "kaputt"; t.create(w, from: Date()); try await wait()
    check(!t.error.isEmpty && t.plan == old, "Bei einem Fehler bleibt der alte Plan")
    // Geführtes Training, die Uhr läuft im Test von Hand
    let run = TrainRun.shared, work = w.workout
    var now = Date()
    func pass(_ secs: Double) { var x = 0.0; while x < secs && run.running { now += 0.25; x += 0.25; run.tick(now) } }
    func start(_ s: TrainSession) {
        t.setPlan(TrainPlan(id: Int.random(in: 10...1_000_000), start: Calendar.current.startOfDay(for: Date()), weeks: 4, note: "", sessions: [s]))
        plans.start(plans.guided!); run.prepare(0, s.day, light: false, w)
    }
    func block(_ m: String, _ phase: String, _ rounds: Int, _ rest: Int, _ ex: String, reps: Int = 0, secs: Int = 0, kg: Bool = false) -> TrainBlock {
        TrainBlock(method: m, phase: phase, rounds: rounds, rest: rest, items: [TrainItem(ex: ex, reps: reps, secs: secs, side: false, kg: kg)])
    }
    var x = s(1); x.blocks = [block("warmup", "warm", 1, 0, "catcow", secs: 30), block("sets", "main", 2, 60, "db_row", reps: 10, kg: true), block("stretch", "cool", 1, 0, "cobra", secs: 30)]
    start(x); run.toggle(at: now); pass(10)
    check(run.left == 20 && work.running && work.sport.id == "strength", "Training läuft, 10 Sekunden gezählt")
    run.toggle(at: now); now += 20; check(work.paused && run.left == 20, "Pause hält an"); run.toggle(at: now)
    while run.steps[run.index].ex != "db_row" { pass(1) }
    let i = run.index; pass(90); check(run.index == i, "Sätze warten auf den Tipp")
    for _ in 0..<8 { run.weigh(1) }
    run.next(at: now); check(StrengthLog.shared.sets.last?.kg == 20 && run.steps[run.index].kind == .rest, "Satz mit 20 kg im Logbuch, dann Pause")
    pass(60.25); check(run.steps[run.index].ex == "db_row" && run.kg == 20, "Gewicht bleibt für den nächsten Satz")
    run.next(skip: true, at: now); check(StrengthLog.shared.sets.count == 1, "Übersprungen zählt nicht")
    now += 600; run.tick(now); check(run.steps[run.index].ex == "cobra" && run.left == 30, "Nach langer Unterbrechung nur ein Schritt weiter")
    run.prepare(0, 1, light: false, w); check(run.started, "Zurückkommen startet nicht neu")
    pass(40); check(run.finished && !run.tooShort && work.log.last == "finish" && plans.done.count >= 1 && run.kcal > 1, "Fertig, gespeichert und im Plan erledigt")
    run.close(); check(run.session == nil, "Anzeige geschlossen")

    start(x); run.toggle(at: now); pass(5); run.stop(save: false)
    check(work.log.last == "discard" && !run.finished && plans.progress(plans.guided!) == 0, "Abbrechen speichert nichts")
    run.close(); start(x); run.toggle(at: now); pass(5); run.stop(save: true)
    check(work.log.last == "discard" && run.tooShort && plans.progress(plans.guided!) == 0, "Unter einer Minute zählt nicht"); run.close()
    work.begin(steps: nil, meters: nil); work.log = []; start(x); run.toggle(at: now); pass(5); run.stop(save: false)
    check(work.log.isEmpty && work.running, "Ein anderes laufendes Training bleibt unberührt"); run.close(); work.running = false

    for (n, s) in f.sessions.enumerated() {
        var s = s; s.ab = 0; start(s); if run.steps.isEmpty { run.close(); continue }
        let want = Double(run.steps.reduce(0) { $0 + $1.secs }), begin = now, count = run.steps.count
        run.toggle(at: now); var seen: Set<Int> = []
        while run.started { seen.insert(run.index); if run.steps[run.index].secs == 0 { run.next(at: now) } else { pass(1) } }
        if !(run.finished && seen.count == count && abs(now.timeIntervalSince(begin) - want) < 3) { check(false, "Einheit \(n) läuft durch: \(now.timeIntervalSince(begin)) statt \(want) s, \(seen.count) von \(count)") }
        run.close()
    }
    check(true, "Alle \(f.sessions.count) Einheiten laufen in der richtigen Zeit durch")

    t.prefs.methods = ["yoga", "tabata"]; t.setPlan(old!); check(t.missing(t.plan!).count == 2, "Fehlende Methoden genannt")

    t.demo()
    check(try JSONDecoder().decode(TrainPlan.self, from: JSONEncoder().encode(t.plan!)) == t.plan!, "Speichern und laden")
    print("Alles in Ordnung")
}
try await pruefen()
