import SwiftUI

// KI-Trainingsplan: Karte, Woche, Einheit, Vorlieben und geführtes Training (Android: ui/TrainPlanScreens.kt)

private let flame = [Color(hex: 0xff7a45), Color(hex: 0xc42b6b)]
private let dayName = Date.FormatStyle.dateTime.weekday(.wide).locale(german)
private let shortDate = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(german)
private let longDate = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide).locale(german)

private extension Set {
    mutating func flip(_ x: Element) { if contains(x) { remove(x) } else { insert(x) } }
}
private func icon(_ s: TrainSession) -> String {
    switch s.sport {
    case "bike", "ergo": return "bicycle"
    case "walk": return "figure.walk"
    case "swim": return "figure.pool.swim"
    case "": break
    default: return "figure.run"
    }
    switch s.area {
    case "kraft": return "dumbbell.fill"
    case "ausdauer": return "flame.fill"
    case "erholung": return "wind"
    default: return "figure.flexibility"
    }
}
private func areaColor(_ area: String) -> Color {
    ["kraft": Hue.training, "ausdauer": Hue.steps, "beweglich": Hue.distance, "balance": Hue.water][area] ?? Hue.breath
}
private func zoneColor(_ z: Int) -> Color { [Hue.water, Hue.distance, Hue.level, Hue.steps, Hue.pulse][min(4, max(0, z - 1))] }
private func clock(_ s: Int) -> String { String(format: "%d:%02d", s / 60, s % 60) }
/// Ab 10 Minuten zählen keine Sekunden mehr
private func length(_ s: Int) -> String { s % 60 == 0 || s >= 600 ? "\((s + 30) / 60) min" : s < 60 ? "\(s) s" : clock(s) + " min" }

/// Eine Einheit in einer Woche, zum Öffnen
struct TrainDay: Identifiable, Hashable { let week: Int; let day: Int; var id: String { "\(week).\(day)" } }

struct HeroLine: View {
    let text: String
    var dim = false
    var body: some View {
        Text(text).font(HUDFont.ui(15, .medium)).foregroundColor(.white.opacity(dim ? 0.85 : 1)).fixedSize(horizontal: false, vertical: true)
    }
}
private struct SafetyNote: View {
    var body: some View {
        MealNote(text: "Von der KI erstellt, ersetzt keine ärztliche Beratung. Bei Schmerzen aufhören. Kläre das Training bei Schwangerschaft, Herzproblemen oder frischen Verletzungen erst ärztlich ab.", size: 13)
    }
}

// MARK: - Karte

/// Einstieg im Training-Reiter und bei den Plänen. `leave` schließt vorher die Seite, auf der die Karte liegt.
struct TrainPlanCard: View {
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var train = TrainPlans.shared
    @ObservedObject private var plans = Plans.shared
    @ObservedObject private var tune = TuneStore.shared
    @Environment(\.palette) private var pal
    @State private var day: TrainDay?
    @State private var hint: Tune.Hint?
    var leave: () -> Void = {}

    var body: some View {
        let p = train.plan, over = p.map { TrainRules.over($0) } ?? false, n = plans.activeID == "kt" ? plans.next : nil
        HeroCard(colors: flame, symbol: "dumbbell.fill") {
            VStack(alignment: .leading, spacing: 10) {
                Text("KI-Trainingsplan").font(HUDFont.ui(22, .bold)).foregroundColor(.white)
                if train.busy == "plan" { HeroLine(text: "Die KI stellt gerade deinen Plan zusammen …") }
                else if p == nil { HeroLine(text: "Kraft, Ausdauer, Beweglichkeit und Gleichgewicht: Die KI baut deinen Plan für 58 Ziele, einzeln oder kombiniert.") }
                else if over { HeroLine(text: "Dein Plan ist vorbei. Zeit für einen neuen.") }
                else if let n {
                    HeroLine(text: when(n.date ?? Date()), dim: true); HeroLine(text: n.title)
                    if let hint, tune.trainingOn, let p, (n.date ?? Date()) <= Date(), case .guided(let week, let d) = n.kind {
                        HeroLine(text: Tune.cardHint(hint, easy: TrainRules.session(p, week, d)?.hard == "leicht"), dim: true)
                    }
                }
                else if plans.activeID != "kt" { HeroLine(text: "Dein Plan wartet. Du kannst ihn jederzeit fortsetzen.") }
                else { HeroLine(text: "Plan geschafft! Such dir den nächsten aus.") }
                if let n, case .guided(let week, let d) = n.kind, train.busy.isEmpty, !over {
                    Button("Einheit ansehen") { day = TrainDay(week: week, day: d) }.buttonStyle(HeroButtonStyle())
                }
                Button(p == nil ? "Plan erstellen" : "Plan ansehen") { leave(); Router.shared.open(.kiplan) }.buttonStyle(HeroButtonStyle(quiet: n != nil && !over))
            }
        }
        .tuneHint($hint)
        .sheet(item: $day) { TrainDayView(ref: $0).environmentObject(w).environment(\.palette, pal) }
    }
    private func when(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Heute dran" }
        return d < Date() ? "Noch offen seit \(d.formatted(dayName))" : "Als Nächstes am \(d.formatted(dayName))"
    }
}

// MARK: - Plan

struct TrainPlanView: View {
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var train = TrainPlans.shared
    @ObservedObject private var plans = Plans.shared
    @Environment(\.palette) private var pal
    /// Gewählte Woche, -1 = die laufende
    @State private var chosen = -1
    @State private var day: TrainDay?

    var body: some View {
        // Ohne Plan gleich zu den Vorlieben: dort steht auch der Knopf zum Erstellen
        if let p = train.plan { page(p) } else { TrainPrefsView() }
    }

    private func page(_ p: TrainPlan) -> some View {
        let week = min(p.weeks - 1, chosen < 0 ? TrainRules.weekNow(p) : chosen), list = TrainRules.sessions(p, week), over = TrainRules.over(p)
        return MealPage(title: "Trainingsplan", photo: .training) {
            if train.busy == "plan" { planning }
            if !train.error.isEmpty { MealNote(text: train.error, color: Palette.amber, size: 15) }
            if over { MealNote(text: "Dieser Plan ist vorbei. Unten kannst du einen neuen erstellen.", color: Palette.green, size: 15) }
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    if p.weeks > 1 {
                        Stepper(value: Binding(get: { week }, set: { chosen = $0 }), in: 0...(p.weeks - 1)) {
                            Text("Woche \(week + 1) von \(p.weeks)").font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text)
                        }
                    }
                    MealNote(text: weekText(p, week))
                    ValueBar(fraction: Double(list.filter { plans.done.contains(TrainPlans.key(p, week, $0.day)) }.count) / Double(max(1, list.count)), color: pal.accent)
                }
            }
            ForEach(list, id: \.day) { row(p, $0, week) }
            if !p.note.isEmpty { MealNote(text: p.note, size: 15) }
            let miss = train.missing(p)
            if !miss.isEmpty { MealNote(text: "Noch nicht dabei: \(miss.joined(separator: ", ")). Dafür reichen die Tage nicht oder es fehlen Geräte.", size: 13) }
            if plans.activeID != "kt" && !over { Button("Diesen Plan fortsetzen") { plans.activeID = "kt" }.buttonStyle(HUDButtonStyle(filled: true)) }
            Group {
                Button("Vorlieben und neuer Plan") { Router.shared.open(.trainVorlieben) }.buttonStyle(HUDButtonStyle())
                SafetyNote()
            }
        }
        .sheet(item: $day) { TrainDayView(ref: $0).environmentObject(w).environment(\.palette, pal) }
        // Ein neuer Plan beginnt wieder bei seiner laufenden Woche
        .onChange(of: p.id) { _ in chosen = -1 }
    }

    private func weekText(_ p: TrainPlan, _ week: Int) -> String {
        let ab = p.sessions.contains { $0.ab == 1 } ? (TrainRules.ab(p, week) == 0 ? "Woche A. " : "Woche B. ") : ""
        switch TrainRules.phase(week, p.weeks) {
        case 1: return ab + "Etwas mehr als in der Woche davor."
        case 2: return ab + "Die stärkste Woche in diesem Abschnitt."
        case 3: return ab + "Entlastung: alles etwas kürzer, damit du dich erholst."
        default: return ab + (week == 0 ? "Zum Reinkommen." : "Neuer Abschnitt, wieder etwas ruhiger.")
        }
    }

    private var planning: some View {
        Panel {
            HStack(spacing: 14) {
                ProgressView().tint(pal.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Die KI stellt deinen Plan zusammen …").font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text)
                    MealNote(text: "Das dauert meist unter einer halben Minute. Lass DigiFit solange offen.")
                }
            }
        }
    }

    private func row(_ p: TrainPlan, _ s: TrainSession, _ week: Int) -> some View {
        let d = TrainRules.date(p, week, s.day), today = Calendar.current.isDateInToday(d), done = plans.done.contains(TrainPlans.key(p, week, s.day))
        let min = TrainRules.minutes(TrainPlans.steps(p, s, week).filter { !s.gps || $0.kind == .cardio })
        return Button { day = TrainDay(week: week, day: s.day) } label: {
            Panel {
                HStack(spacing: 12) {
                    IconChip(symbol: done ? "checkmark" : icon(s), color: done ? Palette.green : areaColor(s.area), size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(today ? "Heute" : d.formatted(shortDate)) · \(min) min · \(s.hard)").font(HUDFont.body(13)).foregroundColor(today ? pal.accent : Palette.dim)
                        Text(s.title).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Text(s.methods.compactMap { TrainPlans.method($0)?.name }.joined(separator: ", ")).font(HUDFont.body(13)).foregroundColor(Palette.dim).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim)
                }
            }
        }
        .buttonStyle(SoftPress()).accessibilityElement(children: .combine).accessibilityValue(done ? "Erledigt" : "").accessibilityHint("Einheit öffnen")
    }
}

// MARK: - Einheit

struct TrainDayView: View {
    let ref: TrainDay
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var train = TrainPlans.shared
    @ObservedObject private var plans = Plans.shared
    @ObservedObject private var run = TrainRun.shared
    @Environment(\.palette) private var pal
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var tune = TuneStore.shared
    /// Selbst umgestellt. Sonst ist nach einer schlechten Nacht die leichte Fassung voreingestellt.
    @State private var choice: Bool?
    @State private var hint: Tune.Hint?
    @State private var player = false
    @State private var taken = false
    @State private var gps: PlanSession?
    @State private var exercise: Exercise?
    @State private var editing = false

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let p = train.plan, let s = TrainRules.session(p, ref.week, ref.day) { content(p, s) }
                    else { header("Einheit"); MealNote(text: "Diese Einheit gibt es im neuen Plan nicht mehr.", size: 16) }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .tuneHint($hint)
        .fullScreenCover(isPresented: $player) { TrainPlayerView(ref: ref, light: light).clockVeil().environmentObject(w).environment(\.palette, pal) }
        .fullScreenCover(item: $gps) { RunView(plan: $0, go: true).clockVeil().environmentObject(w).environment(\.palette, pal) }
        .sheet(item: $exercise) { TrainExerciseView(exercise: $0).environment(\.palette, pal) }
        .sheet(isPresented: $editing) { TrainEditView(ref: ref).environment(\.palette, pal) }
        .alert("Es läuft schon ein Training", isPresented: $taken) { Button("OK", role: .cancel) {} } message: { Text("Beende es zuerst, dann kannst du diese Einheit starten.") }
    }

    /// Läuft schon etwas anderes, wird es weder verworfen noch doppelt gezählt
    private func play(_ key: String) { if (run.started && run.key != key) || RunSession.shared.running { taken = true } else { player = true } }

    /// Gilt für die heutige oder eine offene Einheit
    private var now: Tune.Hint? {
        guard tune.trainingOn, let p = train.plan, TrainRules.date(p, ref.week, ref.day) <= Date(), !plans.done.contains(TrainPlans.key(p, ref.week, ref.day)) else { return nil }
        return hint
    }
    private var easy: Bool { train.plan.flatMap { TrainRules.session($0, ref.week, ref.day) }?.hard == "leicht" }
    private var light: Bool { choice ?? (now != nil && !easy) }

    private func header(_ t: String) -> some View {
        HStack {
            Text(t).font(HUDFont.title).foregroundColor(Palette.text).lineLimit(2).minimumScaleFactor(0.7)
            Spacer()
            Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
        }
    }

    @ViewBuilder private func content(_ p: TrainPlan, _ s: TrainSession) -> some View {
        let key = TrainPlans.key(p, ref.week, ref.day), done = plans.done.contains(key), adj = TrainPlans.adj(p, s)
        let iv = TrainRules.intervals(s, week: ref.week, weeks: p.weeks, adj: adj, light: light)
        let min = TrainRules.minutes(TrainPlans.steps(p, s, ref.week, light: light).filter { !s.gps || $0.kind == .cardio })
        header(glued(TrainRules.date(p, ref.week, ref.day).formatted(longDate)))
        HeroCard(colors: Sports.by(TrainPlans.sport(s)).colors, symbol: icon(s)) {
            VStack(alignment: .leading, spacing: 8) {
                Text(s.title).font(HUDFont.ui(22, .bold)).foregroundColor(.white).fixedSize(horizontal: false, vertical: true)
                HeroLine(text: "\(TrainPlans.areaName(s.area)) · \(min) min · \(s.hard)", dim: true)
                if !s.why.isEmpty { HeroLine(text: s.why) }
                if s.gps {
                    Button("GPS-Training starten") { gps = TrainPlans.planSession(p, s, ref.week, light: light) }.buttonStyle(HeroButtonStyle())
                    if !s.blocks.isEmpty { Button("Danach dehnen") { play(key) }.buttonStyle(HeroButtonStyle(quiet: true)) }
                } else {
                    Button(run.key == key && run.started ? "Weitermachen" : "Training starten") { play(key) }.buttonStyle(HeroButtonStyle())
                }
            }
        }
        if done { MealNote(text: "Erledigt. Stark!", color: Palette.green, size: 15) }
        if let h = now { TuneNote(title: h.title, text: Tune.planHint(h, easy: easy)) }
        Toggle(isOn: Binding(get: { light }, set: { choice = $0 })) { Text("Leichte Fassung: kürzer und lockerer").font(HUDFont.body(16)).foregroundColor(Palette.text) }.tint(pal.accent)
        if !train.error.isEmpty { MealNote(text: train.error, color: Palette.amber, size: 15) }
        if !iv.isEmpty { cardio(s, iv) }
        ForEach(Array(s.blocks.enumerated()), id: \.offset) { _, b in
            BlockPanel(block: TrainRules.block(b, week: ref.week, weeks: p.weeks, adj: adj, light: light)) { exercise = $0 }
        }
        if !s.blocks.isEmpty { Button { editing = true } label: { Label("Übungen und Sätze anpassen", systemImage: "slider.horizontal.3") }.buttonStyle(HUDButtonStyle()) }
        HStack(spacing: 10) {
            Button(done ? "Doch nicht erledigt" : "Erledigt") { if done { plans.reopen(key) } else { plans.complete(TrainPlans.planSession(p, s, ref.week)) } }.buttonStyle(HUDButtonStyle(active: done))
            Button(train.busy == "\(s.ab).\(s.day)" ? "Sucht …" : "Andere Einheit") {
                if Cloud.shared.loggedIn { needAI { train.swap(s, w) } } else { dismiss(); Router.shared.open(.konto) }
            }
            .buttonStyle(HUDButtonStyle()).disabled(!train.busy.isEmpty)
        }
        SafetyNote()
    }

    private func cardio(_ s: TrainSession, _ iv: [TrainInterval]) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: [TrainPlans.sportName(s.sport), TrainPlans.method(s.cardio)?.name ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                if let m = TrainPlans.method(s.cardio) { MealNote(text: m.about, size: 15) }
                IntervalChart(list: iv)
                ForEach(Array(summary(iv).enumerated()), id: \.offset) { _, x in
                    HStack(spacing: 10) {
                        Circle().fill(zoneColor(x.zone)).frame(width: 10, height: 10)
                        MealNote(text: x.text, color: Palette.text, size: 15)
                    }
                }
            }
        }
    }

    /// Gleiche Abschnitte zusammengefasst: „8 × Schnell, 1 min“
    private func summary(_ l: [TrainInterval]) -> [(text: String, zone: Int)] {
        func line(_ x: TrainInterval, _ n: Int = 1) -> (text: String, zone: Int) { ((n > 1 ? "\(n) × " : "") + "\(x.label), \(length(x.secs))", x.zone) }
        if l.count <= 5 { return l.map { line($0) } }
        var kinds: [(TrainInterval, Int)] = []
        for x in l.dropFirst().dropLast() { if let i = kinds.firstIndex(where: { $0.0 == x }) { kinds[i].1 += 1 } else { kinds.append((x, 1)) } }
        return [line(l[0])] + kinds.map { line($0.0, $0.1) } + [line(l[l.count - 1])]
    }
}

private struct IntervalChart: View {
    let list: [TrainInterval]
    var body: some View {
        let total = max(1, list.reduce(0) { $0 + $1.secs })
        Canvas { ctx, size in
            var x = 0.0
            let gap = list.count > 1 ? min(2, size.width / Double(list.count) * 0.25) : 0
            for i in list {
                let w = size.width * Double(i.secs) / Double(total), h = size.height * (0.24 + 0.19 * Double(min(4, max(0, i.zone - 1))))
                ctx.fill(Path(roundedRect: CGRect(x: x, y: size.height - h, width: max(1, w - gap), height: h), cornerRadius: min(4, w / 3)), with: .color(zoneColor(i.zone)))
                x += w
            }
        }
        .frame(height: 72).accessibilityElement().accessibilityLabel("Verlauf mit \(list.count) Abschnitten, zusammen \(length(total))")
    }
}

private struct BlockPanel: View {
    let block: TrainBlock
    let open: (Exercise) -> Void

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Label2(text: TrainPlans.methodName(block)); Spacer(); if !info.isEmpty { MealNote(text: info, size: 13) } }
                let about = TrainPlans.methodAbout(block)
                if !about.isEmpty { MealNote(text: about, size: 13) }
                ForEach(Array(block.items.enumerated()), id: \.offset) { _, i in
                    let e = Catalog.exercise(i.ex)
                    Button { open(e) } label: {
                        HStack(spacing: 12) {
                            ExerciseStill(id: i.ex).frame(width: 56)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(e.name).font(HUDFont.body(16)).foregroundColor(Palette.text).multilineTextAlignment(.leading)
                                // Beim Atmen arbeitet kein bestimmter Muskel, dort steht der Zweck
                                Text(e.muscles.count > 1 ? e.muscles : e.purpose).font(HUDFont.body(13)).foregroundColor(Palette.dim).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                            Text(amount(i)).font(HUDFont.body(15)).foregroundColor(Palette.text).multilineTextAlignment(.trailing)
                        }
                        .padding(.vertical, 3).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityHint("Übung ansehen")
                }
            }
        }
    }

    private var info: String {
        switch block.method {
        case "emom", "amrap": return "\(block.rounds) min"
        case "tabata": return "\(block.rounds) × 20 s"
        case "sets", "heavy", "pyramid", "superset", "dropset", "slow", "iso": return "\(block.rest) s Pause"
        default: return block.phase != "main" ? "" : block.rounds == 1 ? "1 Runde" : "\(block.rounds) Runden"
        }
    }
    private func amount(_ i: TrainItem) -> String {
        let side = i.side && (i.secs == 0 || !["circuit", "hiit", "tabata"].contains(block.method)) ? " je Seite" : ""
        switch block.method {
        case "pyramid": return "12, 10, 8, 6"
        case "sets", "heavy", "superset", "dropset", "slow": return "\(block.rounds) × \(i.reps == 0 && i.secs > 0 ? "\(i.secs) s" : "\(i.reps)")\(side)"
        case "iso": return "\(block.rounds) × \(i.secs) s\(side)"
        case "emom", "amrap": return "\(i.reps) ×"
        default: return "\(i.secs) s\(side)"
        }
    }
}

/// Anleitung zu einer Übung, auch ohne Kraft-Logbuch
struct TrainExerciseView: View {
    let exercise: Exercise
    /// Aus der Übungs-Bibliothek: mit dem Weg ins Kraft-Logbuch
    var log = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(exercise.name).font(HUDFont.title).foregroundColor(Palette.text).lineLimit(2).minimumScaleFactor(0.7)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    ExercisePicture(exercise: exercise)
                    HowTo(exercise: exercise)
                    if log { LogButton(exercise: exercise) }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
    }
}

private struct HowTo: View {
    let exercise: Exercise
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                if exercise.muscles.count > 1 { Label2(text: exercise.muscles) }
                MealNote(text: exercise.purpose, color: Palette.green, size: 15)
                ForEach(Array(exercise.how.enumerated()), id: \.offset) { i, s in MealNote(text: "\(i + 1). \(s)", color: Palette.text, size: 16) }
                if !exercise.tip.isEmpty { MealNote(text: exercise.tip, color: Palette.amber, size: 15) }
            }
        }
    }
}

// MARK: - Vorlieben

struct TrainPrefsView: View {
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var train = TrainPlans.shared
    @ObservedObject private var cloud = Cloud.shared
    @Environment(\.palette) private var pal
    /// Ziele vom Tipp auf eine Gruppe. Das erste, das jemand darin selbst wählt, löst sie ab.
    @State private var auto: [String] = []
    /// Aufgeklappte Gruppen. Am Anfang die mit einem gespeicherten Ziel.
    @State private var shown: [Int]?
    @State private var startIn = 0
    @State private var more: Bool?
    /// Zuletzt gewählte Methode: Bereich und Erklärung
    @State private var about = (area: "", text: "")

    private var age: Int { w.workout.age }
    private var goals: [String] { TrainPlans.goals(train.prefs, age: age) }

    var body: some View {
        MealPage(title: train.plan == nil ? "Trainingsplan" : "Vorlieben", photo: .training) {
            goalPanel
            weekPanel
            placePanel
            carePanel
            Button(open ? "Weniger einstellen" : "Bereiche und Methoden selbst wählen") { withAnimation(.easeOut(duration: 0.2)) { more = !open } }.buttonStyle(HUDButtonStyle())
            if open { areaPanel; methodPanel }
            create
        }
    }

    /// Alles Weitere ist freiwillig. Ist schon etwas gewählt, steht es gleich offen da.
    private var open: Bool {
        let p = train.prefs
        return more ?? (!p.areas.isEmpty || !p.focus.isEmpty || !p.methods.isEmpty || p.split != "auto")
    }

    private func chips(_ list: [(String, String)], _ on: @escaping (String) -> Bool, color: Color? = nil, _ tap: @escaping (String) -> Void) -> some View {
        WrapLayout { ForEach(list, id: \.0) { x in Chip(text: x.1, on: on(x.0), color: color) { tap(x.0) } } }
    }
    private func group<C: View>(_ title: String, _ text: String = "", @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(text: title)
            Panel { VStack(alignment: .leading, spacing: 13) { if !text.isEmpty { MealNote(text: text) }; content() } }
        }
    }
    private func note(_ hint: String) -> some View {
        TextField(hint, text: Binding(get: { train.prefs.note }, set: { train.prefs.note = String($0.prefix(300)) })).textFieldStyle(HUDFieldStyle())
    }

    private var goalPanel: some View {
        let mine = goals
        let pick = GoalPick(goals: mine, auto: auto, open: shown ?? mine.map(GoalPick.group))
        let all = TrainPlans.goalGroups
        let used = Set(mine.map(GoalPick.group))
        return group("Was sind deine Ziele?", "Wähle bis zu \(GoalPick.limit), auch aus verschiedenen Gruppen. Nichts gewählt heißt: von allem etwas.") {
            chips(all.indices.map { ("\($0)", all[$0].name) }, { used.contains(Int($0) ?? -1) }, color: Hue.training) { choose(pick.theme(Int($0) ?? 0)) }
            ForEach(all.indices.filter { used.contains($0) || pick.open.contains($0) }, id: \.self) { i in goalChips(all[i], pick) }
            goalSummary(mine.map(TrainPlans.goal))
        }
    }
    private func choose(_ s: GoalPick?) {
        guard let s = s else { Router.shared.flash("Drei Ziele sind genug, sonst kommt jedes zu kurz. Nimm erst eins weg."); return }
        auto = s.auto; shown = s.open
        train.setGoals(s.goals)
    }
    /// Eine aufgeklappte Gruppe: ihre Ziele, bei „Eigenes“ das Wunschfeld
    private func goalChips(_ g: TrainGoalGroup, _ pick: GoalPick) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Label2(text: g.name)
            if g.goals.count > 1 { chips(g.goals.filter { age >= $0.age }.map { ($0.id, $0.name) }, { pick.goals.contains($0) }) { choose(pick.goal($0)) } }
            else { note("Z. B. ein Klettersteig im Juli") }
        }
    }
    /// Was gewählt ist und was es bringt
    private func goalSummary(_ l: [TrainGoal]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if l.isEmpty {
                goalTitle("Von allem etwas")
                MealNote(text: "Kraft, Ausdauer, Beweglichkeit und Gleichgewicht, gut verteilt.", size: 15)
            } else if l.count == 1 {
                goalTitle("Dein Ziel: \(l[0].name)")
                MealNote(text: goalAbout(l[0]), size: 15)
            } else {
                goalTitle("Deine \(l.count) Ziele")
                MealNote(text: "Die KI verteilt sie auf deine Trainingstage.", size: 15)
                ForEach(l) { g in
                    VStack(alignment: .leading, spacing: 2) { goalTitle(g.name); MealNote(text: goalAbout(g), size: 15) }
                        .padding(.leading, 12)
                        .overlay(alignment: .leading) { Rectangle().fill(pal.accent).frame(width: 3) }
                }
            }
        }
    }
    private func goalTitle(_ s: String) -> some View { Text(s).font(HUDFont.body(16, bold: true)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true) }
    private func goalAbout(_ g: TrainGoal) -> String {
        if g.id != "eigen" { return g.about }
        let empty = train.prefs.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return empty ? "Beschreib oben kurz, was du vorhast. Ohne Text kann die KI dieses Ziel nicht einplanen." : "So, wie du es beschrieben hast."
    }

    private var weekPanel: some View {
        group("Deine Woche") {
            Label2(text: "An welchen Tagen?")
            HStack(spacing: 5) {
                ForEach(Array(["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"].enumerated()), id: \.offset) { i, d in
                    let on = train.prefs.days.contains(i), c = pal.accent
                    Button {
                        let l = (0..<7).filter { train.prefs.days.contains($0) != ($0 == i) }
                        if !l.isEmpty { train.prefs.days = l }
                    } label: {
                        Text(d).font(HUDFont.body(15, bold: on)).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 44)
                            .background(on ? c.opacity(0.22) : Palette.fill).clipShape(ChamferShape(cut: 12))
                            .overlay(ChamferShape(cut: 12).stroke(on ? c : .clear, lineWidth: 1.5))
                    }
                    .buttonStyle(SoftPress()).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if goals.count > train.prefs.days.count {
                MealNote(text: train.prefs.weeks > 1 ? "Du hast mehr Ziele als Trainingstage. Woche A und B setzen deshalb andere Schwerpunkte." : "Du hast mehr Ziele als Trainingstage. Nicht jedes bekommt dann eine eigene Einheit.", color: Palette.amber, size: 15)
            }
            Stepper(value: $train.prefs.minutes, in: 10...120, step: 5) { Text("Zeit je Training: \(train.prefs.minutes) min").font(HUDFont.body(16)).foregroundColor(Palette.text) }
            Label2(text: "Wie viele Wochen?")
            Segmented(options: [1, 4, 8, 12].map { ($0, "\($0)") }, selection: $train.prefs.weeks)
            Label2(text: "Wie fit bist du?")
            Segmented(options: TrainPlans.levels, selection: $train.prefs.level)
        }
    }

    private var placePanel: some View {
        let p = train.prefs
        return group("Wo trainierst du?") {
            Segmented(options: TrainPlans.places, selection: $train.prefs.place)
            if p.place == "studio" { MealNote(text: "Im Studio plant die KI mit allen Geräten.") }
            else { Label2(text: "Was hast du da?"); chips(TrainPlans.gear, { p.gear.contains($0) }) { train.prefs.gear.flip($0) } }
            if p.areas.isEmpty || p.areas.contains("ausdauer") {
                Label2(text: "Ausdauer am liebsten mit")
                chips(TrainPlans.sports.filter { $0.2.isEmpty || p.place == "studio" || p.gear.contains($0.2) }.map { ($0.0, $0.1) }, { p.sports.contains($0) }) { train.prefs.sports.flip($0) }
            }
        }
    }

    private var carePanel: some View {
        group("Worauf achten?") {
            Label2(text: "Das möchte ich schonen")
            chips(TrainPlans.avoid, { train.prefs.avoid.contains($0) }, color: Palette.red) { train.prefs.avoid.flip($0) }
            if !goals.contains("eigen") { note("Noch ein Wunsch? Z. B. samstags Yoga") }
            Label2(text: "Start")
            Segmented(options: [(0, "Heute"), (1, "Morgen"), (2, "Montag")], selection: $startIn)
        }
    }

    private var areaPanel: some View {
        group("Bereiche", "Nichts gewählt heißt: passend zu deinen Zielen.") {
            chips(TrainPlans.areas, { train.prefs.areas.contains($0) }) { train.prefs.areas.flip($0) }
            Label2(text: "Schwerpunkt am Körper")
            chips(TrainPlans.parts, { train.prefs.focus.contains($0) }) { train.prefs.focus.flip($0) }
            if train.prefs.areas.isEmpty || train.prefs.areas.contains("kraft") {
                Label2(text: "Krafttraining aufteilen")
                chips(TrainPlans.splits, { train.prefs.split == $0 }) { train.prefs.split = $0 }
            }
        }
    }

    private var methodPanel: some View {
        group("Trainingsmethoden", "Nichts gewählt heißt: Die KI wechselt durch alle, die zu dir und deinen Zielen passen.") {
            ForEach(TrainPlans.areas, id: \.0) { a in
                Label2(text: a.1)
                chips(TrainPlans.methods.filter { $0.area == a.0 }.map { ($0.id, $0.name) }, { train.prefs.methods.contains($0) }) { m in
                    train.prefs.methods.flip(m)
                    guard train.prefs.methods.contains(m), let x = TrainPlans.method(m) else { about = ("", ""); return }
                    let late = TrainPlans.possible(x, train.prefs, age: age) ? "" : age < x.age ? " Die KI plant das erst ab \(x.age) Jahren ein." : " Die KI plant das erst ab „Geübt“ ein."
                    about = (a.0, "\(x.name): \(x.about)\(late)")
                }
                if about.area == a.0 { MealNote(text: about.text, color: Palette.text, size: 15) }
            }
        }
    }

    @ViewBuilder private var create: some View {
        let has = train.plan != nil
        if !train.error.isEmpty { MealNote(text: train.error, color: Palette.amber, size: 15) }
        Button(!cloud.loggedIn ? "Anmelden und Plan erstellen" : train.busy == "plan" ? "Die KI plant …" : has ? "Neuen Plan erstellen" : "Plan erstellen") {
            let cal = Calendar.current, today = cal.startOfDay(for: Date())
            let start = cal.date(byAdding: .day, value: [0, 1, 7 - TrainRules.weekday(today)][startIn], to: today) ?? today
            needAI { train.create(w, from: start) { Router.shared.leave(.trainVorlieben) } }
        }
        .buttonStyle(HUDButtonStyle(filled: true)).disabled(!train.busy.isEmpty)
        if train.busy == "plan" { MealNote(text: "Das dauert meist unter einer halben Minute. Lass DigiFit solange offen.") }
        if has { MealNote(text: "Der neue Plan ersetzt den jetzigen. Deine Trainings und Sätze bleiben gespeichert.") }
        SafetyNote()
        MealNote(text: "Beim Planen gehen diese Angaben, auch was du schonen möchtest, dein Alter und eine kurze Zusammenfassung deiner Tageswerte über den DigiFit-Server an Claude (Anthropic, USA). Gespeichert ist der Plan nur auf deinem iPhone.", size: 13)
    }
}

// MARK: - Geführtes Training

struct TrainPlayerView: View {
    let ref: TrainDay
    let light: Bool
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var run = TrainRun.shared
    @Environment(\.palette) private var pal
    @Environment(\.dismiss) private var dismiss
    @State private var ask = false
    @State private var rated: Int?

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    header
                    if run.finished { finished }
                    else if run.steps.indices.contains(run.index) { step(run.steps[run.index]) }
                    else { MealNote(text: "Diese Einheit gibt es nicht mehr.", size: 16) }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .onAppear { run.prepare(ref.week, ref.day, light: light, w) }
        .onChange(of: run.running) { UIApplication.shared.isIdleTimerDisabled = $0 }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var header: some View {
        HStack {
            Text(run.session?.title ?? "Training").font(HUDFont.display(16, black: true)).foregroundColor(Palette.text).lineLimit(2).minimumScaleFactor(0.8)
            Spacer()
            Button(run.finished ? "Fertig" : "Abbrechen") { if run.started { ask = true } else { leave() } }.buttonStyle(HUDButtonStyle()).frame(width: 120)
                .alert("Training abbrechen?", isPresented: $ask) {
                    Button("Weitermachen", role: .cancel) {}
                    Button("Training abbrechen", role: .destructive) { leave() }
                } message: { Text("Das Training wird nicht gespeichert. Eingetragene Sätze bleiben.") }
        }
    }
    private func leave() { run.stop(save: false); run.close(); dismiss() }

    private func title(_ x: TrainStep) -> String { x.hint == "amrap" ? "So viele Runden wie möglich" : x.kind == .work ? Catalog.exercise(x.ex).name : x.label }

    private func top(_ x: TrainStep, _ s: TrainSession?) -> String {
        let block = s.flatMap { $0.blocks.indices.contains(x.block) ? $0.blocks[x.block] : nil }
        var out = [x.kind == .cardio ? TrainPlans.sportName(s?.sport ?? "") : block.map(TrainPlans.methodName) ?? ""]
        if x.kind == .cardio { out.append("\(x.round) von \(x.rounds)") }
        else if x.kind == .work && x.rounds > 1 {
            out.append((x.method == "emom" ? "Minute" : TrainRules.setMethods.contains(x.method) ? "Satz" : "Runde") + " \(x.round) von \(x.rounds)")
        }
        if x.side > 0 { out.append(x.side == 1 ? "links" : "rechts") }
        return out.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func hint(_ x: TrainStep) -> String? {
        guard x.kind == .work else { return nil }
        if x.hint == "drop" { return "Etwa ein Viertel weniger Gewicht, ohne Pause weiter." }
        switch x.method {
        case "slow": return "4 Sekunden senken, 1 halten, zügig hoch."
        case "heavy": return "Schwer, aber jede Wiederholung sauber."
        case "pyramid" where x.round > 1: return "Etwas mehr Gewicht als eben."
        default: return nil
        }
    }

    @ViewBuilder private func step(_ x: TrainStep) -> some View {
        let next = run.steps.dropFirst(run.index + 1).first { $0.kind != .rest }
        let shown = x.kind == .rest ? next : x, e = shown.flatMap { $0.ex.isEmpty || $0.hint == "amrap" ? nil : Catalog.exercise($0.ex) }
        let byTap = x.secs == 0 && run.running
        ProgressView(value: min(1, (Double(run.index) + (x.secs > 0 ? 1 - Double(run.left) / Double(x.secs) : 0)) / Double(run.steps.count))).tint(pal.accent)
        Group {
            Text(top(x, run.session)).font(HUDFont.body(15)).foregroundColor(Palette.dim).multilineTextAlignment(.center)
            Text(title(x)).font(HUDFont.display(26, black: true)).foregroundColor(x.kind == .cardio ? zoneColor(x.zone) : pal.accent).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if x.secs > 0 { big(x.secs >= 100 ? clock(run.left) : "\(run.left)") }
            if x.reps > 0 {
                if x.secs > 0 { Text("\(x.reps) Wiederholungen, dann Pause bis zur vollen Minute").font(HUDFont.display(17)).foregroundColor(Palette.text).multilineTextAlignment(.center) }
                else { big("\(x.reps) ×") }
            }
            if let h = hint(x) { Text(h).font(HUDFont.body(16)).foregroundColor(Palette.amber).multilineTextAlignment(.center) }
            if let b = w.bpm { Text("\(b) BPM").font(HUDFont.mono(14)).foregroundColor(pal.hot) }
        }
        Group { if x.kg { weight }; if x.hint == "amrap" { laps(x) } }
        HStack(spacing: 10) {
            Button(!run.started ? "Start" : byTap ? "Satz fertig" : run.running ? "Pause" : "Weiter") { if byTap { run.next() } else { run.toggle() } }.buttonStyle(HUDButtonStyle(filled: true))
            Button("Überspringen") { run.next(skip: true) }.buttonStyle(HUDButtonStyle())
        }
        if x.kind == .rest, let n = next { Text("Danach: \(title(n))" + (n.secs == 0 ? ", \(n.reps) ×" : "")).font(HUDFont.body(16)).foregroundColor(Palette.text).multilineTextAlignment(.center) }
        if let e { ExercisePicture(exercise: e).id(e.id).frame(maxHeight: 230); HowTo(exercise: e) }
        if x.kind != .rest, let n = next { MealNote(text: "Danach: \(title(n))", size: 15) }
        if run.started { Button("Jetzt beenden und speichern") { run.stop(save: true) }.buttonStyle(HUDButtonStyle()) }
    }

    private func big(_ t: String) -> some View {
        Text(t).font(HUDFont.display(64, black: true)).foregroundColor(Palette.text).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            .shadow(color: AppDesign.current.techy ? pal.accent : .clear, radius: 14)
    }

    private var weight: some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                Stepper { Text("Gewicht: \(run.kg > 0 ? String(format: "%.1f kg", locale: german, run.kg) : "ohne")").font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text) }
                    onIncrement: { run.weigh(1) } onDecrement: { run.weigh(-1) }
                MealNote(text: run.kg > 0 ? "Kommt mit dem Satz ins Kraft-Logbuch." : "Trag dein Gewicht ein, dann merkt es sich DigiFit für das nächste Mal.", size: 13)
            }
        }
    }

    private func laps(_ x: TrainStep) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                Label2(text: "Eine Runde")
                if let s = run.session, s.blocks.indices.contains(x.block) {
                    ForEach(Array(s.blocks[x.block].items.enumerated()), id: \.offset) { _, i in
                        HStack(spacing: 12) {
                            ExerciseStill(id: i.ex).frame(width: 48)
                            Text(Catalog.exercise(i.ex).name).font(HUDFont.body(16)).foregroundColor(Palette.text)
                            Spacer(minLength: 0)
                            Text("\(i.reps) ×").font(HUDFont.body(16)).foregroundColor(Palette.text)
                        }
                    }
                }
                Stepper(value: $run.laps, in: 0...99) { Text("Geschafft: \(run.laps == 1 ? "1 Runde" : "\(run.laps) Runden")").font(HUDFont.body(16)).foregroundColor(Palette.text) }
            }
        }
    }

    @ViewBuilder private var finished: some View {
        if run.tooShort {
            SectionTitle(text: "Noch nicht gezählt")
            MealNote(text: "Das war weniger als eine Minute. Die Einheit bleibt offen, du kannst sie jederzeit neu starten.", color: Palette.text, size: 17)
            Button("Zurück") { leave() }.buttonStyle(HUDButtonStyle(filled: true))
        } else {
            Text("Geschafft!").font(HUDFont.display(36, black: true)).foregroundColor(Palette.green).padding(.top, 32)
            FinishedInfo(workout: w.workout, kcal: run.kcal)
            if run.sets > 0 { MealNote(text: run.sets == 1 ? "1 Satz steht im Kraft-Logbuch." : "\(run.sets) Sätze stehen im Kraft-Logbuch.") }
            if let s = run.session, !run.extra {
                Panel {
                    VStack(alignment: .leading, spacing: 10) {
                        Label2(text: "Wie war es?")
                        Segmented(options: [(1, "Zu leicht"), (0, "Passt"), (-1, "Zu schwer")], selection: Binding(get: { rated ?? 9 }, set: { r in
                            // Umentscheiden: erst die alte Rückmeldung zurücknehmen
                            if let old = rated { TrainPlans.shared.rate(s, -old) }
                            rated = r; TrainPlans.shared.rate(s, r)
                        }))
                        MealNote(text: rated == 1 ? "Gut, die nächsten Einheiten in diesem Bereich werden etwas schwerer." : rated == -1 ? "Danke, die nächsten Einheiten in diesem Bereich werden etwas leichter."
                                 : rated == 0 ? "Prima, dann bleibt es so." : "Der Plan passt sich an.")
                    }
                }
            }
            Button("Fertig") { leave() }.buttonStyle(HUDButtonStyle(filled: true))
        }
    }
}

/// Beobachtet das Training selbst, weil das Ergebnis erst nach dem Speichern kommt
private struct FinishedInfo: View {
    @ObservedObject var workout: WorkoutSession
    let kcal: Double
    var body: some View { Text(workout.result.isEmpty ? "\(Int(kcal).formatted()) kcal" : workout.result).font(HUDFont.body(17)).foregroundColor(Palette.text).multilineTextAlignment(.center) }
}
