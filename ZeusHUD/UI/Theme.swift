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
        case .mech: return "Mech"; case .circuit: return "Circuit"; case .real: return "Echt"; case .shatter: return "Splitter"
        case .holo: return "Holo"; case .neon: return "Cyber"; case .grid: return "Gitter"; case .classic: return "Klassik"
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
        [.cyber: "Leuchtendes HUD mit Gitter und Ecken", .glas: "Wie das neue iOS: klares Glas, ruhige Karten",
         .warm: "Warmer Abendhimmel, runde Symbole", .dunkel: "Reines Schwarz wie im iOS-Dunkelmodus", .hell: "Hell und klar wie im iOS-Hellmodus"][self]!
    }
    static var current: AppDesign { AppDesign(rawValue: UserDefaults.standard.string(forKey: "zeus.design") ?? "") ?? .glas }
    var light: Bool { self == .hell }
    var techy: Bool { self == .cyber }
}

/// Aktuelle Farben, abgeleitet vom gewählten Herz-Stil und Design.
struct Palette {
    let style: HeartStyle
    var design: AppDesign = AppDesign.current
    /// Akzentfarbe zum Herz-Stil: in Cyber das Neon der Vorlage, sonst die ruhigeren iOS-Systemfarben (hell mit mehr Kontrast).
    private var accentHex: UInt32 {
        switch design {
        case .warm: return 0xf08a24
        case .cyber: return style.c
        case .hell:
            switch style {
            case .mech: return 0x248a3d; case .circuit: return 0xd70015; case .real, .classic: return 0xd30f45; case .shatter: return 0xc93400
            case .holo: return 0x0071e3; case .neon: return 0x0c817b; case .grid: return 0x0071a4
            }
        case .glas, .dunkel:
            switch style {
            case .mech: return 0x30d158; case .circuit: return 0xff4245; case .real, .classic: return 0xff375f; case .shatter: return 0xff9230
            case .holo: return 0x2e9bff; case .neon: return 0x00dac3; case .grid: return 0x3cd3fe
            }
        }
    }
    var accent: Color { Color(hex: accentHex) }
    var accent2: Color { design == .warm ? Color(hex: 0xffc27a) : design.techy ? Color(hex: style.c2) : accent }
    /// Schrift auf Flächen in der Akzentfarbe
    var onAccent: Color {
        if design.techy { return Color(hex: 0x001018) }
        func lin(_ v: UInt32) -> Double { pow(Double(v & 0xFF) / 255, 2.2) }
        let lum = 0.2126 * lin(accentHex >> 16) + 0.7152 * lin(accentHex >> 8) + 0.0722 * lin(accentHex)
        return lum > 0.5 ? Color(hex: 0x0b0b0f) : .white
    }
    var hot: Color { design == .warm ? Color(hex: 0xe0603a) : Color(hex: style.a2) }
    var tint: Color { design == .warm ? Color(hex: 0x8a5a44) : Color(hex: style.tint) }
    static var d: AppDesign { AppDesign.current }
    static var bg: Color { [.cyber: Color(hex: 0x02070f), .glas: Color(hex: 0x06070c), .warm: Color(hex: 0x2a2427), .dunkel: Color.black, .hell: Color(hex: 0xf2f2f7)][d]! }
    static var panel: Color { d.light ? .white : Color(hex: 0x081c2c, alpha: 0.55) }
    static var text: Color { d.light ? Color(hex: 0x15171a) : .white }
    static var dim: Color { TextScale.contrast ? (d.light ? Color(hex: 0x3a3a40) : Color(hex: 0xdfe3ea)) : dimBase }
    /// Nebentext und Balken direkt auf Hintergrundbild oder Glas: dort ist Weiß (bzw. Schwarz) besser lesbar als Grau oder die Akzentfarbe
    static var onGlass: Color { d.techy || TextScale.contrast ? dim : text.opacity(0.75) }
    static func glassAccent(_ accent: Color) -> Color { d.techy ? accent : text.opacity(0.85) }
    static func glassBar(_ accent: Color) -> Color { d.techy || d.light ? accent : text }
    static var dimBase: Color { [.cyber: Color(hex: 0x7fa6bd), .glas: Color(hex: 0xaeb2bf), .warm: Color(hex: 0xcdbcb0), .dunkel: Color(hex: 0x9a9ca3), .hell: Color(hex: 0x6b6b73)][d]! }
    /// Karten auf Inhaltsseiten: ruhige Fläche, Glas bleibt den Bedienelementen
    static var card: Color {
        [.cyber: Color(hex: 0x081c2c, alpha: 0.55), .glas: Color(hex: 0x1c1d26, alpha: 0.78), .warm: Color(hex: 0x33272a, alpha: 0.62),
         .dunkel: Color(hex: 0x1c1c1e), .hell: Color.white][d]!
    }
    /// Leise Füllung für graue Knöpfe, Felder und Balken
    static var fill: Color { d.light ? Color(hex: 0x767680, alpha: 0.12) : Color(hex: 0x787880, alpha: 0.24) }
    static var green: Color { d.light ? Color(hex: 0x248a3d) : d.techy ? Color(hex: 0x3dffa2) : Color(hex: 0x30d158) }
    static var amber: Color { d.light ? Color(hex: 0xb25000) : d.techy ? Color(hex: 0xffb23d) : Color(hex: 0xff9f0a) }
    static var red: Color { d.light ? Color(hex: 0xd70015) : d.techy ? Color(hex: 0xff2e4d) : Color(hex: 0xff4245) }
}

private struct PaletteKey: EnvironmentKey { static let defaultValue = Palette(style: .holo) }
extension EnvironmentValues {
    var palette: Palette { get { self[PaletteKey.self] } set { self[PaletteKey.self] = newValue } }
}

/// Schriften: im Cyber-Design die der Vorlage (Orbitron, Rajdhani, JetBrains Mono, liegen in Resources/Fonts), sonst San Francisco wie im System.
enum HUDFont {
    static func display(_ size: CGFloat, black: Bool = false) -> Font {
        AppDesign.current.techy ? .custom(black ? "Orbitron-Black" : "Orbitron-Bold", size: size * TextScale.f)
                                : .system(size: TextScale.f * max(size * 1.08, 12), weight: .bold)
    }
    static func mono(_ size: CGFloat, bold: Bool = true) -> Font {
        AppDesign.current.techy ? .custom(bold ? "JetBrainsMono-SemiBold" : "JetBrainsMono-Regular", size: size * TextScale.f)
                                : .system(size: TextScale.f * max(size * 1.12, 12), weight: bold ? .medium : .regular).monospacedDigit()
    }
    /// Fließtext, nie kleiner als 13 (wie auf Android)
    static func body(_ size: CGFloat, bold: Bool = false) -> Font {
        AppDesign.current.techy ? .custom(bold ? "Rajdhani-Bold" : "Rajdhani-SemiBold", size: max(size, 13) * TextScale.f)
                                : .system(size: TextScale.f * max(size * 0.92, 13), weight: bold ? .semibold : .regular, design: .default)
    }
    /// Größe wie im System, im Cyber-Design aber Rajdhani statt San Francisco (läuft schmaler, deshalb etwas größer)
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        AppDesign.current.techy ? .custom(weight == .bold || weight == .heavy ? "Rajdhani-Bold" : "Rajdhani-SemiBold", size: size * 1.08 * TextScale.f)
                                : .system(size: TextScale.f * size, weight: weight)
    }
    /// Seitentitel in der Leiste oben: im Cyber-Design Orbitron wie die übrigen Titel, sonst wie im System
    @MainActor static func applyToNavigationBar() {
        let bar = UINavigationBar.appearance()
        func attributes(_ name: String, _ size: CGFloat) -> [NSAttributedString.Key: Any]? {
            guard AppDesign.current.techy, let font = UIFont(name: name, size: size * TextScale.f) else { return nil }
            return [.font: font]
        }
        bar.titleTextAttributes = attributes("Orbitron-Bold", 14)
        bar.largeTitleTextAttributes = attributes("Orbitron-Black", 22)
    }
    /// Titel einer Seite, die als Blatt oder Vollbild aufgeht
    static var title: Font { AppDesign.current.techy ? display(18, black: true) : .system(size: TextScale.f * 28, weight: .bold) }
    /// Großer Titel eines Reiters (34 pt wie in iOS)
    static var largeTitle: Font { AppDesign.current.techy ? display(18, black: true) : .system(size: TextScale.f * 34, weight: .bold) }
    /// Sperrung und Großschreibung gibt es nur im Cyber-Design
    static func wide(_ t: CGFloat) -> CGFloat { AppDesign.current.techy ? t : 0 }
    static var textCase: Text.Case? { AppDesign.current.techy ? .uppercase : nil }
}

/// Rahmen mit abgeschrägten Ecken wie die Panels der Web-App.
struct ChamferShape: Shape {
    var cut: CGFloat = 14
    func path(in r: CGRect) -> Path {
        // Nur im Cyber-Design eckig, sonst runde Ecken
        if !AppDesign.current.techy {
            return RoundedRectangle(cornerRadius: min(cut * 1.86, r.height / 2), style: .continuous).path(in: r)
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
