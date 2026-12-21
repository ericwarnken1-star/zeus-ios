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
                    TabHeader(title: "TRAINING", subtitle: "PULSZONEN · MINI-WORKOUTS · GERÄTE")
                    PlanCard(readiness: readiness)
                    HStack(spacing: 10) {
                        Button("GPS-LAUF / RAD") { showRun = true }.buttonStyle(HUDButtonStyle(filled: true))
                        Button("FREIES TRAINING") { showWorkout = true }.buttonStyle(HUDButtonStyle(filled: true))
                    }
                    HStack(spacing: 10) {
                        Button("KRAFT-LOGBUCH") { showStrength = true }.buttonStyle(HUDButtonStyle())
                        Button("ATMEN") { showBreath = true }.buttonStyle(HUDButtonStyle())
                    }
                    Button("ROUTEN-VERZEICHNIS · REKORDE") { showRoutes = true }.buttonStyle(HUDButtonStyle(active: true))
                    SectionTitle(text: "MINI-WORKOUTS FÜR DEN ALLTAG")
                    ForEach(Catalog.minis) { m in
                        Button { mini = m } label: {
                            Panel {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(m.name.uppercased()).font(HUDFont.display(14)).foregroundColor(Palette.text)
                                        Text("\(m.goal) · \(m.place)").font(HUDFont.body(14)).foregroundColor(Palette.dim).multilineTextAlignment(.leading)
                                    }
                                    Spacer()
                                    Text("\(m.minutes) MIN").font(HUDFont.mono(12)).foregroundColor(pal.accent)
                                }
                            }
                        }.buttonStyle(.plain)
                    }
                    SectionTitle(text: "GERÄTE & ÜBUNGEN")
                    Button("GERÄT FOTOGRAFIEREN ODER WÄHLEN") { showGym = true }.buttonStyle(HUDButtonStyle(filled: true))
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
                Text(title).font(HUDFont.display(18, black: true)).tracking(3).foregroundColor(Palette.text).shadow(color: pal.accent, radius: 6)
                if !subtitle.isEmpty { Text(subtitle).font(HUDFont.mono(10, bold: false)).tracking(2).foregroundColor(Palette.dim) }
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
                    Text(workout.name.uppercased()).font(HUDFont.display(16, black: true)).foregroundColor(Palette.text)
                    Spacer()
                    Button(finished ? "FERTIG" : "ABBRECHEN") { stop(save: false); dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 120)
                }
                ProgressView(value: Double(index) + (step.seconds > 0 ? 1 - Double(left) / Double(step.seconds) : 0), total: Double(workout.steps.count)).tint(pal.accent)
                if finished {
                    Spacer()
                    Text("GESCHAFFT!").font(HUDFont.display(36, black: true)).foregroundColor(Palette.green).shadow(color: Palette.green, radius: 12)
                    Text(w.workout.result.isEmpty ? "\(Int(kcal)) kcal" : w.workout.result).font(HUDFont.body(17)).multilineTextAlignment(.center)
                    Spacer()
                } else {
                    Text(ex.name.uppercased()).font(HUDFont.display(26, black: true)).foregroundColor(pal.accent).multilineTextAlignment(.center)
                    Text("\(left)").font(HUDFont.display(96, black: true)).foregroundColor(Palette.text).monospacedDigit().shadow(color: pal.accent, radius: 14)
                    if let b = w.bpm { Text("\(b) BPM").font(HUDFont.mono(14)).foregroundColor(pal.hot) }
                    Panel {
                        VStack(alignment: .leading, spacing: 6) {
                            Label2(text: ex.muscles.uppercased())
                            ForEach(Array(ex.how.enumerated()), id: \.offset) { i, s in
                                Text("\(i + 1). \(s)").font(HUDFont.body(16))
                            }
                            if !ex.tip.isEmpty { Text(ex.tip).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                        }
                    }
                    if index + 1 < workout.steps.count {
                        Text("DANACH: \(Catalog.exercise(workout.steps[index + 1].exercise).name.uppercased())").font(HUDFont.mono(11)).foregroundColor(Palette.dim)
                    }
                    Spacer()
                    HStack(spacing: 10) {
                        Button(running ? "PAUSE" : (index == 0 && left == step.seconds ? "START" : "WEITER")) { running ? pause() : start() }
                            .buttonStyle(HUDButtonStyle(filled: true))
                        Button("ÜBERSPRINGEN") { next() }.buttonStyle(HUDButtonStyle())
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
    @State private var key = GymVision.apiKey
    @State private var showKey = false

    var body: some View {
        Group {
            ZStack {
                HUDBackground()
                ScrollView {
                    VStack(spacing: 14) {
                        HStack {
                            Text("GERÄTE").font(HUDFont.display(18, black: true)).foregroundColor(Palette.text)
                            Spacer()
                            Button("FERTIG") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                        }
                        Button("📷 FOTO MACHEN") { camera = true }.buttonStyle(HUDButtonStyle(filled: true))
                        if let photo {
                            Image(uiImage: photo).resizable().scaledToFit().frame(maxHeight: 200).clipShape(ChamferShape())
                            if busy { ProgressView().tint(pal.accent) }
                            if !matches.isEmpty {
                                Label2(text: "ERKANNT (\(source.uppercased())) – TIPPEN ZUM ÖFFNEN")
                                if !tip.isEmpty { Text("✨ " + tip).font(HUDFont.body(15)).foregroundColor(Palette.text) }
                                ForEach(matches) { m in
                                    Button(m.equipment.name.uppercased()) { selected = m.equipment }.buttonStyle(HUDButtonStyle(active: true))
                                }
                            } else if !busy {
                                Text("Nicht sicher erkannt. Wähl das Gerät unten aus der Liste.").font(HUDFont.body(14)).foregroundColor(Palette.amber)
                            }
                        }
                        SectionTitle(text: "ALLE GERÄTE")
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(Catalog.equipment) { e in Button(e.name.uppercased()) { selected = e }.buttonStyle(HUDButtonStyle()) }
                        }
                        DisclosureGroup(isExpanded: $showKey) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Bist du angemeldet, erkennt der Coach das Gerät automatisch und erklärt es dir. Ohne Konto geht es kostenlos auf dem iPhone, oder genauer mit einem eigenen Claude-Schlüssel (ca. 1 Cent pro Foto).")
                                    .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                                SecureField("sk-ant-…", text: $key).textFieldStyle(.roundedBorder)
                                Button("SPEICHERN") { GymVision.apiKey = key }.buttonStyle(HUDButtonStyle())
                            }
                        } label: { Text("KI-ERKENNUNG (OPTIONAL)").font(HUDFont.mono(11)).foregroundColor(Palette.dim) }
                    }
                    .padding(16)
                }
            }
            .sheet(isPresented: $camera) { CameraPicker { img in photo = img; analyse(img) }.ignoresSafeArea() }
            .sheet(item: $selected) { EquipmentDetail(equipment: $0).environment(\.palette, pal) }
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
                        Text(equipment.name.uppercased()).font(HUDFont.display(22, black: true)).foregroundColor(Palette.text)
                        Spacer()
                        Button("FERTIG") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    Text(equipment.summary).font(HUDFont.body(16)).foregroundColor(Palette.dim)
                    ForEach(equipment.exercises) { ex in
                        Panel {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(ex.name.uppercased()).font(HUDFont.display(15)).foregroundColor(pal.accent)
                                Text("MUSKELN: \(ex.muscles)").font(HUDFont.mono(11)).foregroundColor(Palette.text)
                                Text("WOFÜR: \(ex.purpose)").font(HUDFont.body(15)).foregroundColor(Palette.green)
                                ForEach(Array(ex.how.enumerated()), id: \.offset) { i, s in Text("\(i + 1). \(s)").font(HUDFont.body(15)) }
                                if !ex.tip.isEmpty { Text(ex.tip).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                                Text("Empfehlung: 3 Sätze à 8–12 Wiederholungen, 60–90 s Pause.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                                Button("SÄTZE EINTRAGEN") { logEx = ex }.buttonStyle(HUDButtonStyle(active: true))
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .sheet(item: $logEx) { LiftLogger(exercise: $0).environment(\.palette, pal) }
    }
}
