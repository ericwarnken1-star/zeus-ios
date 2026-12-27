import Foundation

// Rennen gegen sich selbst: dieselben Testfälle wie auf Android (RaceTest.kt) und im Web (js/race.js)
var bad = 0, count = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) { count += 1; if !ok { bad += 1; print("FEHLER", what()) } }
func near(_ a: Double, _ b: Double, _ by: Double, _ what: String) { check(abs(a - b) <= by, "\(what): \(a) erwartet, \(b) bekommen") }
func d(_ v: Any) -> Double { (v as! NSNumber).doubleValue }

let json = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: Any]
for a in json["spoken"] as! [[Any]] { let g = RaceText.spoken(d(a[0]), RaceMode(rawValue: a[1] as! String)!); check(g == a[2] as! String, "Ansage \(a): \(g)") }
for a in json["time"] as! [[Any]] { let g = RaceText.time(Int(d(a[0]))); check(g == a[1] as! String, "Zeit \(a): \(g)") }

let cases = json["cases"] as! [[String: Any]]
check(cases.count == 12, "12 Fälle erwartet, \(cases.count) bekommen")
for c in cases {
    let name = c["name"] as! String, mode = RaceMode(rawValue: c["mode"] as! String)!
    let raw = (c["tracks"] as! [[Any]]).map { t -> (Int64, [RacePoint]) in
        let id = (t[0] as! NSNumber).int64Value
        return (id, (t[1] as! [[Any]]).map { RacePoint(lat: d($0[0]), lon: d($0[1]), t: id + Int64(d($0[2])) * 1000, s: $0.count > 3 ? ($0[3] as? NSNumber)?.doubleValue : nil) })
    }
    // Einmal mit den Strecken selbst und einmal so, wie sie gespeichert und wieder gelesen werden
    let direct = raw.compactMap { RaceTrack(id: $0.0, route: $0.1) }
    let store = raw.compactMap { RacePast(start: Date(timeIntervalSince1970: Double($0.0) / 1000), sport: "run", route: $0.1) }
    let read = try! JSONDecoder().decode([RacePast].self, from: JSONEncoder().encode(store)).compactMap { RaceTrack(id: $0.id, route: $0.points) }
    let lengths = c["lengths"] as! [[Any]]
    check(direct.count == lengths.count && read.count == lengths.count, "\(name): Strecken")
    for (l, t) in zip(lengths, direct) { near(d(l[0]), t.length, 0.06, name); near(d(l[1]), t.seconds, 0.06, name) }
    for (l, t) in zip(lengths, read) { near(d(l[0]), t.length, 3, name + " (gespeichert)"); near(d(l[1]), t.seconds, 0.2, name + " (gespeichert)") }

    let views = c["views"] as! [[Any]], want = (c["said"] as! [[Any]]).map { "\(Int(d($0[0]))) \($0[1])" }, live = c["live"] as! [[Any]]
    for (tracks, saved) in [(direct, false), (read, true)] {
        let e = RaceEngine(tracks, mode); var said: [String] = [], seen = 0
        for (i, p) in live.enumerated() {
            if let t = e.point(RacePoint(lat: d(p[0]), lon: d(p[1])), sec: d(p[2]), meters: d(p[3])) { said.append("\(i) \(t)") }
            guard let v = views.first(where: { Int(d($0[0])) == i }) else { continue }
            seen += 1
            let g = e.view(d(p[2]) + d(v[1])), at = "\(name), Punkt \(i)\(saved ? " (gespeichert)" : "")"
            check(g.state.rawValue == v[2] as! String, "\(at): \(v[2]) erwartet, \(g.state) bekommen")
            near(d(v[3]), g.gap, saved ? 1.5 : 0.011, at + ", Sekunden"); near(d(v[4]), g.meters, saved ? 6 : 0.06, at + ", Meter"); near(d(v[5]), g.pos, saved ? 4 : 0.06, at + ", Stelle")
            check(g.day == (v[6] as! NSNumber).int64Value, at + ", Tag")
        }
        check(seen == views.count, "\(name): Stände")
        if !saved { check(said == want, "\(name): Ansagen\n  \(said)\n  \(want)"); check(e.summary == c["summary"] as? String, "\(name): Ergebnis \(e.summary ?? "nil")") }
        else { check(said.count == want.count, "\(name): Ansagen nach dem Speichern\n  \(said)\n  \(want)") }
    }
}

// Speichern: neueste zuerst, nichts doppelt, höchstens 150; nur gleiche Sportart in der Nähe
let line = (0..<200).map { RacePoint(lat: 52.5 + Double($0) * 0.0001, lon: 13.4, t: Int64($0) * 4000, s: nil) }
func past(_ day: Int, _ sport: String = "run") -> RacePast { RacePast(start: Date(timeIntervalSince1970: Double(day) * 86_400), sport: sport, route: line)! }
let many = RacePast.merge([], (1...160).map { past($0) })
check(many.count == 150 && many[0].id == 160 * 86_400_000 && many[149].id == 11 * 86_400_000, "höchstens 150, neueste zuerst")
check(RacePast.merge(many, [past(160), past(161, "cycle")]).map(\.sport).filter { $0 == "cycle" }.count == 1, "nichts doppelt")
check(RacePast.near(many, sport: "run", RacePoint(lat: 52.501, lon: 13.4)).count == 40, "höchstens 40 Gegner")
check(RacePast.near(many, sport: "cycle", RacePoint(lat: 52.501, lon: 13.4)).isEmpty, "andere Sportart")
check(RacePast.near(many, sport: "run", RacePoint(lat: 52.6, lon: 13.4)).isEmpty, "zu weit weg")
check(RacePast(start: Date(), sport: "run", route: Array(line.prefix(30))) == nil, "zu kurz")
let bytes = try! JSONEncoder().encode(many[0]).count
print(bad == 0 ? "Rennen: \(count) Prüfungen in Ordnung, eine Strecke von 2,2 km braucht \(bytes) Zeichen" : "Rennen: \(bad) von \(count) Prüfungen falsch")
exit(bad == 0 ? 0 : 1)
