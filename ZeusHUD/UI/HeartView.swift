import SwiftUI

/// Bilder aus dem Ordner `bilder`, einmal geladen und dann im Speicher
enum Picture {
    private static let cache = NSCache<NSString, UIImage>()
    static func load(_ name: String) -> UIImage? {
        if let i = cache.object(forKey: name as NSString) { return i }
        guard let path = Bundle.main.path(forResource: name, ofType: "webp"), let raw = UIImage(contentsOfFile: path) else { return nil }
        let i = raw.preparingForDisplay() ?? raw
        cache.setObject(i, forKey: name as NSString)
        return i
    }
}

private extension HeartStyle {
    /// Wie stark das Herz bei jedem Schlag aufleuchtet
    var glow: Double {
        switch self {
        case .real: return 0.16
        case .classic: return 0.3
        case .holo: return 0.55
        case .circuit, .shatter: return 0.6
        case .mech, .neon, .grid: return 0.5
        }
    }
}

/// Herz, schlägt im Takt des Pulses. 8 Stile wie in der Web-App: ein Bild, das pocht, sich leicht dreht und bei jedem Schlag aufleuchtet.
struct HeartView: View {
    let style: HeartStyle
    let bpm: Int?
    @Environment(\.palette) private var pal
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var beat = HeartBeat()

    var body: some View {
        let picture = Picture.load("herz-" + style.rawValue)
        // „Bewegung reduzieren“: Das Herz steht still
        TimelineView(.animation(minimumInterval: 1 / 60, paused: calm)) { time in
            let now = calm ? HeartBeat.still : beat.step(time.date, bpm: bpm)
            GeometryReader { g in
                let side = min(g.size.width, g.size.height)
                ZStack {
                    RadialGradient(colors: [pal.accent.opacity(0.22 * now.scale), .clear], center: .center, startRadius: 0, endRadius: side * 0.56)
                        .frame(width: side * 1.12, height: side * 1.12)
                    if let picture {
                        ZStack {
                            Image(uiImage: picture).resizable()
                            Image(uiImage: picture).resizable().blendMode(.plusLighter).opacity(style.glow * now.light)
                        }
                        .frame(width: side * 0.92, height: side * 0.92)
                        .scaleEffect(x: now.scale * now.turn, y: now.scale)
                    }
                }
                .frame(width: g.size.width, height: g.size.height)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Takt des Herzens. Die Phase läuft fortlaufend weiter, damit ein neuer Pulswert nicht ruckelt.
private final class HeartBeat {
    struct Moment { let scale, turn, light: Double }
    static let still = Moment(scale: 1, turn: 1, light: 0)
    private var last: Date?
    private var phase = 0.0, light = 0.0, clock = 0.0

    func step(_ now: Date, bpm: Int?) -> Moment {
        let dt = max(0, min(0.1, last.map { now.timeIntervalSince($0) } ?? 0))
        last = now
        clock += dt
        phase += dt * Double(max(40, min(200, bpm ?? 60))) / 60
        light = max(0, light - dt * 1.6)
        if phase >= 1 { phase -= 1; light = 1 }
        // Leicht hin und her gedreht (8 Sekunden): das Bild wird dabei nur etwas schmaler
        return Moment(scale: Self.scale(phase), turn: cos(0.32 * sin(clock * 2 * .pi / 8)), light: light)
    }

    /// Schnell hoch, runter, kleiner Nachschlag, Ruhe
    private static func scale(_ p: Double) -> Double {
        func mix(_ a: Double, _ b: Double, _ x: Double) -> Double { a + (b - a) * x }
        if p < 0.12 { return mix(1, 1.12, 1 - pow(1 - p / 0.12, 2)) }
        if p < 0.30 { return mix(1.12, 0.98, pow((p - 0.12) / 0.18, 2)) }
        if p < 0.40 { return mix(0.98, 1.05, (p - 0.30) / 0.10) }
        return mix(1.05, 1, (p - 0.40) / 0.60)
    }
}

/// Drehende HUD-Ringe um das Herz (SVG-Ringe der Web-App).
struct HUDRings: View {
    @Environment(\.palette) var pal
    let beatToken: Int
    @State private var spin = false
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 400
            ZStack {
                ring(r: 188, w: 1, dash: [], o: 0.25).rotationEffect(.degrees(spin ? 360 : 0)).animation(.linear(duration: 40).repeatForever(autoreverses: false), value: spin)
                ring(r: 188, w: 3, dash: [2, 10], o: 0.6).rotationEffect(.degrees(spin ? 360 : 0)).animation(.linear(duration: 40).repeatForever(autoreverses: false), value: spin)
                ring(r: 170, w: 2, dash: [120, 40, 20, 40], o: 0.8).rotationEffect(.degrees(spin ? 360 : 0)).animation(.linear(duration: 24).repeatForever(autoreverses: false), value: spin)
                ring(r: 154, w: 6, dash: [60, 180], o: 0.45).rotationEffect(.degrees(spin ? -360 : 0)).animation(.linear(duration: 14).repeatForever(autoreverses: false), value: spin)
                ring(r: 146, w: 1, dash: [], o: 0.4)
                ZStack {
                    Circle().trim(from: 0.75, to: 1).stroke(pal.accent.opacity(0.9), lineWidth: 2).frame(width: 260, height: 260)
                    Circle().trim(from: 0.25, to: 0.5).stroke(pal.accent.opacity(0.9), lineWidth: 2).frame(width: 260, height: 260)
                }
                .rotationEffect(.degrees(spin ? -360 : 0)).animation(.linear(duration: 8).repeatForever(autoreverses: false), value: spin)
                Circle().stroke(pal.hot, lineWidth: 2).frame(width: 300, height: 300)
                    .scaleEffect(pulse ? 1.25 : 0.7).opacity(pulse || calm ? 0 : 0.9)
                if AppDesign.current.techy {
                    Text("Cardio · Scan").font(HUDFont.mono(9, bold: false)).tracking(HUDFont.wide(2)).textCase(HUDFont.textCase).foregroundColor(Palette.dim).offset(y: -164)
                }
            }
            .frame(width: 400, height: 400)
            .scaleEffect(s)
            .frame(width: geo.size.width, height: geo.size.height)
            .shadow(color: pal.accent.opacity(0.6), radius: 3)
        }
        .onAppear { spin = !calm }   // „Bewegung reduzieren“: Ringe stehen still
        .onChange(of: beatToken) { _ in
            guard !calm else { return }
            pulse = false
            withAnimation(.easeOut(duration: 0.9)) { pulse = true }
        }
        .allowsHitTesting(false)
    }

    private func ring(r: CGFloat, w: CGFloat, dash: [CGFloat], o: Double) -> some View {
        Circle().stroke(pal.accent.opacity(o), style: StrokeStyle(lineWidth: w, dash: dash)).frame(width: r * 2, height: r * 2)
    }
}
