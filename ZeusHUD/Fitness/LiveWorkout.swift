import SwiftUI
import ActivityKit

/// Zeigt laufende Trainings auf dem Sperrbildschirm. Alles bleibt auf dem iPhone, es geht nichts über einen Server.
/// Nur vom Hauptthread aufrufen.
final class LiveWorkout {
    static let gps = LiveWorkout(gps: true), free = LiveWorkout(gps: false)
    static let key = "run.lockscreen"
    static var enabled: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    private let isGPS: Bool
    private var id: String?
    private var timerStart = Date()
    private var last = Date.distantPast
    private var shown: State?   // zuletzt geschickter Stand
    private var chain: Task<Void, Never>?   // hält die Reihenfolge der Aktualisierungen ein
    private init(gps: Bool) { isGPS = gps }

    typealias State = WorkoutAttributes.ContentState

    func start(_ sport: Sport, meters: Double?) {
        guard #available(iOS 16.2, *), Self.enabled, !Screenshots.active, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        timerStart = Date(); last = Date(); shown = nil
        let a = WorkoutAttributes(sport: sport.name, icon: sport.icon, gps: isGPS)
        do {
            id = try Activity.request(attributes: a, content: content(State(timerStart: timerStart, elapsed: 0, meters: meters))).id
        } catch {
            id = nil
            NSLog("DigiFit Sperrbildschirm: Anzeige nicht gestartet: %@", "\(error)")
        }
    }

    private static var interval: TimeInterval {
        #if targetEnvironment(simulator)
        // Prüf-Ablauf: auf langsamen Test-Macs bricht jede Aktualisierung das Zeichnen der vorigen ab
        let t = UserDefaults.standard.double(forKey: "lockscreen.interval"); if t > 0 { return t }
        #endif
        return 5
    }

    /// Höchstens alle 5 Sekunden und nur bei sichtbaren Änderungen, bei Pause und Weiter sofort.
    /// Spätestens nach einer Minute trotzdem, sonst gilt die Anzeige als veraltet.
    func update(elapsed: TimeInterval, paused: Bool, bpm: Int?, meters: Double?, speed: String?, kcal: Double, now force: Bool = false) {
        guard #available(iOS 16.2, *), let id else { return }
        let gap = Date().timeIntervalSince(last)
        guard force || gap >= Self.interval else { return }
        let s = state(elapsed, paused, bpm, meters, speed, kcal)
        var visible = s
        visible.elapsed = 0   // die Uhr zählt iOS selbst
        guard force || gap >= 60 || visible != shown else { return }
        last = Date(); shown = visible
        push { await Self.find(id)?.update(self.content(s)) }
    }

    /// `saved`: Ergebnis noch zehn Minuten zeigen, sonst sofort weg
    func end(saved: Bool, elapsed: TimeInterval = 0, meters: Double? = nil, speed: String? = nil, avg: Int? = nil, kcal: Double = 0) {
        guard #available(iOS 16.2, *), let id else { return }
        self.id = nil
        var s = state(elapsed, false, avg, meters, speed, kcal)
        s.finished = true
        let c = ActivityContent(state: s, staleDate: nil)
        push { await Self.find(id)?.end(c, dismissalPolicy: saved ? .after(Date().addingTimeInterval(600)) : .immediate) }
    }

    /// Nach einem Abbruch der App: alte Anzeigen entfernen
    static func clearOld() {
        guard #available(iOS 16.2, *) else { return }
        let keep = [gps.id, free.id].compactMap { $0 }
        let old = Activity<WorkoutAttributes>.activities.filter { !keep.contains($0.id) }
        Task { for a in old { await a.end(nil, dismissalPolicy: .immediate) } }
    }

    #if targetEnvironment(simulator)
    /// Für den Prüf-Ablauf: steht im Geräteprotokoll
    static func logState() {
        guard #available(iOS 16.2, *) else { return }
        NSLog("DigiFit Sperrbildschirm: erlaubt %d, aktiv %d", ActivityAuthorizationInfo().areActivitiesEnabled ? 1 : 0, Activity<WorkoutAttributes>.activities.count)
    }
    #endif

    private func state(_ elapsed: TimeInterval, _ paused: Bool, _ bpm: Int?, _ meters: Double?, _ speed: String?, _ kcal: Double) -> State {
        // Kleine Abweichungen nicht übernehmen, sonst springt die Uhr
        let t = Date().addingTimeInterval(-elapsed)
        if abs(t.timeIntervalSince(timerStart)) > 1 { timerStart = t }
        let age = UserDefaults.standard.object(forKey: "zeus.age") as? Int ?? 30
        let p = Double(bpm ?? 0) / Double(max(1, 220 - age))
        let z = bpm == nil ? 0 : p < 0.6 ? 1 : p < 0.7 ? 2 : p < 0.8 ? 3 : p < 0.9 ? 4 : 5
        return State(timerStart: timerStart, elapsed: elapsed, paused: paused, bpm: bpm, zone: z,
                     meters: meters.map { ($0 / 10).rounded(.down) * 10 }, speed: speed, kcal: Int(kcal))
    }

    @available(iOS 16.2, *)
    private func content(_ s: State) -> ActivityContent<State> {
        // In der Pause schickt die App nichts, dort veraltet die Anzeige nicht
        ActivityContent(state: s, staleDate: s.paused ? nil : Date().addingTimeInterval(120))
    }
    @available(iOS 16.2, *)
    private static func find(_ id: String) -> Activity<WorkoutAttributes>? { Activity<WorkoutAttributes>.activities.first { $0.id == id } }

    private func push(_ job: @escaping () async -> Void) {
        let before = chain
        chain = Task { await before?.value; await job() }
    }
}

struct LockscreenToggle: View {
    @AppStorage(LiveWorkout.key) private var on = true
    @Environment(\.palette) var pal
    var body: some View {
        if #available(iOS 16.2, *) {
            Toggle(isOn: $on) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Auf dem Sperrbildschirm zeigen").font(HUDFont.body(15))
                    Text("Zeit, Puls und Strecke, ohne das iPhone zu entsperren.").font(HUDFont.body(12)).foregroundColor(Palette.dim)
                }
            }.tint(pal.accent)
        }
    }
}

/// Nur für Bildschirmfotos: die Anzeige in allen Zuständen
struct LockscreenPreview: View {
    private func s(_ e: TimeInterval, _ bpm: Int?, _ z: Int, _ m: Double?, _ sp: String?, _ k: Int, paused: Bool = false, finished: Bool = false) -> LiveWorkout.State {
        .init(timerStart: Date().addingTimeInterval(-e), elapsed: e, paused: paused, finished: finished, bpm: bpm, zone: z, meters: m, speed: sp, kcal: k)
    }
    var body: some View {
        let run = WorkoutAttributes(sport: "Laufen", icon: "🏃", gps: true), gym = WorkoutAttributes(sport: "Krafttraining", icon: "🏋️", gps: false)
        VStack(spacing: 12) {
            card(run, s(1694, 148, 3, 5230, "5:24 /km", 310))
            card(gym, s(2410, 121, 2, nil, nil, 268, paused: true))
            card(run, s(8112, 171, 5, 21097, "6:24 /km", 1610))
            card(run, s(1694, 148, 3, 5230, "5:24 /km", 310), stale: true)
            card(run, s(1810, 142, 3, 5580, "5:24 /km", 331, finished: true))
        }
        .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [.blue, .purple], startPoint: .top, endPoint: .bottom))
    }
    private func card(_ a: WorkoutAttributes, _ s: LiveWorkout.State, stale: Bool = false) -> some View {
        WorkoutLockView(a: a, s: s, stale: stale).background(Color.black.opacity(0.55)).clipShape(RoundedRectangle(cornerRadius: 24))
    }
}
