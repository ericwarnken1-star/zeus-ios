import SwiftUI
import AVFoundation

/// Reiter TRAINING: freies Training mit Pulszonen, Mini-Workouts, Geräte & Übungen.
struct TrainingTab: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @State private var showWorkout = false
    @State private var mini: MiniWorkout?
    @State private var showGym = false
    @State private var showExercises = false
    @State private var showRun = false
    @State private var showStrength = false
    @State private var showFlow = false
    @State private var showBreath = false
    @State private var showRoutes = false
    @State private var sport = Sports.recent.first ?? Sports.by("run")
    @State private var picking = false
    @State private var late = false
    @ObservedObject private var run = RunSession.shared
    @ObservedObject private var pro = Pro.shared

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    PhotoSpace(.training, bar: false)
                    TabHeader(title: "Training", subtitle: "Pulszonen · Mini-Workouts · Geräte")
                    hero
                    HStack(spacing: 10) {
                        ForEach(quick) { sp in SportIconTile(sport: sp, active: sp.id == sport.id) { withAnimation(.easeOut(duration: 0.25)) { sport = sp } } }
                    }
                    AfterTrainingLink()
                    PlanCard()
                    SectionTitle(text: "Letzte Trainings")
                    RecentWorkouts()
                    AskCard(symbol: Dest.nachtragen.symbol, color: Hue.steps, text: "Training vergessen? Hier nachtragen") { late = true }
                    ShoeLine()
                    SectionTitle(text: "Kraft, Atem und Routen")
                    HStack(spacing: 10) {
                        ToolTile(symbol: "figure.strengthtraining.traditional", color: Hue.steps, text: "Übungen") { showExercises = true }
                        ToolTile(symbol: "dumbbell.fill", color: Hue.stress, text: "Kraft-Logbuch", locked: !pro.isPro) { showStrength = true }
                    }
                    HStack(spacing: 10) {
                        ToolTile(symbol: "wind", color: Hue.breath, text: "Atmen") { showBreath = true }
                        ToolTile(symbol: "map.fill", color: Hue.distance, text: "Routen", locked: !pro.isPro) { showRoutes = true }
                    }
                    AskCard(symbol: Dest.rekorde.symbol, color: Hue.level, text: "Rekorde und Duelle") { Router.shared.open(.rekorde) }
                    SectionTitle(text: "Mini-Workouts für den Alltag")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) { ForEach(Catalog.minis) { m in MiniCard(workout: m) { mini = m } } }.padding(.horizontal, 16)
                    }
                    .padding(.horizontal, -16)
                    SectionTitle(text: "Geräte & Übungen")
                    AskCard(symbol: "camera.viewfinder", color: Hue.calories, text: "Gerät fotografieren oder wählen") { showGym = true }
                    Text("Mach ein Foto von einem Gerät im Studio. Die App zeigt dir passende Übungen, welche Muskeln sie trainieren und wofür sie gut sind.")
                        .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .fullScreenCover(isPresented: $showWorkout) { WorkoutView(session: w.workout).clockVeil().environmentObject(w).environment(\.palette, pal) }
        .fullScreenCover(item: $mini) { MiniPlayer(workout: $0).environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $late) { NavigationStack { AddWorkoutView(asSheet: true) }.environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $showGym) { GymView().environment(\.palette, pal) }
        .sheet(isPresented: $showExercises) { ExercisesView().environment(\.palette, pal) }
        .fullScreenCover(isPresented: $showRun) { RunView(go: true).clockVeil().environmentObject(w).environment(\.palette, pal) }
        .fullScreenCover(isPresented: $showFlow) { LiftFlowView().clockVeil().environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $showStrength) { ProGate("Kraft-Logbuch") { StrengthView() }.environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $showRoutes) { ProGate("Routen") { RoutesView() }.environmentObject(w).environment(\.palette, pal) }
        .fullScreenCover(isPresented: $showBreath) { BreathView().environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $picking) { SportPicker(selected: $sport).environment(\.palette, pal) }
    }

    /// Vier Sportarten zum schnellen Wechseln: die zuletzt genutzten, aufgefüllt mit beliebten
    private var quick: [Sport] {
        var out: [Sport] = []
        for s in Sports.recent + ["run", "cycle", "strength", "walk"].map(Sports.by) where !out.contains(where: { $0.id == s.id }) { out.append(s) }
        return Array(out.prefix(4))
    }

    /// Große Karte: Sportart wählen und loslegen. Läuft schon ein Training, führt sie dorthin zurück.
    private var hero: some View {
        let free = w.workout.running, busy = run.running || free
        let sp = run.running ? run.sport : free ? w.workout.sport : sport
        return HeroCard(colors: AppDesign.current.techy ? [pal.accent.opacity(0.55), Color(hex: 0x041420)] : sp.colors, symbol: sp.symbol) {
            VStack(alignment: .leading, spacing: 10) {
                Button { picking = true } label: {
                    Label("Alle \(Sports.all.count) Sportarten", systemImage: "square.grid.2x2.fill").font(HUDFont.ui(14, .semibold))
                        .padding(.horizontal, 14).frame(minHeight: 38)
                        .background(Capsule().fill(.white.opacity(0.22))).overlay(Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 1))
                }
                .buttonStyle(SoftPress()).disabled(busy).opacity(busy ? 0 : 1)
                Spacer(minLength: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sp.name).font(HUDFont.ui(34, .bold)).lineLimit(1).minimumScaleFactor(0.5)
                    Text(busy ? "Dein Training läuft" : sp.gps ? "Mit Karte, Strecke und Puls" : "Mit Pulszonen und Kalorien").font(HUDFont.ui(15, .medium)).opacity(0.85)
                }
                Button(busy ? "Zum Training" : "Los geht’s") { start(sp, gps: run.running || (!free && sp.gps)) }.buttonStyle(HeroButtonStyle())
                if !busy && sp.gps { Button("Ohne GPS, nur mit Puls") { start(sp, gps: false) }.buttonStyle(HeroButtonStyle(quiet: true)) }
            }
            .foregroundColor(.white)
        }
    }

    /// Öffnet die Vorbereitung mit der gewählten Sportart, mit GPS läuft gleich der Countdown. Läuft das Krafttraining Satz für Satz, geht es dort weiter.
    private func start(_ sp: Sport, gps: Bool) {
        if !gps && w.workout.running && LiftFlow.shared.state != nil { showFlow = true; return }
        Sports.used(sp)
        if gps {
            if !run.running { run.sport = sp }
            showRun = true
        } else {
            if !w.workout.running { w.workout.sport = sp }
            showWorkout = true
        }
    }
}

struct TabHeader: View {
    @Environment(\.palette) var pal
    let title: String
    var subtitle = ""
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(HUDFont.largeTitle).tracking(HUDFont.wide(3)).textCase(HUDFont.textCase).foregroundColor(Palette.text)
                    .shadow(color: AppDesign.current.techy ? pal.accent : PagePhoto.on ? .black.opacity(0.7) : .clear, radius: 6)
                if !subtitle.isEmpty && AppDesign.current.techy { Text(subtitle).font(HUDFont.mono(10, bold: false)).tracking(2).textCase(.uppercase).foregroundColor(PagePhoto.on ? Palette.text : Palette.dim) }
            }
            Spacer()
        }.padding(.top, 8)
    }
}

// MARK: - Geführtes Mini-Workout
struct MiniPlayer: View {
    let workout: MiniWorkout
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var index = 0
    @State private var left = 0
    @State private var running = false
    @State private var finished = false
    @State private var ask = false
    @State private var timer: Timer?
    @State private var kcal = 0.0
    @State private var started = false
    /// Läuft schon ein freies Training, zählt dieses weiter und wird hier weder angehalten noch beendet
    @State private var own = false

    private var step: MiniStep { workout.steps[min(index, workout.steps.count - 1)] }
    private var ex: Exercise { Catalog.exercise(step.exercise) }

    var body: some View {
        ZStack {
            HUDBackground()
            VStack(spacing: 16) {
                HStack {
                    Text(workout.name).font(HUDFont.display(16, black: true)).foregroundColor(Palette.text)
                    Spacer()
                    Button(finished ? "Fertig" : "Abbrechen") {
                        if started && !finished { if running { pause() }; ask = true } else { dismiss() }
                    }
                    .buttonStyle(HUDButtonStyle()).frame(width: 120)
                    .alert("Workout beenden?", isPresented: $ask) {
                        Button("Weitermachen", role: .cancel) { start() }
                        Button("Beenden", role: .destructive) { stop(save: false); dismiss() }
                    } message: { Text(own ? "Was du bis jetzt geschafft hast, wird gespeichert." : "Dein laufendes Training zählt weiter.") }
                }
                ProgressView(value: Double(index) + (step.seconds > 0 ? 1 - Double(left) / Double(step.seconds) : 0), total: Double(workout.steps.count)).tint(pal.accent)
                if finished {
                    Spacer()
                    Text("Geschafft!").font(HUDFont.display(36, black: true)).foregroundColor(Palette.green).shadow(color: Palette.green, radius: 12)
                    Text(!own || w.workout.result.isEmpty ? "\(Int(kcal).formatted()) kcal" : w.workout.result).font(HUDFont.body(17)).multilineTextAlignment(.center)
                    Spacer()
                } else {
                    Text(ex.name).font(HUDFont.display(26, black: true)).foregroundColor(pal.accent).multilineTextAlignment(.center)
                    Text("\(left)").font(HUDFont.display(64, black: true)).foregroundColor(Palette.text).monospacedDigit().shadow(color: AppDesign.current.techy ? pal.accent : .clear, radius: 14)
                    if let b = w.bpm { Text("\(b) BPM").font(HUDFont.mono(14)).foregroundColor(pal.hot) }
                    // gibt auf kleinen iPhones als Erstes Platz ab
                    ExercisePicture(exercise: ex).id(ex.id).frame(minHeight: 80, maxHeight: 210).layoutPriority(-1)
                    Panel {
                        VStack(alignment: .leading, spacing: 6) {
                            Label2(text: ex.muscles)
                            ForEach(Array(ex.how.enumerated()), id: \.offset) { i, s in
                                Text("\(i + 1). \(s)").font(HUDFont.body(16))
                            }
                            if !ex.tip.isEmpty { Text(ex.tip).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                        }
                    }
                    if index + 1 < workout.steps.count {
                        Text("Danach: \(Catalog.exercise(workout.steps[index + 1].exercise).name)").font(HUDFont.mono(11)).foregroundColor(Palette.dim)
                    }
                    Spacer()
                    HStack(spacing: 10) {
                        Button(running ? "Pause" : started ? "Weiter" : "Start") { running ? pause() : start() }
                            .buttonStyle(HUDButtonStyle(filled: true))
                        Button("Überspringen") { next() }.buttonStyle(HUDButtonStyle())
                    }
                }
            }
            .padding(16).frame(maxWidth: 480)
        }
        .onAppear { left = workout.steps.first?.seconds ?? 30 }
        .onDisappear { timer?.invalidate() }
    }

    private func say(_ s: String) { Speaker.shared.say(s) }

    private func start() {
        if !started {
            started = true; own = !w.workout.running
            if own { w.workout.kind = .hiit; w.workout.begin(steps: w.steps, meters: w.meters) }
            say(ex.name)
        } else if own && w.workout.paused { w.workout.togglePause() }
        running = true
        UIApplication.shared.isIdleTimerDisabled = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in tick() }
    }
    private func pause() { running = false; timer?.invalidate(); if own && w.workout.running && !w.workout.paused { w.workout.togglePause() } }

    private func tick() {
        let weight = Double(w.workout.weight)
        kcal += ex.met * 3.5 * weight / 200 / 60   // MET-Formel, pro Sekunde
        left -= 1
        if left == 3 { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        if left <= 0 { next() }
    }

    private func next() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if index + 1 >= workout.steps.count { stop(save: true); return }
        index += 1; left = step.seconds
        say(step.exercise == "rest" ? "Pause" : ex.name)
    }

    private func stop(save: Bool) {
        timer?.invalidate(); running = false
        UIApplication.shared.isIdleTimerDisabled = false
        guard started else { return }
        if save {
            finished = true; say("Geschafft. Stark!")
            if own { w.workout.fallbackKcal = kcal; w.workout.finish(steps: w.steps, meters: nil, notify: false) }
            Badges.shared.record(.workout)
            Plans.shared.miniFinished(workout.id)
        } else if own {
            w.workout.finish(steps: nil, meters: nil, notify: false)  // kurzes Training trotzdem gespeichert
        }
    }
}

// MARK: - Geräte
struct GymView: View {
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var camera = false
    @State private var pending: UIImage?   // wird ausgewertet, sobald die Kamera zu ist
    @State private var photo: UIImage?
    @State private var matches: [GymVision.Match] = []
    @State private var source = ""
    @State private var tip = ""
    @State private var busy = false
    @State private var selected: Equipment?
    @State private var logEx: Exercise?

    var body: some View {
        Group {
            ZStack {
                HUDBackground()
                ScrollView {
                    VStack(spacing: 14) {
                        PhotoSpace(.training)
                        HStack {
                            Text("Geräte").font(HUDFont.title).foregroundColor(Palette.text)
                            Spacer()
                            Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                        }
                        Button { camera = true } label: { Label("Foto machen", systemImage: "camera.fill") }.buttonStyle(HUDButtonStyle(filled: true))
                        if let photo {
                            Image(uiImage: photo).resizable().scaledToFit().frame(maxHeight: 200).clipShape(ChamferShape())
                            if busy { ProgressView().tint(pal.accent) }
                            if !matches.isEmpty {
                                Label2(text: "Erkannt (\(source))")
                                if !tip.isEmpty { Label(tip, systemImage: "sparkles").font(HUDFont.body(15)).foregroundColor(Palette.text) }
                                if let best = matches.first?.equipment { result(best) }
                            } else if !busy {
                                Text("Nicht sicher erkannt. Wähl das Gerät unten aus der Liste.").font(HUDFont.body(14)).foregroundColor(Palette.amber)
                            }
                        }
                        SectionTitle(text: "Alle Geräte")
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(Catalog.equipment) { e in EquipmentTile(equipment: e) { selected = e } }
                        }
                        Text("Bist du angemeldet und hast der KI zugestimmt, erkennt der Coach das Gerät und erklärt es dir. Sonst erkennt das iPhone es selbst, ohne dass das Foto das Gerät verlässt.")
                            .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    }
                    .padding(16)
                }
            }
            .sheet(isPresented: $camera, onDismiss: { if let p = pending { pending = nil; check(p) } }) { CameraPicker { pending = $0 }.ignoresSafeArea() }
            .sheet(item: $selected) { EquipmentDetail(equipment: $0).environment(\.palette, pal) }
            .sheet(item: $logEx) { ex in ProGate("Kraft-Logbuch") { LiftLogger(exercise: ex) }.environment(\.palette, pal) }
            .onAppear {
                // Bildschirmfotos: Scan-Ergebnis ohne Kamera zeigen
                guard Screenshots.active, matches.isEmpty, let ids = UserDefaults.standard.string(forKey: "gym.test") else { return }
                photo = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 160)).image { c in UIColor.darkGray.setFill(); c.fill(CGRect(x: 0, y: 0, width: 400, height: 160)) }
                matches = ids.split(separator: ",").compactMap { id in Catalog.equipment.first { $0.id == id }.map { GymVision.Match(equipment: $0, score: 1) } }
                source = "iPhone-Erkennung"
            }
        }
    }

    /// Wahrscheinlichstes Gerät gleich mit allen Übungen, die anderen Vorschläge darunter
    @ViewBuilder private func result(_ best: Equipment) -> some View {
        SectionTitle(text: best.name)
        Text(best.summary).font(HUDFont.body(16)).foregroundColor(Palette.dim).frame(maxWidth: .infinity, alignment: .leading)
        PictureHint()
        LazyVStack(spacing: 14) { ForEach(best.exercises) { ex in ExerciseCard(ex: ex) { logEx = ex } } }
        if matches.count > 1 {
            SectionTitle(text: "Doch ein anderes Gerät?")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(matches.dropFirst()) { m in EquipmentTile(equipment: m.equipment) { selected = m.equipment } }
            }
        }
    }

    /// Mit Konto erst nach der KI-Zustimmung fragen, ohne sie erkennt das iPhone das Gerät selbst
    private func check(_ img: UIImage) {
        photo = img; matches = []; tip = ""
        guard Cloud.shared.loggedIn else { return analyse(img) }
        busy = true
        Consent.shared.withAI(otherwise: { analyse(img) }) { analyse(img) }
    }

    private func analyse(_ img: UIImage) {
        busy = true; matches = []; tip = ""
        Task { @MainActor in
            let r = await GymVision.identifyWithTip(img)
            matches = r.matches; source = r.source; tip = r.tip; busy = false
        }
    }
}

struct EquipmentDetail: View {
    let equipment: Equipment
    @Environment(\.palette) var pal
    @State private var logEx: Exercise?
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(equipment.name).font(HUDFont.display(22, black: true)).foregroundColor(Palette.text)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    Text(equipment.summary).font(HUDFont.body(16)).foregroundColor(Palette.dim)
                    PictureHint()
                    LazyVStack(spacing: 14) { ForEach(equipment.exercises) { ex in ExerciseCard(ex: ex) { logEx = ex } } }
                }
                .padding(16)
            }
        }
        .sheet(item: $logEx) { ex in ProGate("Kraft-Logbuch") { LiftLogger(exercise: ex) }.environment(\.palette, pal) }
    }
}
