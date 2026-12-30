import Foundation

func read(_ i: Int) -> [String: Any] { try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[i]))) as! [String: Any] }
let t = read(1), files = Set(try! FileManager.default.contentsOfDirectory(atPath: CommandLine.arguments[2]))
var bad = 0, count = 0
func same<T: Equatable>(_ what: String, _ got: T, _ want: T) { count += 1; if got != want { bad += 1; print("FEHLER \(what)\n  ist  \(got)\n  soll \(want)") } }

let list = t["exercises"] as! [[Any]]
same("Reihenfolge", ExLib.all.map(\.id), list.map { $0[0] as! String })
for e in list {
    let id = e[0] as! String
    same(id, "\(ExInfo.kind(id).rawValue) \(ExInfo.side(id) ? 1 : 0) \(ExInfo.groups(id).joined(separator: " "))", "\(e[1]) \(e[2]) \(e[3])")
    for k in ["a.webp", "b.webp", "film.mp4"] { same("Datei \(id)-\(k)", files.contains("\(id)-\(k)"), true) }
    let x = Catalog.exercise(id)
    same("Angaben \(id)", x.id == id && x.how.count >= 2 && !x.how.contains("") && !x.purpose.isEmpty && x.met > 0, true)
}
same("Unbekannt", Catalog.exercise("gibtsnicht").id, "rest")
for x in t["texts"] as! [[String]] {
    let e = Catalog.exercise(x[0])
    same("Texte \(e.id)", [e.id, e.how.joined(separator: "~"), e.fault, e.easy, e.hard, ExAdvice.breath(e.id), ExAdvice.dose(e.id)], x)
}
let minis = t["minis"] as! [[String: Any]]
same("Kurz-Trainings", Catalog.minis.map(\.id), minis.map { $0["id"] as! String })
for (m, o) in zip(Catalog.minis, minis) {
    same("Kopf \(m.id)", [m.cat, m.cover, m.level, "\(m.minutes)", m.steps.map { "\($0.exercise) \($0.seconds)" }.joined(separator: ",")], [o["cat"] as! String, o["cover"] as! String, o["level"] as! String, "\(o["minutes"]!)", o["steps"] as! String])
    let cues = m.steps.enumerated().flatMap { i, st in (1...st.seconds).reversed().map { [("\(i)"), "\($0)", "\(MiniRules.side(st, $0))", MiniRules.cue(m.steps, i, $0)] }.filter { !$0[3].isEmpty } }
    same("Ansagen \(m.id)", cues, (o["cues"] as! [[Any]]).map { $0.map { "\($0)" } })
}
for c in t["find"] as! [[String: Any]] {
    let q = c["q"] as! String, g = c["group"] as! String, p = c["where"] as! String
    same("Suche \(q)/\(g)/\(p)", ExLib.find(q, group: g, place: p).map(\.id), c["out"] as! [String])
}
for c in t["fits"] as! [[String: Any]] {
    let b = TrainBlock(method: c["method"] as! String, phase: "main", rounds: 1, rest: 0, items: [])
    same("Passt in \(b.method)", ExLib.find(fits: { id, _ in TrainEdit.fits(b, id) }).count, c["out"] as! Int)
}
let start: [TrainSession] = (t["sessions"] as! [[String: Any]]).map {
    let full = ["ab": 0, "day": 0, "title": "", "area": "kraft", "sport": "", "cardio": "", "hard": "", "minutes": 0, "why": "", "iv": [Any]()].merging($0) { _, b in b }
    return try! JSONDecoder().decode(TrainSession.self, from: JSONSerialization.data(withJSONObject: full))
}
func sig(_ s: TrainSession) -> String {
    s.blocks.map { b in "\(b.method)/\(b.phase)/\(b.rounds)/\(b.rest):" + b.items.map { "\($0.ex),\($0.reps),\($0.secs),\($0.side ? 1 : 0),\($0.kg ? 1 : 0)" }.joined(separator: ";") }.joined(separator: "|")
}
var s = start[0]
for (n, o) in (t["ops"] as! [[String: Any]]).enumerated() {
    if o["start"] as! Bool { s = start[o["session"] as! Int] }
    let b = o["block"] as! Int, i = o["item"] as! Int, v = o["value"] as! Int, ex = o["ex"] as! String, op = o["op"] as! String
    switch op {
    case "rounds": s = TrainEdit.setRounds(s, b, v)
    case "rest": s = TrainEdit.setRest(s, b, v)
    case "amount": s = TrainEdit.setAmount(s, b, i, v)
    case "replace": s = TrainEdit.replace(s, b, i, ex)
    case "add": s = TrainEdit.add(s, b, ex)
    case "remove": s = TrainEdit.remove(s, b, i)
    default: s = TrainEdit.up(s, b, i)
    }
    same("Fall \(n) \(op)", sig(s), o["out"] as! String)
}
print(bad == 0 ? "Alle \(count) Prüfungen bestanden" : "\(bad) von \(count) falsch")
exit(bad == 0 ? 0 : 1)
