import Foundation
import UserNotifications

/// Mitteilungen der App auf dem iPhone. Ist die Uhr mit dem iPhone gekoppelt (Mitteilungen erlaubt),
/// zeigt sie diese Mitteilungen wie alle anderen iPhone-Mitteilungen auch auf dem Display an.
final class Notifier: ObservableObject {
    static let shared = Notifier()

    @Published var highHR: Bool { didSet { save() } }
    @Published var highHRLimit: Int { didSet { save() } }
    @Published var lowBattery: Bool { didSet { save() } }
    @Published var sleepReport: Bool { didSet { save() } }
    @Published var stepGoal: Bool { didSet { save() } }
    @Published var disconnect: Bool { didSet { save() } }
    @Published var healthDone: Bool { didSet { save() } }
    @Published var restingWarn: Bool { didSet { save() } }
    @Published var weeklyReport: Bool { didSet { save() } }

    private let d = UserDefaults.standard
    private var last: [String: Date] = [:]

    private init() {
        let ud = UserDefaults.standard
        func b(_ k: String, _ def: Bool) -> Bool { ud.object(forKey: "zeus.n.\(k)") as? Bool ?? def }
        highHR = b("highHR", true)
        highHRLimit = ud.object(forKey: "zeus.n.highHRLimit") as? Int ?? 130
        lowBattery = b("lowBattery", true)
        sleepReport = b("sleepReport", true)
        stepGoal = b("stepGoal", true)
        disconnect = b("disconnect", false)
        healthDone = b("healthDone", false)
        restingWarn = b("restingWarn", true)
        weeklyReport = b("weeklyReport", true)
    }

    private func save() {
        d.set(highHR, forKey: "zeus.n.highHR"); d.set(highHRLimit, forKey: "zeus.n.highHRLimit")
        d.set(lowBattery, forKey: "zeus.n.lowBattery"); d.set(sleepReport, forKey: "zeus.n.sleepReport")
        d.set(stepGoal, forKey: "zeus.n.stepGoal"); d.set(disconnect, forKey: "zeus.n.disconnect")
        d.set(healthDone, forKey: "zeus.n.healthDone"); d.set(restingWarn, forKey: "zeus.n.restingWarn"); d.set(weeklyReport, forKey: "zeus.n.weeklyReport")
    }

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Sendet eine Mitteilung. `id` + `minGap` verhindern, dass dieselbe Meldung zu oft kommt.
    func post(_ title: String, _ body: String, id: String, minGap: TimeInterval = 0) {
        if minGap > 0, let l = last[id], Date().timeIntervalSince(l) < minGap { return }
        last[id] = Date()
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body; c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "zeus.\(id).\(Int(Date().timeIntervalSince1970))", content: c, trigger: nil))
    }

    /// Einmal pro Tag (z. B. Schrittziel, Schlafbericht)
    func postOncePerDay(_ title: String, _ body: String, id: String) {
        let key = "zeus.n.day.\(id)"
        let today = Calendar.current.startOfDay(for: Date())
        if let l = d.object(forKey: key) as? Date, l >= today { return }
        d.set(Date(), forKey: key)
        post(title, body, id: id)
    }

    func test() { post("ZEUS HUD", "Test: So sehen Mitteilungen der App aus. Sie erscheinen auch auf der Uhr.", id: "test") }
}

/// Mitteilungen auch zeigen, während die App offen ist.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent n: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound, .list])
    }
}
