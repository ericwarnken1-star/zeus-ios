import SwiftUI
import UserNotifications

/// Merkt Fluselos Anstupser für heute vor. Die Regeln stehen in Nudge.swift, alles passiert auf dem iPhone.
@MainActor
final class Nudges: ObservableObject {
    static let shared = Nudges()
    private static let id = "nudge", key = "zeus.n.nudgePlan"
    private let d = UserDefaults.standard
    private weak var watch: WatchManager?
    private var looked = Date.distantPast
    private var plan: NudgePlan

    private init() { plan = d.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(NudgePlan.self, from: $0) } ?? NudgePlan() }

    /// Neue Werte. Ohne `force` höchstens einmal pro Minute, denn Schritte kommen beim Gehen ständig.
    func refresh(_ w: WatchManager? = nil, force: Bool = false) {
        if let w { watch = w }
        guard let w = watch, !Screenshots.active else { return }
        let now = Date(), n = Notifier.shared
        // Ziel gerade geschafft: gleich streichen
        let moving = plan.next.map { $0.text.kind != .wasser && $0.text.kind != .schlaf } ?? false
        guard force || now.timeIntervalSince(looked) >= 60 || now < looked || (moving && (w.stepsToday ?? 0) >= StepGoal.value) else { return }
        looked = now
        let old = plan
        guard n.nudge, !w.demo else {
            plan.next = nil; save(old); n.cancel(Self.id)
            return
        }
        let base = day(w, now)
        plan.update(now: now, minute: n.nudgeMinute) { at in
            var x = base.day
            x.age = base.at.map { max(0, Int(at.timeIntervalSince($0) / 60)) }
            return x
        }
        clean(base.day, now)
        guard plan != old else { return }
        save(old)
        guard plan.next != old.next else { return }
        if let p = plan.next {
            n.schedule(p.text.title, p.text.body, at: p.at, id: Self.id, image: picture(p.text.kind, base.day), info: ["seite": p.text.kind == .wasser ? "ernaehrung" : "buddy"])
        } else { n.cancel(Self.id) }
    }

    private func save(_ old: NudgePlan) { if plan != old, let x = try? JSONEncoder().encode(plan) { d.set(x, forKey: Self.key) } }

    /// Ziel geschafft oder neuer Tag: Der Anstupser von vorhin verschwindet aus der Mitteilungszentrale
    private func clean(_ x: NudgeDay, _ now: Date) {
        guard let last = plan.sent.max(by: { $0.value < $1.value }), let k = NudgeKind(rawValue: last.key) else { return }
        let done = k == .wasser ? x.water >= x.waterGoal : k != .schlaf && (x.steps ?? 0) >= x.goal
        if done || !Calendar.current.isDate(last.value, inSameDayAs: now) { Notifier.shared.clear(Self.id) }
    }

    /// Fluselos Wissen von jetzt und der Zeitpunkt, von dem der Schrittstand stammt
    private func day(_ w: WatchManager, _ now: Date) -> (day: NudgeDay, at: Date?) {
        let cal = Calendar.current, scores = Recovery.today(w), f = FluseloBuddy.shared.day(w, scores), food = NutritionStore.shared
        // Der jüngste Beleg für den Schrittstand: letzte Meldung der Uhr oder das Ende des letzten Blocks im Verlauf
        let block = w.history.steps.last.map { $0.t.addingTimeInterval($0.seconds) }
        let at = [w.stepsAt, block].compactMap { $0 }.filter { cal.isDate($0, inSameDayAs: now) }.max()
        // Eingetragenes Krafttraining hat keine Dauer, zählt hier aber als Training
        let train = f.trainMin == 0 && Badges.shared.has(.workout, on: now) ? 30 : f.trainMin
        return (NudgeDay(minute: f.minute, steps: w.stepsToday, age: nil, goal: f.stepGoal, train: train, streak: Badges.shared.streak(.steps), water: food.waterMl(on: now), waterGoal: food.goals.waterMl,
                         sleep: scores.sleepHours, week: f.week, training: f.training, bedtime: Notifier.shared.bedtime, day: cal.ordinality(of: .day, in: .year, for: now) ?? 1), at)
    }

    /// Fluselo als kleines Bild in der Mitteilung. Klappt es nicht, kommt sie ohne Bild.
    private func picture(_ k: NudgeKind, _ x: NudgeDay) -> URL? {
        let full = FluseloRules.move(x.steps ?? 0, x.goal, x.train)
        let r = ImageRenderer(content: FluseloFigure(pose: k.pose, full: full, worn: FluseloBuddy.shared.worn, still: true).frame(width: 240, height: 256))
        r.scale = 1
        guard let png = r.uiImage?.pngData() else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("fluselo-\(UUID().uuidString).png")
        return (try? png.write(to: url)) == nil ? nil : url
    }

    nonisolated static func handles(_ id: String) -> Bool { id == "zeus.plan.nudge" }
}

/// Fluselo darf Mitteilungen schicken, dazu die Uhrzeit. Steht in den Einstellungen und auf seiner Seite.
struct NudgeSwitch: View {
    @ObservedObject private var notes = Notifier.shared
    @Environment(\.palette) private var pal
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $notes.nudge) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fluselo stupst dich an").font(HUDFont.body(17)).foregroundColor(Palette.text)
                    Text("Höchstens einmal am Tag und nur, wenn es passt, zum Beispiel wenn abends noch 1.000 Schritte fehlen.").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                .multilineTextAlignment(.leading)
            }
            .tint(pal.accent)
            if notes.nudge {
                Stepper(value: $notes.nudgeMinute, in: Nudge.first...Nudge.last, step: 30) {
                    Text("Ungefähr um \(notes.nudgeMinute / 60):\(String(format: "%02d", notes.nudgeMinute % 60)) Uhr").font(HUDFont.body(16)).foregroundColor(Palette.text)
                }
            }
        }
    }
}
