// Prüft Everyday.swift und was MealPlan.swift davon nutzt: tests/essen-einkauf/pruefen.sh
import Foundation

typealias Row = [String: Any]
var bad = 0
func same<T: Equatable>(_ have: T, _ want: T, _ what: String) { if have != want { bad += 1; print("FEHLT \(what)\n  ist:  \(have)\n  soll: \(want)") } }
let all = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! Row
func list(_ k: String) -> [Row] { all[k] as! [Row] }
extension Row {
    func s(_ k: String) -> String { self[k] as? String ?? "" }
    func d(_ k: String) -> Double { (self[k] as? NSNumber)?.doubleValue ?? Double(s(k).replacingOccurrences(of: ",", with: ".")) ?? 0 }
    func i(_ k: String) -> Int { Int(d(k)) }
    func b(_ k: String) -> Bool { self[k] as? Bool ?? false }
    func l(_ k: String) -> [String] { self[k] as! [String] }
    func o(_ k: String) -> Row { self[k] as! Row }
    func rows(_ k: String) -> [Row] { self[k] as! [Row] }
}
let now = Date(timeIntervalSince1970: all.d("now") / 1000), cal = Calendar.current
func rows(_ l: [Row]) -> [ShopRow] { l.map { ShopRow(id: $0.s("id"), name: $0.s("name"), amount: $0.s("amount"), done: $0.b("done"), cat: $0.s("cat").isEmpty ? "sonst" : $0.s("cat"), own: $0.b("own")) } }
func often(_ l: [Row]) -> [OftenBought] { l.map { OftenBought(name: $0.s("name"), n: $0.i("n"), last: Date(timeIntervalSince1970: $0.d("last") / 1000)) } }

func liste() {
    for c in list("split") { same(Everyday.split(c.s("text")), c.l("out"), "trennen: \(c.s("text"))") }
    for c in list("entry") { let e = Everyday.entry(c.s("text")); same([e.name, e.amount], [c.s("name"), c.s("amount")], "Name und Menge: \(c.s("text"))") }
    let r = rows(list("rows"))
    for c in list("take") {
        let t = Everyday.take(c.s("text"), r), o = c.o("out")
        same([t.add, t.open, t.drop, t.have], [o.l("add"), o.l("open"), o.l("drop"), o.l("have")], "auf die Liste: \(c.s("text"))")
        same(t.said, c.s("said"), "Antwort: \(c.s("text"))")
    }
    for c in list("aisle") {
        same(RecipeText.shelf(c.s("name")), c.s("cat"), "Regal der Zutat: \(c.s("name"))")
        same(Everyday.aisle(c.s("name"), c.s("cat")), c.s("out"), "Regal: \(c.s("name"))")
    }
    let s = all.o("shelves"), have = Everyday.shelves(rows(s.rows("rows")))
    same(have.map(\.title), s.rows("out").map { $0.s("title") }, "Reihenfolge der Regale")
    same(have.map { $0.rows.map(\.id) }, s.rows("out").map { $0.l("ids") }, "Reihenfolge im Regal")
}

func oft() {
    let l = often(list("often"))
    for c in list("bought") { same(Everyday.bought(l, c.l("names"), now), often(c.rows("out")), "gekauft: \(c.l("names"))") }
    for c in list("unbought") { same(Everyday.unbought(l, c.s("text")), often(c.rows("out")), "doch nicht: \(c.s("text"))") }
    for c in list("suggest") { same(Everyday.suggest(l, onList: c.l("onList"), atHome: c.l("atHome"), now: now, max: c.i("max")), c.l("out"), "Vorschläge ohne \(c.l("onList"))") }
}

func suche() throws {
    let own = list("own").map { OwnFood(name: $0.s("name"), grams: $0.d("grams"), kcal: $0.d("kcal"), protein: $0.d("protein"), carbs: $0.d("carbs"), fat: $0.d("fat"), barcode: $0["barcode"] as? String) }
    let fs = FoodSpeech(json: try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])), own: own)
    for c in list("search") {
        let r = Everyday.search(c.s("text"), own: own, fs), t = "Suche: \(c.s("text"))"
        same(r.sentence, c.b("sentence"), "\(t), ist ein Satz")
        same(r.rows.map { x, own in "\(x.name)|\(x.grams)|\(x.kcal100)|\(x.step)|\(x.unit)|\(own)|\(x.drink)|\(x.water)|\(x.likeName)|\(x.barcode ?? "")" },
             c.rows("rows").map { "\($0.s("name"))|\($0.d("grams"))|\($0.d("kcal"))|\($0.d("step"))|\($0.s("unit"))|\($0.b("own"))|\($0.b("drink"))|\($0.b("water"))|\($0.s("likeName"))|\($0.s("barcode"))" }, t)
    }
    for c in list("code") { same(Everyday.code(c.s("text")), c.s("out"), "Barcode: \(c.s("text"))") }
    for c in list("portions") {
        let f = c.o("f")
        var x = SpokenItem(name: "x", grams: 100, kcal100: 1, protein100: 0, carbs100: 0, fat100: 0)
        x.step = f.d("step"); x.unit = f.s("unit"); x.drink = f.b("drink"); x.serving = f.d("serving"); x.pack = f.d("pack")
        same(Everyday.portions(x).map { "\($0.text)=\($0.grams)" }, c.rows("out").map { "\($0.s("text"))=\($0.d("grams"))" }, "Portionen: \(f)")
    }
    for c in list("size") { same(Everyday.size(c.d("v"), c.d("min"), c.d("max")), c.d("out"), "Packung: \(c)") }
}

func tagebuch() {
    let day = cal.startOfDay(for: now)
    func start(_ ago: Int) -> Date { cal.date(byAdding: .day, value: -ago, to: day)! }
    func meal(_ c: Row) -> FoodEntry.Meal { FoodEntry.Meal(rawValue: c.s("meal").lowercased())! }
    let foods = list("eaten").map { FoodEntry(date: start($0.i("ago")).addingTimeInterval(12 * 3600), meal: meal($0), name: $0.s("name"), grams: 1, kcal100: 1, protein100: 0, carbs100: 0, fat100: 0, barcode: nil) }
    for c in list("lastMeal") {
        let r = Everyday.lastMeal(foods, meal(c), before: day)
        same(r?.items.map(\.name) ?? [], c.l("names"), "letztes Mal: \(c.s("meal"))")
        if let r { same(r.day, start(c.i("ago")), "Tag vom letzten Mal: \(c.s("meal"))") }
    }
    for c in list("ownWater") { same(Everyday.ownWater(c.rows("water").map { Sample(t: now.addingTimeInterval(-$0.d("hours") * 3600), v: $0.d("v")) }, now: now), c.d("out"), "eigene Trinkmenge: \(c)") }
    same(Everyday.like(Date().addingTimeInterval(-86_400)), "Wie gestern", "Wie gestern")
    for c in list("portion") {
        var r = Recipe(title: "x", people: c.i("people"), ingredients: RecipeText.ingredients(c.s("text")), kcal: c.d("kcal"))
        r.protein = c.d("protein"); r.carbs = c.d("carbs"); r.fat = c.d("fat"); r.grams = c.d("grams")
        let p = Everyday.portion(r), o = c.o("out")
        same(p.grams, o.d("grams"), "Portion in Gramm: \(c.s("text"))")
        same(abs(p.kcal100 - o.d("kcal")) + abs(p.protein100 - o.d("protein")) + abs(p.kcal - r.kcal) < 1e-6, true, "Nährwerte der Portion: \(c.s("text"))")
    }
}

@MainActor func plan() throws {
    let l = list("meals").map { PlanMeal(day: $0.i("day"), meal: $0.s("meal"), title: $0.s("title"), minutes: 10, grams: 100, kcal: 1, protein: 1, carbs: 1, fat: 1, ingredients: [], steps: "") }
    for c in list("move") { same(MealPlans.moved(l, l.first { $0.title == c.s("title") }!, to: c.i("to")).map { "\($0.day) \($0.meal) \($0.title)" }, c.l("out"), "verschieben: \(c.s("title")) auf \(c.i("to"))") }
    for c in list("current") { same(MealPlans.current(MealWeek(start: cal.date(byAdding: .day, value: -c.i("since"), to: cal.startOfDay(for: Date()))!, people: 1, note: "", meals: [])) != nil, c.b("out"), "Plan gilt noch nach \(c.i("since")) Tagen") }

    // Die Liste auf dem iPhone: schreiben, abhaken, wieder brauchen
    let p = MealPlans.shared
    p.week = nil; p.recipes = []; p.shop = ShoppingState()
    p.add("Milch, 6 Eier und Brot"); same(p.shop.own.map(\.name), Everyday.split("Milch, 6 Eier und Brot"), "mehreres auf einmal")
    same(p.add("milch").said, "Schon auf der Liste: Milch", "Doppeltes gemeldet"); same(p.often.map(\.n), Array(repeating: 1, count: p.shop.own.count), "Doppeltes zählt nicht als gekauft")
    let milk = p.rows.first { $0.name == "Milch" }!
    p.check(milk); same(p.shop.own.first?.done, true, "abgehakt"); p.add("Milch"); same(p.shop.own.filter { $0.name == "Milch" }.map(\.done), [false], "wieder offen, nicht doppelt")
    same(p.shareText.components(separatedBy: "\n").contains("Kühlregal"), true, "Text nach Regalen"); same(p.openNames.contains("Eier"), true, "offene Namen ohne Menge")
    p.week = MealWeek(start: cal.date(byAdding: .day, value: -9, to: Date())!, people: 1, note: "", meals: [PlanMeal(day: 0, meal: "lunch", title: "Alt", minutes: 1, grams: 1, kcal: 1, protein: 1, carbs: 1, fat: 1, ingredients: RecipeText.ingredients("200 g Reis"), steps: "")])
    same(p.items.isEmpty, true, "abgelaufener Plan steht nicht mehr auf der Liste")

    // Rezepte von früher kennen Eiweiß und Gewicht noch nicht und müssen lesbar bleiben
    let old = #"[{"id":"6B29FC40-CA47-1067-B31D-00DD010662DA","title":"Suppe","people":2,"ingredients":[],"steps":"","minutes":0,"kcal":300,"serves":2,"onList":false}]"#
    same(try JSONDecoder().decode([Recipe].self, from: Data(old.utf8)).first?.kcal, 300, "alte Rezepte lesbar")
    var own = Recipe(title: "x", people: 1, ingredients: []); own.grams = 350
    same(try JSONDecoder().decode(Recipe.self, from: JSONEncoder().encode(own)), own, "neue Rezepte gespeichert")
}

liste(); oft(); try suche(); tagebuch(); try MainActor.assumeIsolated { try plan() }
print(bad == 0 ? "alles gut" : "\(bad) Fehler"); exit(bad == 0 ? 0 : 1)
