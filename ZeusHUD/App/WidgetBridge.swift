import Foundation
import WidgetKit

/// Legt die wichtigsten Werte für die Widgets ab (App-Gruppe) und aktualisiert sie.
@MainActor
enum WidgetBridge {
    private static var lastPush = Date.distantPast

    static func push(_ w: WatchManager, force: Bool = false) {
        guard force || Date().timeIntervalSince(lastPush) > 300 else { return }
        lastPush = Date()
        let d = Recovery.today(w)
        let n = NutritionStore.shared
        DaySnapshot(bpm: w.bpm, steps: w.stepsToday, stepGoal: StepGoal.value, readiness: Pro.shared.isPro ? d.readiness : nil, sleepH: d.sleepHours,
                    kcal: n.totals(on: Date()).kcal, kcalGoal: TuneStore.shared.goals().kcal, water: n.waterMl(on: Date()), updated: Date()).save()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Nur Essen und Wasser neu ablegen, auch wenn die App gar nicht offen ist (Kurzbefehl)
    static func food() {
        let n = NutritionStore.shared
        var s = DaySnapshot.load().valid(at: Date())
        s.kcal = n.totals(on: Date()).kcal; s.kcalGoal = TuneStore.shared.goals().kcal; s.water = n.waterMl(on: Date()); s.updated = Date()
        s.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
