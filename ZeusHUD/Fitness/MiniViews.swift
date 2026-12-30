import SwiftUI
import AVFoundation

// Kurz-Trainings: Auswahl mit Fotos, Übersicht vor dem Start, Ablauf mit Film, Ansagen und Signaltönen (Web: js/ui-mini.js, Android: ui/MiniScreens.kt)

/// Kurzer Signalton; `high` = Start oder Ende eines Abschnitts. Musik läuft weiter.
private enum Beep {
    private static func tone(_ hz: Double, _ secs: Double) -> AVAudioPlayer? {
        let rate = 22050, n = Int(Double(rate) * secs)
        var d = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36 + n * 2)); d.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16)); d.append(contentsOf: Array("data".utf8)); put(UInt32(n * 2))
        for i in 0..<n {
            let t = Double(i), fade: Double = min(1, t / 260) * (1 - t / Double(n))
            let wave: Double = sin(2 * Double.pi * hz * t / Double(rate))
            put(Int16(wave * fade * 11000))
        }
        return try? AVAudioPlayer(data: d)
    }
    private static let low = tone(784, 0.12), up = tone(1175, 0.32)
    static func play(_ high: Bool) {
        guard !Screenshots.active, let p = high ? up : low else { return }
        let s = AVAudioSession.sharedInstance()
        if s.category != .playback { try? s.setCategory(.playback, options: [.mixWithOthers]) }
        p.currentTime = 0; p.play()
    }
}

/// Zustand des laufenden Kurz-Trainings. Zählt nach der Uhrzeit, damit nichts nachgeht.
@MainActor final class MiniRun: ObservableObject {
    @Published private(set) var index = 0
    @Published private(set) var left = 0
    @Published private(set) var running = false
    @Published private(set) var started = false
    @Published private(set) var finished = false
    /// Was zuletzt gesagt wurde, steht auch auf dem Bildschirm
    @Published private(set) var said = ""
    /// Ansagen und Töne an
    @Published var voice = UserDefaults.standard.object(forKey: "mini.voice") as? Bool ?? true {
        didSet { UserDefaults.standard.set(voice, forKey: "mini.voice"); if !voice { Speaker.shared.quiet() } }
    }
    private(set) var kcal = 0.0
    /// Läuft schon ein anderes Training, zählt dieses weiter und wird hier weder angehalten noch beendet
    private(set) var own = false
    private(set) var plan: MiniWorkout
    private var ms = 0.0
    private var last = Date()
    private var timer: Timer?
    init(_ w: MiniWorkout) { plan = w; left = w.steps.first?.seconds ?? 0 }

    /// Vom Fertig-Bild aus gleich das nächste Training
    func load(_ w: MiniWorkout) { halt(); plan = w; index = 0; left = w.steps.first?.seconds ?? 0; started = false; finished = false; kcal = 0; said = "" }

    private var sport: Sport { Sports.by(plan.cat == "dehnen" || plan.id == "calm" ? "flex" : plan.cat == "boxen" ? "boxing" : "hiit") }
    private func speak(_ t: String) { guard !t.isEmpty else { return }; said = t; if voice { Speaker.shared.say(t, now: true) } }
    private func cue() { speak(MiniRules.cue(plan.steps, index, left)) }
    private func halt() { timer?.invalidate(); timer = nil; running = false; UIApplication.shared.isIdleTimerDisabled = false }

    func start(_ w: WatchManager) {
        running = true
        if !started {
            started = true; own = !w.workout.running && !RunSession.shared.running
            if own { w.workout.sport = sport; w.workout.begin(steps: w.steps, meters: w.meters) }
            ms = Double(left); cue()
        } else if own && w.workout.paused { w.workout.togglePause() }
        last = Date(); UIApplication.shared.isIdleTimerDisabled = true
        timer?.invalidate()
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self, weak w] _ in MainActor.assumeIsolated { if let self, let w { self.tick(w) } } }
        RunLoop.main.add(t, forMode: .common); timer = t
    }
    func pause(_ w: WatchManager) { tick(w); guard running else { return }; halt(); if own && w.workout.running && !w.workout.paused { w.workout.togglePause() } }

    private func tick(_ w: WatchManager) {
        guard running else { return }
        let now = Date(), dt = min(max(0, now.timeIntervalSince(last)), max(1, ms))
        last = now; ms -= dt
        kcal += Catalog.exercise(plan.steps[index].exercise).met * 3.5 * Double(w.workout.weight) / 200 / 60 * dt   // MET-Formel
        if ms <= 0 { next(w); return }
        let l = Int(ms.rounded(.up))
        if l == left { return }
        left = l
        if l <= 3 { UIImpactFeedbackGenerator(style: .light).impactOccurred(); if voice { Beep.play(false) } }
        cue()
    }
    private func go(_ i: Int) {
        index = i; left = plan.steps[i].seconds; ms = Double(left); last = Date()
        if started { if voice { Beep.play(true) }; cue() }
    }
    func next(_ w: WatchManager) {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if index + 1 >= plan.steps.count { stop(w, done: true) } else { go(index + 1) }
    }
    /// Zurück: erst an den Anfang der Übung, kurz nach dem Start zur Übung davor
    func back() {
        var i = index
        if plan.steps[i].seconds - left < 4 || plan.steps[i].exercise == "rest" { i -= 1; while i > 0 && plan.steps[i].exercise == "rest" { i -= 1 } }
        go(max(0, i))
    }
    /// `done`: bis zum Ende durchgezogen. Vorher beendet zählt nur die Zeit bis dahin.
    func stop(_ w: WatchManager, done: Bool) {
        halt()
        guard started else { return }
        started = false
        if own { w.workout.fallbackKcal = kcal; w.workout.finish(steps: done ? w.steps : nil, meters: nil, notify: false) }
        guard done else { Speaker.shared.quiet(); return }
        finished = true; speak("Geschafft. Stark!")
        Badges.shared.record(.workout); Plans.shared.miniFinished(plan.id)
    }
    /// Bildschirmfotos: mitten in der ersten Übung
    func demo() { started = true; index = min(1, plan.steps.count - 1); left = max(1, plan.steps[index].seconds - 9) }
}

// MARK: - Auswahl

private struct MiniTag: View {
    let text: String
    var body: some View { Text(text).font(HUDFont.ui(13, .semibold)).foregroundColor(.white).padding(.horizontal, 10).padding(.vertical, 4).background(Capsule().fill(.black.opacity(0.55))) }
}
private let miniShade = LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: Color(hex: 0x0b101a).opacity(0.2), location: 0.42), .init(color: Color(hex: 0x0b101a).opacity(0.95), location: 1)], startPoint: .top, endPoint: .bottom)

/// Kurz-Training als Karte mit Foto zum seitlichen Wischen
struct MiniCard: View {
    let workout: MiniWorkout
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) { MiniTag(text: "\(workout.minutes) min"); MiniTag(text: workout.level) }
                Spacer(minLength: 0)
                Text(workout.name).font(HUDFont.ui(18, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                Text(workout.goal).font(HUDFont.ui(13)).opacity(0.9).lineLimit(2).multilineTextAlignment(.leading).minimumScaleFactor(0.8)
            }
            .foregroundColor(.white).padding(14).frame(width: 206, height: 232, alignment: .leading)
            .background { ExercisePhoto(id: workout.cover).overlay(miniShade) }
            .clipShape(ChamferShape())
        }
        .buttonStyle(SoftPress()).accessibilityLabel("\(workout.name), \(workout.minutes) Minuten, \(workout.level). \(workout.goal)")
    }
}

private struct MiniRow: View {
    let list: [MiniWorkout]
    let open: (MiniWorkout) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) { ForEach(list) { m in MiniCard(workout: m) { open(m) } } }.padding(.horizontal, 16)
        }
        .frame(height: 232).padding(.horizontal, -16)
    }
}

/// Reihe mit allen Kurz-Trainings, oben nach Bereich gefiltert
struct MiniShelf: View {
    let open: (MiniWorkout) -> Void
    @State private var cat = ""
    var body: some View {
        VStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { ForEach([(id: "", name: "Alle")] + ExerciseData.miniGroups, id: \.id) { g in Chip(text: g.name, on: cat == g.id) { cat = g.id } } }.padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
            MiniRow(list: Catalog.minis.filter { cat.isEmpty || $0.cat == cat }, open: open).id(cat)
        }
    }
}

// MARK: - Ablauf

@MainActor struct MiniPlayer: View {
    var demo = false
    @StateObject private var run: MiniRun
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var ask = false
    @State private var info: Exercise?
    init(workout: MiniWorkout, demo: Bool = false) { self.demo = demo; _run = StateObject(wrappedValue: MiniRun(workout)) }
    private var plan: MiniWorkout { run.plan }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(plan.name).font(HUDFont.title).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button(run.started ? "Beenden" : "Fertig") { if run.started { run.pause(w); ask = true } else { dismiss() } }
                            .buttonStyle(HUDButtonStyle()).frame(width: 110)
                            .alert("Training beenden?", isPresented: $ask) {
                                Button("Weitermachen", role: .cancel) { run.start(w) }
                                Button("Beenden", role: .destructive) { run.stop(w, done: false); dismiss() }
                            } message: { Text(run.own ? "Was du bis jetzt geschafft hast, wird gespeichert." : "Dein laufendes Training zählt weiter.") }
                    }
                    if run.finished { done } else if run.started { live } else { intro }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .sheet(item: $info) { TrainExerciseView(exercise: $0).environment(\.palette, pal) }
        .onAppear { if demo { run.demo() } }
        .onDisappear { if run.started && !demo { run.stop(w, done: false) } }
    }

    private var voice: some View { Toggle("Ansagen und Töne", isOn: $run.voice).font(HUDFont.body(16)).foregroundColor(Palette.text).tint(Palette.green) }

    @ViewBuilder private var intro: some View {
        ExercisePhoto(id: plan.cover).overlay(miniShade).aspectRatio(4 / 3, contentMode: .fit)
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(plan.goal).font(HUDFont.body(17)).foregroundColor(.white)
                    HStack(spacing: 6) { MiniTag(text: "\(plan.minutes) min"); MiniTag(text: plan.level); MiniTag(text: plan.place) }
                }.padding(16)
            }
            .clipShape(ChamferShape())
        MealNote(text: plan.about, color: Palette.text, size: 16)
        Button { run.start(w) } label: { Label("Start", systemImage: "play.fill") }.buttonStyle(HUDButtonStyle(filled: true))
        voice
        SectionTitle(text: "\(plan.work.count) Übungen")
        Panel {
            VStack(spacing: 0) {
                ForEach(Array(plan.work.enumerated()), id: \.offset) { _, s in
                    let e = Catalog.exercise(s.exercise)
                    Button { info = e } label: {
                        HStack(spacing: 12) {
                            ExerciseStill(id: e.id).frame(width: 72)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.name).font(HUDFont.body(16)).foregroundColor(Palette.text)
                                Text(ExInfo.side(e.id) ? "\(s.seconds / 2) Sekunden je Seite" : "\(s.seconds) Sekunden").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(Palette.dim).accessibilityHidden(true)
                        }
                        .padding(.vertical, 6).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityHint("Übung ansehen")
                }
            }
        }
    }

    @ViewBuilder private var live: some View {
        let i = min(run.index, plan.steps.count - 1), step = plan.steps[i], rest = step.exercise == "rest"
        let e = Catalog.exercise(rest && i + 1 < plan.steps.count ? plan.steps[i + 1].exercise : step.exercise)
        let side = rest ? 0 : MiniRules.side(step, run.left)
        let nr = plan.steps[...i].filter { $0.exercise != "rest" }.count
        let tag = rest ? (i == 0 ? "Mach dich bereit" : "Gleich") : side == 1 ? "Erste Seite" : side == 2 ? "Zweite Seite" : "Übung \(nr) von \(plan.work.count)"
        HStack(spacing: 3) {
            ForEach(Array(plan.steps.enumerated()), id: \.offset) { n, s in
                if s.exercise != "rest" {
                    let f = n < i ? 1 : n > i ? 0 : 1 - Double(run.left) / Double(s.seconds)
                    Capsule().fill(Palette.text.opacity(0.14)).overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(pal.accent).frame(width: g.size.width * f) } }
                }
            }
        }
        .frame(height: 6).accessibilityHidden(true)
        Group { if rest { ExerciseStill(id: e.id) } else { ExerciseFilm(id: e.id, mirror: side == 2).id(e.id) } }
            .overlay(alignment: .topLeading) { MiniTag(text: tag).padding(12) }
            .overlay(alignment: .bottomTrailing) {
                GradientRing(fraction: Double(run.left) / Double(max(1, step.seconds)), color: rest ? Hue.breath : Hue.steps, width: 7) {
                    Text("\(run.left)").font(HUDFont.display(30, black: true)).foregroundColor(.white).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                }
                .frame(width: 82, height: 82).padding(5).background(Circle().fill(Color(hex: 0x0b101a).opacity(0.8))).padding(12)
                .accessibilityElement(children: .ignore).accessibilityLabel("Noch \(run.left) Sekunden")
            }
        VStack(spacing: 6) {
            Text(e.name).font(HUDFont.display(26, black: true)).foregroundColor(Palette.text).multilineTextAlignment(.center)
            MealNote(text: hint(e, rest), size: 17).multilineTextAlignment(.center).frame(minHeight: 48, alignment: .top)
            if let b = w.bpm { Text("\(b) BPM").font(HUDFont.mono(15)).foregroundColor(pal.hot) }
        }
        .frame(maxWidth: .infinity)
        HStack(spacing: 12) {
            round("backward.end.fill", "Zurück") { run.back() }
            Button { run.running ? run.pause(w) : run.start(w) } label: { Label(run.running ? "Pause" : "Weiter", systemImage: run.running ? "pause.fill" : "play.fill") }.buttonStyle(HUDButtonStyle(filled: true))
            round("forward.end.fill", "Überspringen") { run.next(w) }
        }
        if let n = plan.steps.dropFirst(i + (rest ? 2 : 1)).first(where: { $0.exercise != "rest" }) {
            MealNote(text: "Danach: \(Catalog.exercise(n.exercise).name)", size: 15).frame(maxWidth: .infinity)
        }
        voice
    }
    private func hint(_ e: Exercise, _ rest: Bool) -> String {
        let t = run.said
        if !t.isEmpty && t != e.name && t != "Los" && !t.hasSuffix(": \(e.name)") { return t }
        return rest || e.how.count < 2 ? e.how.first ?? "" : e.how[1]
    }
    private func round(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 20, weight: .semibold)).foregroundColor(Palette.text).frame(width: 56, height: 56).background(Circle().fill(Palette.fill)) }
            .buttonStyle(SoftPress()).accessibilityLabel(label)
    }

    @ViewBuilder private var done: some View {
        let stretch = plan.cat == "dehnen"
        VStack(spacing: 10) {
            Text("Geschafft!").font(HUDFont.display(36, black: true)).foregroundColor(Palette.green)
            Text(!run.own || w.workout.result.isEmpty ? "\(Int(run.kcal).formatted()) kcal" : w.workout.result).font(HUDFont.body(17)).foregroundColor(Palette.text).multilineTextAlignment(.center)
            MealNote(text: "\(plan.work.count) Übungen in \(plan.minutes) Minuten")
        }
        .frame(maxWidth: .infinity).padding(.vertical, 24)
        SectionTitle(text: stretch ? "Passt dazu" : "Jetzt noch dehnen")
        MiniRow(list: Array(Catalog.minis.filter { $0.id != plan.id && $0.cat == (stretch ? "alltag" : "dehnen") }.prefix(3))) { run.load($0) }
    }
}
