import SwiftUI
import UIKit

// Menü (Reiter „Mehr“) wie die „Übersicht zum Drehen“ aus Die Zentrale:
// entweder als Drehscheibe mit einer Karte je Bereich oder als Liste derselben Karten.
// Gleicher Aufbau wie in der Android-App (ui/MenuWheel.kt).

/// Die Bereiche des Menüs. `open` öffnet ein Tipp auf die Karte, `items` sind die direkten Wege darauf.
enum MenuArea: Int, CaseIterable, Identifiable {
    case tag, training, essen, uhr, wohl, coach, freunde, app
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .tag: return "Mein Tag"
        case .training: return "Training"
        case .essen: return "Ernährung"
        case .uhr: return "Uhr & Live-Werte"
        case .wohl: return "Wohlbefinden"
        case .coach: return "Coach"
        case .freunde: return "Freunde"
        case .app: return "Einstellungen"
        }
    }
    /// Kurzer Name für den Rand der Scheibe
    var short: String {
        switch self {
        case .essen: return "Essen"
        case .uhr: return "Uhr"
        case .wohl: return "Wohl"
        default: return title
        }
    }
    /// Von hier kommen Symbol und Farbe
    var face: Dest {
        switch self {
        case .tag: return .tagesform
        case .training: return .fTraining
        case .essen: return .ernaehrung
        case .uhr: return .uhr
        case .wohl: return .fWohl
        case .coach: return .coach
        case .freunde: return .fFreunde
        case .app: return .einstellungen
        }
    }
    var open: Dest {
        switch self {
        case .tag: return .tagesform
        case .training: return .training
        case .essen: return .ernaehrung
        case .uhr: return .uhr
        case .wohl: return .fWohl
        case .coach: return .coach
        case .freunde: return .freunde
        case .app: return .einstellungen
        }
    }
    var items: [Dest] {
        switch self {
        case .tag: return [.level, .buddy, .entdecken]
        case .training: return [.gps, .kiplan, .kraft, .rekorde, .routen, .geraete, .nachtragen]
        case .essen: return [.essen, .wasser, .einkauf, .essensplan, .rezepte, .ziele]
        case .uhr: return [.waagen, .importieren, .anleitung]
        case .wohl: return [.werte, .blutdruck, .stimmung, .medis, .atmen, .zyklus]
        case .coach: return [.kiplan, .essensplan, .geraete]
        case .freunde: return [.rekorde, .routen, .konto, .buddy]
        case .app: return [.aussehen, .konto, .importieren, .backup, .umzug, .support, .anleitung] + (Pro.salesEnabled ? [.pro] : []) + [.datenschutz]
        }
    }

    /// Karten ohne ausgeblendete Bereiche. Ihre Stelle in dieser Liste ist auch die Stelle auf der Scheibe.
    @MainActor static func shown(_ areas: Areas) -> [MenuArea] { allCases.filter { $0.open.isFolder ? !areas.menu($0.items).isEmpty : !areas.hidden($0.open) } }
}

/// Maße der Scheibe (wie in der Zentrale)
private enum Dial {
    static let step = 36.0            // Grad je Karte
    static let hub: CGFloat = 540     // Abstand Karte zur Nabe
    static let cardW: CGFloat = 280
    static let rim: CGFloat = 214     // Platz unter der Karte für die Scheibe
    static let minCard: CGFloat = 284

    /// Kürzester Abstand auf der endlosen Scheibe mit `n` Karten
    static func near(_ x: Double, _ n: Int) -> Double {
        let n = Double(n), d = x - (x / n).rounded(.down) * n
        return d > n / 2 ? d - n : d
    }
    static func wrap(_ i: Int, _ n: Int) -> Int { ((i % n) + n) % n }
}

// MARK: - Reiter „Mehr“

struct MenuView: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @AppStorage("menu.list") private var asList = false
    @ObservedObject private var areas = Areas.shared
    @State private var scores = DayScores()
    @State private var trainings: [LoggedWorkout] = []
    @State private var search = false
    @ObservedObject private var xp = XP.shared

    var body: some View {
        let shown = MenuArea.shown(areas)
        GeometryReader { g in
            // Zu wenig Platz (kleines iPhone mit großer Schrift): dann nur die Liste
            let fits = g.size.height - 60 - Dial.rim >= Dial.minCard * TextScale.f
            let list = asList || !fits
            VStack(spacing: 0) {
                header(list: list, toggle: fits).frame(height: 60)
                if list { MenuList(areas: shown, scores: scores, trainings: trainings) } else { MenuWheel(areas: shown, scores: scores, trainings: trainings) }
            }
        }
        .onAppear {
            trainings = WorkoutLog.all().filter { $0.start > Date().addingTimeInterval(-7 * 86_400) }
        }
        .modifier(LiveScores(scores: $scores))
        .sheet(isPresented: $search) { SearchView().environment(\.palette, pal) }
    }

    private func header(list: Bool, toggle: Bool) -> some View {
        HStack(spacing: 10) {
            Text("Mehr").font(HUDFont.largeTitle).tracking(HUDFont.wide(3)).textCase(HUDFont.textCase).foregroundColor(Palette.text)
                .lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            Spacer()
            if xp.boss { round("shield.fill", "Backoffice öffnen") { UIApplication.shared.open(Legal.backoffice) } }
            round("magnifyingglass", "Suche") { search = true }
            round("pencil", "Meine Bereiche") { Router.shared.open(.setBereiche) }
            if toggle {
                round(list ? "dial.medium" : "rectangle.grid.1x2", list ? "Als Scheibe zeigen" : "Als Liste zeigen") {
                    withAnimation(.easeInOut(duration: 0.2)) { asList.toggle() }
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private func round(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundColor(Palette.text)
                .frame(width: 44, height: 44).background(GlassBackground(shape: Circle())).contentShape(Circle())
        }
        .buttonStyle(PressScale()).accessibilityLabel(label)
    }
}

private struct MenuList: View {
    let areas: [MenuArea]
    let scores: DayScores
    let trainings: [LoggedWorkout]
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ForEach(areas) { a in
                    MenuCard(area: a, scores: scores, trainings: trainings, fill: false)
                        .background(GlassBackground(shape: menuCardShape, moving: true))
                        .contentShape(menuCardShape)
                        .onTapGesture { Router.shared.open(a.open) }
                        .accessibilityAction(named: "\(a.title) öffnen") { Router.shared.open(a.open) }
                }
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 40)
        }
    }
}

// MARK: - Scheibe

/// Hält den Stand, der gerade zu sehen ist (auch mitten in der Bewegung)
private final class DialNow { var pos = 0.0 }

private struct MenuWheel: View {
    let areas: [MenuArea]
    let scores: DayScores
    let trainings: [LoggedWorkout]
    /// Welche Karte vorn steht, bleibt beim Wechsel des Reiters erhalten
    @SceneStorage("menu.pos") private var saved = 0
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var pos = 0.0
    @State private var now = DialNow()
    @State private var from: Double?
    @State private var startAngle = 0.0
    @State private var tick = 0
    private let haptic = UISelectionFeedbackGenerator()

    init(areas: [MenuArea], scores: DayScores, trainings: [LoggedWorkout]) { self.areas = areas; self.scores = scores; self.trainings = trainings }

    var body: some View {
        GeometryReader { g in
            let hubY = Self.hubY(g.size)
            DialStage(pos: pos, areas: areas, size: g.size, scores: scores, trainings: trainings, now: now, turnTo: bring)
                .contentShape(Rectangle())
                .highPriorityGesture(drag(width: g.size.width, hubY: hubY))
                .accessibilityElement(children: .contain)
                .accessibilityAction(named: "Nächster Bereich") { turn(to: pos.rounded() + 1) }
                .accessibilityAction(named: "Voriger Bereich") { turn(to: pos.rounded() - 1) }
        }
        .onAppear { if saved >= areas.count { saved = 0 }; pos = Double(saved); now.pos = pos; tick = saved }
        .onChange(of: areas) { _ in saved = 0; pos = 0; now.pos = 0; tick = 0 }
    }

    static func cardH(_ s: CGSize) -> CGFloat { min(384, max(Dial.minCard, s.height - Dial.rim)) }
    static func centerY(_ s: CGSize) -> CGFloat { let h = cardH(s); return max(4, (s.height - Dial.rim - h) * 0.5) + h / 2 }
    static func hubY(_ s: CGSize) -> CGFloat { centerY(s) + Dial.hub }

    private func turn(to target: Double) {
        saved = Dial.wrap(Int(target), areas.count)
        if Int(target) != tick { tick = Int(target); haptic.selectionChanged() }
        if still { pos = target } else { withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) { pos = target } }
    }
    private func bring(_ i: Int) { let p = pos.rounded(); turn(to: p + Dial.near(Double(i) - p, areas.count)) }

    /// Der Finger zieht wie an einer echten Scheibe: gerechnet wird der Winkel um die Nabe
    private func drag(width: CGFloat, hubY: CGFloat) -> some Gesture {
        func angle(_ p: CGPoint) -> Double { Double(atan2(p.x - width / 2, hubY - p.y)) * 180 / .pi }
        return DragGesture(minimumDistance: 8)
            .onChanged { v in
                if from == nil { from = now.pos; startAngle = angle(v.location); haptic.prepare() }
                let p = (from ?? pos) - (angle(v.location) - startAngle) / Dial.step
                var t = Transaction(); t.disablesAnimations = true
                withTransaction(t) { pos = p }
                if Int(p.rounded()) != tick { tick = Int(p.rounded()); haptic.selectionChanged() }
            }
            .onEnded { v in
                let start = from ?? pos
                from = nil
                let rest = -(angle(v.predictedEndLocation) - angle(v.location)) / Dial.step
                var n = (pos + min(3, max(-3, rest * 0.7))).rounded()
                // Ein kurzer Wisch dreht immer mindestens eine Karte weiter
                if n == start.rounded(), abs(rest) > 0.25 { n += rest > 0 ? 1 : -1 }
                turn(to: n)
            }
    }
}

/// Zeichnet die Scheibe für einen Stand. `Animatable`, damit sie beim Drehen für jedes Bild neu gerechnet wird.
private struct DialStage: View, Animatable {
    var pos: Double
    let areas: [MenuArea]
    let size: CGSize
    let scores: DayScores
    let trainings: [LoggedWorkout]
    let now: DialNow
    let turnTo: (Int) -> Void

    var animatableData: Double {
        get { pos }
        set { pos = newValue }
    }

    var body: some View {
        now.pos = pos
        let cardH = MenuWheel.cardH(size), cy = MenuWheel.centerY(size), hubY = MenuWheel.hubY(size)
        let q = Dial.hub - cardH / 2 - 24
        let n = areas.count, front = Dial.wrap(Int(pos.rounded()), n)
        return ZStack {
            DialDisc(q: q, turn: -pos * Dial.step, glow: areas[front].face.color)
                .frame(width: 2 * q, height: 2 * q)
                .position(x: size.width / 2, y: hubY)
                .allowsHitTesting(false)
            ForEach(Array(areas.enumerated()), id: \.element) { i, a in
                let d = Dial.near(Double(i) - pos, n)
                if abs(d) < 2.4 { name(a, i, d: d, front: i == front, q: q).position(x: size.width / 2, y: hubY - q + 42) }
            }
            Capsule().fill(Palette.text).frame(width: 4, height: 24)
                .position(x: size.width / 2, y: cy + cardH / 2 + 21)
                .allowsHitTesting(false).accessibilityHidden(true)
            ForEach(Array(areas.enumerated()), id: \.element) { i, a in
                let d = Dial.near(Double(i) - pos, n)
                if abs(d) < 1.9 { card(a, i, d: d, front: i == front, height: cardH).position(x: size.width / 2, y: cy) }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func name(_ a: MenuArea, _ i: Int, d: Double, front: Bool, q: CGFloat) -> some View {
        let near = max(0, 1 - abs(d))
        return VStack(spacing: 5) {
            Image(systemName: a.face.symbol).font(.system(size: 22, weight: .semibold)).frame(height: 26).scaleEffect(1 + 0.2 * near)
            Text(a.short).font(.system(size: 14, weight: front ? .bold : .medium)).lineLimit(1).fixedSize()
        }
        .foregroundColor(Palette.text)
        .padding(.top, 24)
        .frame(width: 104, height: 84, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture { turnTo(i) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(a.title).accessibilityAddTraits(.isButton)
        .accessibilityAction { turnTo(i) }
        .opacity(0.62 + 0.38 * near)
        .rotationEffect(.degrees(d * Dial.step), anchor: UnitPoint(x: 0.5, y: q / 84))
    }

    private func card(_ a: MenuArea, _ i: Int, d: Double, front: Bool, height: CGFloat) -> some View {
        let r = d * Dial.step * .pi / 180, side = min(1, abs(d))
        return MenuCard(area: a, scores: scores, trainings: trainings, fill: true)
            .allowsHitTesting(front)       // seitliche Karten drehen sich beim Antippen nur nach vorn
            .frame(width: Dial.cardW, height: height)
            .background(GlassBackground(shape: menuCardShape, moving: true))
            .contentShape(menuCardShape)
            .onTapGesture { if front { Router.shared.open(a.open) } else { turnTo(i) } }
            .accessibilityAction(named: "\(a.title) öffnen") { Router.shared.open(a.open) }
            .accessibilityHidden(!front)
            .scaleEffect(1 - 0.2 * side)
            .rotationEffect(.degrees(d * Dial.step))
            .opacity(1 - 0.45 * side)
            .offset(x: Dial.hub * CGFloat(sin(r)), y: Dial.hub * CGFloat(1 - cos(r)))
    }
}

/// Die gläserne Scheibe: Kern, heller Rand, Teilstriche und ein Schimmer, der sich mitdreht
private struct DialDisc: View {
    let q: CGFloat
    let turn: Double
    let glow: Color

    var body: some View {
        let light = AppDesign.current.light, ink = Palette.text
        ZStack {
            GlassBackground(shape: Circle(), moving: true)
            Circle().fill(Palette.bg.opacity(light ? 0.5 : 0.45))
            Circle().fill(AngularGradient(colors: Self.shimmer(light ? 0.16 : 0.34), center: .center)).rotationEffect(.degrees(turn))
            Circle().fill(RadialGradient(stops: [
                .init(color: .clear, location: 0.74), .init(color: ink.opacity(0.10), location: 0.745), .init(color: ink.opacity(0.02), location: 0.88),
                .init(color: ink.opacity(0.10), location: 0.955), .init(color: ink.opacity(0.18), location: 1),
            ], center: .center, startRadius: 0, endRadius: q))
            // Licht in der Farbe des Bereichs, der vorn steht
            Circle().fill(RadialGradient(colors: [glow.opacity(light ? 0.28 : 0.55), .clear], center: UnitPoint(x: 0.5, y: 30 / q), startRadius: 0, endRadius: 170))
            ticks(big: false).stroke(ink.opacity(0.45), style: StrokeStyle(lineWidth: 1.2, lineCap: .round)).rotationEffect(.degrees(turn))
            ticks(big: true).stroke(ink.opacity(0.95), style: StrokeStyle(lineWidth: 2.2, lineCap: .round)).rotationEffect(.degrees(turn))
            Circle().stroke(LinearGradient(colors: [ink.opacity(light ? 0.25 : 0.85), ink.opacity(0.12)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 85 / q)), lineWidth: 1.4)
        }
        .accessibilityHidden(true)
    }

    private func ticks(big: Bool) -> Path {
        Path { p in
            for i in 0..<120 where (i % 12 == 0) == big {
                let a = Double(i) * 3 * .pi / 180, r0 = q - 8, r1 = q - (big ? 20 : 15)
                p.move(to: CGPoint(x: q + r0 * CGFloat(sin(a)), y: q - r0 * CGFloat(cos(a))))
                p.addLine(to: CGPoint(x: q + r1 * CGFloat(sin(a)), y: q - r1 * CGFloat(cos(a))))
            }
        }
    }

    private static func shimmer(_ o: Double) -> [Color] {
        [.clear, Color(hex: 0x78dcff, alpha: o), Color(hex: 0xbea0ff, alpha: o), Color(hex: 0xffa0c8, alpha: o), .clear, .clear,
         Color(hex: 0xffd28c, alpha: o), Color(hex: 0x8cffd2, alpha: o), .clear, .clear, Color(hex: 0x78c8ff, alpha: o), Color(hex: 0xdca0ff, alpha: o), .clear]
    }
}

// MARK: - Inhalt einer Karte (Scheibe und Liste gleich)

private let menuCardShape = RoundedRectangle(cornerRadius: 30, style: .continuous)

private struct MenuValue {
    var value: String
    var unit = ""
    var sub = ""
    var fraction: Double?
    var trace: [Double] = []
    /// Letzte 7 Tage, heute zuletzt
    var week: [Double] = []
}

private struct MenuCard: View {
    let area: MenuArea
    let scores: DayScores
    let fill: Bool
    @EnvironmentObject var w: WatchManager
    @ObservedObject private var food = NutritionStore.shared
    @ObservedObject private var plans = Plans.shared
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mood = Wellness.shared
    @ObservedObject private var bp = BPDiary.shared
    @ObservedObject private var areas = Areas.shared
    /// Trainings der letzten 7 Tage
    private let trainings: [LoggedWorkout]

    init(area: MenuArea, scores: DayScores, trainings: [LoggedWorkout], fill: Bool) { self.area = area; self.scores = scores; self.trainings = trainings; self.fill = fill }

    var body: some View {
        let v = value
        let color = area.face.color
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                IconFill(color: color).frame(width: 34, height: 34).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(Image(systemName: area.face.symbol).font(.system(size: 16, weight: .semibold)).foregroundColor(IconFill.ink(color)))
                Text(area.title).font(HUDFont.ui(17, .semibold)).foregroundColor(Palette.text).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim)
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(v.value).font(HUDFont.ui(v.value.count > 9 ? 22 : 34, .bold)).foregroundColor(Palette.text)
                if !v.unit.isEmpty { Text(v.unit).font(HUDFont.ui(14)).foregroundColor(Palette.dim) }
            }
            .lineLimit(1).minimumScaleFactor(0.7).padding(.top, 8)
            if !v.sub.isEmpty { Text(v.sub).font(HUDFont.ui(14)).foregroundColor(Palette.dim).lineLimit(1) }
            if let f = v.fraction {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(color.opacity(0.25))
                        Capsule().fill(color).frame(width: g.size.width * CGFloat(min(1, max(0, f))))
                    }
                }.frame(height: 7).padding(.top, 10)
            }
            chart(v, color)
            grid
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: fill ? .infinity : nil, alignment: .topLeading)
    }

    @ViewBuilder private func chart(_ v: MenuValue, _ color: Color) -> some View {
        let has = v.trace.count > 1 || v.week.filter { $0 > 0 }.count > 1
        if fill {
            // Auf der Scheibe nimmt das Diagramm den freien Platz, auf kleinen iPhones entfällt es
            GeometryReader { g in
                if has && g.size.height > 50 { bars(v, color, height: g.size.height - 22).padding(.vertical, 11) }
            }
        } else if has { bars(v, color, height: 74).padding(.vertical, 12) } else { Color.clear.frame(height: 16) }
    }

    @ViewBuilder private func bars(_ v: MenuValue, _ color: Color, height: CGFloat) -> some View {
        if v.trace.count > 1 {
            HRChart(values: v.trace, color: color, height: height)
        } else {
            let top = max(v.week.max() ?? 1, 1)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(v.week.enumerated()), id: \.offset) { i, x in
                    VStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 5).fill(color.opacity(i == v.week.count - 1 ? 1 : 0.5)).frame(height: max(4, (height - 17) * CGFloat(x / top)))
                        Text(Self.day(v.week.count - 1 - i)).font(.system(size: 12)).foregroundColor(Palette.dim).frame(height: 14)
                    }.frame(maxWidth: .infinity)
                }
            }.frame(height: height, alignment: .bottom)
        }
    }

    private var grid: some View {
        // In der Liste ist Platz für vier in einer Reihe, auf der Scheibe für drei. Mehr als sechs stehen auch dort zu viert, sonst wird die Karte zu hoch, und vier, damit keins allein bleibt.
        let items = areas.menu(area.items), many = items.count > 6 || items.count == 4
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: fill && !many ? 3 : 4), spacing: 10) {
            ForEach(items) { d in AppIcon(dest: d, size: fill ? 44 : 50) { Router.shared.open(d) } }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private static func day(_ ago: Int) -> String {
        let d = Calendar.current.date(byAdding: .day, value: -ago, to: Date()) ?? Date()
        return String(d.formatted(.dateTime.weekday(.short).locale(Locale(identifier: "de_DE"))).prefix(2))
    }

    private var value: MenuValue {
        switch area {
        case .tag:
            let today = w.stepsToday, steps = today ?? 0, goal = StepGoal.value
            var sub: [String] = []
            if Pro.shared.isPro, let r = scores.readiness { sub.append("Tagesform \(r)") }
            if let s = scores.sleepHours { sub.append(String(format: "Schlaf %.1f Std.", locale: german, s)) }
            return MenuValue(value: today == nil ? "--" : steps.formatted(), unit: "von \(goal.formatted()) Schritten", sub: sub.joined(separator: " · "),
                             fraction: Double(steps) / Double(max(1, goal)), week: weekSteps)
        case .training:
            let week = trainings, min = Int(week.reduce(0) { $0 + $1.seconds } / 60)
            // Der Plan gehört zu Pro, ohne steht hier nur, was schon trainiert ist
            let next = Pro.shared.allows(.plan) ? plans.next?.title : nil
            return MenuValue(value: "\(week.count)", unit: week.count == 1 ? "Training in 7 Tagen" : "Trainings in 7 Tagen",
                             sub: next.map { "Als Nächstes: \($0)" } ?? (min > 0 ? "\(min / 60) Std. \(min % 60) Min. insgesamt" : "Tippen und loslegen"),
                             week: perDay(week.map { ($0.start, $0.seconds / 60) }))
        case .essen:
            let k = food.totals(on: Date()).kcal, goal = TuneStore.shared.goals().kcal
            return MenuValue(value: Int(k).formatted(), unit: "von \(Int(goal).formatted()) kcal", sub: "Wasser \(Int(food.waterMl(on: Date())).formatted()) ml", fraction: k / max(1, goal))
        case .uhr:
            guard w.linked || w.bpm != nil else { return MenuValue(value: "Uhr getrennt", sub: "Tippen zum Verbinden") }
            var sub: [String] = []
            if let s = w.spo2 { sub.append("SpO₂ \(s) %") }
            if let b = w.battery { sub.append("Akku \(b) %") }
            return MenuValue(value: w.bpm.map(String.init) ?? "--", unit: "BPM", sub: sub.joined(separator: " · "), trace: w.liveHR.suffix(60).map(\.v))
        case .wohl:
            if let m = mood.todayMood { return MenuValue(value: ["😞", "🙁", "😐", "🙂", "😄"][min(4, max(0, m.mood - 1))], sub: "Deine Stimmung heute") }
            if let e = bp.entries.last { return MenuValue(value: "\(e.sys)/\(e.dia)", unit: "mmHg", sub: "Blutdruck vom \(e.date.formatted(.dateTime.day().month(.wide).locale(german)))") }
            return MenuValue(value: "Wie geht’s dir?", sub: "Stimmung oder Blutdruck eintragen")
        case .coach:
            return MenuValue(value: "Frag den Coach", sub: "Training, Schlaf und Ernährung")
        case .freunde:
            guard cloud.loggedIn else { return MenuValue(value: "Zusammen aktiv", sub: "Anmelden für Feed und Duelle") }
            let n = cloud.friends.filter { !$0.pending }.count, open = cloud.friends.filter { $0.pending && $0.incoming }.count
            return MenuValue(value: "\(n)", unit: n == 1 ? "Freund" : "Freunde", sub: open > 0 ? "\(open) offene Anfrage\(open > 1 ? "n" : "")" : "Feed, Duelle und Live")
        case .app:
            // Ohne Verkauf auf dem iPhone wäre „DigiFit Free“ nur verwirrend
            return MenuValue(value: AppDesign.current.label, unit: "Design", sub: !Pro.salesEnabled ? "Konto, Sicherung und Datenschutz" : Pro.shared.isPro ? "DigiFit Pro ist aktiv" : "Du nutzt DigiFit Free")
        }
    }

    private var weekSteps: [Double] {
        var out = perDay(w.history.steps.map { ($0.t, Double($0.steps)) })
        out[6] = max(out[6], Double(w.steps ?? 0))
        return out
    }

    /// Summe je Tag für die letzten 7 Tage, heute zuletzt
    private func perDay(_ items: [(Date, Double)]) -> [Double] {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        var out = [Double](repeating: 0, count: 7)
        // Älteres gleich weglassen, der Verlauf kann lang sein
        for (t, v) in items where t > today.addingTimeInterval(-8 * 86_400) {
            let ago = cal.dateComponents([.day], from: cal.startOfDay(for: t), to: today).day ?? 99
            if (0...6).contains(ago) { out[6 - ago] += v }
        }
        return out
    }
}
