import Foundation

// Einzelnes Training, Kraft-Logbuch und Wecker: dieselben Testfälle wie auf Android (TrainingRulesTest.kt) und im Web (js/training-regeln.js)
var bad = 0, count = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) { count += 1; if !ok { bad += 1; print("FEHLER", what()) } }
func same<T: Equatable>(_ want: T, _ got: T, _ what: String) { check(want == got, "\(what): \(want) erwartet, \(got) bekommen") }
func near(_ want: Double?, _ got: Double?, _ by: Double, _ what: String) {
    guard let a = want, let b = got else { return check(want == nil && got == nil, "\(what): \(String(describing: want)) erwartet, \(String(describing: got)) bekommen") }
    check(abs(a - b) <= by, "\(what): \(a) erwartet, \(b) bekommen")
}
func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
func d(_ v: Any?) -> Double { num(v)! }
func nums(_ v: Any?) -> [Double?] { (v as! [Any]).map { num($0) } }

let json = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: Any]
func cases(_ k: String) -> [(String, [String: Any])] { let l = json[k] as! [[String: Any]]; check(!l.isEmpty, k); return l.map { ("\(k), \($0["name"] as! String)", $0) } }
let t0: Int64 = 1_797_000_000_000
func points(_ c: [String: Any]) -> [TrackPoint] { (c["punkte"] as! [[Any]]).map { TrackPoint(lat: d($0[0]), lon: d($0[1]), t: t0 + Int64(d($0[2])), alt: num($0[3]), s: num($0[4])) } }

for (n, c) in cases("strecken") {
    let r = points(c), s = WorkoutDetail.splits(r, meters: d(c["meters"]))
    if let km = c["km"] as? [Any] {
        same(km.count, s?.km.count ?? -1, n)
        for (a, b) in zip(km, s?.km ?? []) { near(d(a), b, 0.06, n) }
        let rest = c["rest"] as? [Any]
        near(num(rest?[0]), s?.rest?.m, 0.6, n + ", Rest"); near(num(rest?[1]), s?.rest?.s, 0.06, n + ", Rest")
    } else { check(s == nil, n) }
    near(d(c["anstieg"]), WorkoutDetail.climb(r), 0.06, n + ", Anstieg")
}
for (n, c) in cases("zeilen") {
    let got = WorkoutDetail.rows(nums(c["km"]).map { $0! }), want = c["zeilen"] as! [[Any]]
    same(want.count, got.rows.count, n); same(Int(d(c["best"])), got.best, n)
    for (w, g) in zip(want, got.rows) { same([Int(d(w[0])), Int(d(w[1]))], [g.from, g.to], n); near(d(w[2]), g.s, 0.006, n) }
}
for (n, c) in cases("jetzt") { near(num(c["tempo"]), WorkoutDetail.now(points(c), sec: d(c["sekunden"])), 0.06, n) }
for (n, c) in cases("kurven") {
    let hr = (c["puls"] as! [[Any]]).map { (t: t0 + Int64(d($0[0])), v: d($0[1])) }
    let got = WorkoutDetail.curve(hr, start: t0, end: t0 + Int64(d(c["dauer"])), n: Int(d(c["abschnitte"]))), want = nums(c["erwartet"])
    same(want.count, got.count, n)
    for (a, b) in zip(want, got) { near(a, b, 0.006, n) }
}
for (n, c) in cases("vergleiche") {
    func e(_ v: Any?) -> WorkoutDetail.Effort { let x = nums(v); return WorkoutDetail.Effort(secs: x[0]!, meters: x[1]!, hr: x[2]!) }
    same(c["satz"] as? String, WorkoutDetail.compare(e(c["training"]), (c["frueher"] as! [Any]).map { e($0) }, pace: c["einheit"] as! String == "pace"), n)
}
for (n, c) in cases("kraft") {
    func w(_ v: Any?) -> LiftRules.Work? { (v as? [Any]).map { LiftRules.Work(kg: d($0[0]), reps: Int(d($0[1]))) } }
    let k = LiftRules.kind(c["uebung"] as! String), l = (c["frueher"] as! [Any]).map { w($0)! }, new = w(c["neu"])
    same(c["art"] as! String, k.rawValue, n)
    same(c["satz"] as? String, new.map { LiftRules.set(k, $0) }, n)
    same(w(c["start"])!, LiftRules.start(k, l.last), n)
    same(c["kurz"] as? String, LiftRules.short(k, l), n)
    same(c["rekord"] as? String, LiftRules.record(k, l), n)
    same(c["schlaegt"] as? Bool, new.map { LiftRules.beats(k, l, $0) }, n)
    same(c["vorschlag"] as! String, LiftRules.suggestion(k, l), n)
}
for (n, c) in cases("zuletzt") {
    same(c["erwartet"] as! [String], LiftRules.recent((c["saetze"] as! [[Any]]).map { (exercise: $0[0] as! String, t: d($0[1])) }, n: Int(d(c["n"]))), n)
}
func ring(_ v: Any) -> AlarmTime.Ring { let a = v as! [Any]; return AlarmTime.Ring(hour: Int(d(a[0])), minute: Int(d(a[1])), enabled: (a[2] as! NSNumber).boolValue, days: Int(d(a[3]))) }
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
for (n, c) in cases("wecker") {
    let j = nums(c["jetzt"]).map { Int($0!) }, l = (c["wecker"] as! [Any]).map(ring)
    let now = cal.date(from: DateComponents(year: j[0], month: j[1], day: j[2], hour: j[3], minute: j[4], second: j[5]))!
    same(c["text"] as? String, AlarmTime.text(l, now: now, cal: cal), n)
    same(c["tage"] as! [String], l.map { AlarmTime.days($0.days) }, n)
}
for (n, c) in cases("setzen") {
    let x = nums(c["neu"]).map { Int($0!) }
    same((c["erwartet"] as? [Any])?.map(ring), AlarmTime.put((c["wecker"] as! [Any]).map(ring), Int(d(c["stelle"])), AlarmTime.Ring(hour: x[0], minute: x[1], enabled: true, days: x[2])), n)
}
print(bad == 0 ? "Training: \(count) Prüfungen in Ordnung" : "Training: \(bad) von \(count) Prüfungen falsch")
exit(bad == 0 ? 0 : 1)
