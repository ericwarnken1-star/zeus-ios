// Prüft FamilyRules.swift und FamilyList.swift ohne iPhone: tests/familienliste/pruefen.sh
import Foundation

struct Cases: Decodable {
    struct Names: Decodable { let names: [String]; let out: String }
    struct Code: Decodable { let text: String, out: String }
    struct Apply: Decodable { let name: String, me: String; let items: [FamilyItem]; let ops: [FamilyOp]; let out: [FamilyItem] }
    struct Merge: Decodable { let name: String; let local: [LocalItem]; let links: [String: FamilyLink]; let items: [FamilyItem]; let me: String; let mine: Bool; let out: FamilyRules.Merged }
    let names: [Names], codes: [Code], apply: [Apply], merge: [Merge]
}

var count = 0, bad = 0
func same<T: Equatable>(_ a: T, _ b: T, _ what: String) { count += 1; if a != b { bad += 1; print("FALSCH \(what):\n  \(a)\n  statt \(b)") } }

let c = try JSONDecoder().decode(Cases.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
for t in c.names { same(FamilyRules.names(t.names), t.out, "Namen") }
for t in c.codes { same(FamilyRules.code(t.text), t.out, "Code aus „\(t.text)“") }
for t in c.apply { same(FamilyRules.apply(t.items, t.ops, me: t.me), t.out, t.name) }
for t in c.merge {
    var n = 0
    let r = FamilyRules.merge(local: t.local, links: t.links, view: t.items, me: t.me, mine: t.mine) { n += 1; return "n\(n)" }
    same(r, t.out, t.name)
    // Ein zweiter Abgleich mit dem Ergebnis darf nichts mehr ändern
    let left = t.local.filter { !r.drop.contains($0.key) }.map { x in var y = x; y.done = r.done[x.key] ?? x.done; return y }
    let again = FamilyRules.merge(local: left, links: r.links, view: FamilyRules.apply(t.items, r.ops, me: t.me), me: t.me, mine: t.mine) { n += 1; return "x\(n)" }
    same(again, FamilyRules.Merged(links: r.links), t.name + " (zweimal)")
}
same(c.names.count + c.codes.count + c.apply.count + c.merge.count, 36, "Zahl der Fälle")

if Cloud.bridge.isEmpty { print("Ablauf mit Server übersprungen, dafür die Brücke starten (familienliste/server/bruecke.py)") } else { try await walk() }
print(bad == 0 ? "\(count) Prüfungen bestanden" : "\(bad) von \(count) falsch")
exit(bad == 0 ? 0 : 1)
