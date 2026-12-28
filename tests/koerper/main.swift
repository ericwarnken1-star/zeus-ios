// Prüft Measures.swift ohne iPhone: tests/koerper/pruefen.sh
import Foundation

typealias Obj = [String: Any]
let all = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! Obj
var count = 0, bad = 0
func same<T: Equatable>(_ a: T, _ b: T, _ what: String) { count += 1; if a != b { bad += 1; print("FALSCH \(what): \(a) statt \(b)") } }
func list(_ k: String) -> [Obj] { all[k] as! [Obj] }
func num(_ x: Any?) -> Double? { (x as? NSNumber)?.doubleValue }
func values(_ x: Any?) -> [String: Double] { (x as! Obj).mapValues { num($0)! } }

for c in list("parse") { same(Measures.parse(c["in"] as! String), num(c["out"]), "Eingabe \(c["in"]!)") }
for c in list("date") { same(Measures.date(Int(num(c["d"])!)), c["out"] as! String, "Datum") }
for c in list("one") { same(Measures.one(num(c["in"])!), c["out"] as! String, "Zahl") }
same(Measures.parts.map { [$0.id, $0.name, $0.how] }, all["parts"] as! [[String]], "Stellen")
var log: [Measures.Entry] = []
for (i, s) in list("steps").enumerated() {
    let d = Int(num(s["d"])!)
    log = s["op"] as! String == "put" ? Measures.put(log, d, values(s["v"])) : Measures.remove(log, d, s["part"] as! String)
    same(log, (s["log"] as! [Obj]).map { Measures.Entry(d: Int(num($0["d"])!), v: values($0["v"])) }, "Schritt \(i)")
    same(Measures.summary(log), s["summary"] as? String, "Satz \(i)")
    for (k, v) in s["change"] as! Obj { same(Measures.change(log, k), v as? String, "Änderung \(i) \(k)") }
}
print(bad == 0 ? "\(count) Prüfungen in Ordnung" : "\(bad) von \(count) falsch"); exit(bad == 0 ? 0 : 1)
