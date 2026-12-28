// Prüft Nutrients.swift und RecipeLink.swift: tests/rezeptlink/pruefen.sh
import Foundation

typealias Row = [String: Any]
var bad = 0
func same<T: Equatable>(_ have: T, _ want: T, _ what: String) { if have != want { bad += 1; print("FEHLT \(what)\n  ist:  \(have)\n  soll: \(want)") } }
let all = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! Row
func list(_ k: String) -> [[Any]] { all[k] as! [[Any]] }
func d(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
func close(_ a: Double?, _ b: Double?, _ what: String) { same(a == nil, b == nil, what); if let a, let b { same(abs(a - b) < 1e-9, true, "\(what): \(a) statt \(b)") } }
func more(_ r: Row) -> Nutrients { Nutrients(fiber: d(r["fiber"]), sugar: d(r["sugar"]), salt: d(r["salt"])) }

for c in list("produkte") { same(Nutrients.product(c[0] as! Row), more(c[1] as! Row), "Produkt \(c[0])") }
for c in list("zahlen") { same(Nutrients.shown(d(c[0])!), c[1] as! String, "Zahl \(c[0])") }
for c in list("texte") { same(more(c[0] as! Row).text(d(c[1])!), c[2] as! String, "Text \(c[0])") }
for t in all["tage"] as! [Row] {
    let items = (t["items"] as! [Row]).map { NutrientDay.Item(name: $0["name"] as! String, grams: d($0["grams"])!, more: more($0)) }, day = NutrientDay(items)
    for k in Nutrients.Key.allCases {
        let w = (t["tiles"] as! [String: Row])[k.rawValue]!, x = day.tile(k)
        same([x.value, x.note, x.level.rawValue], [w["value"] as! String, w["note"] as! String, w["level"] as! String], "Kachel \(k) bei \(items.map(\.name))")
    }
    same(day.gap, t["gap"] as! String, "Lücke")
}
for c in list("links") { same([RecipeLink.url(c[0] as! String), RecipeLink.site(c[1] as! String)], [c[1] as! String, c[2] as! String], "Link \(c[0])") }
for c in list("minuten") { same(RecipeLink.minutes(c[0]), Int(d(c[1])!), "Minuten \(c[0])") }
for c in list("nummern") { close(RecipeLink.number(c[0]), d(c[1]), "Nummer \(c[0])") }
for c in list("personen") { same(RecipeLink.people(c[0]), Int(d(c[1])!), "Personen \(c[0])") }
for c in list("gramm") { close(RecipeLink.grams(c[0]), d(c[1]), "Gramm \(c[0])") }
for (i, p) in (all["seiten"] as! [Row]).enumerated() {
    let r = RecipeLink.read(p["html"] as! String), w = p["rezept"] as? Row
    same(r == nil, w == nil, "Seite \(i) hat ein Rezept")
    guard let r, let w else { continue }
    same([r.title, r.steps], [w["title"] as! String, w["steps"] as! String], "Seite \(i)")
    same(r.ingredients, w["ingredients"] as! [String], "Zutaten \(i)")
    same([Double(r.people), Double(r.minutes), r.kcal], ["people", "minutes", "kcal"].map { d(w[$0])! }, "Zahlen \(i)")
    for (a, k) in [(r.protein, "protein"), (r.carbs, "carbs"), (r.fat, "fat"), (r.more.fiber, "fiber"), (r.more.sugar, "sugar"), (r.more.salt, "salt")] { close(a, d(w[k]), "\(k) \(i)") }
    let z = RecipeText.ingredients(r.ingredients.joined(separator: "\n")), wz = p["zutaten"] as! [Row]
    same(z.map { "\($0.name)|\($0.amount)|\($0.unit)|\($0.cat)" }, wz.map { "\($0["name"]!)|\(d($0["amount"])!)|\($0["unit"]!)|\($0["cat"]!)" }, "gelesene Zutaten \(i)")
}

// Liste, ältere Einträge und Rezept-Portionen
let json = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])), fs = FoodSpeech(json: json)
same(fs.foods.filter { !$0.more.all }.map(\.name), [], "Liste vollständig")
let apple = fs.foods.first { $0.name == "Apfel" }!
var old = OwnFood(name: "Apfel", grams: 150, kcal: apple.kcal, protein: 0, carbs: 0, fat: 0, barcode: nil)
same(Everyday.item(old, fs).more, apple.more, "älterer Eintrag bekommt die Werte der Liste")
same(FoodSpeech(json: json, own: [old]).parse("ein Apfel").items[0].more, apple.more, "auch im Satz")
old.kcal += 5
same(Everyday.item(old, fs).more.none, true, "andere Kalorien: nicht raten")
var cake = Recipe(title: "Kuchen", people: 4, ingredients: [], kcal: 300)
cake.sugar = 20; cake.grams = 200
same(Everyday.portion(cake).more, Nutrients(sugar: 10), "Portion")
let back = try JSONDecoder().decode(Recipe.self, from: Data(#"{"id":"\#(UUID().uuidString)","title":"Alt","people":2,"ingredients":[],"steps":"","minutes":0,"kcal":0,"serves":2,"onList":true}"#.utf8))
same(back.source == nil && back.more.none, true, "älteres Rezept lässt sich lesen")
print(bad == 0 ? "Nährwerte und Rezept-Links: alles richtig" : "\(bad) falsch")
exit(bad == 0 ? 0 : 1)
