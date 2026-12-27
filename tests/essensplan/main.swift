// Prüft MealPlan.swift ohne iPhone: tests/essensplan/pruefen.sh
import Foundation

func check(_ ok: Bool, _ what: String) { print(ok ? "ok    \(what)" : "FEHLT \(what)"); if !ok { exit(1) } }

@MainActor func pruefen() async throws {
    let p = MealPlans.shared, n = NutritionStore.shared
    p.demo()
    let items = MealPlans.items(p.week)
    check(p.recipes.first?.title == "Omas Lasagne" && p.items.contains { $0.name == "Hackfleisch" && $0.amount == "500 g" }, "Rezept steht auf der Einkaufsliste")
    p.recipes = []
    func amount(_ s: String) -> String? { items.first { $0.name == s }?.amount }
    check(amount("Hähnchenbrust") == "2,4 kg" && amount("Gurke") == "4 Stück" && amount("Olivenöl") == "7 EL" && amount("Haferdrink") == "3,5 l", "Mengen der Woche zusammengezählt")
    check(items.first?.cat == "obst" && items.last?.cat == "gewuerz", "nach Regal sortiert")
    check(["Zwiebeln", "apfel", "Öl", "Äpfel", "Nudeln"].sorted { $0.abcKey < $1.abcKey } == ["apfel", "Äpfel", "Nudeln", "Öl", "Zwiebeln"], "Umlaute richtig einsortiert")
    check(p.open == items.count - 2 + 1 && p.shareText.contains("- Kaffee"), "offene Einträge und Text zum Teilen")

    p.addFood("  brokkoli ", -1)
    check(p.taste("Brokkoli") == -1 && !p.prefs.likes.contains("Brokkoli"), "Vorliebe umgestellt")

    let m = p.week!.meals[0]
    p.toggleEaten(m)
    check(n.foods.count == 1 && abs(n.foods[0].kcal100 * n.foods[0].grams / 100 - 540) < 0.01 && p.isEaten(p.week!.meals[0]), "ins Tagebuch eingetragen")
    p.toggleEaten(p.week!.meals[0])
    check(n.foods.isEmpty && !p.isEaten(p.week!.meals[0]), "wieder herausgenommen")

    p.week!.meals.removeAll { $0.day == 1 && $0.meal == "lunch" }
    Cloud.shared.answer = #"{"meal":{"day":1,"meal":"lunch","title":"Linsensuppe","minutes":20,"grams":400,"kcal":700,"protein":30,"carbs":90,"fat":15,"ingredients":[{"name":"Linsen","amount":200,"unit":"g","cat":"vorrat"}],"steps":"Kochen."}}"#
    p.swap(day: 1, meal: .lunch)
    while !p.busy.isEmpty { try await Task.sleep(nanoseconds: 5_000_000) }
    check(p.error.isEmpty && p.week!.meals.count == 21 && p.week!.meals[4].title == "Linsensuppe" && Cloud.shared.body["target"] == nil, "Lücke gefüllt, richtig einsortiert")

    Cloud.shared.answer = #"{"note":"Neu","meals":[]}"#
    var fertig = false
    p.planWeek(from: Date()) { fertig = true }
    while !p.busy.isEmpty { try await Task.sleep(nanoseconds: 5_000_000) }
    let prefs = Cloud.shared.body["prefs"] as! [String: Any]
    check(fertig && p.week!.note == "Neu" && p.shop.checked.isEmpty && Cloud.shared.body["mode"] as? String == "plan" && prefs["allergies"] as? [String] == ["lactose"], "neue Woche geplant")

    Cloud.shared.answer = "kaputt"
    p.planWeek(from: Date())
    while !p.busy.isEmpty { try await Task.sleep(nanoseconds: 5_000_000) }
    check(p.error.contains("nicht lesen") && p.week!.note == "Neu", "alter Plan bleibt bei Fehlern")
}

@MainActor func rezepte() async throws {
    func z(_ s: String) -> String { RecipeText.ingredient(s).map { "\($0.amount)|\($0.unit)|\($0.name)|\($0.cat)" } ?? "nichts" }
    // Dieselben Beispiele wie auf Android (RecipeTest.kt)
    for (k, v) in [
        "500 g Hackfleisch": "500.0|g|Hackfleisch|fleisch", "200g Reis": "200.0|g|Reis|vorrat", "1,5 kg Kartoffeln": "1500.0|g|Kartoffeln|obst",
        "½ Bund Petersilie": "0.5|Bund|Petersilie|obst", "1 1/2 l Milch": "1500.0|ml|Milch|kuehl", "1½ TL Zimt": "1.5|TL|Zimt|gewuerz", "2 ¼ l Wasser": "2250.0|ml|Wasser|sonst", "¾ l Brühe": "750.0|ml|Brühe|gewuerz", "½-1 TL Salz": "0.5|TL|Salz|gewuerz", "⅛ l Milch": "125.0|ml|Milch|kuehl", "1 ⅛ l Milch": "1125.0|ml|Milch|kuehl", "1 ½ TL Salz": "1.5|TL|Salz|gewuerz",
        "- 2 Eier": "2.0|Stück|Eier|kuehl", "Salz": "0.0|Stück|Salz|gewuerz", "2-3 Zwiebeln": "2.0|Stück|Zwiebeln|obst",
        "1 EL Olivenöl": "1.0|EL|Olivenöl|gewuerz", "1 Dose gehackte Tomaten": "1.0|Dose|Gehackte Tomaten|vorrat", "ca. 100 ml Sahne": "100.0|ml|Sahne|kuehl",
        "1 Pck. Backpulver": "1.0|Packung|Backpulver|vorrat", "Preiselbeeren": "0.0|Stück|Preiselbeeren|obst", "1 Glas": "1.0|Stück|Glas|sonst", "12": "nichts", "---": "nichts",
    ] { check(z(k) == v, "Zutat „\(k)“ gelesen: \(z(k))") }
    check(RecipeText.ingredients("200 g Reis, 0,5 l Milch, Salz").count == 3 && RecipeText.ingredients("2 Tomaten, gehackt\n\n100 g Reis").map(\.name) == ["Tomaten, gehackt", "Reis"], "Zeilen und Kommas getrennt")

    let p = MealPlans.shared
    let r = Recipe(title: "Lasagne", people: 2, ingredients: RecipeText.ingredients("500 g Hackfleisch\n1 Zwiebel\n1 Dose Tomaten\nSalz"), serves: 4)
    let m = PlanMeal(day: 0, meal: "lunch", title: "x", minutes: 5, grams: 1, kcal: 1, protein: 1, carbs: 1, fat: 1,
                     ingredients: [Ingredient(name: "Zwiebeln", amount: 2, unit: "Stück", cat: "obst"), Ingredient(name: "Hackfleisch", amount: 100, unit: "g", cat: "fleisch")], steps: "")
    let w = MealWeek(start: Date(), people: 1, note: "", meals: [m])
    let l = Dictionary(uniqueKeysWithValues: MealPlans.items(w, [r]).map { ($0.name, $0.amount) })
    check(l == ["Zwiebeln": "4 Stück", "Hackfleisch": "1,1 kg", "Tomaten": "2 Dosen", "Salz": ""], "Plan und Rezept zusammengezählt")

    p.week = nil; p.shop = ShoppingState(); p.recipes = []
    p.addRecipe(r)
    check(p.open == 4 && p.shareText.components(separatedBy: "\n").contains("- Salz"), "ohne Wochenplan auf der Liste")
    p.check(p.items[0])
    var off = r; off.onList = false; p.setRecipe(off)
    check(p.open == 0, "von der Liste genommen")
    p.setRecipe(r)
    check(p.open == 4, "wieder auf der Liste, Haken weg")

    Cloud.shared.answer = #"{"meal":{"day":0,"meal":"dinner","title":"Linsensuppe","minutes":20,"grams":400,"kcal":700,"protein":30,"carbs":90,"fat":15,"ingredients":[{"name":"Linsen","amount":200,"unit":"g","cat":"vorrat"}],"steps":"Kochen."}}"#
    var neu: Recipe?
    p.askRecipe(" Suppe ", .dinner, people: 3) { neu = $0 }
    while !p.busy.isEmpty { try await Task.sleep(nanoseconds: 5_000_000) }
    let prefs = Cloud.shared.body["prefs"] as! [String: Any]
    check(neu?.people == 3 && p.recipes.first?.title == "Linsensuppe" && p.open == 5 && prefs["note"] as? String == "Suppe" && prefs["people"] as? Int == 3, "Rezept von der KI geholt")
}

/// Dieselben Beispiele wie auf Android (RecipeTest.kt, zentrale)
@MainActor func zentrale() throws {
    let start = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 28))!
    func m(_ d: Int, _ i: [Ingredient]) -> PlanMeal {
        PlanMeal(day: d, meal: "lunch", title: "Geheimes Gericht", minutes: 5, grams: 1, kcal: 1, protein: 1, carbs: 1, fat: 1, ingredients: i, steps: "")
    }
    func z(_ n: String, _ a: Double, _ u: String) -> Ingredient { Ingredient(name: n, amount: a, unit: u, cat: "obst") }
    var w = MealWeek(start: start, people: 2, note: "", meals: [m(0, [z("Reis", 180, "g"), z("Zwiebel", 1, "Stück")]), m(6, [z("Reis", 90.5, "g"), z("Zwiebeln", 2, "Stück")])])
    func json(_ s: ShoppingState, _ r: [Recipe] = []) throws -> String {
        String(data: try JSONSerialization.data(withJSONObject: MealPlans.shareRow(w, s, r), options: .sortedKeys), encoding: .utf8)!
    }
    let reis = #"{"amount":180,"name":"Reis","tag":"2026-12-28","unit":"g"}"#, reis2 = #"{"amount":90.5,"name":"Reis","tag":"2027-01-03","unit":"g"}"#
    func row(_ l: [String]) -> String { "{\"items\":[\(l.joined(separator: ","))],\"tage\":7,\"von\":\"2026-12-28\"}" }
    let alles = row([reis, #"{"amount":1,"name":"Zwiebel","tag":"2026-12-28","unit":"Stück"}"#, reis2, #"{"amount":2,"name":"Zwiebeln","tag":"2027-01-03","unit":"Stück"}"#])
    check(try json(ShoppingState()) == alles, "Zentrale: eine Zeile je Zutat und Mahlzeit, sonst nichts")
    let zwiebel = MealPlans.items(w).first { $0.name == "Zwiebel" }!.id
    check(try json(ShoppingState(checked: [zwiebel], own: [OwnItem(name: "Kaffee")])) == row([reis, reis2]), "Zentrale: Abgehaktes und eigene Einträge fehlen")
    check(try !json(ShoppingState(), [Recipe(title: "x", people: 1, ingredients: RecipeText.ingredients("1 l Milch"))]).contains("Milch"), "Zentrale: Rezepte bleiben auf dem iPhone")
    w.meals[0].eaten = UUID()
    check(try json(ShoppingState()) == alles, "Zentrale: „Gegessen“ ändert nichts")
}
try await pruefen()
try await rezepte()
try zentrale()
