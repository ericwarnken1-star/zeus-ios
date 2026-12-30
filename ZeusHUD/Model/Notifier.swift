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
    /// Ruhepuls außerhalb der Grenzen oder Puls 10 Minuten lang auffällig (ohne Training)
    @Published var restingWarn: Bool { didSet { save() } }
    @Published var restHigh: Int { didSet { save() } }
    @Published var restLow: Int { didSet { save() } }
    @Published var weeklyReport: Bool { didSet { save(); Task { @MainActor in WeekUi.shared.plan() } } }
    @Published var bedtime: Bool { didSet { save(); if !bedtime { cancel("bedtime") } } }

    /// Fluselo stupst an, höchstens einmal am Tag um `nudgeMinute` (Fitness/Nudge.swift)
    @Published var nudge: Bool { didSet { save(); Task { @MainActor in Nudges.shared.refresh(force: true) } } }
    @Published var nudgeMinute: Int { didSet { save(); Task { @MainActor in Nudges.shared.refresh(force: true) } } }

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
        restHigh = ud.object(forKey: "zeus.n.restHigh") as? Int ?? 100
        restLow = ud.object(forKey: "zeus.n.restLow") as? Int ?? 40
        weeklyReport = b("weeklyReport", true)
        bedtime = b("bedtime", false)
        nudge = b("nudge", true)
        nudgeMinute = ud.object(forKey: "zeus.n.nudgeMinute") as? Int ?? Nudge.time
    }

    private func save() {
        d.set(highHR, forKey: "zeus.n.highHR"); d.set(highHRLimit, forKey: "zeus.n.highHRLimit")
        d.set(lowBattery, forKey: "zeus.n.lowBattery"); d.set(sleepReport, forKey: "zeus.n.sleepReport")
        d.set(stepGoal, forKey: "zeus.n.stepGoal"); d.set(disconnect, forKey: "zeus.n.disconnect")
        d.set(healthDone, forKey: "zeus.n.healthDone"); d.set(restingWarn, forKey: "zeus.n.restingWarn"); d.set(weeklyReport, forKey: "zeus.n.weeklyReport")
        d.set(bedtime, forKey: "zeus.n.bedtime"); d.set(restHigh, forKey: "zeus.n.restHigh"); d.set(restLow, forKey: "zeus.n.restLow")
        d.set(nudge, forKey: "zeus.n.nudge"); d.set(nudgeMinute, forKey: "zeus.n.nudgeMinute")
    }

    func requestPermission() {
        #if targetEnvironment(simulator)
        if UserDefaults.standard.bool(forKey: "zeus.noprompt") { return }   // Prüf-Ablauf: die Abfrage verdeckt sonst das Bild
        #endif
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

    /// 30 Minuten vor der Schlafenszeit erinnern (`b` kommt aus `Recovery.today`)
    func scheduleBedtime(_ b: Date?) {
        guard bedtime, var b else { return }
        // Wer erst nach Mitternacht schlafen soll: Die Uhrzeit von heute früh ist schon vorbei, gemeint ist die kommende Nacht
        let cal = Calendar.current
        if b.addingTimeInterval(-30 * 60) <= Date(), cal.component(.hour, from: b) < 12 { b = cal.date(byAdding: .day, value: 1, to: b) ?? b }
        schedule("Bald Schlafenszeit 🌙", "Für volle Erholung heute um \(b.formatted(date: .omitted, time: .shortened)) ins Bett.", at: b.addingTimeInterval(-30 * 60), id: "bedtime")
    }

    /// Geplante Mitteilung zu einer Uhrzeit (ersetzt eine frühere mit derselben id). `image`: kleines Bild daneben, `info`: für das Antippen
    func schedule(_ title: String, _ body: String, at date: Date, id: String, image: URL? = nil, info: [String: String] = [:]) {
        guard date > Date() else { return }
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body; c.sound = .default
        c.userInfo = info
        if let image, let a = try? UNNotificationAttachment(identifier: "bild", url: image) { c.attachments = [a] }
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "zeus.plan.\(id)", content: c,
                                                                     trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
    }
    func cancel(_ id: String) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["zeus.plan.\(id)"]) }

    /// Eine schon gezeigte geplante Mitteilung wieder wegnehmen
    func clear(_ id: String) { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["zeus.plan.\(id)"]) }

    func test() { post("DigiFit", "Test: So sehen Mitteilungen der App aus. Sie erscheinen auch auf der Uhr.", id: "test") }
}

/// Mitteilungen auch zeigen, während die App offen ist.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent n: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound, .list])
    }

    /// „Blutdruck messen“ angetippt: gleich das Tagebuch öffnen. „Bald aufbrauchen“: den Vorrat. „Deine Woche ist da“: die Story. Fluselo: seine Seite oder die Ernährung. Medikamente: Seite öffnen, abhaken oder später erinnern
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let id = r.notification.request.identifier
        // Erst fertig melden, wenn das Abhaken gespeichert ist: iOS beendet die App sonst womöglich vorher
        if MedReminder.handles(id) { Task { @MainActor in await MedReminder.handle(r); done() }; return }
        if SmartAlarm.handles(id) { Task { @MainActor in SmartAlarm.shared.answered(r.actionIdentifier); done() }; return }
        if id.hasPrefix(BPReminder.prefix), r.actionIdentifier == UNNotificationDefaultActionIdentifier {
            Task { @MainActor in Router.shared.show(.blutdruck) }
        }
        if id.hasPrefix(Pantry.prefix), r.actionIdentifier == UNNotificationDefaultActionIdentifier {
            Task { @MainActor in Router.shared.show(.vorrat) }
        }
        if Nudges.handles(id), r.actionIdentifier == UNNotificationDefaultActionIdentifier {
            let food = r.notification.request.content.userInfo["seite"] as? String == "ernaehrung"
            Task { @MainActor in Router.shared.show(food ? .ernaehrung : .buddy) }
        }
        if r.actionIdentifier == UNNotificationDefaultActionIdentifier, id.hasPrefix("zeus.pr.") || id.hasPrefix("zeus.duel.") {
            let duel = id.hasPrefix("zeus.duel.")
            Task { @MainActor in Rec.shared.tab = duel ? 2 : 0; Router.shared.show(.rekorde) }
        }
        if WeekUi.handles(id), r.actionIdentifier == UNNotificationDefaultActionIdentifier {
            Task { @MainActor in WeekUi.shared.fromNote() }
        }
        done()
    }
}
