import SwiftUI
import AVFoundation

/// Fotos und Film zu jeder Übung aus Resources/uebungen (dieselben Dateien wie im Web und auf Android):
/// <id>-a.webp Start, <id>-b.webp Ende, <id>-film.mp4 die Bewegung in Schleife.
enum ExerciseMedia {
    static let stage = Color(hex: 0x18202f)
    private static let cache: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.totalCostLimit = 40 << 20; return c }()
    static func url(_ id: String, _ kind: String) -> URL? { Bundle.main.url(forResource: "\(id)-\(kind)", withExtension: kind == "film" ? "mp4" : "webp", subdirectory: "uebungen") }
    static func cached(_ id: String, _ kind: String) -> UIImage? { cache.object(forKey: "\(id)-\(kind)" as NSString) }
    /// Liest und entpackt das Foto abseits der Oberfläche, damit Listen flüssig bleiben
    static func load(_ id: String, _ kind: String) async -> UIImage? {
        if let i = cached(id, kind) { return i }
        guard let u = url(id, kind) else { return nil }
        return await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let raw = UIImage(contentsOfFile: u.path) else { return nil }
            let i = raw.preparingForDisplay() ?? raw
            cache.setObject(i, forKey: "\(id)-\(kind)" as NSString, cost: Int(i.size.width * i.size.height * 4))
            return i
        }.value
    }
}

/// Ein Foto, füllt die Fläche. Fehlt es, steht dort eine ruhige Fläche mit Zeichen.
struct ExercisePhoto: View {
    let id: String
    var end = true
    @State private var image: UIImage?
    @State private var missing = false
    private var kind: String { end ? "b" : "a" }
    var body: some View {
        ExerciseMedia.stage
            .overlay {
                if let i = image ?? ExerciseMedia.cached(id, kind) { Image(uiImage: i).resizable().scaledToFill() }
                else if missing { Image(systemName: "dumbbell.fill").font(.system(size: 22, weight: .semibold)).foregroundColor(.white.opacity(0.35)) }
            }
            .clipped()
            .accessibilityHidden(true)
            .task(id: "\(id)-\(kind)") { image = nil; missing = false; image = await ExerciseMedia.load(id, kind); missing = image == nil }
    }
}

/// Kleines Foto für Listen; `end` = Endhaltung statt Ausgangshaltung
struct ExerciseStill: View {
    let id: String
    var end = true
    var body: some View { ExercisePhoto(id: id, end: end).aspectRatio(4 / 3, contentMode: .fit).clipShape(ChamferShape()) }
}

/// Spielt den Film stumm in Schleife. Musik läuft dabei weiter.
private struct FilmLayer: UIViewRepresentable {
    let url: URL
    let playing: Bool
    let mirror: Bool
    let shown: () -> Void

    final class Screen: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var video: AVPlayerLayer { layer as! AVPlayerLayer }
        let player = AVQueuePlayer()
        var looper: AVPlayerLooper?
        var watch: NSKeyValueObservation?
        var wanted = false
        private var back: NSObjectProtocol?
        override init(frame: CGRect) {
            super.init(frame: frame)
            player.isMuted = true; player.preventsDisplaySleepDuringVideoPlayback = false; player.allowsExternalPlayback = false
            video.player = player; video.videoGravity = .resizeAspectFill
            // iOS hält Filme im Hintergrund an, danach geht es von selbst weiter
            back = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in if self?.wanted == true { self?.player.play() } }
        }
        required init?(coder: NSCoder) { nil }
        deinit { if let back { NotificationCenter.default.removeObserver(back) } }
    }

    func makeUIView(context: Context) -> Screen {
        let s = AVAudioSession.sharedInstance()
        if s.category == .soloAmbient { try? s.setCategory(.ambient) }
        let v = Screen()
        v.looper = AVPlayerLooper(player: v.player, templateItem: AVPlayerItem(url: url))
        v.watch = v.video.observe(\.isReadyForDisplay) { l, _ in if l.isReadyForDisplay { DispatchQueue.main.async(execute: shown) } }
        return v
    }
    func updateUIView(_ v: Screen, context: Context) {
        v.transform = mirror ? CGAffineTransform(scaleX: -1, y: 1) : .identity
        v.wanted = playing
        if playing { v.player.play() } else { v.player.pause() }
    }
    static func dismantleUIView(_ v: Screen, coordinator: ()) { v.wanted = false; v.watch = nil; v.looper?.disableLooping(); v.player.pause(); v.player.removeAllItems() }
}

/// Film der Bewegung. Tippen hält an. `mirror`: zweite Seite, gespiegelt. Mit „Bewegung reduzieren“ startet nichts von allein.
struct ExerciseFilm: View {
    let id: String
    var mirror = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var toggled = false
    @State private var shown = false
    private var held: Bool { reduce != toggled }
    var body: some View {
        ZStack {
            if let u = ExerciseMedia.url(id, "film") { FilmLayer(url: u, playing: !held, mirror: mirror) { shown = true } }
            if !shown { ExercisePhoto(id: id) }
            if held { Image(systemName: "play.fill").font(.system(size: 26, weight: .bold)).foregroundColor(.white).frame(width: 58, height: 58).background(Circle().fill(.black.opacity(0.5))) }
        }
        .aspectRatio(4 / 3, contentMode: .fit)
        .background(ExerciseMedia.stage)
        .clipShape(ChamferShape())
        .contentShape(Rectangle())
        .onTapGesture { toggled.toggle() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Film der Bewegung: \(Catalog.exercise(id).name)")
        .accessibilityHint(held ? "Spielt den Film ab" : "Hält den Film an")
        .accessibilityAddTraits(.isButton)
    }
}

/// Film groß, darunter Start, Ende und Bewegung zum Antippen
struct ExercisePicture: View {
    let exercise: Exercise
    @Environment(\.palette) private var pal
    @State private var kind = "film"

    var body: some View {
        if exercise.id != "rest" {
            VStack(spacing: 8) {
                if kind == "film" { ExerciseFilm(id: exercise.id) }
                else {
                    ExerciseStill(id: exercise.id, end: kind == "b")
                        .accessibilityHidden(false).accessibilityLabel("\(exercise.name), \(kind == "b" ? "Ende" : "Anfang")")
                }
                HStack(spacing: 8) { thumb("a", "Anfang"); thumb("b", "Ende"); thumb("film", "Bewegung") }
            }
        }
    }

    private func thumb(_ k: String, _ name: String) -> some View {
        Button { kind = k } label: {
            VStack(spacing: 4) {
                ExerciseStill(id: exercise.id, end: k != "a")
                    .overlay { if k == "film" { Image(systemName: "play.fill").font(.system(size: 13, weight: .bold)).foregroundColor(.white).frame(width: 30, height: 30).background(Circle().fill(.black.opacity(0.5))) } }
                    .overlay(ChamferShape().stroke(pal.accent, lineWidth: kind == k ? 2.5 : 0))
                Text(name).font(HUDFont.body(13, bold: kind == k)).foregroundColor(kind == k ? Palette.text : Palette.dim)
            }
        }
        .buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(kind == k ? .isSelected : [])
    }
}

/// Anleitung mit allem, was dazugehört: Schritte, Tipp, häufiger Fehler, Atmung, Menge, leichter und schwerer
struct HowToText: View {
    let exercise: Exercise
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            MealNote(text: exercise.purpose, color: Palette.green, size: 15)
            ForEach(Array(exercise.how.enumerated()), id: \.offset) { i, s in MealNote(text: "\(i + 1). \(s)", color: Palette.text, size: 16) }
            if !exercise.tip.isEmpty { MealNote(text: exercise.tip, color: Palette.amber, size: 15) }
            if exercise.id != "rest" {
                VStack(alignment: .leading, spacing: 12) {
                    note("exclamationmark.triangle.fill", Color(hex: 0xff9f0a), "Häufiger Fehler", exercise.fault)
                    note("wind", Hue.breath, "Atmung", ExAdvice.breath(exercise.id))
                    note("repeat", Color(hex: 0x6e8bff), "So viel", ExAdvice.dose(exercise.id))
                    note("arrow.down.right", Color(hex: 0x34b84a), "Leichter", exercise.easy)
                    note("arrow.up.right", Color(hex: 0xff5e3a), ExInfo.groups(exercise.id).contains("dehnen") ? "Tiefer" : "Schwerer", exercise.hard)
                }
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func note(_ symbol: String, _ color: Color, _ title: String, _ text: String) -> some View {
        if !text.isEmpty {
            HStack(alignment: .top, spacing: 12) {
                IconChip(symbol: symbol, color: color, size: 34).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(HUDFont.body(15, bold: true)).foregroundColor(Palette.text)
                    MealNote(text: text, size: 15)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// Erklärung zu den Bildern
struct PictureHint: View {
    var body: some View {
        Text("Rot markiert sind die Muskeln, die arbeiten. Unter dem Film kannst du Start und Ende einzeln ansehen.")
            .font(HUDFont.body(13)).foregroundColor(Palette.dim)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Gerät mit Vorschaubild (Endhaltung der ersten Übung)
struct EquipmentTile: View {
    let equipment: Equipment
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Panel {
                VStack(spacing: 6) {
                    ExerciseStill(id: equipment.exercises.first?.id ?? "squat")
                    Text(equipment.name).font(HUDFont.body(15)).foregroundColor(Palette.text)
                        .lineLimit(2).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// Eine Übung am Gerät: Film, Fotos, Muskeln, Schritte
struct ExerciseCard: View {
    let ex: Exercise
    let log: () -> Void
    @Environment(\.palette) var pal
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                Text(ex.name).font(HUDFont.display(17)).foregroundColor(pal.accent)
                ExercisePicture(exercise: ex)
                Text("Muskeln: \(ex.muscles)").font(HUDFont.mono(11)).foregroundColor(Palette.text)
                HowToText(exercise: ex)
                if LiftRules.kind(ex.id) != .cardio { Button("Sätze eintragen", action: log).buttonStyle(HUDButtonStyle(active: true)) }
            }
        }
    }
}
