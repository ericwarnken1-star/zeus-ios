// Prüft MealPlan.swift ohne iPhone: tests/essensplan/pruefen.sh
import Foundation

func check(_ ok: Bool, _ what: String) { print(ok ? "ok    \(what)" : "FEHLT \(what)"); if !ok { exit(1) } }

@MainActor func pruefen() async throws {
    let p = MealPlans.shared, n = NutritionStore.shared
    p.demo()
    let items = MealPlans.items(p.week)
    func amount(_ s: String) -> String? { items.first { $0.name == s }?.amount }
    check(amount("Hähnchenbrust") == "2,4 kg" && amount("Gurke") == "4 Stück" && amount("Olivenöl") == "7 EL" && amount("Haferdrink") == "3,5 l", "Mengen der Woche zusammengezählt")
    check(items.first?.cat == "obst" && items.last?.cat == "gewuerz", "nach Regal sortiert")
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
try await pruefen()
