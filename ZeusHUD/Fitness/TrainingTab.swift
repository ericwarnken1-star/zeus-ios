import SwiftUI
import AVFoundation

/// Reiter TRAINING: freies Training mit Pulszonen, Mini-Workouts, Geräte & Übungen.
struct TrainingTab: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @State private var showWorkout = false
    @State private var mini: MiniWorkout?
    @State private var showGym = false
    @State private var showRun = false
    @State private var showStrength = false
    @State private var showBreath = false
    @State private var showRoutes = false
    @State private var readiness: Int?

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    TabHeader(title: "Training", subtitle: "Pulszonen · Mini-Workouts · Geräte")
                    PlanCard(readiness: readiness)
                    HStack(spacing: 10) {
                        Button("GPS-Lauf / Rad") { showRun = true }.buttonStyle(HUDButtonStyle(filled: true))
                        Button("Freies Training") { showWorkout = true }.buttonStyle(HUDButtonStyle(filled: true))
                    }
                    HStack(spacing: 10) {
                        Button("Kraft-Logbuch") { showStrength = true }.buttonStyle(HUDButtonStyle())
                        Button("Atmen") { showBreath = true }.buttonStyle(HUDButtonStyle())
                    }
                    Button("Routen-Verzeichnis · Rekorde") { showRoutes = true }.buttonStyle(HUDButtonStyle(active: true))
                    SectionTitle(text: "Mini-Workouts für den Alltag")
                    ForEach(Catalog.minis) { m in
                        Button { mini = m } label: {
                            Panel {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(m.name).font(HUDFont.display(14)).foregroundColor(Palette.text)
                                        Text("\(m.goal) · \(m.place)").font(HUDFont.body(14)).foregroundColor(Palette.dim).multilineTextAlignment(.leading)
                                    }
                                    Spacer()
                                    Text("\(m.minutes) min").font(HUDFont.mono(12)).foregroundColor(pal.accent)
                                }
                            }
                        }.buttonStyle(.plain)
                    }
                    SectionTitle(text: "Geräte & Übungen")
                    Button("Gerät fotografieren oder wählen") { showGym = true }.buttonStyle(HUDButtonStyle(filled: true))
                    Text("Mach ein Foto von einem Gerät im Studio. Die App zeigt dir passende Übungen, welche Muskeln sie trainieren und wofür sie gut sind.")
                        .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .fullScreenCover(isPresented: $showWorkout) { WorkoutView(session: w.workout).environmentObject(w).environment(\.palette, pal) }
        .fullScreenCover(item: $mini) { MiniPlayer(workout: $0).environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $showGym) { GymView().environment(\.palette, pal) }
        .fullScreenCover(isPresented: $showRun) { RunView().environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $showStrength) { ProGate("Kraft-Logbuch") { StrengthView() }.environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $showRoutes) { ProGate("Routen") { RoutesView() }.environmentObject(w).environment(\.palette, pal) }
        .fullScreenCover(isPresented: $showBreath) { BreathView().environmentObject(w).environment(\.palette, pal) }
        .onAppear {
            readiness = Recovery.compute(history: w.history, live: w.live, liveHR: w.liveHR, age: w.workout.age,
                                         hrv: (today: nil, base: nil), healthResting: [:]).readiness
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
                    .shadow(color: AppDesign.current.techy ? pal.accent : .clear, radius: 6)
                if !subtitle.isEmpty && AppDesign.current.techy { Text(subtitle).font(HUDFont.mono(10, bold: false)).tracking(2).textCase(.uppercase).foregroundColor(Palette.dim) }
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
    @State private var timer: Timer?
    @State private var kcal = 0.0
    private let voice = AVSpeechSynthesizer()

    private var step: MiniStep { workout.steps[min(index, workout.steps.count - 1)] }
    private var ex: Exercise { Catalog.exercise(step.exercise) }

    var body: some View {
        ZStack {
            HUDBackground()
            VStack(spacing: 16) {
                HStack {
                    Text(workout.name).font(HUDFont.display(16, black: true)).foregroundColor(Palette.text)
                    Spacer()
                    Button(finished ? "Fertig" : "Abbrechen") { stop(save: false); dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 120)
                }
                ProgressView(value: Double(index) + (step.seconds > 0 ? 1 - Double(left) / Double(step.seconds) : 0), total: Double(workout.steps.count)).tint(pal.accent)
                if finished {
                    Spacer()
                    Text("Geschafft!").font(HUDFont.display(36, black: true)).foregroundColor(Palette.green).shadow(color: Palette.green, radius: 12)
                    Text(w.workout.result.isEmpty ? "\(Int(kcal)) kcal" : w.workout.result).font(HUDFont.body(17)).multilineTextAlignment(.center)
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
                        Button(running ? "Pause" : (index == 0 && left == step.seconds ? "Start" : "Weiter")) { running ? pause() : start() }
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

    private func say(_ s: String) {
        let u = AVSpeechUtterance(string: s); u.voice = AVSpeechSynthesisVoice(language: "de-DE"); voice.speak(u)
    }

    private func start() {
        if index == 0 && left == step.seconds && !w.workout.running {
            w.workout.kind = .hiit
            w.workout.begin(steps: w.steps, meters: w.meters)
            say(ex.name)
        } else if w.workout.paused { w.workout.togglePause() }
        running = true
        UIApplication.shared.isIdleTimerDisabled = true
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in tick() }
    }
    private func pause() { running = false; timer?.invalidate(); if !w.workout.paused { w.workout.togglePause() } }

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
        guard w.workout.running else { return }
        if save {
            finished = true; say("Geschafft. Stark!")
            w.workout.fallbackKcal = kcal
            w.workout.finish(steps: w.steps, meters: nil, notify: false)
            Badges.shared.record(.workout)
            Plans.shared.miniFinished(workout.id)
        } else {
            w.workout.finish(steps: nil, meters: nil, notify: false)  // kurzes Training trotzdem gespeichert
        }
    }
}

// MARK: - Geräte
struct GymView: View {
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var camera = false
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
                        HStack {
                            Text("Geräte").font(HUDFont.title).foregroundColor(Palette.text)
                            Spacer()
                            Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                        }
                        Button("📷 Foto machen") { camera = true }.buttonStyle(HUDButtonStyle(filled: true))
                        if let photo {
                            Image(uiImage: photo).resizable().scaledToFit().frame(maxHeight: 200).clipShape(ChamferShape())
                            if busy { ProgressView().tint(pal.accent) }
                            if !matches.isEmpty {
                                Label2(text: "Erkannt (\(source))")
                                if !tip.isEmpty { Text("✨ " + tip).font(HUDFont.body(15)).foregroundColor(Palette.text) }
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
            .sheet(isPresented: $camera) { CameraPicker { img in photo = img; analyse(img) }.ignoresSafeArea() }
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
        ForEach(best.exercises) { ex in ExerciseCard(ex: ex) { logEx = ex } }
        if matches.count > 1 {
            SectionTitle(text: "Doch ein anderes Gerät?")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(matches.dropFirst()) { m in EquipmentTile(equipment: m.equipment) { selected = m.equipment } }
            }
        }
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
                    ForEach(equipment.exercises) { ex in ExerciseCard(ex: ex) { logEx = ex } }
                }
                .padding(16)
            }
        }
        .sheet(item: $logEx) { ex in ProGate("Kraft-Logbuch") { LiftLogger(exercise: ex) }.environment(\.palette, pal) }
    }
}
