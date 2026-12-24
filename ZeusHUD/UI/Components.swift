import SwiftUI

/// Hintergrund je nach Design. `wallpaper` = Startseite mit vollem Hintergrundbild; sonst im Glas-Design ruhig und dunkel
/// mit einem Farbschein oben (wie in Apples Health-App), damit Inhalte gut lesbar sind.
struct HUDBackground: View {
    @Environment(\.palette) var pal
    var wallpaper = false
    init(wallpaper: Bool = false) { self.wallpaper = wallpaper }
    var body: some View {
        let d = AppDesign.current
        ZStack {
            Palette.bg
            switch d {
            case .glas:
                if wallpaper { GlassWallpaper() } else {
                    LinearGradient(stops: [.init(color: pal.accent.opacity(0.30), location: 0), .init(color: pal.accent.opacity(0.08), location: 0.2), .init(color: .clear, location: 0.42)],
                                   startPoint: .top, endPoint: .bottom)
                    GeometryReader { g in
                        RadialGradient(colors: [Color(hex: 0x6a5cff, alpha: 0.22), .clear], center: .topTrailing, startRadius: 0, endRadius: g.size.width * 0.9)
                    }
                }
            case .cyber:
                GeometryReader { g in
                    let w = g.size.width, h = g.size.height
                    ZStack {
                        Circle().fill(pal.accent.opacity(0.55)).frame(width: w * 0.9).position(x: w * 0.15, y: h * 0.12)
                        Circle().fill(pal.accent2.opacity(0.45)).frame(width: w * 0.8).position(x: w * 0.95, y: h * 0.42)
                        Circle().fill(pal.tint.opacity(0.40)).frame(width: w * 1.0).position(x: w * 0.25, y: h * 0.82)
                        Circle().fill(pal.hot.opacity(0.25)).frame(width: w * 0.6).position(x: w * 0.8, y: h * 0.95)
                    }
                    .blur(radius: 90)
                }
                Canvas { ctx, size in
                    var grid = Path()
                    stride(from: 0.0, through: size.width, by: 40).forEach { grid.move(to: CGPoint(x: $0, y: 0)); grid.addLine(to: CGPoint(x: $0, y: size.height)) }
                    stride(from: 0.0, through: size.height, by: 40).forEach { grid.move(to: CGPoint(x: 0, y: $0)); grid.addLine(to: CGPoint(x: size.width, y: $0)) }
                    ctx.stroke(grid, with: .color(.white.opacity(0.035)), lineWidth: 1)
                }
                LinearGradient(colors: [.clear, Palette.bg.opacity(0.55)], startPoint: .top, endPoint: .bottom)
            case .warm:
                LinearGradient(colors: [Color(hex: 0x3a4152), Color(hex: 0x6a5560), Color(hex: 0x9a6a52), Color(hex: 0x3a2a2a), Color(hex: 0x1d1719)],
                               startPoint: .top, endPoint: .bottom)
                GeometryReader { g in
                    let w = g.size.width, h = g.size.height
                    ZStack {
                        Circle().fill(Color(hex: 0xf3a25a).opacity(0.45)).frame(width: w * 1.1).position(x: w * 0.5, y: h * 0.42).blur(radius: 80)
                        Mountains(seed: 1).fill(Color(hex: 0x4a3640).opacity(0.85)).frame(height: h * 0.32).position(x: w / 2, y: h * 0.62)
                        Mountains(seed: 2).fill(Color(hex: 0x2f2329).opacity(0.95)).frame(height: h * 0.3).position(x: w / 2, y: h * 0.72)
                    }
                }
                LinearGradient(colors: [.clear, Color(hex: 0x2a2124).opacity(0.6)], startPoint: .center, endPoint: .bottom)
            case .dunkel, .hell:
                EmptyView()
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// Weiche Hügelkette für das warme Design
struct Mountains: Shape {
    var seed: Int
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        let n = 7
        for i in 0...n {
            let x = r.minX + r.width * CGFloat(i) / CGFloat(n)
            let y = r.minY + r.height * (0.25 + 0.35 * CGFloat(abs(sin(Double(i * (seed + 2)) * 1.7 + Double(seed)))))
            if i == 0 { p.addLine(to: CGPoint(x: x, y: y)) }
            else {
                let px = r.minX + r.width * (CGFloat(i) - 0.5) / CGFloat(n)
                p.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: px, y: y - r.height * 0.18))
            }
        }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Hintergrundbild der Startseite: weiche, übereinanderliegende Glaswellen in Blau und Violett
struct GlassWallpaper: View {
    private struct Wave { let y0, y1, bend: CGFloat; let top, bottom: UInt32 }
    private let waves = [
        Wave(y0: 0.34, y1: 0.10, bend: 0.16, top: 0x3f7bff, bottom: 0x1b2c86),
        Wave(y0: 0.62, y1: 0.30, bend: 0.14, top: 0x7a63f2, bottom: 0x27216f),
        Wave(y0: 0.86, y1: 0.56, bend: 0.12, top: 0xb765c9, bottom: 0x2a1b5c),
        Wave(y0: 1.02, y1: 0.80, bend: 0.08, top: 0x4a3fb0, bottom: 0x0e1034),
    ]
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Color(hex: 0x0b1b4d), Color(hex: 0x16205e), Color(hex: 0x0a0e2a)]), startPoint: .zero, endPoint: CGPoint(x: w, y: h)))
            for v in waves {
                var edge = Path()
                edge.move(to: CGPoint(x: -w * 0.1, y: h * v.y0))
                edge.addCurve(to: CGPoint(x: w * 1.1, y: h * v.y1),
                              control1: CGPoint(x: w * 0.30, y: h * (v.y0 - v.bend)), control2: CGPoint(x: w * 0.55, y: h * (v.y1 + v.bend)))
                var area = edge
                area.addLine(to: CGPoint(x: w * 1.1, y: h)); area.addLine(to: CGPoint(x: -w * 0.1, y: h)); area.closeSubpath()
                ctx.fill(area, with: .linearGradient(Gradient(colors: [Color(hex: v.top), Color(hex: v.bottom)]),
                                                     startPoint: CGPoint(x: w, y: h * min(v.y0, v.y1)), endPoint: CGPoint(x: 0, y: h)))
                // helle Glaskante
                ctx.stroke(edge, with: .linearGradient(Gradient(colors: [.white.opacity(0.04), .white.opacity(0.34), .white.opacity(0.06)]),
                                                       startPoint: .zero, endPoint: CGPoint(x: w, y: 0)), lineWidth: 1.5)
            }
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(0.16)))
        }
    }
}

/// Glas-Fläche für Bedienelemente und Widgets. Ab iOS 26 Apples Liquid Glass, davor Milchglas mit Lichtkante.
struct GlassBackground<S: Shape>: View {
    @Environment(\.palette) var pal
    let shape: S
    var strength: Double = 1
    /// Große oder sich drehende Flächen (Menü-Scheibe): immer Milchglas, weil Liquid Glass dafür zu viel rechnet und Deckkraft nicht mitmacht
    var moving = false
    /// Schleier in Hintergrundfarbe (0 bis 1), damit durchlaufender Text die Beschriftung nicht stört
    var veil: Double = 0
    var body: some View {
        if AppDesign.current.techy { cyber } else if TextScale.contrast { solid } else { glass }
    }

    @ViewBuilder private var glass: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), !moving { Color.clear.glassEffect(veil > 0 ? .regular.tint(Palette.bg.opacity(veil)) : .regular, in: shape) } else { frosted }
        #else
        frosted
        #endif
    }

    private var frosted: some View {
        let light = AppDesign.current.light
        return ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill(Palette.bg.opacity(veil))
            shape.fill(Color.white.opacity(light ? 0.6 : 0.06 * strength))
            shape.stroke(LinearGradient(colors: light ? [.black.opacity(0.07), .black.opacity(0.07)] : [.white.opacity(0.5), .white.opacity(0.1), .white.opacity(0.05), .white.opacity(0.28)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
        }
    }

    /// „Mehr Kontrast": deckende Fläche mit klarer Kante
    private var solid: some View {
        ZStack {
            shape.fill(AppDesign.current.light ? Color.white : Color(hex: 0x1c1c1e))
            shape.stroke(AppDesign.current.light ? Color.black.opacity(0.35) : Color.white.opacity(0.45), lineWidth: 1)
        }
    }

    private var cyber: some View {
        ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill(LinearGradient(colors: [Color.white.opacity(0.14 * strength), pal.accent.opacity(0.06 * strength), Color.white.opacity(0.02)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.stroke(LinearGradient(colors: [Color.white.opacity(0.55), pal.accent.opacity(0.35), Color.white.opacity(0.08), pal.accent.opacity(0.25)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        }
    }
}

/// Karte für Inhalte: ruhige Fläche ohne Glanz. Im Cyber-Design weiter die Glas-Kachel mit Ecken.
struct CardBackground<S: Shape>: View {
    let shape: S
    var body: some View {
        if AppDesign.current.techy || TextScale.contrast { GlassBackground(shape: shape) } else { shape.fill(Palette.card) }
    }
}

struct Panel<Content: View>: View {
    @Environment(\.palette) var pal
    @ViewBuilder var content: Content
    var body: some View {
        let techy = AppDesign.current.techy
        content
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CardBackground(shape: ChamferShape()))
            .clipShape(ChamferShape())
            .overlay(alignment: .topLeading) { if techy { Rectangle().fill(pal.accent).frame(width: 22, height: 2).shadow(color: pal.accent, radius: 5) } }
            .overlay(alignment: .bottomTrailing) { if techy { Rectangle().fill(pal.accent).frame(width: 22, height: 2).shadow(color: pal.accent, radius: 5) } }
            .shadow(color: .black.opacity(techy ? 0.35 : 0), radius: 14, y: 8)
    }
}

struct SectionTitle: View {
    @Environment(\.palette) var pal
    let text: String
    var body: some View {
        if AppDesign.current.techy {
            HStack(spacing: 8) {
                Rectangle().fill(pal.accent).frame(width: 14, height: 2)
                Text(text).font(HUDFont.mono(11)).tracking(3).textCase(.uppercase).foregroundColor(pal.accent)
                Rectangle().fill(pal.accent.opacity(0.25)).frame(height: 1)
            }
            .padding(.top, 8)
        } else {
            // Abschnitt wie in iOS: normale Schreibweise, fett, ohne Linien
            Text(text).font(.system(size: TextScale.f * 20, weight: .bold)).foregroundColor(Palette.text)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12).padding(.leading, 4)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

struct Label2: View {
    let text: String
    var body: some View { Text(text).font(HUDFont.mono(11)).tracking(HUDFont.wide(2)).textCase(HUDFont.textCase).foregroundColor(Palette.dim) }
}

/// Wert-Kachel (SpO₂, Blutdruck, …) mit Balken.
struct StatTile: View {
    @Environment(\.palette) var pal
    let title: String
    let value: String
    let unit: String
    let fraction: Double
    var live = false
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Label2(text: title)
                    Spacer()
                    if live { Circle().fill(Palette.green).frame(width: 7, height: 7).accessibilityLabel("Live") }
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value).font(HUDFont.display(24)).foregroundColor(Palette.text).minimumScaleFactor(0.6).lineLimit(1)
                    Text(unit).font(HUDFont.mono(12)).foregroundColor(Palette.dim)
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(AppDesign.current.techy ? pal.accent.opacity(0.12) : Palette.fill)
                        Capsule().fill(pal.accent).frame(width: g.size.width * min(1, max(0, fraction))).shadow(color: AppDesign.current.techy ? pal.accent : .clear, radius: 4)
                    }
                }
                .frame(height: AppDesign.current.techy ? 3 : 6).padding(.top, 6)
                .animation(.easeOut(duration: 0.6), value: fraction)
            }
        }
    }
}

/// Knopf: Kapsel wie im neuen iOS (gefüllt = getöntes Liquid Glass, sonst leise graue Füllung), im Cyber-Design HUD-Stil.
struct HUDButtonStyle: ButtonStyle {
    @Environment(\.palette) var pal
    var filled = false
    var active = false
    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        if AppDesign.current.techy { cyber(configuration) } else { modern(configuration) }
    }

    /// Bei einer Zeile eine Kapsel, bei zwei Zeilen ein abgerundetes Rechteck
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 26, style: .continuous) }

    private func modern(_ configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: TextScale.f * (filled ? 17 : 15), weight: .semibold))
            .multilineTextAlignment(.center).minimumScaleFactor(0.8)
            .foregroundColor(filled ? pal.onAccent : active ? pal.accent : Palette.text)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: filled ? 52 : 46)
            .modifier(ButtonSurface(filled: filled, active: active, shape: shape))
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }

    private func cyber(_ configuration: Configuration) -> some View {
        configuration.label
            .font(HUDFont.display(filled ? 15 : 11))
            .tracking(filled ? 2 : 1).textCase(.uppercase)
            .multilineTextAlignment(.center)
            .foregroundColor(filled ? pal.onAccent : (active ? pal.accent : pal.accent.opacity(0.9)))
            .frame(maxWidth: .infinity, minHeight: filled ? 52 : 46)
            .padding(.horizontal, 4)
            .background {
                if filled {
                    LinearGradient(colors: [pal.accent, pal.accent.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                    LinearGradient(colors: [Color.white.opacity(0.45), .clear], startPoint: .top, endPoint: .center)
                } else {
                    Rectangle().fill(.ultraThinMaterial)
                    active ? pal.accent.opacity(0.18) : Color.white.opacity(0.04)
                    LinearGradient(colors: [Color.white.opacity(0.16), .clear], startPoint: .top, endPoint: .center)
                }
            }
            .overlay(ChamferShape(cut: 12).stroke(LinearGradient(colors: [Color.white.opacity(filled ? 0.7 : 0.45), active || filled ? pal.accent : pal.accent.opacity(0.35)],
                                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .clipShape(ChamferShape(cut: 12))
            .shadow(color: pal.accent.opacity(filled || active ? 0.4 : 0), radius: 10)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Fläche eines Knopfes im neuen Stil
private struct ButtonSurface: ViewModifier {
    @Environment(\.palette) var pal
    let filled: Bool
    let active: Bool
    let shape: RoundedRectangle
    @ViewBuilder func body(content: Content) -> some View {
        if filled {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) { content.glassEffect(.regular.tint(pal.accent).interactive(), in: shape) }
            else { content.background(shape.fill(pal.accent)) }
            #else
            content.background(shape.fill(pal.accent))
            #endif
        } else if active {
            content.background(shape.fill(pal.accent.opacity(0.22))).overlay(shape.strokeBorder(pal.accent, lineWidth: 1.5))
        } else {
            content.background(shape.fill(Palette.fill)).overlay(shape.strokeBorder(Palette.text.opacity(TextScale.contrast ? 0.45 : 0), lineWidth: 1))
        }
    }
}

/// Eingabefeld: leise graue Füllung mit runden Ecken wie im neuen iOS (auf Android `HudField`), im Cyber-Design mit HUD-Rahmen.
struct HUDFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View { configuration.modifier(FieldSurface()) }
}

private struct FieldSurface: ViewModifier {
    @Environment(\.palette) var pal
    @FocusState private var focused: Bool
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous), techy = AppDesign.current.techy
        content
            .textFieldStyle(.plain)
            .font(HUDFont.body(18)).foregroundColor(Palette.text).tint(pal.accent)
            .focused($focused)
            .padding(.horizontal, 14).padding(.vertical, 11).frame(minHeight: 46)
            .background {
                if techy {
                    ChamferShape(cut: 10).fill(Palette.panel)
                    ChamferShape(cut: 10).stroke(pal.accent.opacity(focused ? 0.9 : 0.35), lineWidth: 1)
                } else {
                    shape.fill(Palette.fill)
                    shape.strokeBorder(Palette.text.opacity(TextScale.contrast ? 0.45 : 0), lineWidth: 1)
                }
            }
            // Auch ein Tipp auf den Rand soll das Feld öffnen
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
    }
}

struct StatusPill: View {
    let status: WatchManager.Status
    var color: Color {
        switch status {
        case .connected: return Palette.green
        case .scanning, .connecting, .confirmOnWatch, .needsBind: return Palette.amber
        case .failed: return Palette.red
        default: return Palette.dim
        }
    }
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8).shadow(color: color, radius: 4)
            Text(status.text).font(HUDFont.mono(12)).textCase(HUDFont.textCase).foregroundColor(AppDesign.current.techy ? color : Palette.text)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(GlassBackground(shape: Capsule()))
    }
}

/// Pulsverlauf der letzten Messwerte.
struct HRChart: View {
    @Environment(\.palette) var pal
    let values: [Double]
    var body: some View {
        Canvas { ctx, size in
            guard values.count > 1 else { return }
            let lo = (values.min() ?? 40) - 5, hi = (values.max() ?? 120) + 5
            var p = Path()
            for (i, v) in values.enumerated() {
                let pt = CGPoint(x: size.width * CGFloat(i) / CGFloat(values.count - 1),
                                 y: size.height * (1 - CGFloat((v - lo) / max(1, hi - lo))))
                i == 0 ? p.move(to: pt) : p.addLine(to: pt)
            }
            var fill = p
            fill.addLine(to: CGPoint(x: size.width, y: size.height)); fill.addLine(to: CGPoint(x: 0, y: size.height)); fill.closeSubpath()
            ctx.fill(fill, with: .linearGradient(Gradient(colors: [pal.accent.opacity(0.35), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(p, with: .color(pal.accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
        .frame(height: 90)
    }
}

/// Schlafphasen als Hypnogramm (4 Bahnen: Wach, REM, Leicht, Tief).
struct Hypnogram: View {
    @Environment(\.palette) var pal
    let segments: [SleepSegment]
    static func color(_ s: SleepStage, _ pal: Palette) -> Color {
        switch s { case .awake: return Palette.amber; case .rem: return Color(hex: 0xff2bd6); case .light: return pal.accent; case .deep: return Color(hex: 0x5b3cff) }
    }
    var body: some View {
        Canvas { ctx, size in
            guard let st = segments.first?.start, let en = segments.last?.end, en > st else { return }
            let span = en.timeIntervalSince(st)
            let lane: [SleepStage: CGFloat] = [.awake: 0, .rem: 1, .light: 2, .deep: 3]
            let h = size.height / 4
            for s in segments {
                let x = CGFloat(s.start.timeIntervalSince(st) / span) * size.width
                let w = max(1, CGFloat(s.end.timeIntervalSince(s.start) / span) * size.width)
                let r = AppDesign.current.techy ? 0 : min(w / 2, 5)
                ctx.fill(Path(roundedRect: CGRect(x: x, y: lane[s.stage]! * h + 1, width: w, height: h - 2), cornerRadius: r), with: .color(Self.color(s.stage, pal)))
            }
        }
        .frame(height: 90)
    }
}
