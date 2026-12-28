import Foundation

// Datei, Schuhe und Zeitprognose: dieselben Testfälle wie auf Android (LaufTest.kt) und im Web (js/lauf.js)
var bad = 0, count = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) { count += 1; if !ok { bad += 1; print("FEHLER", what()) } }
func same<T: Equatable>(_ want: T, _ got: T, _ what: String) { check(want == got, "\(what): \(want) erwartet, \(got) bekommen") }
func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
func d(_ v: Any?) -> Double { num(v)! }
let json = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: Any]
func cases(_ k: String) -> [(String, [String: Any])] { let l = json[k] as! [[String: Any]]; check(!l.isEmpty, k); return l.map { ("\(k), \($0["name"] as! String)", $0) } }
let t0: Int64 = 1_797_000_000_000, day: Int64 = 86_400_000
func at(_ v: Any?) -> Int64 { t0 + Int64(d(v)) * day }
func beats(_ c: [String: Any]) -> [RunFile.Beat] { (c["puls"] as! [[Any]]).map { RunFile.Beat(t: t0 + Int64(d($0[0])), v: d($0[1])) } }

for (n, c) in cases("gpx") {
    let r = (c["punkte"] as! [[Any]]).map { TrackPoint(lat: d($0[0]), lon: d($0[1]), t: t0 + Int64(d($0[2])), alt: num($0[3]), s: num($0[4])) }
    same(c["datei"] as! String, RunFile.gpx(name: c["titel"] as! String, sport: c["sport"] as! String, route: r, hr: beats(c)), n)
}
for (n, c) in cases("tcx") {
    same(c["datei"] as! String, RunFile.tcx(sport: c["sport"] as! String, start: t0 + Int64(d(c["start"])), secs: d(c["sekunden"]), meters: num(c["meter"]) ?? 0, kcal: d(c["kcal"]), hr: beats(c)), n)
}
for (n, c) in cases("arten") { same(c["art"] as? String, RunFile.kind(points: Int(d(c["punkte"])), beats: Int(d(c["puls"]))), n) }
for (n, c) in cases("schuhe") {
    var st = ShoeState()
    st.shoes = (c["schuhe"] as! [[String: Any]]).map { x in
        Shoe(id: x["id"] as! String, name: x["name"] as! String, kind: x["kind"] as! String, start: d(x["start"]), limit: d(x["limit"]), uses: (x["uses"] as! [Any]).map { at($0) }, gone: num(x["gone"]) == nil ? nil : at(x["gone"]))
    }
    for (k, v) in c["anders"] as! [String: String] { st.worn[Shoes.key(t0 + Int64(k)! * day)] = v }
    let w = (c["trainings"] as! [[Any]]).map { Shoes.Walk(sport: $0[0] as! String, start: at($0[1]) + 250, meters: num($0[2]) ?? 0) }
    same((c["paar"] as! [Any]).map { $0 as? String }, w.map { Shoes.of(st, $0.sport, $0.start)?.id }, n)
    let km = c["km"] as! [String: Any], got = Shoes.km(st, w)
    same(Set(km.keys), Set(got.keys), n)
    for (k, v) in km { check(abs(d(v) - (got[k] ?? -1)) < 0.001, "\(n), \(k)") }
    same(c["lauf"] as? String, Shoes.at(st.shoes, "run", t0 + 40 * day)?.id, n); same(c["gehen"] as? String, Shoes.at(st.shoes, "walk", t0 + 40 * day)?.id, n)
}
for (n, c) in cases("stand") { same(Int(d(c["stufe"])), Shoes.level(d(c["km"]), d(c["grenze"])), n); same(c["text"] as! String, Shoes.note(d(c["km"]), d(c["grenze"])), n) }
for (n, c) in cases("prognosen") {
    let l = (c["laeufe"] as! [[Any]]).map { RunForecast.Effort(start: at($0[0]), secs: d($0[1]), meters: d($0[2])) }
    let now = RunForecast.of(l, from: t0, to: t0 + 90 * day), want = c["prognose"] as! [[Any]]
    same(want.count, now.count, n)
    for (w, g) in zip(want, now) {
        same(Int(d(w[0])), g.goal, n); check(abs(d(w[2]) - g.secs) < 0.06, n); same(Int64(d(w[5])), (g.run.start - t0) / day, n)
        same([w[1] as! String, w[3] as! String, w[4] as! String], [g.label, RunForecast.text(g.secs), RunForecast.pace(g.pace)], n)
    }
    same(c["satz"] as? String, RunForecast.trend(now, RunForecast.of(l, from: t0 - 90 * day, to: t0)), n)
}
for (n, c) in cases("texte") { let s = d(c["sekunden"]); same(c["text"] as! String, RunForecast.text(s), n); same(c["tempo"] as! String, RunForecast.pace(s / 5), n) }
print(bad == 0 ? "Lauf: \(count) Prüfungen in Ordnung" : "Lauf: \(bad) von \(count) Prüfungen falsch")
exit(bad == 0 ? 0 : 1)
