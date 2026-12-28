import SwiftUI

/// Wann das Kalorienziel zuletzt geprüft wurde (kcal-check.json) und womit gerechnet wird. Alles bleibt auf dem iPhone.
@MainActor
final class KcalStore: ObservableObject {
    static let shared = KcalStore()

    /// `last`: Tag der letzten Antwort oder der letzten eigenen Änderung am Kalorienziel
    struct State: Codable, Equatable { var on = true; var last: Int? }
    @Published private(set) var state: State = Storage.load("kcal-check.json", as: State.self) ?? State() { didSet { Storage.save(state, "kcal-check.json") } }

    var on: Bool { get { state.on } set { state.on = newValue } }
    var pause: String? { KcalCheck.pause(last: state.last, today: GoodStore.number(Date())) }

    /// Eine Woche Ruhe: nach einer Antwort und wenn man das Ziel selbst ändert
    func answered() { state.last = GoodStore.number(Date()) }
    func accept(_ kcal: Int) { NutritionStore.shared.goals.kcal = Double(kcal); answered() }
    /// „Rückgängig“ nach `accept` oder „So lassen“
    func undo(_ kcal: Double, _ before: State) { NutritionStore.shared.goals.kcal = kcal; state = before }

    /// Alles, was das Ergebnis ändert. Die Seite fragt bei jedem Neuzeichnen, gerechnet wird nur bei Änderungen.
    private struct Key: Equatable { let foods: [FoodEntry], weights: [WeightEntry], kcal: Double, target: Double?, body: BodyInfo, age: Int, tune: Bool, log: Date?, today: Int }
    private var cache: (key: Key, result: KcalCheck.Result)?

    func result() -> KcalCheck.Result {
        #if targetEnvironment(simulator)
        if GoodStore.demo { return Self.demoResult }
        #endif
        let n = NutritionStore.shared, now = Date(), today = GoodStore.number(now), body = BodyStore.shared.info, tune = TuneStore.shared
        let k = Key(foods: n.foods, weights: n.weights, kcal: n.goals.kcal, target: n.goals.targetKg, body: body, age: WatchManager.current?.workout.age ?? 30, tune: tune.foodOn, log: Storage.modified("workouts.json"), today: today)
        if let c = cache, c.key == k { return c.result }
        let cal = Calendar.current, from = cal.date(byAdding: .day, value: -28, to: cal.startOfDay(for: now)) ?? now
        let trainings = WorkoutLog.all().filter { $0.start >= from }
        let days = Dictionary(grouping: n.foods.filter { $0.date >= from }) { cal.startOfDay(for: $0.date) }
            .map { d, l in KcalCheck.Eaten(d: GoodStore.number(d), kcal: l.reduce(0) { $0 + $1.kcal }, extra: Double(tune.food(on: d, trainings)?.kcal ?? 0)) }
        let r = KcalCheck.check(days: days, weights: n.weights.filter { $0.date >= from }.map { .init(d: GoodStore.number($0.date), kg: $0.kg) }, today: today, goal: k.kcal,
                                .init(age: k.age, cm: body.cm, male: body.male, activity: body.activity, aim: body.aim, target: k.target))
        cache = (k, r)
        return r
    }

    #if targetEnvironment(simulator)
    /// Vier Wochen mit 2.200 kcal am Tag und gleichem Gewicht, Ziel ist abnehmen
    private static let demoResult = KcalCheck.check(days: (1...26).map { .init(d: 1000 - $0, kcal: 2200) }, weights: (0...26).map { .init(d: 1000 - $0, kg: 82) }, today: 1000, goal: 2200,
                                                    .init(age: 35, cm: 180, male: true, activity: 0, aim: -1, target: 76))
    #endif
}
