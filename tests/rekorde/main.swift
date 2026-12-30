import Foundation

// Persönliche Rekorde: dieselben Testfälle wie auf Android (RekordTest.kt) und im Web (js/rekorde.js)
var bad = 0, count = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) { count += 1; if !ok { bad += 1; print("FEHLER", what()) } }
func same<T: Equatable>(_ want: T, _ got: T, _ what: String) { check(want == got, "\(what): \(want) erwartet, \(got) bekommen") }
func d(_ v: Any?) -> Double { (v as! NSNumber).doubleValue }
func i(_ v: Any?) -> Int64 { (v as! NSNumber).int64Value }
func plain(_ s: String) -> String { s.replacingOccurrences(of: "\u{a0}", with: " ") }
typealias R = RecordRules

let json = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: Any]
func rows(_ k: String) -> [[Any]] { json[k] as! [[Any]] }
func unit(_ v: Any) -> RecUnit { RecUnit(rawValue: v as! String)! }

for a in rows("slug") { same(a[1] as! String, R.slug(a[0] as! String), "slug"); same(a[2] as? String, R.ownKey(a[0] as! String, .count), "ownKey") }
for a in rows("unit") { same(a[1] as? String, R.unit(a[0] as! String)?.rawValue, "Einheit \(a[0])") }
for a in rows("title") { let k = a[0] as! String; same(a[1] as! String, R.title(k, exercise: { "Ü \($0)" }, kind: LiftRules.kind, sport: { "S \($0)" }, own: k.hasPrefix("own") ? "Weitsprung" : nil), "Titel") }
for a in rows("fmt") { same(a[2] as! String, plain(R.fmt(unit(a[0]), d(a[1]))), "Anzeige \(a)") }
for a in rows("gain") { same(a[3] as! String, plain(R.gain(unit(a[0]), d(a[1]), d(a[2]))), "Gewinn \(a)") }
for a in rows("seconds") { same((a[1] as? NSNumber)?.intValue, R.seconds(a[0] as! String), "Sekunden \(a[0])") }

for c in json["lift"] as! [[String: Any]] {
    let r = R.lift(LiftKind(rawValue: c["kind"] as! String)!, c["exercise"] as! String, LiftRules.Work(kg: d(c["kg"]), reps: Int(i(c["reps"]))), date: 0), o = c["out"] as? [String: Any]
    same(o?["key"] as? String, r?.key, "Satz"); same(o?["detail"] as? String, r?.detail, "Satz"); same(o?["unit"] as? String, r?.unit.rawValue, "Satz")
    if let o, let r { check(abs(d(o["value"]) - r.value) < 0.006, "Satz \(o) \(r)") }
}
for (n, c) in (json["workout"] as! [[String: Any]]).enumerated() {
    let w = c["in"] as! [String: Any], out = c["out"] as! [[Any]]
    let route = (w["route"] as! [[String: Any]]).map { RacePoint(lat: d($0["lat"]), lon: d($0["lon"]), t: i($0["t"]), s: d($0["s"])) }
    let r = R.workout(sport: w["sport"] as! String, start: i(w["start"]), secs: d(w["secs"]), meters: d(w["meters"]), route: route)
    same(out.map { "\($0[0]) \($0[1])" }, r.map { "\($0.key) \($0.unit.rawValue)" }, "Training \(n)")
    for (a, b) in zip(out, r) { check(abs(d(a[2]) - b.value) < 0.02, "Training \(n) \(b.key): \(a[2]) erwartet, \(b.value) bekommen") }
}
let b = json["board"] as! [String: Any]
func attempt(_ e: [String: Any]) -> RecTry { RecTry(key: e["key"] as! String, unit: unit(e["unit"]!), value: d(e["value"]), date: i(e["date"])) }
let tries = (b["tries"] as! [[String: Any]]).map(attempt), board = R.board(tries), out = b["out"] as! [[String: Any]]
same(out.map { $0["key"] as! String }, board.map(\.key), "Liste")
for (a, e) in zip(out, board) { same((a["steps"] as! [Any]).map { d($0) }, e.steps.map(\.value), "Schritte \(e.key)"); same(i(a["date"]), e.date, "Tag \(e.key)") }
for a in b["best"] as! [[Any]] { same((a[3] as? NSNumber)?.doubleValue, R.best(tries, key: a[0] as! String, from: i(a[1]), to: i(a[2]))?.value, "Duell \(a[0])") }
for c in b["beaten"] as! [[String: Any]] {
    same((c["out"] as! [[Any]]).map { "\($0[0]) \(d($0[1])) \(d($0[2]))" }, R.beaten(board, tries + [attempt(c["add"] as! [String: Any])]).map { "\($0.entry.key) \($0.entry.value) \($0.old)" }, "Verbessert")
}
check(count > 90, "zu wenige Fälle: \(count)")
print(bad == 0 ? "Rekorde: \(count) Prüfungen in Ordnung" : "Rekorde: \(bad) von \(count) Prüfungen falsch")
exit(bad == 0 ? 0 : 1)
