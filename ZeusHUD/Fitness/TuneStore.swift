import SwiftUI

/// Verbindet die Regeln aus Tune.swift mit den Daten auf dem iPhone. Nichts davon geht an die KI oder den Server.
@MainActor
final class TuneStore: ObservableObject {
    static let shared = TuneStore()

    /// `turn` und `eaten` (Eintrag im Tagebuch) gelten nur an `day`
    struct State: Codable, Equatable { var training = true; var food = true; var day = ""; var turn = 0; var eaten: UUID? }
    @Published private var saved: State = Storage.load("tune.json", as: State.self) ?? State() { didSet { Storage.save(saved, "tune.json") } }
    static let snacks: [Tune.Snack] = Bundle.main.url(forResource: "nachtraining", withExtension: "json").flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([Tune.Snack].self, from: $0) } ?? []

    var trainingOn: Bool { get { saved.training } set { saved.training = newValue } }
    var foodOn: Bool { get { saved.food } set { saved.food = newValue; WidgetBridge.food() } }

    /// Der Stand für heute, morgen fängt alles neu an
    private var today: State {
        let day = WeekStories.key(Date())
        return saved.day == day ? saved : State(training: saved.training, food: saved.food, day: day)
    }

    /// Neu rechnen, wenn ein Training dazukommt oder ein neuer Tag beginnt
    private init() {
        for n in [WorkoutLog.changed, .NSCalendarDayChanged] {
            NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { _ in Task { @MainActor in TuneStore.shared.objectWillChange.send(); WidgetBridge.food() } }
        }
    }

    /// Soll das Training heute leichter sein? nil auch, wenn das ausgeschaltet ist
    func training(_ w: WatchManager) -> Tune.Hint? {
        guard saved.training else { return nil }
        #if targetEnvironment(simulator)
        if Self.demo { return Tune.training(hours: 5.2, usual: 7.3, score: 58, readiness: 52, sick: false) }
        #endif
        let d = Recovery.today(w), cal = Calendar.current, t = cal.startOfDay(for: Date()), from = cal.date(byAdding: .day, value: -14, to: t) ?? t
        let nights = w.history.sleepHours(from: from).filter { $0.key < t && $0.key >= from }.sorted { $0.key < $1.key }.map(\.value)
        return Tune.training(hours: d.sleepHours, usual: Tune.usual(nights), score: d.sleepScore, readiness: d.readiness, sick: d.sick)
    }

    /// Was am Tag `day` wegen harten Trainings mehr gegessen werden darf. `log`: schon gelesene Trainings, wenn es um viele Tage geht
    func food(on day: Date = Date(), _ log: [LoggedWorkout]? = nil) -> Tune.Extra? {
        guard saved.food else { return nil }
        let cal = Calendar.current, w = WatchManager.current?.workout, n = NutritionStore.shared
        #if targetEnvironment(simulator)
        if Self.demo, cal.isDateInToday(day) { return Tune.food([.init(start: day.addingTimeInterval(-4000), end: day, minutes: 60, kcal: 640, avgHR: 152, met: 9.8)], kg: 75, perKg: 1.6, activity: 1, age: 35) }
        #endif
        let list = (log ?? (cal.isDateInToday(day) ? WorkoutLog.today() : WorkoutLog.all())).filter { cal.isDate($0.start, inSameDayAs: day) }
        return Tune.food(list.map { .init(start: $0.start, end: $0.end, minutes: Int($0.seconds / 60), kcal: $0.kcal, avgHR: $0.avgHR ?? 0, met: Sports.by($0.kind).met) },
                         kg: n.latestKg ?? Double(w?.weight ?? 75), perKg: n.goals.proteinPerKg, activity: BodyStore.shared.info.activity, age: w?.age ?? 30)
    }

    /// Tagesziele samt dem, was das Training dazugibt
    struct Goals { var base: Double; var kcal: Double; var protein: Double; var carbs: Double; var fat: Double; var extra: Tune.Extra? }
    func goals(on day: Date = Date()) -> Goals {
        let n = NutritionStore.shared, k = n.goals.kcal, x = food(on: day)
        return Goals(base: k, kcal: k + Double(x?.kcal ?? 0), protein: n.proteinGoal + Double(x?.protein ?? 0), carbs: k * 0.45 / 4 + Double(x?.carbs ?? 0), fat: k * 0.3 / 9, extra: x)
    }

    func snack(_ x: Tune.Extra) -> Tune.Snack? {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let day = Int((utc.date(from: c) ?? Date()).timeIntervalSince1970 / 86_400)
        return Tune.snack(Self.snacks, MealPlans.shared.prefs, day: day, turn: today.turn, kcal: x.kcal)
    }
    func next() { var s = today; s.turn += 1; saved = s }

    /// Heute als gegessen eingetragener Vorschlag
    var eaten: FoodEntry? { today.eaten.flatMap { id in NutritionStore.shared.foods.first { $0.id == id } } }
    /// Ins Ernährungstagebuch eintragen oder wieder herausnehmen
    func toggleEaten(_ n: Tune.Snack) {
        var s = today
        if let old = eaten { NutritionStore.shared.remove(old); s.eaten = nil } else {
            let f = 100 / Double(n.grams)
            let e = FoodEntry(date: Date(), meal: .now(), name: n.title, grams: Double(n.grams), kcal100: Double(n.kcal) * f, protein100: Double(n.protein) * f, carbs100: Double(n.carbs) * f, fat100: Double(n.fat) * f, barcode: nil)
            NutritionStore.shared.add(e); s.eaten = e.id
        }
        saved = s
    }

    /// Zutaten auf die Einkaufsliste. Was dort schon offen steht, kommt nicht doppelt dazu. Liefert, wie viele neu sind.
    func shop(_ n: Tune.Snack) -> Int {
        let p = MealPlans.shared
        let own = p.shop.own.filter { !$0.done }.map { String($0.name.prefix(while: { $0 != "," })) }
        let planned = p.items.filter { !p.shop.checked.contains($0.id) }.map(\.name)
        let have = Set((own + planned).map { MealPlans.stem($0) })
        let new = n.items.filter { !have.contains(MealPlans.stem($0.name)) }
        for i in new { p.addOwn("\(i.name), \(MealPlans.amount(i.amount, i.unit))") }
        return new.count
    }

    #if targetEnvironment(simulator)
    /// Für Bilder: kurze Nacht und eine Stunde Laufen (Startwert -tune.demo YES)
    private static let demo = UserDefaults.standard.bool(forKey: "tune.demo")
    #endif
}
