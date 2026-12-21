import SwiftUI

/// Hintergrund: dunkles Raster, farbiger Schein, Scanlines.
struct HUDBackground: View {
    @Environment(\.palette) var pal
    var body: some View {
        ZStack {
            Palette.bg
            RadialGradient(colors: [pal.tint.opacity(0.16), .clear], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: 420)
            Canvas { ctx, size in
                var grid = Path()
                stride(from: 0.0, through: size.width, by: 40).forEach { grid.move(to: CGPoint(x: $0, y: 0)); grid.addLine(to: CGPoint(x: $0, y: size.height)) }
                stride(from: 0.0, through: size.height, by: 40).forEach { grid.move(to: CGPoint(x: 0, y: $0)); grid.addLine(to: CGPoint(x: size.width, y: $0)) }
                ctx.stroke(grid, with: .color(pal.accent.opacity(0.05)), lineWidth: 1)
                var scan = Path()
                stride(from: 0.0, through: size.height, by: 3).forEach { scan.addRect(CGRect(x: 0, y: $0, width: size.width, height: 1)) }
                ctx.fill(scan, with: .color(.black.opacity(0.18)))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

struct Panel<Content: View>: View {
    @Environment(\.palette) var pal
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.panel)
            .overlay(ChamferShape().stroke(pal.accent.opacity(0.28), lineWidth: 1))
            .clipShape(ChamferShape())
            .overlay(alignment: .topLeading) { Rectangle().fill(pal.accent).frame(width: 22, height: 2).shadow(color: pal.accent, radius: 4) }
            .overlay(alignment: .bottomTrailing) { Rectangle().fill(pal.accent).frame(width: 22, height: 2).shadow(color: pal.accent, radius: 4) }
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
            .background(filled ? pal.accent : (active ? pal.accent.opacity(0.12) : Color.clear))
            .overlay(ChamferShape(cut: 12).stroke(active || filled ? pal.accent : pal.accent.opacity(0.35), lineWidth: 1))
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
