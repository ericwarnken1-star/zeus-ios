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

/// Aktuelle Farben, abgeleitet vom gewählten Herz-Stil.
struct Palette {
    let style: HeartStyle
    var accent: Color { Color(hex: style.c) }
    var accent2: Color { Color(hex: style.c2) }
    var hot: Color { Color(hex: style.a2) }
    var tint: Color { Color(hex: style.tint) }
    static let bg = Color(hex: 0x02070f)
    static let panel = Color(hex: 0x081c2c, alpha: 0.55)
    static let dim = Color(hex: 0x7fa6bd)
    static let green = Color(hex: 0x3dffa2)
    static let amber = Color(hex: 0xffb23d)
    static let red = Color(hex: 0xff2e4d)
}

private struct PaletteKey: EnvironmentKey { static let defaultValue = Palette(style: .holo) }
extension EnvironmentValues {
    var palette: Palette { get { self[PaletteKey.self] } set { self[PaletteKey.self] = newValue } }
}

/// Schriften der Vorlage (Orbitron, Rajdhani, JetBrains Mono) – liegen in Resources/Fonts.
enum HUDFont {
    static func display(_ size: CGFloat, black: Bool = false) -> Font { .custom(black ? "Orbitron-Black" : "Orbitron-Bold", size: size) }
    static func mono(_ size: CGFloat, bold: Bool = true) -> Font { .custom(bold ? "JetBrainsMono-SemiBold" : "JetBrainsMono-Regular", size: size) }
    static func body(_ size: CGFloat, bold: Bool = false) -> Font { .custom(bold ? "Rajdhani-Bold" : "Rajdhani-SemiBold", size: size) }
}

/// Rahmen mit abgeschrägten Ecken wie die Panels der Web-App.
struct ChamferShape: Shape {
    var cut: CGFloat = 14
    func path(in r: CGRect) -> Path {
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
