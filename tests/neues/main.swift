// Prüft Allergy.swift, KcalCheck.swift und Good.swift ohne iPhone: tests/neues/pruefen.sh
import Foundation

typealias Obj = [String: Any]
let all = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! Obj
var count = 0, bad = 0
func same<T: Equatable>(_ a: T, _ b: T, _ what: String) { count += 1; if a != b { bad += 1; print("FALSCH \(what): \(a) statt \(b)") } }
func list(_ o: Obj, _ k: String) -> [Obj] { o[k] as! [Obj] }
func num(_ o: Obj, _ k: String) -> Double? { (o[k] as? NSNumber)?.doubleValue }
func int(_ o: Obj, _ k: String) -> Int? { (o[k] as? NSNumber)?.intValue }
func flag(_ o: Obj, _ k: String) -> Bool? { (o[k] as? NSNumber)?.boolValue }

for (i, c) in list(all, "allergy").enumerated() {
    let f = (c["product"] as? Obj).map(Allergy.facts)
    same(f, (c["facts"] as? Obj).map { Allergy.Facts(has: $0["has"] as! [String], traces: $0["traces"] as! [String], known: flag($0, "known")!, lactoseFree: flag($0, "lactoseFree")!) }, "Angaben \(i)")
    for t in list(c, "checks") {
        same(Allergy.check(f, mine: t["mine"] as! [String]), (t["out"] as? Obj).map { Allergy.Hint(level: Allergy.Level(rawValue: $0["level"] as! String)!, title: $0["title"] as! String, text: $0["text"] as! String) }, "Hinweis \(i)")
    }
}
for (i, c) in list(all, "kcal").enumerated() {
    let n = c["in"] as! Obj, o = c["out"] as! Obj
    let r = KcalCheck.check(days: list(n, "days").map { .init(d: int($0, "d")!, kcal: num($0, "kcal")!, extra: num($0, "extra")!) }, weights: list(n, "weights").map { .init(d: int($0, "d")!, kg: num($0, "kg")!) },
        today: int(n, "today")!, goal: num(n, "goal")!, .init(age: int(n, "age")!, cm: int(n, "cm"), male: flag(n, "male"), activity: int(n, "activity"), aim: int(n, "aim"), target: num(n, "target")))
    same(r, KcalCheck.Result(kind: .init(rawValue: o["kind"] as! String)!, text: o["text"] as! String, title: o["title"] as? String, need: int(o, "need"), kcal: int(o, "kcal")), "Kalorienziel \(i)")
}
for c in list(all, "due") { same(KcalCheck.due(last: int(c, "last"), today: int(c, "today")!), flag(c, "out")!, "Fällig"); same(KcalCheck.pause(last: int(c, "last"), today: int(c, "today")!), c["pause"] as? String, "Pause") }
for (i, c) in list(all, "good").enumerated() {
    let log = list(c, "log").map { Good.Evening(d: int($0, "d")!, tags: $0["tags"] as! [String]) }
    let next = Dictionary(uniqueKeysWithValues: list(c, "next").map { (int($0, "d")!, Good.Next(sleep: num($0, "sleep"), pulse: num($0, "pulse"), mood: num($0, "mood"), energy: num($0, "energy"))) })
    same(Good.findings(log, next), list(c, "findings").map { Good.Finding(tag: $0["tag"] as! String, value: .init(rawValue: $0["key"] as! String)!, good: flag($0, "good")!, text: $0["text"] as! String, days: $0["days"] as! String) }, "Ergebnis \(i)")
    same(Good.status(log), c["status"] as! String, "Satz \(i)")
}
for c in list(all, "day") { same(Good.day(int(c, "number")!, hour: int(c, "hour")!), int(c, "out")!, "Tag") }
print(bad == 0 ? "\(count) Prüfungen in Ordnung" : "\(bad) von \(count) falsch"); exit(bad == 0 ? 0 : 1)
