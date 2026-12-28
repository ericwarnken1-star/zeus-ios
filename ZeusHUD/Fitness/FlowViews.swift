import SwiftUI

// Kürzere Abläufe: Krafttraining wiederholen, Eingekauftes in den Vorrat, GPS-Start mit Countdown, Neues aus Apple Health.
// Regeln in FlowRules.swift. Gegenstücke: Android ui/Flows.kt und health/AutoImport.kt, Web js/ablauf.js

// MARK: - Letztes Krafttraining wiederholen

/// Läuft Übung für Übung durch das letzte Krafttraining und zeichnet dabei Puls und Zeit auf
@MainActor
final class LiftFlow: ObservableObject {
    static let shared = LiftFlow()

    struct State {
        let plan: [FlowRules.Item]
        /// Ab wann Sätze mitzählen
        var since: Date
        let begun: Date
        var skip: [String] = []
        /// Beginn des Trainings, das hier gestartet wurde
        var own: Date?
    }
    struct Result { let text: String; /** Kennung des gespeicherten Trainings */ let id: String?; let short: Bool }

    @Published private(set) var state: State?
    @Published private(set) var result: Result?

    private static func day(_ d: Date) -> Int { Int(Calendar.current.startOfDay(for: d).timeIntervalSince1970) }

    /// Was sich wiederholen lässt. Übungen, die es nicht mehr gibt, fallen weg.
    static func last(_ sets: [LiftSet]) -> (plan: [FlowRules.Item], date: Date)? {
        let l = sets.filter { Catalog.exercise($0.exercise).id == $0.exercise }.sorted { $0.date < $1.date }, today = Calendar.current.startOfDay(for: Date())
        let plan = FlowRules.plan(l.map { .init(exercise: $0.exercise, day: day($0.date), set: $0.work) }, today: day(today))
        guard !plan.isEmpty, let d = l.last(where: { $0.date < today })?.date else { return nil }
        return (plan, d)
    }

    static func sets(_ s: State, _ all: [LiftSet]) -> [LiftSet] { all.filter { $0.date >= s.since } }
    static func done(_ s: State, _ all: [LiftSet]) -> [String: Int] { Dictionary(grouping: sets(s, all), by: \.exercise).mapValues(\.count) }
    static func step(_ s: State, _ all: [LiftSet]) -> FlowRules.Step? { FlowRules.step(s.plan, done(s, all), skip: s.skip) }
    private var log: [LiftSet] { StrengthLog.shared.sets }

    /// false, wenn schon ein geführtes Training läuft
    func start(_ w: WatchManager) -> Bool {
        if state != nil { return true }
        if TrainRun.shared.started { Router.shared.flash("Es läuft schon ein Training. Beende es zuerst."); return false }
        guard let p = Self.last(log) else { return false }
        let now = Date()
        // Heute schon angefangen? Dann geht es dort weiter.
        var s = State(plan: p.plan, since: Calendar.current.startOfDay(for: now), begun: now)
        if Self.step(s, log) == nil { s.since = now }
        if !w.workout.running && !RunSession.shared.running {
            w.workout.sport = Sports.by("strength")
            w.workout.begin(steps: w.steps, meters: w.meters)
            s.own = w.workout.start
        }
        result = nil; state = s
        return true
    }

    func save(_ exercise: String, _ x: LiftRules.Work, _ w: WatchManager) {
        guard let s = state else { return }
        let set = LiftSet(date: Date(), exercise: exercise, kg: x.kg, reps: x.reps)
        Haptic.success()
        StrengthLog.shared.add(set)
        if Self.step(s, log) == nil { finish(w); return }
        RestTimer.shared.start()
        Router.shared.flash("Satz gespeichert") { StrengthLog.shared.remove(set) }
    }

    func skip(_ exercise: String, _ w: WatchManager) {
        guard var s = state else { return }
        s.skip.append(exercise); state = s
        RestTimer.shared.stop()
        if Self.step(s, log) == nil { finish(w) }
    }

    /// Beendet auch das Training, aber nur das selbst gestartete
    func finish(_ w: WatchManager) {
        guard let s = state else { return }
        let l = Self.sets(s, log).filter { $0.date >= s.begun }, mine = s.own != nil && w.workout.running && w.workout.start == s.own
        RestTimer.shared.stop(); state = nil
        var id: String?
        if mine {
            if l.isEmpty { w.workout.discard() } else {
                let sport = w.workout.sport.id
                w.workout.finish(steps: w.steps, meters: nil, notify: false)
                // Kürzer als eine Minute wird es verworfen, dann ist der Beginn wieder leer
                if let d = w.workout.start { id = "\(sport)-\(Int(d.timeIntervalSince1970))" }
            }
        }
        result = Result(text: FlowRules.finished(Set(l.map(\.exercise)).count, l.count), id: id, short: mine && !l.isEmpty && id == nil)
    }

    #if targetEnvironment(simulator)
    /// Für die Bilder: Training von letzter Woche, davon heute schon ein Satz
    func demo(_ w: WatchManager, running: Bool) {
        StrengthLog.shared.demo()
        guard running, start(w) else { return }
        StrengthLog.shared.demo(more: LiftSet(date: Date(), exercise: "bb_squat", kg: 62.5, reps: 8))
    }
    #endif
}

/// Oben im Kraft-Logbuch: ein Tipp, dann nur noch Sätze speichern
struct LiftFlowCard: View {
    let open: () -> Void
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var flow = LiftFlow.shared
    @ObservedObject private var log = StrengthLog.shared
    @Environment(\.palette) private var pal

    var body: some View {
        let on = flow.state != nil, last = LiftFlow.last(log.sets), sport = Sports.by("strength")
        if on || last != nil {
            HeroCard(colors: AppDesign.current.techy ? [pal.accent.opacity(0.55), Color(hex: 0x041420)] : sport.colors, symbol: sport.symbol) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(on ? "Krafttraining läuft" : "Letztes Training wiederholen").font(HUDFont.ui(22, .bold)).foregroundColor(.white).fixedSize(horizontal: false, vertical: true)
                    if !on, let last { HeroLine(text: "\(last.date.formatted(Date.FormatStyle(locale: german).weekday(.abbreviated).day().month(.abbreviated))): \(FlowRules.about(last.plan))") }
                    Button(on ? "Weitermachen" : "Start") { if flow.start(w) { Haptic.firm(); open() } }.buttonStyle(HeroButtonStyle())
                }
            }
        }
    }
}

struct LiftFlowView: View {
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var flow = LiftFlow.shared
    @ObservedObject private var log = StrengthLog.shared
    @Environment(\.palette) private var pal
    @Environment(\.dismiss) private var dismiss
    @State private var how: Exercise?

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Krafttraining").font(HUDFont.title).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.6)
                        Spacer()
                        Button(flow.state != nil ? "Minimieren" : "Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: flow.state != nil ? 130 : 100)
                    }
                    if let s = flow.state, let step = LiftFlow.step(s, log.sets) { now(s, step) } else { end }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .flashBar()
        .sheet(item: $how) { LiftLogger(exercise: $0).environment(\.palette, pal) }
    }

    @ViewBuilder private func now(_ s: LiftFlow.State, _ step: FlowRules.Step) -> some View {
        let done = LiftFlow.done(s, log.sets)
        let rest = s.plan.dropFirst(step.at + 1).filter { !s.skip.contains($0.exercise) && (done[$0.exercise] ?? 0) < $0.sets.count }
        if s.own != nil { LiftFlowClock(session: w.workout, own: s.own) }
        RestCard()
        LiftFlowSet(state: s, step: step, today: LiftFlow.sets(s, log.sets)) { how = $0 }.id("\(step.at)-\(step.set)")
        if !rest.isEmpty {
            SectionTitle(text: "Danach")
            Panel {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(rest), id: \.exercise) { x in
                        HStack {
                            Text(Catalog.exercise(x.exercise).name).font(HUDFont.body(16)).foregroundColor(Palette.text)
                            Spacer(minLength: 8)
                            Text(FlowRules.setCount(x.sets.count)).font(HUDFont.body(15)).foregroundColor(Palette.dim).fixedSize()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        Button("Training beenden") { flow.finish(w) }.buttonStyle(HUDButtonStyle())
        MealNote(text: "Zeit und Puls laufen mit. Nach dem letzten Satz endet das Training von selbst.", size: 13)
    }

    private var end: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Text(flow.result?.text ?? "Gerade läuft kein Krafttraining.").font(HUDFont.display(20)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
                if flow.result?.id != nil { MealNote(text: "Das Training ist gespeichert.", size: 15) }
                if flow.result?.short == true { MealNote(text: "Kürzer als eine Minute, deshalb steht es nicht bei den Trainings. Die Sätze sind gespeichert.", size: 15) }
                SavedWorkoutButton(id: flow.result?.id)
                Button("Zum Kraft-Logbuch") { dismiss() }.buttonStyle(HUDButtonStyle())
            }
        }
    }
}

/// Zeit und Puls des laufenden Trainings
private struct LiftFlowClock: View {
    @ObservedObject var session: WorkoutSession
    let own: Date?
    @EnvironmentObject private var w: WatchManager
    var body: some View {
        if session.running && session.start == own {
            Panel {
                HStack {
                    Text(durationText(Int(session.elapsed))).font(HUDFont.display(20, black: true)).monospacedDigit().foregroundColor(Palette.text)
                    Spacer()
                    Text(w.bpm.map { "Puls \($0)" } ?? "Ohne Puls").font(HUDFont.body(15)).foregroundColor(Palette.dim)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Der Satz, der gerade dran ist
private struct LiftFlowSet: View {
    let state: LiftFlow.State
    let step: FlowRules.Step
    let how: (Exercise) -> Void
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var log = StrengthLog.shared
    @Environment(\.palette) private var pal
    @State private var kg: Double
    @State private var reps: Int

    init(state: LiftFlow.State, step: FlowRules.Step, today: [LiftSet], how: @escaping (Exercise) -> Void) {
        self.state = state; self.step = step; self.how = how
        let item = state.plan[step.at], first = FlowRules.prefill(item.sets, today.filter { $0.exercise == item.exercise }.sorted { $0.date < $1.date }.map(\.work))
        _kg = State(initialValue: first.kg); _reps = State(initialValue: first.reps)
    }

    var body: some View {
        let item = state.plan[step.at], ex = Catalog.exercise(item.exercise), kind = LiftRules.kind(ex.id)
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Übung \(step.at + 1) von \(state.plan.count)")
                HStack(spacing: 12) {
                    ExerciseStill(id: ex.id).frame(width: 72)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ex.name).font(HUDFont.display(22)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
                        Text("Satz \(step.set + 1) von \(item.sets.count)").font(HUDFont.body(16)).foregroundColor(pal.accent)
                    }
                }
                .accessibilityElement(children: .combine)
                MealNote(text: "Letztes Mal: \(LiftRules.set(kind, item.sets[step.set]))", size: 15)
                Text(log.suggestion(ex.id)).font(HUDFont.body(15)).foregroundColor(Palette.green).fixedSize(horizontal: false, vertical: true)
                LiftInput(kind: kind, kg: $kg, reps: $reps)
                Button("Satz speichern") { LiftFlow.shared.save(ex.id, .init(kg: kind == .time ? 0 : kg, reps: reps), w) }.buttonStyle(HUDButtonStyle(filled: true))
                HStack(spacing: 10) {
                    Button("So geht’s") { how(ex) }.buttonStyle(HUDButtonStyle())
                    Button("Übung auslassen") { LiftFlow.shared.skip(ex.id, w) }.buttonStyle(HUDButtonStyle()).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
    }
}

/// Gewicht und Wiederholungen oder Sekunden mit Minus und Plus
struct LiftInput: View {
    let kind: LiftKind
    @Binding var kg: Double
    @Binding var reps: Int

    var body: some View {
        if kind == .time {
            step("Gehalten", LiftRules.secs(reps), "5 Sekunden") { reps = min(900, max(5, reps + 5 * $0)) }
        } else {
            step(kind == .body ? "Zusatzgewicht" : "Gewicht", LiftRules.kg(kg), "2,5 Kilo") { kg = min(500, max(0, kg + 2.5 * Double($0))) }
            step("Wiederholungen", "\(reps)", "Eine Wiederholung") { reps = min(200, max(1, reps + $0)) }
        }
    }

    private func step(_ name: String, _ value: String, _ by: String, _ change: @escaping (Int) -> Void) -> some View {
        HStack {
            Label2(text: name).lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            Button { change(-1) } label: { Image(systemName: "minus") }.buttonStyle(HUDButtonStyle()).frame(width: 50).accessibilityLabel("\(by) weniger")
            Text(value).font(HUDFont.display(18)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(width: 100)
            Button { change(1) } label: { Image(systemName: "plus") }.buttonStyle(HUDButtonStyle()).frame(width: 50).accessibilityLabel("\(by) mehr")
        }
    }
}

// MARK: - Eingekauftes in den Vorrat

/// Abgehakt auf der Einkaufsliste kommt von selbst in den Vorrat, kurz nach dem letzten Haken
@MainActor
enum AutoStock {
    private static var wait: [(key: String, row: ShopRow)] = []
    /// Schlüssel der Zeile und was dafür im Vorrat liegt, damit ein versehentlicher Haken wieder zurückgeht
    private static var put: [String: UUID] = [:]
    private static var job: Task<Void, Never>?

    /// `key` wie in `Pantry.fresh`, bei fremden Einträgen der gemeinsamen Liste „fam:…“. `row`: so, wie sie vor dem Antippen war
    static func tick(_ key: String, _ row: ShopRow) {
        wait.removeAll { $0.key == key }
        if row.done {
            if let id = put.removeValue(forKey: key), let i = Pantry.shared.state.items.first(where: { $0.id == id }) { Pantry.shared.remove(i) }
        } else if Pantry.shared.auto {
            wait.append((key, row))
            job?.cancel()
            job = Task { try? await Task.sleep(nanoseconds: 1_500_000_000); if !Task.isCancelled { flush() } }
        }
    }

    private static func item(_ r: ShopRow) -> PantryItem {
        let i = r.amount.isEmpty ? RecipeText.ingredient(r.name) : nil
        return Pantry.suggest(i?.name ?? r.name, i.map { MealPlans.amount($0.amount, $0.unit) } ?? r.amount, r.cat)
    }

    private static func flush() {
        let l = wait.map { (key: $0.key, item: item($0.row)) }, pantry = Pantry.shared
        wait = []
        guard !l.isEmpty else { return }
        let have = Dictionary(grouping: pantry.state.items) { FoodWords.key($0.name) }
        let take = l.filter { x in
            let k = FoodWords.key(x.item.name), left = k.isEmpty ? nil : have[k]?.map { Pantry.left($0) }.max()
            return FlowRules.stocks(aisle: Everyday.aisle(x.item.name, x.item.cat), cat: x.item.cat, left: left)
        }
        let keys = l.map(\.key)
        pantry.stock(take.map(\.item), all: keys)
        guard !take.isEmpty else { return }
        for x in take { put[x.key] = x.item.id }
        Router.shared.flash(FlowRules.stocked(take.map(\.item.name))) {
            for x in take { put[x.key] = nil }
            Pantry.shared.unstock(Set(take.map(\.item.id)), keys: keys)
        }
    }
}

struct AutoStockPanel: View {
    @ObservedObject private var pantry = Pantry.shared
    @Environment(\.palette) private var pal
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(Pantry.autoTitle, isOn: Binding(get: { pantry.auto }, set: { pantry.setAuto($0) })).font(HUDFont.body(16)).tint(pal.accent)
                MealNote(text: Pantry.autoHint, size: 13)
            }
        }
    }
}

// MARK: - GPS-Training mit einem Tipp

/// Drei Sekunden bis zum Start, damit das iPhone noch in die Tasche passt
struct CountdownBar: View {
    let left: Int
    let cancel: () -> Void
    let now: () -> Void
    @Environment(\.palette) private var pal
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Text("Start in").font(HUDFont.body(16)).foregroundColor(Palette.text)
                Text("\(left)").font(HUDFont.display(48, black: true)).monospacedDigit().foregroundColor(pal.accent)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 10) {
                Button("Abbrechen", action: cancel).buttonStyle(HUDButtonStyle())
                Button("Sofort starten") { Haptic.firm(); now() }.buttonStyle(HUDButtonStyle(filled: true)).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .padding(12)
        .background(GlassBackground(shape: ChamferShape(cut: 17), veil: 0.6).shadow(color: .black.opacity(0.25), radius: 12, y: 4))
        .frame(maxWidth: 480).padding(.horizontal, 16).padding(.bottom, 6).frame(maxWidth: .infinity)
        .onAppear { UIAccessibility.post(notification: .announcement, argument: "Start in \(left) Sekunden") }
    }
}

// MARK: - Neues aus Apple Health

/// Holt Trainings und Gewicht anderer Apps von selbst aus Apple Health, sobald DigiFit aufgeht. Muss einmal eingeschaltet werden.
@MainActor
final class AutoImport: ObservableObject {
    static let shared = AutoImport()
    static let title = "Trainings und Gewicht aus anderen Apps von selbst holen"
    static let hint = "Beim Öffnen sieht DigiFit in Apple Health nach, zum Beispiel nach Apple Watch, Garmin oder deiner Waage."

    @Published private(set) var on = UserDefaults.standard.bool(forKey: "zeus.health.auto")
    /// Steht unter dem Schalter, nachdem man ihn eingeschaltet hat
    @Published private(set) var note = ""
    private var busy = false

    func set(_ v: Bool) {
        on = v; note = ""
        UserDefaults.standard.set(v, forKey: "zeus.health.auto")
        guard v else { return }
        Task {
            do { try await HealthExporter.shared.requestAuthorization() } catch { note = "Apple Health: \(HealthExporter.text(error))"; return }
            await run(force: true)
        }
    }

    func run(force: Bool = false) async {
        guard on, !busy, !Screenshots.active, HealthExporter.shared.isAvailable else { return }
        let d = UserDefaults.standard, now = Int(Date().timeIntervalSince1970 * 1000), last = d.integer(forKey: "zeus.health.autoLast")
        guard force || FlowRules.importDue(now: now, last: last) else { return }
        busy = true
        defer { busy = false }
        let r = await HealthImporter.importRecent(since: Date(timeIntervalSince1970: Double(FlowRules.importFrom(now: now, last: last)) / 1000), gone: Self.gone())
        // Gesperrtes iPhone oder gerade keine Antwort: beim nächsten Öffnen wieder
        guard let r else { if force { note = "Apple Health antwortet gerade nicht. DigiFit versucht es beim nächsten Öffnen wieder." }; return }
        d.set(now, forKey: "zeus.health.autoLast")
        let said = FlowRules.imported(r.workouts, r.weights)
        if !said.isEmpty { Router.shared.flash(said) }
        // Ob Lesen erlaubt ist, verrät iOS keiner App
        else if force { note = "Gerade nichts Neues. Fehlt etwas, erlaube in der App Health unter deinem Bild › Apps › DigiFit das Lesen von Trainings und Gewicht." }
    }

    // Gelöschte Trainings kämen sonst beim nächsten Öffnen wieder
    nonisolated static func gone() -> Set<Int> { Set(UserDefaults.standard.array(forKey: "zeus.health.autoGone") as? [Int] ?? []) }
    nonisolated static func forget(_ start: Date) {
        let since = Int(Date().timeIntervalSince1970) - 40 * 86_400
        UserDefaults.standard.set(Array(gone().filter { $0 > since }) + [Int(start.timeIntervalSince1970)], forKey: "zeus.health.autoGone")
    }
}

struct AutoImportSwitch: View {
    @ObservedObject private var auto = AutoImport.shared
    @Environment(\.palette) private var pal
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(get: { auto.on }, set: { auto.set($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(AutoImport.title).font(HUDFont.body(16)).foregroundColor(Palette.text)
                    MealNote(text: AutoImport.hint, size: 13)
                }
            }
            .tint(pal.accent)
            if !auto.note.isEmpty { MealNote(text: auto.note, color: Palette.amber) }
        }
    }
}
