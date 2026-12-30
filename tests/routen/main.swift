import Foundation

// Routen zeichnen und werten: dieselben Testfälle wie auf Android (RoutenTest.kt) und im Web (js/routenbau.js)
var bad = 0, count = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) { count += 1; if !ok { bad += 1; print("FEHLER", what()) } }
func d(_ v: Any?) -> Double { (v as! NSNumber).doubleValue }
func pt(_ v: Any?) -> RoutePoint { let l = v as! [Any]; return RoutePoint(lat: d(l[0]), lon: d(l[1]), t: l.count > 2 ? Int64(d(l[2])) : 0) }
func pts(_ v: Any?) -> [RoutePoint] { (v as! [Any]).map(pt) }
let json = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: Any]
func cases(_ k: String) -> [(String, [String: Any])] { let l = json[k] as! [[String: Any]]; check(!l.isEmpty, k); return l.map { ("\(k), \($0["name"] as! String)", $0) } }

for (n, c) in cases("zeichnen") {
    var s: RouteDraw.Steps = []
    for t in c["tun"] as! [[String: Any]] {
        switch t["k"] as! String {
        case "tap": s = RouteDraw.tap(s, pt(t["punkt"]))
        case "malen": s = RouteDraw.stroke(s, pts(t["linie"]), d(t["tol"]))
        case "weg": s = RouteDraw.undo(s)
        case "start": s = RouteDraw.close(s)
        default: s = RouteDraw.back(s)
        }
    }
    let want = (c["schritte"] as! [Any]).map(pts), m = RouteDraw.length(RouteDraw.line(s))
    check(want == s, "\(n): \(want) erwartet, \(s) bekommen")
    check(abs(d(c["meter"]) - m) < 0.06, "\(n): \(m) m")
    check(c["offen"] as! Bool == RouteDraw.open(s), "\(n): offen")
}
for (n, c) in cases("dicht") {
    let l = RouteDraw.dense(pts(c["linie"]))
    check(Int(d(c["anzahl"])) == l.count, "\(n): \(l.count) Punkte")
    check(abs(d(c["meter"]) - RouteDraw.length(l)) < 0.06, "\(n): \(RouteDraw.length(l)) m")
    if c["dritter"] is [Any] { let p = pt(c["dritter"]); check(abs(p.lat - l[2].lat) < 1e-6 && abs(p.lon - l[2].lon) < 1e-6, "\(n): \(l[2])") }
}
for (n, c) in cases("wertung") {
    let got = RouteDraw.attempt(RouteDraw.dense(pts(c["linie"])), pts(c["weg"])), want = c["ergebnis"] as? [Any]
    check(want.map { Int64(d($0[0])) } == got?.start && want.map { Int(d($0[1])) } == got?.seconds, "\(n): \(want ?? []) erwartet, \(String(describing: got)) bekommen")
}

// Fertige Routen aussuchen: Fälle aus der Web-Fassung (js/ui-routen.js), gleich auf Android (RouteFindTest.kt)
let find = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))) as! [String: Any]
for f in find["wertung"] as! [[Any]] { let k = f[0] as! String, s = f[1] as! String; check(RouteFind.fair(k, s) == (f[2] as! Bool), "Wertung \(k) mit \(s)") }
for f in find["laengen"] as! [[String: Any]] {
    let got = RouteFind.lengths(f["art"] as? String), want = f["liste"] as! [[Any]]
    check(got.count == want.count && zip(got, want).allSatisfy { $0.km.lowerBound == d($1[0]) && $0.km.upperBound == d($1[1]) && $0.name == $1[2] as! String }, "Längen \(f["art"] ?? "")")
}
for f in find["texte"] as! [[String: Any]] {
    let r = f["route"] as! [String: Any]
    let got = RouteFind.text(id: r["id"] as! String, title: r["title"] as! String, meters: d(r["distance_m"]), kind: r["kind"] as! String, place: r["place"] as? String, site: "https://digifit-app.github.io")
    check(got == f["text"] as! String, "Text: \(got)")
}
print(bad == 0 ? "Routen: \(count) Prüfungen in Ordnung" : "Routen: \(bad) von \(count) Prüfungen falsch")
exit(bad == 0 ? 0 : 1)
