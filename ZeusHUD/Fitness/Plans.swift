import SwiftUI

/// Trainingspläne: mehrere Wochen, je 3 Einheiten, passen sich der Tagesform an.
struct PlanSession: Identifiable, Hashable {
    enum Kind: Hashable {
        case run, mini(String), gym([String]), free
        /// Einheit aus dem KI-Trainingsplan: Woche und Wochentag, beide ab 0
        case guided(Int, Int)
    }
    let id: String
    let week: Int
    let title: String
    let detail: String
    let kind: Kind
    var intervalsRaw: [Int] = []   // abwechselnd Laufen/Gehen in Sekunden, beginnt mit Gehen (Aufwärmen)
    /// Tag, an dem die Einheit geplant ist
    var date: Date?
    /// Sportart fürs GPS-Training, sonst Laufen
    var sport: String?
    var labels: [TrainInterval] = []

    var intervals: [(String, Int)] {
        if !labels.isEmpty { return labels.map { ($0.label, $0.secs) } }
        return intervalsRaw.enumerated().map { ($0.offset % 2 == 0 ? "Gehen" : "Laufen", $0.element) }
    }
}

struct TrainingPlan: Identifiable {
    let id: String
    let name: String
    let goal: String
    let weeks: Int
    let sessions: [PlanSession]
}

final class Plans: ObservableObject {
    static let shared = Plans()
    @Published var activeID: String? = UserDefaults.standard.string(forKey: "zeus.plan") {
        didSet { UserDefaults.standard.set(activeID, forKey: "zeus.plan") }
    }
    @Published private(set) var done: Set<String> = Storage.load("plan-done.json", as: Set<String>.self) ?? []

    /// KI-Trainingsplan als normaler Plan, setzt TrainPlans
    @Published var guided: TrainingPlan? = Storage.load("train-plan.json", as: TrainPlan.self).map(TrainPlans.training)

    /// Der KI-Trainingsplan geht vor, die fertigen danach
    var active: TrainingPlan? { activeID == "kt" ? guided : (Self.all + [Self.aiTraining].compactMap { $0 }).first { $0.id == activeID } }
    var next: PlanSession? {
        let open = active?.sessions.filter { !done.contains($0.id) } ?? []
        // Mit festen Tagen: heute dran, sonst die nächste. Sind nur noch alte offen, die erste davon.
        let today = Calendar.current.startOfDay(for: Date())
        return open.first { $0.date.map { $0 >= today } ?? false } ?? open.first
    }
    func progress(_ p: TrainingPlan) -> Double { Double(p.sessions.filter { done.contains($0.id) }.count) / Double(max(1, p.sessions.count)) }

    func start(_ p: TrainingPlan) {
        activeID = p.id
        done = done.filter { !$0.hasPrefix(p.id + ".") }
        Storage.save(done, "plan-done.json")
    }
    /// Erledigt zurücknehmen
    func reopen(_ id: String) { done.remove(id); Storage.save(done, "plan-done.json") }
    func complete(_ s: PlanSession) {
        done.insert(s.id); Storage.save(done, "plan-done.json")
        if let p = active, progress(p) >= 1 {
            Notifier.shared.post("🏁 Plan geschafft: \(p.name)", "Alle \(p.sessions.count) Einheiten erledigt. Respekt!", id: "plan")
        }
    }
    /// Kurz-Training beendet: zählt, wenn es die nächste Einheit im Plan ist
    func miniFinished(_ id: String) {
        if let n = next, case .mini(let m) = n.kind, m == id { complete(n) }
    }

    // MARK: Pläne

    static var all: [TrainingPlan] { [couchTo5k, bodyweight, gym] }

    static var couchTo5k: TrainingPlan {
        // (Laufen s, Gehen s, Wiederholungen)
        let weeks: [(Int, Int, Int)] = [(60, 90, 8), (90, 120, 6), (180, 90, 5), (300, 150, 4), (480, 180, 3), (600, 120, 3), (1200, 0, 1), (1800, 0, 1)]
        var s: [PlanSession] = []
        for (i, w) in weeks.enumerated() {
            var raw = [300]   // 5 min Gehen zum Aufwärmen, dann abwechselnd Laufen/Gehen, am Ende 5 min Gehen
            for r in 0..<w.2 { raw.append(w.0); if r < w.2 - 1 { raw.append(w.1) } }
            raw.append(300)
            let detail = w.1 > 0 ? "\(w.2)× \(w.0 >= 60 ? "\(w.0 / 60) min" : "\(w.0) s") laufen, \(w.1 >= 60 ? "\(w.1 / 60) min" : "\(w.1) s") gehen" : "\(w.0 / 60) min am Stück laufen"
            for d in 1...3 {
                s.append(PlanSession(id: "c25k.\(i + 1).\(d)", week: i + 1, title: "Woche \(i + 1) · Lauf \(d)", detail: detail + ". Davor und danach 5 min gehen. Die Sprachansage sagt dir, wann du wechselst.", kind: .run, intervalsRaw: raw))
            }
        }
        return TrainingPlan(id: "c25k", name: "Couch zu 5 km", goal: "In 8 Wochen 30 Minuten am Stück laufen", weeks: 8, sessions: s)
    }

    static var bodyweight: TrainingPlan {
        let rot = ["hiit7", "core", "legs"]
        var s: [PlanSession] = []
        for w in 1...6 {
            for d in 0..<3 {
                let m = rot[(d + w) % 3]
                let mini = Catalog.minis.first { $0.id == m }!
                let rounds = w <= 2 ? 1 : w <= 4 ? 2 : 3
                s.append(PlanSession(id: "bw.\(w).\(d + 1)", week: w, title: "Woche \(w) · \(mini.name)", detail: "\(rounds) Runde\(rounds > 1 ? "n" : "") (nach jeder Runde 1 min Pause, dann neu starten)", kind: .mini(m)))
            }
        }
        return TrainingPlan(id: "bw", name: "Fit mit Körpergewicht", goal: "6 Wochen, ohne Geräte, 3× pro Woche", weeks: 6, sessions: s)
    }

    static var gym: TrainingPlan {
        let a = ["bb_squat", "bb_bench", "cable_row", "sp_press", "mat_crunch"]
        let b = ["bb_dead", "lat_pull", "db_press", "lp_press", "hy_ext"]
        var s: [PlanSession] = []
        for w in 1...8 {
            for d in 1...3 {
                let ex = (w + d) % 2 == 0 ? a : b
                let names = ex.map { Catalog.exercise($0).name }.joined(separator: ", ")
                let reps = w <= 2 ? "3 × 12, leicht" : w <= 6 ? "3 × 8–12" : "4 × 6–8, schwer"
                s.append(PlanSession(id: "gym.\(w).\(d)", week: w, title: "Woche \(w) · Ganzkörper \((w + d) % 2 == 0 ? "A" : "B")", detail: "\(reps): \(names). Das Logbuch schlägt dir das Gewicht vor.", kind: .gym(ex)))
            }
        }
        return TrainingPlan(id: "gym", name: "Gym-Einsteiger", goal: "8 Wochen Ganzkörper, Kraft aufbauen", weeks: 8, sessions: s)
    }
}

/// Karte im Training-Reiter: aktueller Plan und nächste Einheit
struct PlanCard: View {
    @EnvironmentObject var w: WatchManager
    @ObservedObject private var plans = Plans.shared
    @Environment(\.palette) var pal
    @State private var showPicker = false
    @State private var runSession: PlanSession?
    @State private var mini: MiniWorkout?
    @State private var gymLog = false
    @ObservedObject private var tune = TuneStore.shared
    @State private var hint: Tune.Hint?

    var body: some View {
        VStack(spacing: 14) {
            // Ohne Plan oder mit dem KI-Trainingsplan steht hier dessen Karte. Ohne Plan gilt der Hinweis für jedes freie Training.
            if plans.active == nil, let h = now { TuneNote(title: h.title, text: Tune.fixedHint(h, .free)) }
            if plans.active == nil || plans.activeID == "kt" { TrainPlanCard() } else { panel }
        }
        .tuneHint($hint)
    }
    private var now: Tune.Hint? { tune.trainingOn ? hint : nil }
    /// Laufpläne mit Intervallen lassen sich von selbst kürzen
    private func easier(_ n: PlanSession) -> PlanSession? {
        guard now != nil, n.kind == .run else { return nil }
        var e = n; e.intervalsRaw = Tune.easier(n.intervalsRaw)
        return e == n ? nil : e
    }

    private var panel: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                if let p = plans.active {
                    HStack {
                        Label2(text: p.name)
                        Spacer()
                        Text("\(Int(plans.progress(p) * 100)) %").font(HUDFont.mono(11)).foregroundColor(pal.accent)
                    }
                    if let n = plans.next {
                        Text(n.title).font(HUDFont.display(14)).foregroundColor(Palette.text)
                        Text(n.detail).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                        if let h = now { TuneLine(title: h.title, text: Tune.fixedHint(h, n.kind)) }
                        let short = easier(n)
                        if let short { Button("Leichter starten") { open(short) }.buttonStyle(HUDButtonStyle(filled: true)) }
                        HStack(spacing: 8) {
                            Button(short == nil ? "Starten" : "Normal starten") { open(n) }.buttonStyle(HUDButtonStyle(filled: short == nil))
                            Button("Erledigt") { plans.complete(n) }.buttonStyle(HUDButtonStyle())
                        }
                    } else {
                        Label("Plan geschafft! Such dir den nächsten aus.", systemImage: "flag.checkered").font(HUDFont.body(15)).foregroundColor(Palette.green)
                    }
                    Button("Plan wechseln") { showPicker = true }.buttonStyle(HUDButtonStyle())
                }
            }
        }
        .sheet(isPresented: $showPicker) { ProGate("Trainingspläne") { PlanPicker(sheet: true) }.environmentObject(w).environment(\.palette, pal) }
        .fullScreenCover(item: $runSession) { RunView(plan: $0, go: true).clockVeil().environmentObject(w).environment(\.palette, pal) }
        .fullScreenCover(item: $mini) { MiniPlayer(workout: $0).environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $gymLog) { ProGate("Kraft-Logbuch") { StrengthView() }.environmentObject(w).environment(\.palette, pal) }
    }

    private func open(_ s: PlanSession) {
        switch s.kind {
        case .run: runSession = s
        case .mini(let id): mini = Catalog.minis.first { $0.id == id }
        case .gym: gymLog = true
        case .free, .guided: plans.complete(s)
        }
    }
}

struct PlanPicker: View {
    /// Als Blatt geöffnet, sonst als Seite in der Navigation
    var sheet = false
    @ObservedObject private var plans = Plans.shared
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PhotoSpace(.training)
                    PageHead {
                        HStack {
                            Text("Trainingspläne").font(HUDFont.title).foregroundColor(Palette.text)
                            Spacer()
                            Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                        }
                    }
                    TrainPlanCard { if sheet { dismiss() } }
                    SectionTitle(text: "Fertige Pläne")
                    ForEach(Plans.all) { p in
                        Panel {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(p.name).font(HUDFont.display(15)).foregroundColor(pal.accent)
                                Text(p.goal).font(HUDFont.body(15))
                                Text("\(p.weeks) Wochen · \(p.sessions.count) Einheiten").font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                                Button(plans.activeID == p.id ? "Neu beginnen" : "Diesen Plan starten") { plans.start(p); dismiss() }
                                    .buttonStyle(HUDButtonStyle(active: plans.activeID == p.id))
                            }
                        }
                    }
                    if plans.activeID != nil {
                        Button("Plan beenden") { let id = plans.activeID; plans.activeID = nil; dismiss(); Router.shared.flash("Plan beendet") { plans.activeID = id } }.buttonStyle(HUDButtonStyle())
                    }
                }
                .padding(16)
            }
        }
    }
}
