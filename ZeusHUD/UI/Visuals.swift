import SwiftUI
import UIKit

// MARK: - Farben

/// Feste Farbe je Messwert: Schritte sind überall orange, Wasser überall blau. So erkennt man Werte, ohne zu lesen.
/// Auf Android heißen sie genauso (`Hue` in `Visuals.kt`).
enum Hue {
    static let pulse = Color(hex: 0xff375f)
    static let steps = Color(hex: 0xff6b3d)
    static let training = Color(hex: 0x8b6cff)
    static let water = Color(hex: 0x22a7f2)
    static let food = Color(hex: 0x34b84a)
    static let sleep = Color(hex: 0x6e6bff)
    static let calories = Color(hex: 0xff5e3a)
    static let oxygen = Color(hex: 0x1fb3c9)
    static let pressure = Color(hex: 0xe0457b)
    static let breath = Color(hex: 0x1db8a0)
    static let stress = Color(hex: 0xb45cf0)
    static let distance = Color(hex: 0x22b573)
    static let battery = Color(hex: 0x34b84a)
    static let level = Color(hex: 0xf2a81d)
    static let day = Color(hex: 0xff9f0a)
    static let weight = Color(hex: 0x5b7ba6)
    static let protein = Color(hex: 0xff4f9a)
    static let carbs = Color(hex: 0xffb02e)
    static let fat = Color(hex: 0x7c6bff)

    /// Heller Ton für den Anfang eines Verlaufs
    static func light(_ c: Color) -> Color { c.blended(.white, 0.34) }
    /// Im Cyber-Design bleibt alles in der Farbe des Herzens
    static func of(_ c: Color, _ pal: Palette) -> Color { AppDesign.current.techy ? pal.accent : c }
}

extension Color {
    /// Mischt die Farbe mit einer zweiten (0 = unverändert, 1 = ganz die zweite)
    func blended(_ other: UIColor, _ t: CGFloat) -> Color {
        let a = rgb, b = Color(uiColor: other).rgb
        func mix(_ x: CGFloat, _ y: CGFloat) -> Double { Double(x + (y - x) * t) }
        return Color(.sRGB, red: mix(a.r, b.r), green: mix(a.g, b.g), blue: mix(a.b, b.b), opacity: 1)
    }
    fileprivate var rgb: (r: CGFloat, g: CGFloat, b: CGFloat) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (r, g, b)
    }
}

/// Farbschein oben auf der Seite: jeder Bereich hat seinen eigenen, wie in Apples Health-App. nil = Farbe des Herzens.
private struct PageTintKey: EnvironmentKey { static let defaultValue: Color? = nil }
extension EnvironmentValues {
    var pageTint: Color? { get { self[PageTintKey.self] } set { self[PageTintKey.self] = newValue } }
}
extension Dest {
    /// Graue Bereiche nehmen die Farbe des Herzens, Gelb würde auf Schwarz braun wirken und wird Orange
    var pageTint: Color? {
        let c = color.rgb
        if max(c.r, c.g, c.b) - min(c.r, c.g, c.b) < 0.25 { return nil }
        return c.r > 0.9 && c.g > 0.55 ? Hue.steps : color
    }
}

// MARK: - Kleine Bausteine

/// Läuft beim Erscheinen einmal weich von 0 auf 1 (Ringe und Balken wachsen dann auf ihren Wert)
struct Grow<C: View>: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var t: Double = 0
    let seconds: Double
    let content: (Double) -> C
    init(_ seconds: Double = 0.9, @ViewBuilder content: @escaping (Double) -> C) { self.seconds = seconds; self.content = content }
    var body: some View {
        content(t).animation(calm ? nil : .easeOut(duration: seconds), value: t).onAppear { t = 1 }
    }
}

/// Kleines farbiges Symbol vor einem Wert oder Titel
struct IconChip: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 30
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.5, weight: .semibold)).foregroundColor(IconFill.ink(color))
            .frame(width: size, height: size)
            .background(IconFill.deep ? AnyView(IconFill(color: color)) : AnyView(LinearGradient(colors: [color.blended(.white, 0.20), color.blended(.black, 0.08)], startPoint: .top, endPoint: .bottom)))
            .clipShape(IconOutline(size: size))
            .overlay { if IconFill.deep { IconOutline(size: size).stroke(IconFill.rim(color), lineWidth: 0.8) } }
            .accessibilityHidden(true)
    }
}

/// Fläche einer antippbaren Karte
struct TileSurface: ViewModifier {
    var cut: CGFloat = 13
    func body(content: Content) -> some View {
        content.background(CardBackground(shape: ChamferShape(cut: cut))).contentShape(ChamferShape(cut: cut))
    }
}

/// Zieht sich beim Drücken leicht zusammen und federt zurück
struct SoftPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.965 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Balken mit Farbverlauf. `over`: wird rot, wenn das Ziel überschritten ist.
struct ValueBar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 6
    var over = false
    var body: some View {
        let c = over && fraction > 1 ? Palette.red : color
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(AppDesign.current.techy ? c.opacity(0.15) : Palette.fill)
                Grow { t in
                    Capsule().fill(LinearGradient(colors: [c, Hue.light(c)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * min(1, max(0, fraction)) * t)
                        .shadow(color: AppDesign.current.techy ? c : .clear, radius: 4)
                }
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.6), value: fraction)
        .accessibilityHidden(true)
    }
}

/// Nährwert als Zeile mit eigenem Balken
struct MacroBar: View {
    let label: String
    let value: Double
    let goal: Double
    let color: Color
    var dim = Palette.dim
    var showGoal = false
    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(label).foregroundColor(dim)
                Spacer(minLength: 4)
                Text("\(Int(value))").fontWeight(.semibold).foregroundColor(Palette.text)
                Text(showGoal ? " / \(Int(goal)) g" : " g").foregroundColor(showGoal ? dim : Palette.text)
            }
            .font(HUDFont.ui(12)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            ValueBar(fraction: value / max(1, goal), color: color, height: 5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(Int(value)) von \(Int(goal)) Gramm")
    }
}

// MARK: - Herz-Ringe

struct HeartGoal: Identifiable {
    var id: String { label }
    let label: String
    let value: String
    let fraction: Double
    let color: Color
}

/// Tagesziele für die Herz-Ringe: Schritte, Training, Trinken
@MainActor
enum DayGoals {
    /// Bewegungsziel pro Tag in Minuten
    static let trainingMinutes = 30.0

    static func build(_ w: WatchManager) -> [HeartGoal] {
        let n = NutritionStore.shared, run = RunSession.shared
        let steps = w.stepsToday ?? 0
        var minutes = WorkoutLog.today().reduce(0.0) { $0 + $1.seconds / 60 }
        if run.running { minutes += run.elapsed / 60 }
        if w.workout.running { minutes += w.workout.elapsed / 60 }
        let ml = n.waterMl(on: Date())
        return [
            HeartGoal(label: "Schritte", value: steps.formatted(.number.locale(german)), fraction: Double(steps) / Double(max(1, StepGoal.value)), color: Hue.steps),
            HeartGoal(label: "Training", value: "\(Int(minutes)) / \(Int(trainingMinutes)) min", fraction: minutes / trainingMinutes, color: Hue.training),
            HeartGoal(label: "Trinken", value: "\(liters(ml)) / \(liters(n.goals.waterMl)) l", fraction: ml / max(1, n.goals.waterMl), color: Hue.water),
        ]
    }
}

/// Hält „28. Dezember“ zusammen, damit ein Datum nach dem Wochentag umbricht und nicht mittendrin
func glued(_ date: String) -> String { date.replacingOccurrences(of: ". ", with: ".\u{00A0}") }
/// Schlafdauer überall gleich: „7 h 5 min“, unter einer Stunde „45 min“
func sleepTime(_ minutes: Double) -> String {
    let m = max(0, Int(minutes.rounded()))
    return m < 60 ? "\(m) min" : "\(m / 60) h \(m % 60) min"
}
/// Eine Nachkommastelle mit Komma
func comma1(_ v: Double) -> String { String(format: "%.1f", locale: german, v) }

/// Milliliter als Liter: „1,2“, und wenn es genauer ist „1,25“. Sonst stünde bei 1.250 ml „1,2“ und daneben 50 %.
func liters(_ ml: Double) -> String { let c = Int((ml / 10).rounded()); return String(format: c % 10 == 0 ? "%.1f" : "%.2f", locale: german, Double(c) / 100) }

/// Herz als offene Linie: beginnt in der Kerbe oben und läuft im Uhrzeigersinn. `ring` 0 außen, 1, 2 innen.
struct HeartLine: Shape {
    let ring: Int
    func path(in r: CGRect) -> Path {
        let s = min(r.width, r.height), k = 1 - 0.30 * CGFloat(ring), top = 0.24 + 0.095 * CGFloat(ring)
        let ox = r.midX - s / 2, oy = r.midY - s / 2 + s * 0.02
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + ((x - 0.5) * k + 0.5) * s, y: oy + ((y - 0.24) * k + top) * s) }
        var h = Path()
        h.move(to: p(0.5, 0.24))
        h.addCurve(to: p(0.91, 0.14), control1: p(0.58, 0.05), control2: p(0.80, 0))
        h.addCurve(to: p(0.5, 0.92), control1: p(1.04, 0.31), control2: p(0.96, 0.50))
        h.addCurve(to: p(0.09, 0.14), control1: p(0.04, 0.50), control2: p(-0.04, 0.31))
        h.addCurve(to: p(0.5, 0.24), control1: p(0.20, 0), control2: p(0.42, 0.05))
        return h
    }
}

/// Das Zeichen von DigiFit als Tagesziel: drei Herzen ineinander, die sich mit Schritten, Training und Wasser füllen.
/// Mit Absicht keine runden Ringe: Apple möchte seine Aktivitätsringe nicht für andere Werte nachgemacht haben.
struct HeartRings: View {
    let goals: [HeartGoal]
    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            let line = StrokeStyle(lineWidth: s * 0.062, lineCap: .round, lineJoin: .round)
            ZStack {
                ForEach(Array(goals.prefix(3).enumerated()), id: \.element.id) { i, goal in
                    HeartLine(ring: i).stroke(goal.color.opacity(0.20), style: line)
                    if goal.fraction > 0.005 {
                        Grow { t in
                            HeartLine(ring: i).trim(from: 0, to: min(1, goal.fraction) * t)
                                .stroke(LinearGradient(colors: [Hue.light(goal.color), goal.color], startPoint: UnitPoint(x: 0.4, y: 0), endPoint: UnitPoint(x: 0.7, y: 1)), style: line)
                        }
                        .animation(.easeOut(duration: 0.7), value: goal.fraction)
                    }
                }
            }
            .padding(s * 0.045)
            .frame(width: g.size.width, height: g.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(goals.map { "\($0.label) \(Int($0.fraction * 100)) Prozent" }.joined(separator: ", "))
    }
}

/// Zeile neben den Herz-Ringen: Farbstrich, Name, Wert
struct GoalLine: View {
    let goal: HeartGoal
    var dim = Palette.dim
    var body: some View {
        HStack(spacing: 10) {
            Capsule().fill(LinearGradient(colors: [Hue.light(goal.color), goal.color], startPoint: .top, endPoint: .bottom)).frame(width: 4, height: 32 * TextScale.f)
            VStack(alignment: .leading, spacing: 1) {
                Text(goal.label).font(HUDFont.ui(12)).foregroundColor(dim)
                Text(goal.value).font(HUDFont.ui(15, .bold)).foregroundColor(Palette.text).monospacedDigit()
            }
            .lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

/// Karte mit Herz-Ringen und den drei Werten daneben
struct HeartGoalsPanel: View {
    let goals: [HeartGoal]
    var body: some View {
        Panel {
            HStack(spacing: 22) {
                HeartRings(goals: goals).frame(width: 150, height: 142)
                VStack(alignment: .leading, spacing: 11) { ForEach(goals) { GoalLine(goal: $0) } }
            }
            .padding(.vertical, 4)
        }
    }
}

/// Runder Fortschritt mit Farbverlauf, in der Mitte freier Inhalt
struct GradientRing<C: View>: View {
    let fraction: Double
    let color: Color
    var width: CGFloat = 12
    @ViewBuilder var center: C
    var body: some View {
        ZStack {
            Circle().inset(by: width / 2).stroke(color.opacity(0.18), lineWidth: width)
            if fraction > 0.002 {
                Grow { t in
                    Circle().inset(by: width / 2).trim(from: 0, to: min(1, fraction) * t)
                        .stroke(LinearGradient(colors: [Hue.light(color), color], startPoint: .leading, endPoint: .trailing), style: StrokeStyle(lineWidth: width, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .shadow(color: AppDesign.current.techy ? color : .clear, radius: 5)
                }
                .animation(.easeOut(duration: 0.7), value: fraction)
            }
            center.padding(width + 7)
        }
    }
}

/// Zahl mit kleiner Zeile darunter für die Mitte eines Rings
struct RingValue: View {
    let value: String
    let label: String
    var size: CGFloat = 26
    var dim = Palette.dim
    var body: some View {
        VStack(spacing: 0) {
            Text(value).font(AppDesign.current.techy ? HUDFont.display(size * 0.8, black: true) : .system(size: TextScale.f * size, weight: .bold)).foregroundColor(Palette.text).monospacedDigit().contentTransition(.numericText())
            if !label.isEmpty { Text(label).font(HUDFont.ui(max(11, size * 0.4))).foregroundColor(dim) }
        }
        .lineLimit(1).minimumScaleFactor(0.5)
    }
}

// MARK: - Wasser, Balken, Auswahl

private struct Wave: Shape {
    var level: Double
    let phase: Double
    let height: CGFloat
    var animatableData: Double { get { level } set { level = newValue } }
    func path(in r: CGRect) -> Path {
        let y = r.maxY - r.height * level
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        let turn = 2 * Double.pi / Double(max(1, r.width))
        for x in stride(from: 0.0, through: Double(r.width) + 6, by: 6) {
            p.addLine(to: CGPoint(x: r.minX + CGFloat(x), y: y + height * CGFloat(sin(x * turn + phase))))
        }
        p.addLine(to: CGPoint(x: r.maxX + 6, y: r.maxY)); p.closeSubpath()
        return p
    }
}

/// Wasserstand mit sanften Wellen, füllt die Fläche von unten
struct WaterWaves: View {
    let fraction: Double
    var color = Hue.water
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var visible = true
    var body: some View {
        let f = min(1, max(0, fraction)), h: CGFloat = f > 0.985 ? 0 : 3.5
        if f > 0.001 {
            Grow(1.2) { t in
                TimelineView(.animation(minimumInterval: 1 / 24, paused: calm || !visible)) { c in
                    let phase = c.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 5.2) / 5.2 * 2 * .pi
                    ZStack {
                        Wave(level: f * t, phase: 1.8 - phase, height: h).fill(LinearGradient(colors: [Hue.light(color).opacity(0.45), color.opacity(0.30)], startPoint: .top, endPoint: .bottom))
                        Wave(level: f * t, phase: phase, height: h).fill(LinearGradient(colors: [color.opacity(0.80), color.opacity(0.50)], startPoint: .top, endPoint: .bottom)).offset(y: 3)
                    }
                }
            }
            .animation(.easeOut(duration: 0.9), value: f)
            .onAppear { visible = true }.onDisappear { visible = false }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// Kleine Balken ohne Beschriftung (Widgets): der letzte Tag leuchtet
struct MiniBars: View {
    let values: [Double]
    let color: Color
    var goal: Double?
    var body: some View {
        let top = max(values.max() ?? 1, goal ?? 0, 1)
        GeometryReader { g in
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                    let w = min(g.size.width / CGFloat(max(1, values.count)) * 0.58, 14)
                    Grow { t in
                        Capsule().fill(LinearGradient(colors: [Hue.light(color), color], startPoint: .top, endPoint: .bottom))
                            .frame(width: w, height: max(w, g.size.height * v / top * t))
                    }
                    .opacity(v <= 0 ? 0.18 : i == values.count - 1 ? 1 : 0.42)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Auswahl nebeneinander: die Leiste von iOS, im Cyber-Design HUD-Knöpfe
struct Segmented<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T
    var body: some View {
        if AppDesign.current.techy {
            HStack(spacing: 8) {
                ForEach(options, id: \.0) { o in
                    // Ein einzelnes Wort wird lieber kleiner als mitten im Wort getrennt
                    Button { selection = o.0 } label: { Text(o.1).lineLimit(o.1.contains(" ") ? 2 : 1).minimumScaleFactor(0.6) }.buttonStyle(HUDButtonStyle(active: selection == o.0))
                }
            }
        } else {
            Picker("Auswahl", selection: $selection) { ForEach(options, id: \.0) { Text($0.1).tag($0.0) } }
                .pickerStyle(.segmented).controlSize(.large)
        }
    }
}

// MARK: - Sport

extension Sport {
    private static let symbols: [String: String] = [
        "run": "figure.run", "walk": "figure.walk", "hike": "figure.hiking", "trail": "figure.run", "climbstairs": "figure.stairs", "wheelchair": "figure.roll",
        "cycle": "figure.outdoor.cycle", "mtb": "figure.outdoor.cycle", "ebike": "figure.outdoor.cycle", "handcycle": "figure.hand.cycling", "indoorcycle": "figure.indoor.cycle",
        "sail": "figure.sailing", "canoe": "figure.rower", "kayak": "figure.rower", "sup": "figure.surfing", "rowboat": "figure.rower", "swimopen": "figure.open.water.swim",
        "swimpool": "figure.pool.swim", "surf": "figure.surfing", "kite": "figure.surfing", "waterpolo": "figure.waterpolo", "waterfit": "figure.water.fitness", "fishing": "figure.fishing",
        "ski": "figure.skiing.downhill", "xc": "figure.skiing.crosscountry", "snowboard": "figure.snowboarding", "skate": "figure.skating", "curling": "figure.curling",
        "strength": "figure.strengthtraining.traditional", "functional": "figure.strengthtraining.functional", "hiit": "figure.highintensity.intervaltraining",
        "crosstraining": "figure.cross.training", "core": "figure.core.training", "elliptical": "figure.elliptical", "rowing": "figure.rower", "stepper": "figure.stair.stepper",
        "jumprope": "figure.jumprope", "mixedcardio": "figure.mixed.cardio", "fitnessgaming": "gamecontroller.fill", "cooldown": "figure.cooldown",
        "yoga": "figure.yoga", "pilates": "figure.pilates", "barre": "figure.barre", "taichi": "figure.taichi", "flex": "figure.flexibility", "mindbody": "figure.mind.and.body",
        "dance": "figure.socialdance", "cardiodance": "figure.dance", "soccer": "figure.soccer", "basketball": "figure.basketball", "volleyball": "figure.volleyball",
        "handball": "figure.handball", "tennis": "figure.tennis", "padel": "figure.tennis", "squash": "figure.squash", "badminton": "figure.badminton", "tabletennis": "figure.table.tennis",
        "pickleball": "figure.pickleball", "golf": "figure.golf", "hockey": "figure.hockey", "rugby": "figure.rugby", "americanfootball": "figure.american.football",
        "baseball": "figure.baseball", "softball": "figure.softball", "cricket": "figure.cricket", "lacrosse": "figure.lacrosse", "racquetball": "figure.racquetball",
        "discsports": "figure.disc.sports", "bowling": "figure.bowling", "boxing": "figure.boxing", "kickboxing": "figure.kickboxing", "martialarts": "figure.martial.arts",
        "wrestling": "figure.wrestling", "fencing": "figure.fencing", "climbing": "figure.climbing", "gymnastics": "figure.gymnastics", "archery": "figure.archery",
        "equestrian": "figure.equestrian.sports", "hunting": "figure.hunting", "track": "figure.track.and.field", "play": "figure.play",
    ]

    /// Symbol zur Sportart. Fehlt eines auf einem älteren iPhone, kommt das der Gruppe.
    var symbol: String {
        if let s = Self.symbols[id], UIImage(systemName: s) != nil { return s }
        switch group {
        case "Rad": return "bicycle"
        case "Wasser": return "water.waves"
        case "Winter": return "snowflake"
        case "Kraft & Fitness": return "dumbbell.fill"
        case "Ballsport": return "sportscourt.fill"
        default: return "figure.walk"
        }
    }

    /// Verlauf der großen Trainingskarte, je Art von Sport eine eigene Stimmung
    var colors: [Color] {
        if ["walk", "hike", "trail"].contains(id) { return [Color(hex: 0x3fcf8e), Color(hex: 0x0f8a6d)] }
        switch group {
        case "Laufen & Gehen": return [Color(hex: 0xff8a3d), Color(hex: 0xee2f5e)]
        case "Rad": return [Color(hex: 0x4fa8ff), Color(hex: 0x4a4fe0)]
        case "Wasser": return [Color(hex: 0x36c8e8), Color(hex: 0x1767c9)]
        case "Winter": return [Color(hex: 0x8fc7f5), Color(hex: 0x4a6fd0)]
        case "Kraft & Fitness": return [Color(hex: 0xff6a5e), Color(hex: 0xb02a7c)]
        case "Körper & Geist": return [Color(hex: 0xb06cf5), Color(hex: 0x5e3fd0)]
        case "Ballsport": return [Color(hex: 0x7ccb45), Color(hex: 0x1e8e5a)]
        case "Kampfsport & mehr": return [Color(hex: 0xff8a4a), Color(hex: 0xc4233b)]
        default: return [Color(hex: 0x8a93a8), Color(hex: 0x4b5470)]
        }
    }
}

/// Fläche einer Farbkarte: in Glas und Schlicht dunkel tief und ruhig mit einem Farbschein oben rechts, sonst kräftig
struct HeroFill: View {
    let colors: [Color]
    let light: Double
    let reach: CGFloat
    var body: some View {
        let a = colors.first ?? .gray, b = colors.last ?? .gray
        if IconFill.deep {
            LinearGradient(colors: [a.blended(UIColor(hex: 0x14161f), 0.66), b.blended(UIColor(hex: 0x0d0e14), 0.86)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(RadialGradient(colors: [a.opacity(0.48), .clear], center: .topTrailing, startRadius: 0, endRadius: reach))
        } else {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(RadialGradient(colors: [.white.opacity(light), .clear], center: .topLeading, startRadius: 0, endRadius: reach))
        }
    }
}

/// Große farbige Karte mit Lichtschein und durchscheinendem Symbol
struct HeroCard<C: View>: View {
    let colors: [Color]
    let symbol: String
    @ViewBuilder var content: C
    var body: some View {
        let shape = ChamferShape(cut: 16)
        content
            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .topTrailing) {
                Image(systemName: symbol).font(.system(size: 150, weight: .bold)).foregroundColor(.white.opacity(0.17)).offset(x: 22, y: 6)
            }
            .background(HeroFill(colors: colors, light: 0.20, reach: 330))
            .clipShape(shape)
            .overlay(shape.stroke(LinearGradient(colors: [.white.opacity(0.45), .clear, .white.opacity(0.16)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
            .shadow(color: (colors.last ?? .black).opacity(AppDesign.current.light ? 0.30 : 0), radius: 14, y: 8)
    }
}

/// Knopf auf einer Farbkarte: weiß gefüllt oder leise durchscheinend
struct HeroButtonStyle: ButtonStyle {
    var quiet = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(HUDFont.ui(quiet ? 15 : 18, quiet ? .semibold : .bold))
            .foregroundColor(quiet ? .white : Color(hex: 0x15171a))
            .frame(maxWidth: .infinity, minHeight: quiet ? 46 : 54)
            .background(Color.white.opacity(quiet ? 0.18 : 1)).clipShape(ChamferShape(cut: 14.5))
            .scaleEffect(configuration.isPressed ? 0.97 : 1).opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Zuletzt gemachte Sportart als Kachel mit Symbol
struct SportIconTile: View {
    let sport: Sport
    let active: Bool
    let action: () -> Void
    @Environment(\.palette) private var pal
    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                IconChip(symbol: sport.symbol, color: Hue.of(sport.colors[1], pal), size: 38)
                Text(sport.name).font(HUDFont.ui(13, active ? .bold : .medium)).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(.vertical, 12).padding(.horizontal, 5).frame(maxWidth: .infinity)
            .modifier(TileSurface())
            .overlay(ChamferShape(cut: 13).stroke(Hue.of(sport.colors[0], pal), lineWidth: active ? 2 : 0))
        }
        .buttonStyle(SoftPress()).accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Werkzeug als Kachel: Symbol oben, Name darunter
struct ToolTile: View {
    let symbol: String
    let color: Color
    let text: String
    var locked = false
    let action: () -> Void
    @Environment(\.palette) private var pal
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    IconChip(symbol: symbol, color: Hue.of(color, pal), size: 38)
                    Spacer(minLength: 0)
                    if locked { Image(systemName: "lock.fill").font(.system(size: 13, weight: .semibold)).foregroundColor(Color(hex: 0xe8b830)).accessibilityLabel("Pro") }
                }
                Text(text).font(HUDFont.ui(13, .semibold)).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.65)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).modifier(TileSurface())
        }
        .buttonStyle(SoftPress())
    }
}

extension MiniWorkout {
    /// Symbol und Verlauf der Karte
    var look: (symbol: String, colors: [Color]) {
        switch id {
        case "morning": return ("sun.max.fill", [Color(hex: 0xffb63d), Color(hex: 0xf26a3d)])
        case "office": return ("figure.cooldown", [Color(hex: 0x45b8f0), Color(hex: 0x2e6bd9)])
        case "hiit7": return ("flame.fill", [Color(hex: 0xff6a5e), Color(hex: 0xc4245c)])
        case "core": return ("figure.core.training", [Color(hex: 0xb06cf5), Color(hex: 0x6a3fd0)])
        case "legs": return ("figure.strengthtraining.functional", [Color(hex: 0x3fcf8e), Color(hex: 0x138a72)])
        default: return ("moon.stars.fill", [Color(hex: 0x6e7bff), Color(hex: 0x3a3aa8)])
        }
    }
}

/// Mini-Workout als farbige Karte zum seitlichen Wischen
struct MiniCard: View {
    let workout: MiniWorkout
    let action: () -> Void
    @Environment(\.palette) private var pal
    var body: some View {
        let l = workout.look, techy = AppDesign.current.techy
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(workout.minutes) min").font(HUDFont.ui(12, .bold))
                    .padding(.horizontal, 10).padding(.vertical, 4).background(Capsule().fill(.white.opacity(0.24)))
                Spacer(minLength: 0)
                Text(workout.name).font(HUDFont.ui(17, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                Text(workout.goal).font(HUDFont.ui(12)).opacity(0.92).lineLimit(3).multilineTextAlignment(.leading).minimumScaleFactor(0.8)
            }
            .foregroundColor(.white).padding(14).frame(width: 158, height: 178, alignment: .leading)
            .background(alignment: .topTrailing) {
                Image(systemName: l.symbol).font(.system(size: 88, weight: .bold)).foregroundColor(.white.opacity(0.20)).offset(x: 16, y: -4)
            }
            .background(HeroFill(colors: techy ? [pal.accent.opacity(0.45), Color(hex: 0x041420)] : l.colors, light: 0.24, reach: 150))
            .clipShape(ChamferShape())
        }
        .buttonStyle(SoftPress()).accessibilityLabel("\(workout.name), \(workout.minutes) Minuten. \(workout.goal)")
    }
}

// MARK: - Karten der Seiten

/// Abzeichen-Serie: Ring bis zum nächsten Abzeichen, in der Mitte das Symbol
struct StreakTile: View {
    let kind: Badges.Kind
    @ObservedObject private var badges = Badges.shared
    @Environment(\.palette) private var pal
    init(kind: Badges.Kind) { self.kind = kind }
    private var look: (symbol: String, color: Color) {
        switch kind {
        case .steps: return ("figure.walk", Hue.steps)
        case .water: return ("drop.fill", Hue.water)
        case .workout: return ("flame.fill", Hue.calories)
        case .sleep: return ("moon.fill", Hue.sleep)
        }
    }
    var body: some View {
        let days = badges.streak(kind), next = Badges.levels.first { $0 > days }, c = Hue.of(look.color, pal)
        Panel {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 10) {
                    GradientRing(fraction: next.map { Double(days) / Double($0) } ?? 1, color: c, width: 6) {
                        Image(systemName: look.symbol).font(.system(size: 20, weight: .semibold)).foregroundColor(c)
                    }
                    .frame(width: 54, height: 54)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(days)").font(HUDFont.display(24)).foregroundColor(Palette.text)
                        Text(days == 1 ? "Tag" : "Tage").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    }
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(badges.label(kind)).font(HUDFont.body(16, bold: true)).foregroundColor(Palette.text)
                    Text(next.map { "Nächstes: \($0) Tage" } ?? "Alle Abzeichen geschafft").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    Text("Rekord \(badges.best(kind)) · \(badges.earned(kind).count) Abzeichen").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Diese Woche von Montag bis Sonntag: Tage mit Training sind gefüllt, heute hat einen Rand
struct WeekDots: View {
    let color: Color
    @ObservedObject private var badges = Badges.shared
    init(color: Color) { self.color = color }
    var body: some View {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        let back = (cal.component(.weekday, from: today) + 5) % 7   // Montag = 0
        HStack(spacing: 0) {
            ForEach(Array(["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"].enumerated()), id: \.offset) { i, n in
                let on = badges.has(.workout, on: cal.date(byAdding: .day, value: i - back, to: today) ?? today), now = i == back
                VStack(spacing: 4) {
                    ZStack {
                        if on { Circle().fill(LinearGradient(colors: [Hue.light(color), color], startPoint: .top, endPoint: .bottom)) } else { Circle().fill(Palette.text.opacity(0.12)) }
                        if on { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundColor(.white) }
                        Circle().strokeBorder(Palette.text.opacity(now ? 0.85 : 0), lineWidth: 2)
                    }
                    .frame(width: 32, height: 32)
                    Text(n).font(HUDFont.ui(12, now ? .bold : .regular)).foregroundColor(now ? Palette.text : Palette.onGlass)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore).accessibilityLabel(on ? "\(n): trainiert" : n)
            }
        }
    }
}

private struct TrailLine: Shape {
    func path(in r: CGRect) -> Path {
        let e: CGFloat = 7.5, w = r.width, h = r.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x, y: r.minY + y) }
        var t = Path()
        t.move(to: p(e, h - e))
        t.addCurve(to: p(w * 0.48, h * 0.46), control1: p(w * 0.50, h * 1.02), control2: p(w * 0.10, h * 0.36))
        t.addCurve(to: p(w - e, e), control1: p(w * 0.86, h * 0.56), control2: p(w * 0.52, h * 0.02))
        return t
    }
}

/// Punkt am erreichten Stand der Strecke, wandert beim Erscheinen mit
private struct TrailDot: Shape {
    var at: Double
    let radius: CGFloat
    var animatableData: Double { get { at } set { at = newValue } }
    func path(in r: CGRect) -> Path {
        let line = TrailLine().path(in: r)
        let c = line.trimmedPath(from: 0, to: max(0.001, min(1, at))).currentPoint ?? CGPoint(x: r.minX, y: r.maxY)
        return Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: 2 * radius, height: 2 * radius))
    }
}

/// Geschlängelter Weg mit Punkt am erreichten Stand (virtuelle Strecke)
struct Trail: View {
    let fraction: Double
    let color: Color
    var body: some View {
        let f = min(1, max(0, fraction))
        ZStack {
            TrailLine().stroke(Palette.text.opacity(0.30), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [0.5, 7]))
            Grow(1.1) { t in
                ZStack {
                    TrailLine().trim(from: 0, to: f * t).stroke(LinearGradient(colors: [color, Hue.light(color)], startPoint: .bottomLeading, endPoint: .topTrailing), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                    TrailDot(at: f * t, radius: 6.8).fill(.white)
                    TrailDot(at: f * t, radius: 4.3).fill(color)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Coach

/// Leuchtende Kugel des Coachs: Farben fließen langsam im Kreis
struct CoachOrb: View {
    @Environment(\.palette) private var pal
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var turn = 0.0
    var size: CGFloat = 118
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Color(hex: 0x7c6bff, alpha: 0.55), Color(hex: 0x22a7f2, alpha: 0.16), .clear], center: .center, startRadius: 0, endRadius: size * 0.8))
                .frame(width: size * 1.6, height: size * 1.6)
            ZStack {
                Circle().fill(AngularGradient(colors: [Color(hex: 0x6a5cff), Color(hex: 0x22a7f2), Color(hex: 0x3fd6c0), Color(hex: 0xffb06b), pal.accent, Color(hex: 0xb45cf0), Color(hex: 0x6a5cff)], center: .center))
                    .rotationEffect(.degrees(turn))
                    .animation(calm ? nil : .linear(duration: 14).repeatForever(autoreverses: false), value: turn)
                // weicher Kern, Glanz oben links und dunkler Rand unten machen daraus eine Kugel
                Circle().fill(RadialGradient(colors: [Color(hex: 0x8e7bff, alpha: 0.95), Color(hex: 0x7c6bff, alpha: 0.35), .clear], center: .center, startRadius: 0, endRadius: size / 2))
                Circle().fill(RadialGradient(colors: [.white.opacity(0.75), .clear], center: UnitPoint(x: 0.32, y: 0.27), startRadius: 0, endRadius: size * 0.37))
                Circle().fill(RadialGradient(colors: [.clear, .clear, Color(hex: 0x14104a, alpha: 0.45)], center: UnitPoint(x: 0.42, y: 0.40), startRadius: 0, endRadius: size * 0.62))
                Image(systemName: "sparkles").font(.system(size: size * 0.34, weight: .semibold)).foregroundColor(.white)
            }
            .frame(width: size, height: size)
        }
        .frame(height: size * 1.4)
        .onAppear { if !calm { turn = 360 } }
        .accessibilityHidden(true)
    }
}

/// Vorschlag für eine Frage: Symbol, Text, Pfeil
struct AskCard: View {
    let symbol: String
    let color: Color
    let text: String
    let action: () -> Void
    @Environment(\.palette) private var pal
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconChip(symbol: symbol, color: Hue.of(color, pal), size: 38)
                Text(text).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim)
            }
            .padding(14).modifier(TileSurface())
        }
        .buttonStyle(SoftPress())
    }
}
