import SwiftUI

/// Hintergrund je nach Design. `wallpaper` = Startseite mit vollem Hintergrundbild; sonst im Glas-Design ruhig und dunkel
/// mit einem Farbschein oben (wie in Apples Health-App), damit Inhalte gut lesbar sind. Die Farbe kommt vom Bereich (`pageTint`).
struct HUDBackground: View {
    var wallpaper = false
    init(wallpaper: Bool = false) { self.wallpaper = wallpaper }
    var body: some View { BackgroundLayers(wallpaper: wallpaper).ignoresSafeArea().allowsHitTesting(false) }
}

/// Die Flächen des Hintergrunds. Füllen genau den Platz, den sie bekommen.
private struct BackgroundLayers: View {
    @Environment(\.palette) var pal
    @Environment(\.pageTint) private var pageTint
    var wallpaper = false
    var body: some View {
        let d = AppDesign.current, top = pageTint ?? pal.accent
        ZStack {
            Palette.bg
            switch d {
            case .glas:
                if wallpaper { GlassWallpaper() } else {
                    LinearGradient(stops: [.init(color: top.opacity(0.34), location: 0), .init(color: top.opacity(0.10), location: 0.24), .init(color: .clear, location: 0.48)],
                                   startPoint: .top, endPoint: .bottom)
                    GeometryReader { g in
                        RadialGradient(colors: [top.opacity(0.42), .clear], center: UnitPoint(x: 0.12, y: -0.04), startRadius: 0, endRadius: g.size.width * 0.95)
                        RadialGradient(colors: [Color(hex: 0x6a5cff, alpha: 0.26), .clear], center: .topTrailing, startRadius: 0, endRadius: g.size.width * 0.9)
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
            case .hell:
                LinearGradient(stops: [.init(color: top.opacity(0.30), location: 0), .init(color: top.opacity(0.10), location: 0.22), .init(color: .clear, location: 0.44)],
                               startPoint: .top, endPoint: .bottom)
                GeometryReader { g in
                    RadialGradient(colors: [Color(hex: 0x6a5cff, alpha: 0.16), .clear], center: .topTrailing, startRadius: 0, endRadius: g.size.width * 0.8)
                }
            case .dunkel:
                EmptyView()
            }
        }
    }
}

/// Seiten ohne Kopfleiste: Beim Scrollen läuft der Inhalt sonst quer durch Uhrzeit und Akku-Anzeige. Hier liegt oben noch einmal
/// derselbe Hintergrund darüber, an derselben Stelle, darum sieht man ihn nicht, solange nichts darunter liegt.
/// Auf einem Foto (`PhotoSpace`) erscheint er erst, wenn der Titel oben ankommt.
struct ClockVeil: ViewModifier {
    @State private var edge: CGFloat?
    func body(content: Content) -> some View {
        content.onPreferenceChange(PhotoEdgeKey.self) { e in
            // Nur der Bereich rund um die Uhrzeit zählt, sonst zeichnet jedes Scrollen neu
            let new = e.map { min(200, max(0, $0)) }
            if new != edge { edge = new }
        }
        .overlay {
            GeometryReader { g in
                let top = g.safeAreaInsets.top
                if top > 0 {
                    BackgroundLayers()
                        .frame(width: g.size.width, height: g.size.height + top + g.safeAreaInsets.bottom)
                        .mask(alignment: .top) {
                            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.78), .init(color: .clear, location: 1)],
                                           startPoint: .top, endPoint: .bottom).frame(height: top)
                        }
                        .offset(y: -top)
                        .opacity(edge.map { Double(min(1, max(0, (top + 40 - $0) / 30))) } ?? 1)
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

extension View {
    func clockVeil() -> some View { modifier(ClockVeil()) }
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
            .padding(.top, 8).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
        } else {
            // Abschnitt wie in iOS: normale Schreibweise, fett, ohne Linien
            Text(text).font(HUDFont.ui(20, .bold)).foregroundColor(Palette.text)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12).padding(.leading, 4)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// Kurzer Tipp zum Fühlen beim Eintragen und Abhaken, deutlicher beim Starten und Beenden eines Trainings.
/// Mehrere Einträge auf einmal (z. B. eine ganze Mahlzeit) geben nur einen Tipp.
enum Haptic {
    private static var last = Date.distantPast
    static func tap() { play { UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
    static func firm() { play { UIImpactFeedbackGenerator(style: .medium).impactOccurred() } }
    static func success() { play { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
    private static func play(_ feel: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            guard Date().timeIntervalSince(last) > 0.3 else { return }
            last = Date()
            feel()
        }
    }
}

/// Beschriftung mit Haken davor, solange `on` gilt. Als Symbol statt „✓“ im Text, damit VoiceOver nicht „Häkchen“ vorliest.
struct CheckLabel: View {
    let text: String
    let on: Bool
    init(_ text: String, _ on: Bool) { self.text = text; self.on = on }
    var body: some View {
        HStack(spacing: 6) {
            if on { Image(systemName: "checkmark").accessibilityHidden(true) }
            Text(text)
        }
    }
}

/// Suchfeld mit Lupe und Knopf zum Leeren
struct SearchField: View {
    let hint: String
    @Binding var text: String
    let focus: FocusState<Bool>.Binding?
    init(_ hint: String, text: Binding<String>, focus: FocusState<Bool>.Binding? = nil) { self.hint = hint; _text = text; self.focus = focus }
    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundColor(Palette.dim).accessibilityHidden(true)
            if let focus { field.focused(focus) } else { field }
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(Palette.dim).frame(width: 24, height: 24).contentShape(Rectangle().inset(by: -10)) }
                    .buttonStyle(.plain).accessibilityLabel("Suche leeren")
            }
        }
        .padding(12).background(GlassBackground(shape: Capsule()))
    }
    private var field: some View {
        TextField(hint, text: $text).font(HUDFont.body(17)).foregroundColor(Palette.text).autocorrectionDisabled().submitLabel(.search)
    }
}

struct Label2: View {
    let text: String
    var body: some View { Text(text).font(HUDFont.mono(11)).tracking(HUDFont.wide(2)).textCase(HUDFont.textCase).foregroundColor(Palette.dim) }
}

/// Wert-Kachel (SpO₂, Blutdruck, …) mit Balken. Mit `symbol` steht ein farbiges Zeichen vor dem Namen, `color` färbt es und den Balken.
struct StatTile: View {
    @Environment(\.palette) var pal
    let title: String
    let value: String
    let unit: String
    let fraction: Double
    var live = false
    var symbol: String?
    var color: Color?
    var body: some View {
        let c = color.map { Hue.of($0, pal) } ?? pal.accent
        Panel {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    if let symbol { IconChip(symbol: symbol, color: c, size: 26) }
                    Label2(text: title).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    if live { Circle().fill(Palette.green).frame(width: 7, height: 7).accessibilityLabel("Live") }
                }
                .padding(.bottom, symbol == nil ? 0 : 4)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value).font(HUDFont.display(24)).foregroundColor(Palette.text).minimumScaleFactor(0.6).lineLimit(1)
                    Text(unit).font(HUDFont.mono(12)).foregroundColor(Palette.dim)
                }
                ValueBar(fraction: fraction, color: c, height: AppDesign.current.techy ? 3 : 6).padding(.top, 6)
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
        if AppDesign.current.techy { cyber(configuration).modifier(DimDisabled()) } else { modern(configuration).modifier(DimDisabled()) }
    }

    /// Bei einer Zeile eine Kapsel, bei zwei Zeilen ein abgerundetes Rechteck
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 26, style: .continuous) }

    private func modern(_ configuration: Configuration) -> some View {
        configuration.label
            .font(HUDFont.ui(filled ? 17 : 15, .semibold))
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
            .multilineTextAlignment(.center).minimumScaleFactor(0.8)
            .foregroundColor(filled ? pal.onAccent : (active ? pal.accent : pal.accent.opacity(0.9)))
            .padding(.horizontal, filled ? 14 : 4).padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: filled ? 52 : 46)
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

/// Gesperrte Knöpfe blasser zeigen, sonst sieht es aus, als ob sie nichts tun
struct DimDisabled: ViewModifier {
    @Environment(\.isEnabled) private var on
    func body(content: Content) -> some View { content.opacity(on ? 1 : 0.5) }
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

/// Weiche Linie durch alle Punkte, ohne über die Werte hinauszuschießen
func smoothPath(_ pts: [CGPoint]) -> Path {
    var p = Path()
    guard let first = pts.first else { return p }
    p.move(to: first)
    for (a, b) in zip(pts, pts.dropFirst()) {
        let mid = (a.x + b.x) / 2
        p.addCurve(to: b, control1: CGPoint(x: mid, y: a.y), control2: CGPoint(x: mid, y: b.y))
    }
    return p
}

/// Verlauf der letzten Messwerte (Puls, Gewicht) als Linie mit Punkt am neuesten Wert.
struct HRChart: View {
    @Environment(\.palette) var pal
    let values: [Double]
    var color: Color?
    /// nil = so hoch wie der Platz
    var height: CGFloat? = 90
    var body: some View {
        let c = color.map { Hue.of($0, pal) } ?? pal.accent, techy = AppDesign.current.techy
        Canvas { ctx, size in
            guard values.count > 1 else { return }
            let lo = values.min() ?? 40, hi = values.max() ?? 120
            let dot: CGFloat = 4.5, w = size.width - dot * 1.6, h = size.height - 2 * dot
            let step = w / CGFloat(values.count - 1), span = max(1, hi - lo)
            let pts = values.enumerated().map { i, v -> CGPoint in
                let up = CGFloat((v - lo) / span)
                return CGPoint(x: step * CGFloat(i), y: dot + h * (0.86 - 0.80 * up))
            }
            let end = pts[pts.count - 1]
            var line = Path()
            if techy { line.addLines(pts) } else { line = smoothPath(pts) }
            var fill = line
            fill.addLine(to: CGPoint(x: end.x, y: size.height)); fill.addLine(to: CGPoint(x: 0, y: size.height)); fill.closeSubpath()
            ctx.fill(fill, with: .linearGradient(Gradient(colors: [c.opacity(0.38), c.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(line, with: .linearGradient(Gradient(colors: [Hue.light(c), c]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)),
                       style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            func spot(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: end.x - r, y: end.y - r, width: 2 * r, height: 2 * r)) }
            ctx.fill(spot(dot * 1.6), with: .color(c.opacity(0.28)))
            ctx.fill(spot(dot), with: .color(.white))
            ctx.fill(spot(dot * 0.62), with: .color(c))
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Schlafphasen als Hypnogramm (4 Bahnen: Wach, REM, Leicht, Tief).
struct Hypnogram: View {
    @Environment(\.palette) var pal
    let segments: [SleepSegment]
    /// nil = so hoch wie der Platz
    var height: CGFloat? = AppDesign.current.techy ? 90 : 120
    static func color(_ s: SleepStage, _ pal: Palette) -> Color {
        if AppDesign.current.techy {
            switch s { case .awake: return Palette.amber; case .rem: return Color(hex: 0xff2bd6); case .light: return pal.accent; case .deep: return Color(hex: 0x5b3cff) }
        }
        switch s { case .awake: return Color(hex: 0xff9f5a); case .rem: return Color(hex: 0x7fc4ff); case .light: return Color(hex: 0x6c8cff); case .deep: return Color(hex: 0x5a45e0) }
    }
    var body: some View {
        let techy = AppDesign.current.techy
        Canvas { ctx, size in
            guard let st = segments.first?.start, let en = segments.last?.end, en > st else { return }
            let span = en.timeIntervalSince(st)
            let lane: [SleepStage: CGFloat] = [.awake: 0, .rem: 1, .light: 2, .deep: 3]
            let h = size.height / 4
            func x(_ t: Date) -> CGFloat { CGFloat(t.timeIntervalSince(st) / span) * size.width }
            func mid(_ s: SleepStage) -> CGFloat { ((lane[s] ?? 0) + 0.5) * h }
            // Feine Verbindungen zwischen den Phasen
            if !techy {
                for (a, b) in zip(segments, segments.dropFirst()) where a.stage != b.stage {
                    var l = Path()
                    l.move(to: CGPoint(x: x(b.start), y: mid(a.stage))); l.addLine(to: CGPoint(x: x(b.start), y: mid(b.stage)))
                    ctx.stroke(l, with: .linearGradient(Gradient(colors: [Self.color(a.stage, pal).opacity(0.55), Self.color(b.stage, pal).opacity(0.55)]),
                                                        startPoint: CGPoint(x: 0, y: mid(a.stage)), endPoint: CGPoint(x: 0, y: mid(b.stage))), lineWidth: 2)
                }
            }
            for s in segments {
                let w = max(techy ? 1 : 5, x(s.end) - x(s.start))
                let r = techy ? 0 : min(w / 2, 7)
                ctx.fill(Path(roundedRect: CGRect(x: min(x(s.start), size.width - w), y: (lane[s.stage] ?? 0) * h + 1, width: w, height: h - 2), cornerRadius: r), with: .color(Self.color(s.stage, pal)))
            }
        }
        .frame(height: height)
    }
}
