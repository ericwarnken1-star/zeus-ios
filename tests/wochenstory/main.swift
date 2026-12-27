// Prüft Karten, Texte und Bildaufbau der Wochen-Story gegen die gemeinsamen Testfälle, ohne iPhone.
// Aufruf: tests/wochenstory/pruefen.sh
import Foundation

let cases = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [[String: Any]]
var checked = 0, wrong = 0
func same<T: Equatable>(_ at: String, _ want: T?, _ have: T?) { checked += 1; if want != have { wrong += 1; if wrong < 20 { print("FALSCH \(at): soll \(String(describing: want)), ist \(String(describing: have))") } } }
func near(_ at: String, _ want: Any?, _ have: Double?) {
    checked += 1; let w = (want as? NSNumber)?.doubleValue
    if (w == nil) != (have == nil) || abs((w ?? 0) - (have ?? 0)) > 0.11 { wrong += 1; if wrong < 20 { print("FALSCH \(at): soll \(String(describing: w)), ist \(String(describing: have))") } }
}

for c in cases {
    let name = c["name"] as! String
    let w = try! JSONDecoder().decode(WeekData.self, from: JSONSerialization.data(withJSONObject: c["week"]!)), cards = WeekStory.cards(w)
    same(name, c["headline"] as? String, WeekStory.headline(w))
    same(name, c["alt"] as? [String], cards.map(\.alt))
    let scenes = c["scenes"] as! [[String: Any]]
    same(name, scenes.map { $0["id"] as! String }, cards.map(\.id))
    for (s, card) in zip(scenes, cards) {
        let want = s["ops"] as! [[String: Any]], have = WeekStory.scene(card, w.monday)
        same("\(name) \(card.id) Anzahl", want.count, have.count)
        for (i, (x, o)) in zip(want, have).enumerated() {
            let at = "\(name) \(card.id) \(i)", k = x["k"] as! String
            same(at, x["i"] as? Int, o.i)
            if k != "bg" { same(at, x["m"] as? String ?? "rise", o.move.rawValue) }
            if k != "bg" && k != "f" { same(at, (x["f"] ?? x["s"]) as? String, o.color); near(at, x["a"], o.alpha) }
            switch o.kind {
            case let .back(from, to): same(at, "bg", k); same(at, x["c1"] as? String, from); same(at, x["c2"] as? String, to)
            case let .circle(cx, cy, r): same(at, "c", k); near(at, x["x"], cx); near(at, x["y"], cy); near(at, x["r"], r)
            case let .rect(rx, ry, rw, rh, r): same(at, "r", k); near(at, x["x"], rx); near(at, x["y"], ry); near(at, x["w"], rw); near(at, x["h"], rh); near(at, x["r"], r)
            case let .shape(d, stroke, width): same(at, "p", k); same(at, x["d"] as? String, d); same(at, x["s"] != nil, stroke); near(at, x["w"] ?? 0, width)
            case let .words(t, tx, ty, tw, size, weight, align, lines, value, digits):
                same(at, "t", k); same(at, x["t"] as? String, t); near(at, x["x"], tx); near(at, x["y"], ty); near(at, x["w"], tw); near(at, x["s"], size); same(at, x["g"] as? Int, weight)
                same(at, x["al"] as? String, String(align)); same(at, x["n"] as? Int, lines); near(at, x["v"], value); same(at, x["d"] as? Int ?? 0, digits)
            case let .figure(pose, fx, fy, h): same(at, "f", k); same(at, x["pose"] as? String, pose); near(at, x["x"], fx); near(at, x["y"], fy); near(at, x["h"], h)
            }
        }
    }
}

// Pfade: Alle müssen sich lesen lassen, und der Mond (zwei Kreisbögen) muss auf seinen Kreisen liegen
for c in cases {
    let w = try! JSONDecoder().decode(WeekData.self, from: JSONSerialization.data(withJSONObject: c["week"]!))
    for card in WeekStory.cards(w) { for o in WeekStory.scene(card, w.monday) {
        guard case let .shape(d, _, _) = o.kind else { continue }
        let s = StoryPath.steps(d), ends = s.compactMap { x -> StoryPath.Point? in switch x { case let .move(p), let .line(p), let .curve(_, _, p): return p; case .close: return nil } }
        same("Pfad \(card.id)", true, s.count > 1 && ends.allSatisfy { $0.x.isFinite && $0.y.isFinite && abs($0.x) < 6000 && abs($0.y) < 6000 })
        if d.contains("A") {
            same("Mond", true, abs(ends.last!.x - 930) < 0.01 && abs(ends.last!.y - 214) < 0.01)
            // Drei Punkte auf jedem Bogen ergeben wieder seinen Radius
            func radius(_ a: StoryPath.Point, _ b: StoryPath.Point, _ c: StoryPath.Point) -> Double {
                func l(_ p: StoryPath.Point, _ q: StoryPath.Point) -> Double { hypot(p.x - q.x, p.y - q.y) }
                return l(a, b) * l(b, c) * l(c, a) / (2 * abs((b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)))
            }
            same("Mond Bögen", 6, ends.count); near("Mond außen", 130, radius(ends[0], ends[1], ends[2])); near("Mond außen", 130, radius(ends[1], ends[2], ends[3])); near("Mond innen", 106, radius(ends[3], ends[4], ends[5]))
        }
    } }
}

// Datensammlung: dieselbe Woche wie im Android-Test, mit Umstellung auf Sommerzeit in der Woche davor
setenv("TZ", "Europe/Berlin", 1); tzset()
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Berlin")!; NSTimeZone.default = cal.timeZone
func at(_ y: Int, _ mo: Int, _ d: Int, _ h: Int = 0, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: m))! }
func collect(_ y: Int, _ mo: Int, _ d: Int) {
    let first = at(y, mo, d), t = "\(y)-\(mo)-\(d)"
    func day(_ i: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: cal.date(byAdding: .day, value: i, to: first)!)! }
    var h = HistoryData(), live = LiveLog()
    let steps = [6100, 5400, 8800, 7000, 4300, 9100, 6000, 7421, 9310, 14203, 5120, 6240, 11890, 8020], nights = [6.5, 6.9, 7.0, 6.4, 7.2, 7.5, 7.1, 7.1, 6.6, 7.9, 7.2, 0, 8.83, 8.1]
    for (i, s) in steps.enumerated() { for k in 8...17 { h.steps.append(StepBlock(t: day(i - 7, k), seconds: 3600, steps: s / 10, meters: 0, kcal: 0)) } }
    for (i, s) in nights.enumerated() where s > 0 { let e = day(i - 7, 7); h.sleep += [SleepSegment(start: e.addingTimeInterval(-s * 3600), end: e, stage: .light), SleepSegment(start: e, end: e.addingTimeInterval(600), stage: .awake)] }
    for i in 0..<160 { h.hr.append(Sample(t: first.addingTimeInterval(Double(i) * 3600), v: 71 + Double(i % 3))) }
    live.restingHR = [Sample(t: day(-3, 6), v: 58), Sample(t: day(2, 6), v: 56), Sample(t: day(4, 6), v: 54)]
    let ride = LoggedWorkout(kind: "cycle", start: day(5, 10, 20), end: day(5, 12), kcal: 0, meters: 26_350, avgHR: nil, maxHR: nil, paused: 960)
    let work = [LoggedWorkout(kind: "run", start: day(-5, 18), end: day(-5, 19), kcal: 0, meters: 9000, avgHR: nil, maxHR: nil), LoggedWorkout(kind: "strength", start: day(0, 18), end: day(0, 18, 52), kcal: 0, meters: nil, avgHR: nil, maxHR: nil), ride]
    let sets = [(-9, 60.0, 8), (0, 62.5, 8), (0, 60.0, 8), (2, 62.5, 8)].map { LiftSet(date: day($0.0, 18), exercise: "squat", kg: $0.1, reps: $0.2) }
    let water = [Sample(t: day(-1, 12), v: 1500), Sample(t: day(0, 0), v: 250), Sample(t: day(6, 23, 59), v: 2000)]
    let round: [(lat: Double, lon: Double)] = (0..<900).map { i in let a = Double(i) / 143; return (48.1 + 0.02 * sin(a), 11.5 + 0.03 * cos(a)) }
    let src = WeekStories.Source(history: h, live: live, workouts: work, sets: sets, water: water, waterGoal: 2500, stepGoal: 10_000, routes: [WeekStories.routeKey(ride.start): WeekStories.shape(round)],
                                 health: .init(steps: [day(0, 0): 9000, day(1, 0): 100], sleep: [day(4, 0): 6.25, day(5, 0): 3]))
    let w = WeekStories.data(first, src, now: day(6, 19, 30), sport: { "S" + $0 }, exercise: { "E" + $0 })
    same(t, WeekStories.key(first), w.monday); same(t, [9000, 9310, 14200, 5120, 6240, 11890, 8020], w.steps); same(t, [6100, 5400, 8800, 7000, 4300, 9100, 6000], w.stepsBefore); same(t, 9100, w.stepsBest)
    same(t, [7.1, 6.6, 7.9, 7.2, 6.25, 8.83, 8.1], w.sleep.map { ($0 * 100).rounded() / 100 }); same(t, [250, 0, 0, 0, 0, 0, 2000], w.water); same(t, 1500, w.waterBefore[6])
    same(t, 55, w.resting); same(t, 58, w.restingBefore); same(t, true, w.pulse > 71.9 && w.pulse < 72.1)
    same(t, [WeekTraining(day: 0, minute: 1080, sport: "Sstrength", min: 52, meters: 0), WeekTraining(day: 5, minute: 620, sport: "Scycle", min: 84, meters: 26_350)], w.trainings)
    same(t, 60, w.trainMinBefore); same(t, 9000, w.farBefore); same(t, [true, false, false], w.lifts.map { $0.record }); same(t, [0, 0, 2], w.lifts.map { $0.day }); same(t, 1, w.routeOf)
    same(t, true, w.route.count > 150 && w.route.count <= 201 && w.route[0] == [0, 0]); same(t, true, w.route.allSatisfy { abs($0[0]) < 0.1 && abs($0[1]) < 0.1 })
    same(t, true, WeekStory.cards(w).contains { $0.id == "strecke" })
    // Wann welche Woche dran ist
    same(t, WeekStories.key(day(-7, 0)), WeekStories.key(WeekStories.latest(day(6, 18, 59)))); same(t, w.monday, WeekStories.key(WeekStories.latest(day(6, 19)))); same(t, w.monday, WeekStories.key(WeekStories.latest(day(13, 18))))
    same(t, true, WeekStories.fresh(seen: "", day(6, 19))); same(t, true, WeekStories.fresh(seen: WeekStories.key(day(-7, 0)), day(8, 23, 59))); same(t, false, WeekStories.fresh(seen: "", day(9, 0))); same(t, false, WeekStories.fresh(seen: w.monday, day(7, 9)))
    same(t, day(6, 19), WeekStories.release(first)); same(t, 5, WeekStories.shown(day(7, 9)).count)
}
collect(2026, 12, 21); collect(2027, 3, 29); collect(2026, 10, 19); collect(2026, 12, 28)

print("\(checked) Vergleiche, \(wrong) falsch")
exit(wrong == 0 && checked > 5000 ? 0 : 1)
