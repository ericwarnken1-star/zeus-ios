import Foundation
import WidgetKit

/// Legt die wichtigsten Werte für die Sperrbildschirm-Widgets ab (App-Gruppe) und aktualisiert sie.
@MainActor
enum WidgetBridge {
    private static var lastPush = Date.distantPast
    private struct Snapshot: Codable {
        var bpm: Int?; var steps: Int?; var stepGoal: Int = 10_000; var readiness: Int?; var sleepH: Double?
        var kcal: Double?; var kcalGoal: Double?; var water: Double?; var updated: Date = Date()
    }

    static func push(_ w: WatchManager, force: Bool = false) {
        guard force || Date().timeIntervalSince(lastPush) > 300 else { return }
        guard let ud = UserDefaults(suiteName: "group.de.zeushud.app") else { return }
        lastPush = Date()
        let d = Recovery.compute(history: w.history, live: w.live, liveHR: w.liveHR, age: w.workout.age, hrv: (today: nil, base: nil), healthResting: [:])
        let n = NutritionStore.shared
        let s = Snapshot(bpm: w.bpm, steps: w.steps, stepGoal: StepGoal.value, readiness: Pro.shared.isPro ? d.readiness : nil, sleepH: d.sleepHours,
                         kcal: n.totals(on: Date()).kcal, kcalGoal: n.goals.kcal, water: n.waterMl(on: Date()))
        if let data = try? JSONEncoder().encode(s) { ud.set(data, forKey: "widget.snapshot") }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
