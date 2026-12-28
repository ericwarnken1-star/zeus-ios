import Foundation
import UserNotifications
import UIKit

/// Smart-Wecker auf dem iPhone: gibt `WakeCore` den Takt und führt aus, was er sagt. Alles bleibt auf iPhone und Uhr.
/// Zur Weckzeit klingeln auch Mitteilungen, die iOS selbst zustellt, falls die App bis dahin beendet wurde.
final class SmartAlarm: ObservableObject {
    static let shared = SmartAlarm()
    private static let prefix = "zeus.wake.", action = "zeus.wake.awake"
    /// Knopf unter der Mitteilung. Angemeldet wird er zusammen mit denen der Medikamente.
    static var buttons: UNNotificationCategory {
        UNNotificationCategory(identifier: "zeus.wake", actions: [UNNotificationAction(identifier: action, title: "Ich bin wach")], intentIdentifiers: [], options: .customDismissAction)
    }
    static func handles(_ id: String) -> Bool { id.hasPrefix(prefix) }

    @Published private(set) var plan = WakePlan()
    @Published private(set) var ringing: SmartWake.Reason?
    /// Die Uhr hat schon ihre höchste Zahl an Weckern, die Sicherung passt nicht mehr dazu
    @Published private(set) var watchFull = false
    @Published private(set) var faceNames: [String: String] = [:]

    private let core = WakeCore()
    private weak var watch: WatchManager?
    private var timer: Timer?
    private var lastTick = Date.distantPast
    private var planned: Date?
    private var center: UNUserNotificationCenter { .current() }
    private static let step = 20.0

    func start(_ w: WatchManager) {
        watch = w
        faceNames = UserDefaults.standard.dictionary(forKey: "clock.faces") as? [String: String] ?? [:]
        core.sleep = { [weak w] in Array((w?.history.sleep ?? []).suffix(40)) }
        core.save = { [weak self] in self?.store($0) }
        core.ring = { [weak self] in self?.ring($0) }
        core.buzz = { [weak self] in self?.buzz($0) }
        core.observe = { [weak w] in w?.observe($0) }
        core.fetchSleep = { [weak w] in w?.syncSleep() }
        core.backup = { [weak self] in self?.backup($0) }
        guard !Screenshots.active else { return }
        if let d = UserDefaults.standard.data(forKey: "clock.plan"), let p = try? JSONDecoder().decode(WakePlan.self, from: d) { core.load(p); plan = p }
        schedule()
        run()
    }

    private func store(_ p: WakePlan) {
        plan = p
        if let d = try? JSONEncoder().encode(p) { UserDefaults.standard.set(d, forKey: "clock.plan") }
        schedule()
    }

    func edit(_ change: (inout WakePlan) -> Void) {
        var p = plan
        change(&p)
        if watch?.demo != false { plan = p; return }
        core.edit(p, now: Date())
        run()
    }

    func awake() { core.awake(Date()); if ringing != nil { ring(nil) } }

    private func run() {
        timer?.invalidate()
        guard core.plan.on else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.step, repeats: true) { [weak self] _ in self?.tick() }
    }

    private func tick() {
        guard watch?.demo == false else { return }
        lastTick = Date()
        core.tick(lastTick)
        if !core.plan.on, core.ringing == nil { timer?.invalidate() }
    }

    /// Im Hintergrund hält iOS die App an. Jeder Wert der Uhr weckt sie kurz auf, deshalb wird auch hier geprüft.
    private func poke() { if core.plan.on || core.ringing != nil, Date().timeIntervalSince(lastTick) >= Self.step { tick() } }
    func bpm(_ v: Int) { core.bpm(Date(), Double(v)); poke() }
    func steps(_ v: Int) { core.steps(Date(), Double(v)); poke() }

    /// Uhr angemeldet: Messung wieder anstellen und die Sicherung prüfen, sobald die Wecker der Uhr gelesen sind
    func ready() {
        guard core.plan.on || core.plan.backup >= 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.core.resume(); self?.tick() }
    }

    private func backup(_ want: Int) {
        if want < 0, core.plan.backup < 0 { if watchFull { watchFull = false }; return }
        guard let b = watch?.wakeBackup(own: core.plan.backup, want: want) else { return }
        core.owns(b.own)
        if watchFull != b.full { watchFull = b.full }
    }

    // MARK: Klingeln
    private func ring(_ r: SmartWake.Reason?) {
        ringing = r
        Task { @MainActor in
            TopPresenter.close(tag: "alarm")
            if let r { TopPresenter.present(WakeView(reason: r), blocking: true, tag: "alarm") }
        }
        if r == nil { center.removeDeliveredNotifications(withIdentifiers: ids) }
    }

    /// Die Uhr vibriert, dazu kommt jedes Mal eine Mitteilung mit Ton. Zur vollen Zeit stellt iOS die geplanten selbst zu.
    private func buzz(_ on: Bool) {
        watch?.buzz(on)
        guard on, let r = core.ringing, r != .end else { return }
        center.add(UNNotificationRequest(identifier: Self.prefix + "jetzt", content: note(r.text), trigger: nil))
    }

    private func note(_ text: String) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = "Guten Morgen ☀️"; c.body = text; c.categoryIdentifier = "zeus.wake"
        c.sound = UNNotificationSound(named: UNNotificationSoundName("wecker.wav")); c.interruptionLevel = .timeSensitive
        return c
    }

    private var ids: [String] { (0..<5).map { "\(Self.prefix)\($0)" } + [Self.prefix + "jetzt"] }

    /// Fünf Mitteilungen im Abstand von einer Minute ab der Weckzeit. „Ich bin wach“ nimmt die übrigen weg.
    private func schedule() {
        let now = Date(), end = SmartWake.end(core.plan, now: now)
        guard end != planned else { return }
        planned = end
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard let end else { return }
        for i in 0..<5 {
            let t = end.addingTimeInterval(Double(i) * 60)
            guard t > now else { continue }
            let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: t)
            center.add(UNNotificationRequest(identifier: "\(Self.prefix)\(i)", content: note(SmartWake.Reason.end.text), trigger: UNCalendarNotificationTrigger(dateMatching: c, repeats: false)))
        }
    }

    /// Mitteilung beantwortet: Antippen, Wegwischen und der Knopf heißen alle „wach“
    func answered(_ id: String) {
        // Hat iOS die App erst dafür gestartet, weiß sie noch nichts vom Klingeln
        if core.ringing == nil, let end = SmartWake.end(core.plan, now: Date()), end <= Date() { core.tick(Date()) }
        awake()
    }

    // MARK: Namen der Zifferblätter
    func nameFace(_ key: String, _ name: String) {
        let n = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
        faceNames[key] = n.isEmpty ? nil : n
        UserDefaults.standard.set(faceNames, forKey: "clock.faces")
    }

    /// Nur für Bildschirmfotos
    func demo() { plan = WakePlan(on: true, minute: 420, days: 31, window: 30) }
}
