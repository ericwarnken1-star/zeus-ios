import SwiftUI

/// Hintergrund: tiefes Dunkel mit leuchtenden Farbflächen, durch die die Glas-Kacheln schimmern.
struct HUDBackground: View {
    @Environment(\.palette) var pal
    var body: some View {
        ZStack {
            Palette.bg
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
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// Glas-Kachel: unscharfer, durchscheinender Hintergrund, Glanzkante oben links, farbiger Schimmer.
struct GlassBackground<S: Shape>: View {
    @Environment(\.palette) var pal
    let shape: S
    var strength: Double = 1
    var body: some View {
        ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill(LinearGradient(colors: [Color.white.opacity(0.14 * strength), pal.accent.opacity(0.06 * strength), Color.white.opacity(0.02)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.stroke(LinearGradient(colors: [Color.white.opacity(0.55), pal.accent.opacity(0.35), Color.white.opacity(0.08), pal.accent.opacity(0.25)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        }
    }
}

struct Panel<Content: View>: View {
    @Environment(\.palette) var pal
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GlassBackground(shape: ChamferShape()))
            .clipShape(ChamferShape())
            .overlay(alignment: .top) {
                // Lichtreflex oben
                LinearGradient(colors: [Color.white.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 18).clipShape(ChamferShape()).allowsHitTesting(false)
            }
            .overlay(alignment: .topLeading) { Rectangle().fill(pal.accent).frame(width: 22, height: 2).shadow(color: pal.accent, radius: 5) }
            .overlay(alignment: .bottomTrailing) { Rectangle().fill(pal.accent).frame(width: 22, height: 2).shadow(color: pal.accent, radius: 5) }
            .shadow(color: Color.black.opacity(0.35), radius: 14, y: 8)
    }
}

struct SectionTitle: View {
    @Environment(\.palette) var pal
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Rectangle().fill(pal.accent).frame(width: 14, height: 2)
            Text(text).font(HUDFont.mono(11)).tracking(3).foregroundColor(pal.accent)
            Rectangle().fill(pal.accent.opacity(0.25)).frame(height: 1)
        }
        .padding(.top, 8)
    }
}

struct Label2: View {
    let text: String
    var body: some View { Text(text).font(HUDFont.mono(11)).tracking(2).foregroundColor(Palette.dim) }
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
                    if live { Text("LIVE").font(HUDFont.mono(8)).foregroundColor(Palette.green) }
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value).font(HUDFont.display(24)).foregroundColor(.white).minimumScaleFactor(0.6).lineLimit(1)
                    Text(unit).font(HUDFont.display(12)).foregroundColor(Palette.dim)
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(pal.accent.opacity(0.12))
                        Rectangle().fill(pal.accent).frame(width: g.size.width * min(1, max(0, fraction))).shadow(color: pal.accent, radius: 4)
                    }
                }
                .frame(height: 3).padding(.top, 4)
                .animation(.easeOut(duration: 0.6), value: fraction)
            }
        }
    }
}

/// Knopf im HUD-Stil.
struct HUDButtonStyle: ButtonStyle {
    @Environment(\.palette) var pal
    var filled = false
    var active = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(HUDFont.display(filled ? 15 : 11))
            .tracking(filled ? 2 : 1)
            .multilineTextAlignment(.center)
            .foregroundColor(filled ? Color(hex: 0x001018) : (active ? pal.accent : pal.accent.opacity(0.85)))
            .frame(maxWidth: .infinity, minHeight: filled ? 52 : 46)
            .padding(.horizontal, 4)
            .background {
                if filled {
                    ZStack {
                        LinearGradient(colors: [pal.accent, pal.accent.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                        LinearGradient(colors: [Color.white.opacity(0.45), .clear], startPoint: .top, endPoint: .center)
                    }
                } else {
                    ZStack {
                        Rectangle().fill(.ultraThinMaterial)
                        (active ? pal.accent.opacity(0.18) : Color.white.opacity(0.04))
                        LinearGradient(colors: [Color.white.opacity(0.16), .clear], startPoint: .top, endPoint: .center)
                    }
                }
            }
            .overlay(ChamferShape(cut: 12).stroke(LinearGradient(colors: [Color.white.opacity(filled ? 0.7 : 0.45), active || filled ? pal.accent : pal.accent.opacity(0.35)],
                                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .clipShape(ChamferShape(cut: 12))
            .shadow(color: pal.accent.opacity(filled || active ? 0.4 : 0), radius: 10)
            .opacity(configuration.isPressed ? 0.6 : 1)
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
            Text(status.text).font(HUDFont.mono(12)).foregroundColor(color)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(Capsule().fill(Color(hex: 0x020c16, alpha: 0.7)))
        .overlay(Capsule().stroke(Palette.dim.opacity(0.3)))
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
            ctx.stroke(p, with: .color(pal.accent), lineWidth: 2)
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
                ctx.fill(Path(CGRect(x: x, y: lane[s.stage]! * h + 1, width: w, height: h - 2)), with: .color(Self.color(s.stage, pal)))
            }
        }
        .frame(height: 90)
    }
}
