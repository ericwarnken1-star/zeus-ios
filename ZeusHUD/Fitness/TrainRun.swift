import AVFoundation
import UIKit

/// Laufendes geführtes Training aus dem KI-Plan, außerhalb der Oberfläche (Android: fitness/TrainRun.kt).
/// Gezählt wird nach der Uhr des iPhones, damit ein verspäteter Takt keine Sekunden verliert.
@MainActor
final class TrainRun: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    static let shared = TrainRun()
    @Published private(set) var session: TrainSession?
    @Published private(set) var steps: [TrainStep] = []
    @Published private(set) var key = ""
    @Published private(set) var index = 0
    @Published private(set) var left = 0
    @Published private(set) var running = false
    @Published private(set) var started = false
    @Published private(set) var finished = false
    /// Gewicht für den laufenden Satz, 0 = ohne
    @Published private(set) var kg = 0.0
    /// Geschaffte Runden bei AMRAP
    @Published var laps = 0
    /// Ins Logbuch eingetragene Sätze
    @Published private(set) var sets = 0
    /// Nur das Dehnen nach dem GPS-Training: zählt nicht als die Einheit selbst
    private(set) var extra = false
    /// Nach weniger als einer Minute beendet: nicht gespeichert, die Einheit bleibt offen
    private(set) var tooShort = false
    private(set) var kcal = 0.0

    private var plan: TrainPlan?
    private var week = 0
    private var leftSecs = 0.0
    private var last = Date()
    private var total = 0.0
    private var used: [String: Double] = [:]
    private var timer: Timer?
    private let voice = AVSpeechSynthesizer()
    private weak var w: WatchManager?
    /// Läuft schon ein freies Training, zählt dieses weiter und wird hier weder beendet noch verworfen
    private var own = false

    private override init() { super.init(); voice.delegate = self }

    /// `now` nur für die Tests
    func tick(_ now: Date = Date()) {
        guard running, steps.indices.contains(index) else { return }
        let dt = now.timeIntervalSince(last), x = steps[index]; last = now
        // Nach einer Unterbrechung (App war im Hintergrund) höchstens den laufenden Schritt beenden, nie mehrere überspringen
        let spent = x.secs > 0 ? min(dt, leftSecs) : min(dt, 120)
        burn(x, spent); total += spent
        guard x.secs > 0 else { return }
        leftSecs -= dt
        if leftSecs <= 0 {
            let over = dt < 2 ? -leftSecs : 0
            next(at: now)
            if running && steps[index].secs > 0 { leftSecs = max(1, leftSecs - over) }
            return
        }
        let l = Int(leftSecs.rounded(.up))
        if l != left { left = l; if l == 3 && x.secs >= 15 { say("Drei, zwei, eins") } }
    }

    private func burn(_ x: TrainStep, _ secs: Double) {
        let met: Double
        switch x.kind {
        case .rest: met = 1.8
        case .cardio: met = (session.map { Sports.by(TrainPlans.sport($0)).met } ?? 5) * (0.6 + 0.13 * Double(x.zone))
        case .work: met = Catalog.exercise(x.ex).met
        }
        kcal += met * 3.5 * Double(w?.workout.weight ?? 75) / 200 / 60 * secs
    }

    /// Beim Öffnen: läuft diese Einheit schon, geht es weiter, sonst neu vorbereiten
    func prepare(_ week: Int, _ day: Int, light: Bool, _ w: WatchManager) {
        guard let p = TrainPlans.shared.plan else { return }
        let k = TrainPlans.key(p, week, day)
        if key == k && (started || finished) { return }
        if started { stop(save: false) }
        let s = TrainRules.session(p, week, day)
        self.w = w; plan = p; self.week = week; key = k; session = s; extra = s?.gps ?? false
        steps = (s.map { TrainPlans.steps(p, $0, week, light: light) } ?? []).filter { !extra || $0.kind != .cardio }
        index = 0; running = false; finished = false; kcal = 0; sets = 0; laps = 0; total = 0; tooShort = false; used = [:]
        enter()
    }

    private func enter() {
        guard steps.indices.contains(index) else { return }
        let x = steps[index]
        leftSecs = Double(x.secs); left = x.secs
        kg = x.kg ? suggest(x) : 0
        if x.hint == "amrap" { laps = 0 }
    }

    private func suggest(_ x: TrainStep) -> Double {
        let before = used[x.ex], best = StrengthLog.shared.best(x.ex) ?? 0
        if x.hint == "drop", let b = before { return max(2.5, (b * 0.75 / 2.5).rounded() * 2.5) }
        if x.method != "pyramid", let b = before { return b }
        if best > 0 { return TrainRules.weight(best, x.reps) }
        return before.map { $0 > 0 ? $0 + 2.5 : 0 } ?? 0
    }

    func weigh(_ d: Int) { kg = min(500, max(0, kg + Double(d) * 2.5)) }

    func toggle(at now: Date = Date()) {
        guard !steps.isEmpty, let w else { return }
        if running {
            running = false; timer?.invalidate()
            if own && w.workout.running && !w.workout.paused { w.workout.togglePause() }
            return
        }
        if !started {
            started = true
            own = !w.workout.running
            if own {
                w.workout.sport = Sports.by(extra ? "flex" : session.map(TrainPlans.sport) ?? "strength")
                w.workout.begin(steps: w.steps, meters: w.meters)
            }
            announce()
        } else if own && w.workout.paused { w.workout.togglePause() }
        running = true; last = now
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in Task { @MainActor in TrainRun.shared.tick() } }
    }

    /// Weiter zum nächsten Schritt. Ein geschaffter Satz mit Gewicht kommt ins Logbuch.
    func next(skip: Bool = false, at now: Date = Date()) {
        guard steps.indices.contains(index) else { return }
        let x = steps[index]
        if !skip && started && x.kg {
            used[x.ex] = kg
            if kg > 0 { StrengthLog.shared.add(LiftSet(date: Date(), exercise: x.ex, kg: kg, reps: x.reps)); sets += 1 }
        }
        if index + 1 >= steps.count { if started { stop(save: true) }; return }
        index += 1; last = now; enter()
        if started { UIImpactFeedbackGenerator(style: .medium).impactOccurred(); announce() }
    }

    private func announce() {
        func name(_ y: TrainStep) -> String {
            if y.hint == "amrap" { return "So viele Runden wie möglich" }
            return y.kind == .work ? Catalog.exercise(y.ex).name + (y.side == 1 ? ", links" : y.side == 2 ? ", rechts" : "") : y.label
        }
        let x = steps[index], then = steps.dropFirst(index + 1).first { $0.kind != .rest }
        // Beim kurzen Wechsel nur die nächste Übung nennen, sonst überholt die Stimme das Training
        if x.kind == .rest { say(x.secs <= 5 ? then.map(name) ?? "" : "Pause, \(spokenTime(x.secs))." + (then.map { " Danach \(name($0))." } ?? "")); return }
        let amount = x.reps > 0 ? "\(x.reps) Wiederholungen" : spokenTime(x.secs)
        let named = index > 0 && steps[index - 1].kind == .rest && steps[index - 1].secs <= 5
        say(named ? amount : "\(name(x)), \(amount)")
    }

    private func say(_ t: String) {
        guard !t.isEmpty, !Screenshots.active else { return }
        let a = AVAudioSession.sharedInstance()
        try? a.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .mixWithOthers])
        try? a.setActive(true)
        let u = AVSpeechUtterance(string: t); u.voice = AVSpeechSynthesisVoice(language: "de-DE"); voice.speak(u)
    }
    /// Nach der Ansage Musik wieder laut
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        if !s.isSpeaking { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }

    func stop(save: Bool) {
        running = false; timer?.invalidate()
        guard started, let w else { return }
        started = false
        tooShort = save && total < 60
        finished = save
        guard save && !tooShort else { if own { w.workout.discard() }; return }
        say("Geschafft. Stark!")
        if own {
            w.workout.fallbackKcal = kcal
            // Strecke von der Uhr zählt nur, wo wirklich gegangen oder gelaufen wird
            w.workout.finish(steps: w.steps, meters: session?.sport == "treadmill" && !extra ? w.meters : nil, notify: false)
        }
        if let p = plan, let s = session, !extra { Plans.shared.complete(TrainPlans.planSession(p, s, week)) }
    }

    /// Fertig-Anzeige verlassen
    func close() { if !started { finished = false; key = ""; session = nil; steps = []; index = 0 } }

    #if targetEnvironment(simulator)
    /// Für die Bilder: gleich zu einem Schritt mit Gewicht springen
    func demo() { index = steps.firstIndex { $0.kg } ?? 0; enter(); kg = 40 }
    #endif
}
