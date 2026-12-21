import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
}
extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

/// Die 8 Herz-Stile der Web-Vorlage mit ihren Farben.
enum HeartStyle: String, CaseIterable, Identifiable {
    case mech, circuit, real, shatter, holo, neon, grid, classic
    var id: String { rawValue }
    var label: String {
        switch self {
        case .mech: return "MECH"; case .circuit: return "CIRCUIT"; case .real: return "ECHT"; case .shatter: return "SPLITTER"
        case .holo: return "HOLO"; case .neon: return "CYBER"; case .grid: return "GITTER"; case .classic: return "KLASSIK"
        }
    }
    var c: UInt32 { [.mech: 0x9dff1a, .circuit: 0xff2a3a, .real: 0xff4d5e, .shatter: 0xff6a2a, .holo: 0x29d9ff, .neon: 0x19ffd1, .grid: 0x29d9ff, .classic: 0xff5c7a][self]! }
    var c2: UInt32 { [.mech: 0xd8ff8a, .circuit: 0xff9aa5, .real: 0xffb0b8, .shatter: 0xffc39a, .holo: 0x9cf0ff, .neon: 0xa8fff0, .grid: 0x9cf0ff, .classic: 0xffc2cf][self]! }
    var a2: UInt32 { [.mech: 0xff2bd6, .circuit: 0xffb23d, .real: 0xff8a3d, .shatter: 0xff2a3a, .holo: 0xff2e7a, .neon: 0xff2bd6, .grid: 0xffb23d, .classic: 0xffd23d][self]! }
    var tint: UInt32 { [.mech: 0x9dff1a, .circuit: 0xff2a3a, .real: 0xb40a1e, .shatter: 0xff5a1e, .holo: 0x29d9ff, .neon: 0xff2bd6, .grid: 0x29d9ff, .classic: 0xff3c64][self]! }
}

/// Wählbare Designs (Aussehen der ganzen App). Das Herz und seine Farbe wählt man zusätzlich.
enum AppDesign: String, CaseIterable, Identifiable {
    case cyber, glas, warm, dunkel, hell
    var id: String { rawValue }
    var label: String { [.cyber: "Cyber", .glas: "Glas", .warm: "Warm", .dunkel: "Schlicht dunkel", .hell: "Schlicht hell"][self]! }
    var info: String {
        [.cyber: "Leuchtendes HUD mit Gitter und Ecken", .glas: "Wie beim iPhone: Milchglas, runde Symbole",
         .warm: "Warmer Abendhimmel, runde Kacheln", .dunkel: "Ruhig, dunkel, ohne Effekte", .hell: "Hell und klar wie eine System-App"][self]!
    }
    static var current: AppDesign { AppDesign(rawValue: UserDefaults.standard.string(forKey: "zeus.design") ?? "") ?? .glas }
    var light: Bool { self == .hell }
    var techy: Bool { self == .cyber }
}

/// Aktuelle Farben, abgeleitet vom gewählten Herz-Stil und Design.
struct Palette {
    let style: HeartStyle
    var design: AppDesign = AppDesign.current
    private func shade(_ c: UInt32) -> Color {
        guard design.light else { return Color(hex: c) }
        // auf hellem Grund dunkler, damit es lesbar bleibt
        let r = Double((c >> 16) & 0xFF) * 0.62, g = Double((c >> 8) & 0xFF) * 0.62, b = Double(c & 0xFF) * 0.62
        return Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: 1)
    }
    var accent: Color { design == .warm ? Color(hex: 0xf08a24) : shade(style.c) }
    var accent2: Color { design == .warm ? Color(hex: 0xffc27a) : shade(style.c2) }
    var hot: Color { design == .warm ? Color(hex: 0xe0603a) : Color(hex: style.a2) }
    var tint: Color { design == .warm ? Color(hex: 0x8a5a44) : Color(hex: style.tint) }
    static var d: AppDesign { AppDesign.current }
    static var bg: Color { [.cyber: Color(hex: 0x02070f), .glas: Color(hex: 0x070b18), .warm: Color(hex: 0x2a2427), .dunkel: Color(hex: 0x0f1012), .hell: Color(hex: 0xf2f2f7)][d]! }
    static var panel: Color { d.light ? .white : Color(hex: 0x081c2c, alpha: 0.55) }
    static var text: Color { d.light ? Color(hex: 0x15171a) : .white }
    static var dim: Color { TextScale.contrast ? (d.light ? Color(hex: 0x3a3a40) : Color(hex: 0xdfe3ea)) : dimBase }
    static var dimBase: Color { [.cyber: Color(hex: 0x7fa6bd), .glas: Color(hex: 0xa9b4c8), .warm: Color(hex: 0xcdbcb0), .dunkel: Color(hex: 0x9a9ca3), .hell: Color(hex: 0x6b6b73)][d]! }
    static var green: Color { d.light ? Color(hex: 0x1f9d55) : Color(hex: 0x3dffa2) }
    static var amber: Color { d.light ? Color(hex: 0xb86e00) : Color(hex: 0xffb23d) }
    static var red: Color { d.light ? Color(hex: 0xd0182f) : Color(hex: 0xff2e4d) }
}

private struct PaletteKey: EnvironmentKey { static let defaultValue = Palette(style: .holo) }
extension EnvironmentValues {
    var palette: Palette { get { self[PaletteKey.self] } set { self[PaletteKey.self] = newValue } }
}

/// Schriften der Vorlage (Orbitron, Rajdhani, JetBrains Mono) – liegen in Resources/Fonts.
enum HUDFont {
    static func display(_ size: CGFloat, black: Bool = false) -> Font {
        AppDesign.current.techy ? .custom(black ? "Orbitron-Black" : "Orbitron-Bold", size: size * TextScale.f)
                                : .system(size: TextScale.f * size * 1.02, weight: black ? .heavy : .bold, design: .rounded)
    }
    static func mono(_ size: CGFloat, bold: Bool = true) -> Font {
        AppDesign.current.techy ? .custom(bold ? "JetBrainsMono-SemiBold" : "JetBrainsMono-Regular", size: size * TextScale.f)
                                : .system(size: TextScale.f * size * 1.05, weight: bold ? .semibold : .regular, design: .rounded)
    }
    static func body(_ size: CGFloat, bold: Bool = false) -> Font {
        AppDesign.current.techy ? .custom(bold ? "Rajdhani-Bold" : "Rajdhani-SemiBold", size: size * TextScale.f)
                                : .system(size: TextScale.f * size * 0.92, weight: bold ? .semibold : .regular, design: .default)
    }
}

/// Rahmen mit abgeschrägten Ecken wie die Panels der Web-App.
struct ChamferShape: Shape {
    var cut: CGFloat = 14
    func path(in r: CGRect) -> Path {
        // Nur im Cyber-Design eckig, sonst runde Ecken
        if !AppDesign.current.techy {
            return RoundedRectangle(cornerRadius: min(cut * 1.45, r.height / 2), style: .continuous).path(in: r)
        }
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - cut, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + cut))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + cut, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - cut))
        p.closeSubpath()
        return p
    }
}
