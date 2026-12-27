// Prüft FoodSpeech.swift mit denselben Sätzen wie Android und Web: testfaelle.json, je [Satz, Ergebnis].
import Foundation

/// Ersatz für Nutrition.swift, das Apple Health braucht
struct FoodEntry { enum Meal: String { case breakfast, lunch, dinner, snack } }

let folder = CommandLine.arguments[1], list = try! Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
var wrong = 0
func check(_ ok: Bool, _ text: @autoclosure () -> String) { if !ok { wrong += 1; print("FALSCH", text()) } }

func num(_ v: Double) -> String { v == v.rounded() ? "\(Int(v))" : "\(v)" }
func write(_ r: SpokenMeal) -> String {
    let when = { (m: FoodEntry.Meal?, d: Int?) in (m.map { " @" + $0.rawValue.uppercased() } ?? "") + (d.map { " -\($0)" } ?? "") }
    let items = r.items.map { x in
        "\(x.name) \(num(x.grams))" + (x.water ? " Wasser" : "") + (x.likeName.isEmpty ? "" : " ~" + x.likeName) + (x.heard.isEmpty ? "" : " \"\(x.heard)\"") + when(x.meal, x.daysAgo)
    }
    let unknown = r.unknown.map { u in "?" + u.name + (u.grams > 0 ? " " + num(u.grams) : u.count > 0 ? " \(num(u.count))x" : "") + when(u.meal, u.daysAgo) }
    return (items + unknown).joined(separator: ", ")
}

let own = [OwnFood(name: "Mein Skyr Vanille · Marke", grams: 180, kcal: 70, protein: 9, carbs: 7, fat: 0.2, barcode: "4001234"),
           OwnFood(name: "Hähnchenpfanne Wok", grams: 420, kcal: 118, protein: 11, carbs: 9, fat: 4, barcode: nil)]
let speech = FoodSpeech(json: list, own: own), plain = FoodSpeech(json: list)
check(speech.foods.count > 300, "Liste nicht gelesen")

let cases = try! JSONDecoder().decode([[String]].self, from: Data(contentsOf: URL(fileURLWithPath: folder + "/testfaelle.json")))
for c in cases { let got = write(speech.parse(c[0])); check(got == c[1], "\(c[0])\n    soll \(c[1])\n    ist  \(got)") }

// Jedes Wort der Liste findet genau sein Lebensmittel
for f in plain.foods {
    for w in [FoodSpeech.plain(f.name)] + f.words {
        let r = plain.parse(w)
        check(r.items.count == 1 && r.unknown.isEmpty && r.items[0].kcal100 == f.kcal && r.items[0].likeName.isEmpty, "\(w) (\(f.name)) → \(write(r))")
    }
}
check(plain.find("brez").first?.name == "Laugenbrezel", "Suche: \(plain.find("brez").map { $0.name })")
check(speech.best(["zwei Brötchen mit Kehse", "zwei Brötchen mit Käse", "zwei Röschen mit Käse"])?.text == "zwei Brötchen mit Käse", "beste Fassung")

// Nach einer Sprechpause fängt die Erkennung von vorn an
func hear(_ parts: [(Double, String)], last: String? = nil) -> String {
    var h = HeardText()
    for (t, s) in parts { h.hear(s, at: 100 + t) }
    return last.map { h.finished($0) } ?? h.text
}
let pause: [(what: String, got: String, want: String)] = [
    ("ohne Pause", hear([(0, "zwei"), (0.3, "zwei Brot"), (0.6, "zwei Brötchen mit"), (1, "zwei Brötchen mit Käse")]), "zwei Brötchen mit Käse"),
    ("fängt neu an", hear([(0, "zwei Brötchen"), (0.5, "zwei Brötchen mit Käse"), (2.2, "und"), (2.5, "und ein Kaffee")]), "zwei Brötchen mit Käse und ein Kaffee"),
    ("fängt gleich an", hear([(0, "zwei Eier"), (1.5, "zwei"), (1.8, "zwei Brötchen")]), "zwei Eier zwei Brötchen"),
    ("ein Wort", hear([(0, "Kaffee"), (1.5, "Banane")]), "Kaffee Banane"),
    ("läuft weiter", hear([(0, "zwei Brötchen mit Käse"), (2, "zwei Brötchen mit Käse und"), (2.4, "zwei Brötchen mit Käse und Kaffee")]), "zwei Brötchen mit Käse und Kaffee"),
    ("Ende nur letzter Teil", hear([(0, "zwei Brötchen mit Käse"), (2, "und ein Kaffee")], last: "und einen Kaffee"), "zwei Brötchen mit Käse und einen Kaffee"),
    ("Ende mit allem", hear([(0, "zwei Brötchen mit Käse"), (2, "und ein Kaffee")], last: "Zwei Brötchen mit Käse und ein Kaffee"), "Zwei Brötchen mit Käse und ein Kaffee"),
    ("Ende anders geschrieben", hear([(0, "ein Käse Brot")], last: "ein Käsebrot"), "ein Käsebrot"),
    ("Ende leer", hear([(0, "zwei Eier")], last: ""), "zwei Eier"),
]
for p in pause { check(p.got == p.want, "Pause, \(p.what): \(p.got)") }

let start = Date()
_ = speech.parse(cases.map { $0[0] }.joined(separator: ". "))
print(wrong == 0 ? "Alle \(cases.count) Sätze richtig, \(pause.count) Pausen, alle Sätze am Stück in \(Int(Date().timeIntervalSince(start) * 1000)) ms" : "\(wrong) falsch")
exit(wrong == 0 ? 0 : 1)
