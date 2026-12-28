// Prüft FlowRules.swift ohne iPhone: tests/ablaeufe/pruefen.sh
import Foundation

typealias Obj = [String: Any]
let all = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! Obj
var count = 0, bad = 0
func same<T: Equatable>(_ a: T, _ b: T, _ what: String) { count += 1; if a != b { bad += 1; print("FALSCH \(what): \(a) statt \(b)") } }
func list(_ k: String) -> [Obj] { all[k] as! [Obj] }
func int(_ x: Any?) -> Int { (x as! NSNumber).intValue }
func work(_ x: Any?) -> LiftRules.Work { let o = x as! Obj; return .init(kg: (o["kg"] as! NSNumber).doubleValue, reps: int(o["reps"])) }
func works(_ x: Any?) -> [LiftRules.Work] { (x as! [Any]).map { work($0) } }

same(FlowRules.count, int(all["countdown"]), "Sekunden")
let plans = list("plan").map { c -> [FlowRules.Item] in
    let p = FlowRules.plan((c["saetze"] as! [Obj]).map { .init(exercise: $0["exercise"] as! String, day: int($0["day"]), set: work($0)) }, today: int(c["heute"]))
    same(p, (c["plan"] as! [Obj]).map { .init(exercise: $0["exercise"] as! String, sets: works($0["sets"])) }, "Plan \(c["name"]!)")
    same(FlowRules.about(p), c["text"] as! String, "Text \(c["name"]!)")
    return p
}
for c in list("schritt") {
    let want = (c["schritt"] as? Obj).map { FlowRules.Step(at: int($0["at"]), set: int($0["set"])) }
    same(FlowRules.step(plans[2], (c["gemacht"] as! Obj).mapValues { int($0) }, skip: c["weg"] as! [String]), want, "Schritt \(c["name"]!)")
}
for c in list("vorgabe") { same(FlowRules.prefill(works(c["saetze"]), works(c["gemacht"])), work(c["vorgabe"]), "Vorgabe \(c["name"]!)") }
for c in list("fertig") { same(FlowRules.finished(int(c["uebungen"]), int(c["saetze"])), c["text"] as! String, "Fertig") }
for c in list("vorrat") { same(FlowRules.stocks(aisle: c["regal"] as! String, cat: c["art"] as! String, left: (c["rest"] as? NSNumber)?.intValue), c["rein"] as! Bool, "Vorrat \(c)") }
for c in list("gesagt") { same(FlowRules.stocked(c["namen"] as! [String]), c["text"] as! String, "Gesagt") }
for c in list("abruf") {
    same(FlowRules.importDue(now: int(c["jetzt"]), last: int(c["zuletzt"])), c["faellig"] as! Bool, "Fällig \(c)")
    same(FlowRules.importFrom(now: int(c["jetzt"]), last: int(c["zuletzt"])), int(c["ab"]), "Ab \(c)")
}
for c in list("doppelt") { same(FlowRules.twin(int(c["von"]), int(c["bis"]), (c["da"] as! [[Any]]).map { (int($0[0]), int($0[1])) }), c["doppelt"] as! Bool, "Doppelt \(c["name"]!)") }
for c in list("neu") { same(FlowRules.imported(int(c["trainings"]), int(c["gewichte"])), c["text"] as! String, "Neu") }
print(bad == 0 ? "\(count) Prüfungen in Ordnung" : "\(bad) von \(count) falsch"); exit(bad == 0 ? 0 : 1)
