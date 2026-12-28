import Foundation
import UserNotifications

/// Erinnerung an Medikamente mit den Knöpfen „Genommen“ und „In 30 Min. erinnern“.
/// `due` ist immer der geplante Zeitpunkt: Wer die Abend-Tablette erst nach Mitternacht abhakt, hakt damit den Vortag ab.
@MainActor
enum MedReminder {
    nonisolated static let prefix = "zeus.med."
    nonisolated static let laterPrefix = "zeus.medlater."
    nonisolated static let category = "zeus.med", taken = "zeus.med.taken", later = "zeus.med.later"
    static let snoozeMinutes = 30
    private static var center: UNUserNotificationCenter { .current() }

    nonisolated static func handles(_ id: String) -> Bool { id.hasPrefix(prefix) || id.hasPrefix(laterPrefix) }

    /// Beim Start: Knöpfe anmelden. Erinnerungen aus älteren Versionen haben noch keine und werden einmal neu geplant.
    static func start() {
        center.setNotificationCategories([SmartAlarm.buttons, UNNotificationCategory(identifier: category, actions: [
            UNNotificationAction(identifier: taken, title: "Genommen"),
            UNNotificationAction(identifier: later, title: "In \(snoozeMinutes) Min. erinnern"),
        ], intentIdentifiers: [])])
        guard !UserDefaults.standard.bool(forKey: "zeus.med.actions") else { return }
        UserDefaults.standard.set(true, forKey: "zeus.med.actions")
        Wellness.shared.meds.forEach(plan)
    }

    private static func content(_ m: Medication, _ mins: Int) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = "💊 \(m.name)"
        // Ohne Datum, denn diese Mitteilung wiederholt sich jeden Tag mit demselben Text
        var left = ""
        if let s = Wellness.shared.stock(m), s.low { left = m.stock == 0 ? "\nDie Packung ist leer." : "\nNoch \(MedStock.num(m.stock ?? 0)) Stück in der Packung." }
        c.body = (m.dose.isEmpty ? "Zeit für \(m.name)." : "Zeit für \(m.name): \(m.dose)") + left
        c.sound = .default
        c.categoryIdentifier = category
        c.userInfo = ["med": m.id.uuidString, "mins": mins]
        return c
    }

    /// Tägliche Erinnerungen neu planen
    static func plan(_ m: Medication) {
        center.removePendingNotificationRequests(withIdentifiers: (0..<12).map { "\(prefix)\(m.id).\($0)" })
        guard m.on else { return }
        for (i, mins) in m.minutes.prefix(12).enumerated() {
            center.add(UNNotificationRequest(identifier: "\(prefix)\(m.id).\(i)", content: content(m, mins),
                                             trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: mins / 60, minute: mins % 60), repeats: true)))
        }
    }

    /// Beim Zurückkehren in die App: Auf einem neuen iPhone sind die geplanten Mitteilungen nicht dabei. Fehlen welche, werden sie hier nachgeholt.
    static func check(ask: Bool = false) async {
        let want = Wellness.shared.meds.filter(\.on).reduce(0) { $0 + min(12, $1.minutes.count) }
        guard want > 0, !Screenshots.active else { return }
        if ask, !UserDefaults.standard.bool(forKey: "zeus.noprompt"), await center.notificationSettings().authorizationStatus == .notDetermined { _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge]) }
        let status = await center.notificationSettings().authorizationStatus
        guard status != .denied, status != .notDetermined else { return }
        if await center.pendingNotificationRequests().filter({ $0.identifier.hasPrefix(prefix) }).count != want { Wellness.shared.meds.forEach(plan) }
    }

    static func remove(_ m: Medication) {
        center.removePendingNotificationRequests(withIdentifiers: (0..<12).map { "\(prefix)\(m.id).\($0)" })
        m.minutes.forEach { clear(m, $0) }
    }

    /// Offene Mitteilung und verschobene Erinnerung wegnehmen
    static func clear(_ m: Medication, _ mins: Int) {
        let again = "\(laterPrefix)\(m.id).\(mins)"
        center.removePendingNotificationRequests(withIdentifiers: [again])
        center.removeDeliveredNotifications(withIdentifiers: [again] + (m.minutes.firstIndex(of: mins).map { ["\(prefix)\(m.id).\($0)"] } ?? []))
    }

    /// Mitteilung oder einer ihrer Knöpfe angetippt
    static func handle(_ r: UNNotificationResponse) async {
        let info = r.notification.request.content.userInfo
        guard r.actionIdentifier == taken || r.actionIdentifier == later else {
            if r.actionIdentifier == UNNotificationDefaultActionIdentifier { Router.shared.show(.medis) }
            return
        }
        guard let id = info["med"] as? String, let mins = info["mins"] as? Int, let m = Wellness.shared.meds.first(where: { $0.id.uuidString == id }) else { return }
        let due = (info["due"] as? Double).map { Date(timeIntervalSince1970: $0) } ?? r.notification.date
        if r.actionIdentifier == taken { Wellness.shared.setTaken(m, mins, true, due: due); return }
        let c = content(m, mins); c.userInfo["due"] = due.timeIntervalSince1970
        try? await center.add(UNNotificationRequest(identifier: "\(laterPrefix)\(m.id).\(mins)", content: c,
                                                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: Double(snoozeMinutes) * 60, repeats: false)))
    }
}
