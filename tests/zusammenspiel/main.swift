// Prüft Tune.swift ohne iPhone: tests/zusammenspiel/pruefen.sh
import Foundation

func read<T: Decodable>(_ i: Int, _ t: T.Type) -> T { try! JSONDecoder().decode(T.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[i]))) }

struct Cases: Decodable {
    struct Usual: Decodable { let nights: [Double]; let out: Double? }
    struct Night: Decodable { let hours: Double?, usual: Double?; let score: Int?, readiness: Int?; let sick: Bool }
    struct Hint: Decodable { let kind: String, title: String, why: String; let rest: Bool }
    struct Training: Decodable { let `in`: Night; let out: Hint?; let plan: String?, easy: String?; let card: [String]?, fixed: [String]? }
    struct Easier: Decodable { let iv: [Int], out: [Int] }
    struct Session: Decodable { let start: Double, end: Double; let minutes: Int; let kcal: Double; let avgHr: Double?; let met: Double }
    struct Day: Decodable { let list: [Session]; let kg: Double, perKg: Double; let activity: Int?; let age: Int }
    struct Extra: Decodable { let minutes: Int, kcal: Int, protein: Int, carbs: Int, water: Int }
    struct Food: Decodable { let `in`: Day; let out: Extra?; let text: String? }
    struct Prefs: Decodable { let diet: String; let allergies: [String], likes: [String], dislikes: [String] }
    struct Pick: Decodable { let id: String; let grams: Int, kcal: Int, protein: Int, carbs: Int, fat: Int; let amounts: [Double] }
    struct Snack: Decodable { let prefs: Prefs; let day: Int, turn: Int, kcal: Int; let ids: [String]; let out: Pick? }
    let usual: [Usual], training: [Training], easier: [Easier], food: [Food], snack: [Snack]
}

let c = read(1, Cases.self), snacks = read(2, [Tune.Snack].self)
var count = 0, bad = 0
func same<T: Equatable>(_ a: T, _ b: T, _ what: String) { count += 1; if a != b { bad += 1; print("FALSCH \(what): \(a) statt \(b)") } }

for (i, t) in c.usual.enumerated() { same(Tune.usual(t.nights).map { ($0 * 1e6).rounded() }, t.out.map { ($0 * 1e6).rounded() }, "üblich \(i)") }
for (i, t) in c.training.enumerated() {
    let n = t.in, h = Tune.training(hours: n.hours, usual: n.usual, score: n.score, readiness: n.readiness, sick: n.sick)
    same(h, t.out.map { Tune.Hint(kind: $0.kind, title: $0.title, why: $0.why, rest: $0.rest) }, "Schlaf \(i)")
    same(h.map { Tune.planHint($0, easy: false) }, t.plan, "Plan \(i)"); same(h.map { Tune.planHint($0, easy: true) }, t.easy, "Locker \(i)")
    same(h.map { h in [false, true].map { Tune.cardHint(h, easy: $0) } }, t.card, "Karte \(i)")
    same(h.map { h in [PlanSession.Kind.run, .mini(""), .gym([]), .free].map { Tune.fixedHint(h, $0) } }, t.fixed, "Fertige Pläne \(i)")
}
for (i, t) in c.easier.enumerated() { same(Tune.easier(t.iv), t.out, "Intervalle \(i)") }
for (i, t) in c.food.enumerated() {
    let n = t.in, list = n.list.map { Tune.Session(start: Date(timeIntervalSince1970: $0.start / 1000), end: Date(timeIntervalSince1970: $0.end / 1000), minutes: $0.minutes, kcal: $0.kcal, avgHR: $0.avgHr ?? 0, met: $0.met) }
    let x = Tune.food(list, kg: n.kg, perKg: n.perKg, activity: n.activity, age: n.age)
    same(x, t.out.map { Tune.Extra(minutes: $0.minutes, kcal: $0.kcal, protein: $0.protein, carbs: $0.carbs, water: $0.water) }, "Essen \(i)")
    same(x.map(Tune.foodText), t.text, "Essen-Text \(i)")
}
for (i, t) in c.snack.enumerated() {
    var p = MealPrefs(); p.diet = t.prefs.diet; p.allergies = t.prefs.allergies; p.likes = t.prefs.likes; p.dislikes = t.prefs.dislikes
    same(Tune.snacks(snacks, p).map(\.id), t.ids, "Auswahl \(i)")
    let s = Tune.snack(snacks, p, day: t.day, turn: t.turn, kcal: t.kcal)
    same(s.map(\.id), t.out.map(\.id), "Vorschlag \(i)")
    same(s.map { [$0.grams, $0.kcal, $0.protein, $0.carbs, $0.fat] }, t.out.map { [$0.grams, $0.kcal, $0.protein, $0.carbs, $0.fat] }, "Nährwerte \(i)")
    same(s.map { $0.items.map(\.amount) }, t.out.map(\.amounts), "Mengen \(i)")
}
print(bad == 0 ? "\(count) Prüfungen in Ordnung" : "\(bad) von \(count) falsch"); exit(bad == 0 ? 0 : 1)
