import AppIntents
import Foundation

/// Siri und Kurzbefehle: „Hey Siri, Wasser in DigiFit“, „Tagesform in DigiFit“ …
struct AddWaterIntent: AppIntent {
    static var title: LocalizedStringResource = "Wasser eintragen"
    static var description = IntentDescription("Trägt getrunkenes Wasser ein und speichert es in der Health-App.")
    @Parameter(title: "Milliliter", default: 250) var ml: Int

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let ml = min(3000, max(1, ml))
        NutritionStore.shared.addWater(Double(ml))
        WidgetBridge.food()
        let total = Int(NutritionStore.shared.waterMl(on: Date()))
        return .result(dialog: "\(ml) ml eingetragen. Heute bisher \(total) ml.")
    }
}

struct ReadinessIntent: AppIntent {
    static var title: LocalizedStringResource = "Tagesform abfragen"
    static var description = IntentDescription("Sagt dir deine Tagesform, Belastung und deinen Schlaf-Score.")

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        guard Pro.shared.isPro else { return .result(dialog: "Die Tagesform gehört zu DigiFit Pro. Öffne DigiFit, um Pro anzusehen.") }
        let h = Storage.load("history.json", as: HistoryData.self) ?? HistoryData()
        let l = Storage.load("live.json", as: LiveLog.self) ?? LiveLog()
        let age = UserDefaults.standard.object(forKey: "zeus.age") as? Int ?? 30
        await RecoveryHealth.shared.load()
        let health = RecoveryHealth.shared
        let d = Recovery.compute(history: h, live: l, liveHR: [], age: age, hrv: health.hrv, healthResting: health.resting)
        guard let r = d.readiness else { return .result(dialog: "Für die Tagesform fehlen noch Daten. Trag die Uhr eine Nacht und hol den Verlauf.") }
        let sleep = d.sleepScore.map { " Schlaf-Score \($0)." } ?? ""
        return .result(dialog: "Tagesform \(r) von 100. \(d.readinessText)\(sleep)")
    }
}

struct StartFastIntent: AppIntent {
    static var title: LocalizedStringResource = "Fasten starten"
    static var description = IntentDescription("Startet den Fasten-Timer mit deinem gewählten Plan.")

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let f = Fasting.shared
        if f.start != nil { return .result(dialog: "Du fastest schon. \(f.phase).") }
        f.begin()
        return .result(dialog: "Fasten gestartet: \(f.hours) Stunden. Ich sag dir Bescheid, wenn es geschafft ist.")
    }
}

/// Öffnet die Seite und hört gleich zu; eingetragen wird erst nach dem Prüfen
struct FoodVoiceIntent: AppIntent {
    static var title: LocalizedStringResource = "Essen ansagen"
    static var description = IntentDescription("Öffnet DigiFit und hört zu, was du gegessen hast.")
    static var openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        Router.shared.show(.essenSprache)
        return .result()
    }
}

struct ZeusShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddWaterIntent(), phrases: ["Wasser in \(.applicationName)", "Trinken in \(.applicationName) eintragen"])
        AppShortcut(intent: FoodVoiceIntent(), phrases: ["Essen ansagen in \(.applicationName)", "Essen in \(.applicationName) eintragen"])
        AppShortcut(intent: ReadinessIntent(), phrases: ["Tagesform in \(.applicationName)", "Wie fit bin ich in \(.applicationName)"])
        AppShortcut(intent: StartFastIntent(), phrases: ["Fasten starten in \(.applicationName)"])
    }
}
