import SwiftUI
import AudioToolbox
import UserNotifications

/// Pausen-Uhr fürs Krafttraining: läuft nach einem gespeicherten Satz von selbst und auch dann weiter, wenn man die Seite wechselt.
/// Ist das iPhone gesperrt oder eine andere App offen, meldet sich am Ende eine Mitteilung (die auch auf der Uhr ankommt).
@MainActor
final class RestTimer: ObservableObject {
    static let shared = RestTimer()
    /// Sekunden und Beschriftung, 0 = keine Pause
    static let choices = [(0, "Aus"), (60, "1 min"), (90, "1:30"), (120, "2 min"), (180, "3 min")]
    private static let key = "run.restSecs"

    @Published var secs = UserDefaults.standard.object(forKey: RestTimer.key) as? Int ?? 90 { didSet { UserDefaults.standard.set(secs, forKey: RestTimer.key) } }
    /// Restliche Sekunden, 0 = läuft nicht
    @Published private(set) var left = 0
    private(set) var total = 0
    private var end = Date()
    private var timer: Timer?

    private init() {
        let c = NotificationCenter.default
        c.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.remind() } }
        c.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                Notifier.shared.cancel("pause")
                self?.tick()
            }
        }
    }

    func start() {
        guard secs > 0 else { return }
        total = secs; end = Date().addingTimeInterval(Double(secs))
        run()
    }
    func add(_ s: Int) {
        guard left > 0 else { return }
        end = end.addingTimeInterval(Double(s))
        total = max(total, Int(end.timeIntervalSinceNow.rounded(.up)))
        run()
    }
    func stop() {
        timer?.invalidate(); timer = nil
        left = 0
        Notifier.shared.cancel("pause")
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func run() {
        timer?.invalidate()
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
        RunLoop.main.add(t, forMode: .common)   // läuft auch beim Blättern weiter
        timer = t
        UIApplication.shared.isIdleTimerDisabled = true   // sonst geht in der Pause der Bildschirm aus
        tick()
    }
    private func tick() {
        guard timer != nil else { return }
        let n = max(0, Int(end.timeIntervalSinceNow.rounded(.up)))
        if n != left { left = n }
        guard n == 0 else { return }
        stop()
        // Im Hintergrund ist die Mitteilung schon unterwegs
        guard UIApplication.shared.applicationState == .active else { return }
        Haptic.success()
        AudioServicesPlayAlertSound(SystemSoundID(1007))
    }
    private func remind() {
        let s = end.timeIntervalSinceNow
        guard left > 0, s > 1 else { return }
        let c = UNMutableNotificationContent()
        c.title = "Pause vorbei"; c.body = "Weiter mit dem nächsten Satz."; c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "zeus.plan.pause", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: s, repeats: false)))
    }
}

/// Läuft gerade eine Pause, steht sie oben auf der Seite
struct RestCard: View {
    @ObservedObject private var rest = RestTimer.shared
    @Environment(\.palette) private var pal
    var body: some View {
        if rest.left > 0 {
            Panel {
                VStack(spacing: 10) {
                    HStack {
                        Label2(text: "Pause")
                        Spacer()
                        Text(durationText(rest.left)).font(HUDFont.display(28, black: true)).monospacedDigit().foregroundColor(pal.accent)
                    }
                    .accessibilityElement(children: .combine)
                    ValueBar(fraction: Double(rest.left) / Double(max(1, rest.total)), color: pal.accent, height: 6)
                    HStack(spacing: 10) {
                        Button("− 15 s") { rest.add(-15) }.buttonStyle(HUDButtonStyle()).frame(width: 92).accessibilityLabel("15 Sekunden kürzer")
                        Button("+ 15 s") { rest.add(15) }.buttonStyle(HUDButtonStyle()).frame(width: 92).accessibilityLabel("15 Sekunden länger")
                        Button("Überspringen") { rest.stop() }.buttonStyle(HUDButtonStyle()).lineLimit(1)
                    }
                }
            }
        }
    }
}

/// Wie lang die Pause nach jedem Satz ist
struct RestSetup: View {
    @ObservedObject private var rest = RestTimer.shared
    var body: some View {
        SectionTitle(text: "Pausen-Uhr")
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Pause nach jedem Satz")
                Segmented(options: RestTimer.choices, selection: $rest.secs)
                Text("Nach „Satz speichern“ läuft die Pause von selbst. Am Ende vibriert das iPhone, bei gesperrtem Bildschirm kommt eine Mitteilung.").font(HUDFont.body(14)).foregroundColor(Palette.dim)
            }
        }
    }
}
