import SwiftUI

// Wochen-Story: Zeichner, Ansicht zum Durchtippen, Hinweis auf der Startseite und Seite „Deine Woche“.
// Regeln und Bildaufbau stehen in Fitness/WeekStory.swift, die Werte sammelt Fitness/WeekStories.swift.

/// Eine fertig gerechnete Story. Bleibt beim Ansehen gleich, auch wenn die Uhr gerade neue Werte schickt.
struct Story {
    let week: WeekData, cards: [StoryCard], scenes: [[StoryOp]]
    init?(_ w: WeekData) {
        let c = WeekStory.cards(w)
        guard !c.isEmpty else { return nil }
        week = w; cards = c; scenes = c.map { WeekStory.scene($0, w.monday) }
    }
    func file(_ i: Int) -> String { "digifit-woche-\(week.monday)-\(i < 9 ? "0" : "")\(i + 1).png" }
}

// MARK: - Zeichner

/// Zeichnet die Bilder auf den Schirm und in die Datei zum Teilen. Umbruch, Schriftgröße und Bewegung werden auf Android, iPhone und Web gleich gerechnet.
final class StoryPainter {
    static let shared = StoryPainter()
    private struct Fitted { let size: Double, lines: [String] }
    private struct TextKey: Hashable { let text: String, w: Double, size: Double, weight: Int, lines: Int }
    private var paths: [String: Path] = [:], texts: [TextKey: Fitted] = [:]

    private static func color(_ s: String) -> Color { Color(hex: UInt32(s.dropFirst(), radix: 16) ?? 0) }
    private static func font(_ w: Int) -> (ui: UIFont.Weight, text: Font.Weight) {
        switch w { case 800: return (.heavy, .heavy); case 700: return (.bold, .bold); case 600: return (.semibold, .semibold); default: return (.medium, .medium) }
    }

    private func path(_ d: String) -> Path {
        if let p = paths[d] { return p }
        var p = Path()
        for s in StoryPath.steps(d) {
            switch s {
            case let .move(a): p.move(to: CGPoint(x: a.x, y: a.y))
            case let .line(a): p.addLine(to: CGPoint(x: a.x, y: a.y))
            case let .curve(a, b, c): p.addCurve(to: CGPoint(x: c.x, y: c.y), control1: CGPoint(x: a.x, y: a.y), control2: CGPoint(x: b.x, y: b.y))
            case .close: p.closeSubpath()
            }
        }
        if paths.count > 400 { paths = [:] }
        paths[d] = p
        return p
    }

    /// Zeilen umbrechen und die Schrift verkleinern, bis alles passt
    private func fit(_ text: String, _ w: Double, _ size: Double, _ weight: Int, _ count: Int) -> Fitted {
        let key = TextKey(text: text, w: w, size: size, weight: weight, lines: count)
        if let f = texts[key] { return f }
        func wide(_ t: String, _ s: Double) -> Double { Double((t as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: s, weight: Self.font(weight).ui)]).width) }
        func wrap(_ s: Double) -> [String] {
            var out: [String] = []
            for part in text.components(separatedBy: "\n") {
                var l = ""
                for word in part.components(separatedBy: " ") {
                    let t = l.isEmpty ? word : l + " " + word
                    if !l.isEmpty && wide(t, s) > w { out.append(l); l = word } else { l = t }
                }
                out.append(l)
            }
            return out
        }
        var s = size, l = wrap(s)
        while (l.count > count || l.contains { wide($0, s) > w }) && s > size * 0.4 { s *= 0.95; l = wrap(s) }
        let f = Fitted(size: s, lines: l)
        if texts.count > 400 { texts = [:] }
        texts[key] = f
        return f
    }

    private func ease(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
    private func back(_ x: Double) -> Double { 1 + 2.4 * pow(x - 1, 3) + 1.4 * pow(x - 1, 2) }

    /// `ms`: Zeit seit dem Einblenden, unendlich = fertiges Bild. `sec`: Zeit für Fluselos Bewegung.
    func draw(_ ops: [StoryOp], ms: Double = .infinity, sec: Double = 1, still: Bool = true, worn: [String], in ctx: GraphicsContext, width: CGFloat) {
        var c = ctx
        c.scaleBy(x: width / WeekStory.w, y: width / WeekStory.w)
        for o in ops {
            let since = ms - 120 - Double(o.i ?? 0) * 90
            let p = o.i == nil || ms.isInfinite ? 1 : min(1, max(0, since / 520))
            if p > 0 { draw(o, p, since, ms.isInfinite, sec, still, worn, c) }
        }
    }

    private func draw(_ o: StoryOp, _ p: Double, _ since: Double, _ done: Bool, _ sec: Double, _ still: Bool, _ worn: [String], _ ctx: GraphicsContext) {
        var c = ctx
        func zoom(_ x: Double, _ y: Double, _ at: CGPoint) { c.translateBy(x: at.x, y: at.y); c.scaleBy(x: x, y: y); c.translateBy(x: -at.x, y: -at.y) }
        switch o.move {
        case .pop:
            // Nie ganz auf 0: Eine Fläche ohne Ausdehnung lässt sich nicht umrechnen
            let z = max(0.001, back(p)), at: CGPoint
            switch o.kind {
            case let .rect(_, y, _, h, _): at = CGPoint(x: 540, y: y + h / 2)
            case let .circle(x, y, _), let .figure(_, x, y, _): at = CGPoint(x: x, y: y)
            default: at = CGPoint(x: 540, y: 1200)
            }
            if p < 1 { zoom(z, z, at) }
        case .grow:
            var bottom = WeekStory.h
            if case let .rect(_, y, _, h, _) = o.kind { bottom = y + h }
            if p < 1 { zoom(1, max(0.001, ease(p)), CGPoint(x: 0, y: bottom)) }
        case .rise: if p < 1 { c.translateBy(x: 0, y: 46 * (1 - ease(p))) }
        case .wide, .draw: break
        }
        let fade = o.move == .draw ? 1 : min(1, p * 2), ink = GraphicsContext.Shading.color(Self.color(o.color).opacity(o.alpha * fade))
        switch o.kind {
        case let .back(from, to):
            let all = CGRect(x: 0, y: 0, width: WeekStory.w, height: WeekStory.h)
            c.fill(Path(all), with: .linearGradient(Gradient(colors: [Self.color(from), Self.color(to)]), startPoint: .zero, endPoint: CGPoint(x: all.maxX, y: all.maxY)))
        case let .circle(x, y, r): c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: ink)
        case let .rect(x, y, full, h, r):
            let w = o.move == .wide ? max(h, full * ease(p)) : full
            c.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: min(r, h / 2, w / 2)), with: ink)
        case let .shape(d, stroke, width):
            if stroke {
                let q = min(1, max(0, since / 1400)), part = o.move == .draw && !done && q < 1
                c.stroke(path(d), with: ink, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: part ? [max(0.1, 9000 * ease(q) * 0.7), 20_000] : []))
            } else { c.fill(path(d), with: ink) }
        case let .words(text, x, y, w, size, weight, align, count, value, digits):
            let f = fit(text, w, size, weight, count), lines = value != nil && p < 1 ? [WeekStory.num(value! * ease(p), digits)] : f.lines
            let side = align == "l" ? 0 : align == "c" ? 0.5 : 1, big = CGSize(width: 4000, height: 4000)
            // Kleiner gerechnete Zeilen sitzen auf derselben Grundlinie wie große
            let base = y + (count == 1 ? size : f.size) * 0.95, step = f.size * (f.size > 100 ? 1 : 1.28)
            for (i, l) in lines.enumerated() {
                let t = c.resolve(Text(verbatim: l).font(.system(size: f.size, weight: Self.font(weight).text)).foregroundColor(Self.color(o.color).opacity(o.alpha * fade)))
                c.draw(t, at: CGPoint(x: x + w * side, y: base + Double(i) * step - t.firstBaseline(in: big)), anchor: UnitPoint(x: side, y: 0))
            }
        case let .figure(pose, x, y, h):
            guard let book = FluseloBook.shared else { return }
            let w = h * book.w / book.h
            c.translateBy(x: x - w / 2, y: y - h * (book.oben + book.boden) / book.h)
            let size = CGSize(width: w, height: h)
            // Er setzt seine Deckkraft selbst, deshalb blendet ihn beim Erscheinen eine eigene Ebene ein
            if fade < 1 { c.opacity = fade; c.drawLayer { book.draw(pose, time: sec, full: 1, worn: worn, still: still, in: $0, size: size) } }
            else { book.draw(pose, time: sec, full: 1, worn: worn, still: still, in: c, size: size) }
        }
    }

    /// Fertiges Bild in voller Größe, zum Teilen
    @MainActor func image(_ ops: [StoryOp], worn: [String]) -> UIImage? {
        let r = ImageRenderer(content: StoryPicture(ops: ops, worn: worn).frame(width: WeekStory.w, height: WeekStory.h))
        r.scale = 1; r.isOpaque = true
        return r.uiImage
    }
}

/// Ein Bild der Story, fertig eingeblendet
struct StoryPicture: View {
    let ops: [StoryOp]
    let worn: [String]
    var body: some View {
        Canvas { ctx, size in StoryPainter.shared.draw(ops, worn: worn, in: ctx, width: size.width) }
            .aspectRatio(WeekStory.w / WeekStory.h, contentMode: .fit).accessibilityHidden(true)
    }
}

// MARK: - Zustand

@MainActor
final class WeekUi: ObservableObject {
    static let shared = WeekUi()
    struct Opened: Identifiable { let id = UUID(); let story: Story, at: Int }
    private struct Saved: Codable { var seen = "" }
    private static let file = "weekstory.json"
    private nonisolated static let noteId = "weekstory"

    /// Offene Story und das Bild, mit dem sie anfängt
    @Published var open: Opened?
    /// Aus der Mitteilung geöffnet: Die Story startet, sobald die Werte da sind
    @Published var play = false
    /// Montag der zuletzt angesehenen oder weggetippten Story
    @Published private(set) var seen = (Storage.load("weekstory.json", as: Saved.self) ?? Saved()).seen
    /// Fertige Storys nach Montag
    @Published private(set) var stories: [String: Story] = [:]
    @Published private(set) var ready = false

    func show(_ s: Story, at: Int = 0) { open = Opened(story: s, at: at); markSeen(s.week.monday) }
    /// Ältere Wochen ändern nichts daran, was schon gesehen ist
    func markSeen(_ monday: String) { if monday > seen { seen = monday; Storage.save(Saved(seen: monday), Self.file) } }

    /// Story für den Hinweis auf der Startseite
    var fresh: Story? { WeekStories.fresh(seen: seen) || Screenshots.active ? stories[WeekStories.key(WeekStories.latest())] : nil }

    /// Mitteilung angetippt
    nonisolated static func handles(_ id: String) -> Bool { id == "zeus.plan." + noteId }
    func fromNote() {
        close {
            // Während eines Trainings nichts darüberlegen, die Seite wartet dahinter
            self.play = Router.shared.cover == nil
            Router.shared.show(.woche)
        }
    }
    /// Offene Story schließen und erst danach weitermachen: iOS zeigt nichts Neues, solange sie noch hinausgleitet
    func close(_ then: @escaping @MainActor () -> Void) {
        guard open != nil else { then(); return }
        open = nil
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600_000_000)
            then()
        }
    }

    // MARK: Rechnen

    private struct Key: Equatable {
        let hour: Int, steps: Int, lastStep: Date?, sleep: Int, pulse: Int, resting: Int, log: Date?, routes: Date?, sets: Int, water: Int, drunk: Double, waterGoal: Double, stepGoal: Int, health: Date?
    }
    private var key: Key?, health: WeekStories.Health?, healthAt: Date?

    /// Nur wenn Apple Health schon erlaubt ist: Hier soll kein Fenster von Apple aufgehen
    private func readHealth() async {
        if let t = healthAt, Date().timeIntervalSince(t) < 1800 { return }
        guard await HealthExporter.shared.permissionSettled else { return }
        let r = HealthReader()
        await r.load(days: 7 * (WeekStories.earlier + 2))
        guard r.complete else { return }
        var h = WeekStories.Health()
        for d in r.steps { h.steps[d.day] = d.value }
        for d in r.resting { h.resting[d.day] = d.value }
        for d in r.heart { h.pulse[d.day] = d.avg }
        for d in r.sleep where d.stage != .awake { h.sleep[d.day, default: 0] += d.hours }
        health = h; healthAt = Date()
    }

    /// Rechnet die gezeigten Wochen neben der Oberfläche, wenn sich etwas geändert hat, und plant die Mitteilung
    func refresh(_ w: WatchManager) async {
        guard !Screenshots.active else { return }
        await readHealth()
        let food = NutritionStore.shared, h = w.history, now = Date()
        let k = Key(hour: Int(now.timeIntervalSince1970 / 3600), steps: h.steps.count, lastStep: h.steps.last?.t, sleep: h.sleep.count, pulse: h.hr.count, resting: w.live.restingHR.count,
                    log: Storage.modified("workouts.json"), routes: Storage.modified(WeekStories.routeFile), sets: StrengthLog.shared.sets.count, water: food.water.count, drunk: food.water.reduce(0) { $0 + $1.v },
                    waterGoal: food.goals.waterMl, stepGoal: StepGoal.value, health: healthAt)
        guard k != key else { if ready { plan() }; return }
        key = k
        let live = w.live, pulse = w.liveHR, sets = StrengthLog.shared.sets, water = food.water, health = health
        // Die laufende Woche rechnet mit, damit die Mitteilung nur kommt, wenn es etwas zu zeigen gibt
        let weeks = Set(WeekStories.shown(now) + [WeekStories.monday(now)])
        let made = await Task.detached(priority: .userInitiated) { () -> [String: Story] in
            let s = WeekStories.Source(history: h, live: live, pulse: pulse, workouts: WorkoutLog.all(), sets: sets, water: water, waterGoal: k.waterGoal, stepGoal: k.stepGoal,
                                       routes: Storage.load(WeekStories.routeFile, as: [String: [[Double]]].self) ?? [:], health: health)
            var out: [String: Story] = [:]
            for m in weeks { out[WeekStories.key(m)] = Story(WeekStories.data(m, s, now: now, sport: { Sports.by($0).name }, exercise: { Catalog.exercise($0).name })) }
            return out
        }.value
        guard key == k else { return }
        stories = made; ready = true
        plan()
    }

    /// Mitteilung am Sonntag um 19 Uhr. Der Text steht schon vorher fest, deshalb ohne Zahlen.
    func plan() {
        let m = WeekStories.monday(Date())
        guard Notifier.shared.weeklyReport, hasStory else { Notifier.shared.cancel(Self.noteId); return }
        Notifier.shared.schedule("Deine Woche ist da 🎉", "Deine besten Momente als bunte Bilder. Tippe für deine Story.", at: WeekStories.release(m), id: Self.noteId)
    }
    /// Die laufende Woche hat schon genug Werte
    var hasStory: Bool { stories[WeekStories.key(WeekStories.monday(Date()))] != nil }

    #if targetEnvironment(simulator)
    /// Beispielwoche für die Bilder im Simulator
    func demo() {
        for m in WeekStories.shown().prefix(3) {
            var d = WeekData.sample
            d.monday = WeekStories.key(m)
            stories[d.monday] = Story(d)
        }
        ready = true
    }
    #endif
}

#if targetEnvironment(simulator)
extension WeekData {
    static var sample: WeekData {
        let ring = (0...120).map { i -> [Double] in let a = Double(i) / 120 * 2 * .pi, r = 1 + 0.22 * sin(3 * a); return [0.012 * r * sin(a), 0.017 * r * cos(a)] }
        return WeekData(monday: "2026-12-21", minutes: 9810, stepGoal: 10_000, steps: [7420, 9310, 14_200, 5120, 6240, 11_890, 8020], stepsBefore: [6100, 5400, 8800, 7000, 4300, 9100, 6000], stepsBest: 13_100,
                        sleep: [7.1, 6.6, 7.9, 7.2, 0, 8.83, 8.1], sleepBefore: [6.5, 6.9, 7, 6.4, 7.2, 7.5, 7.1], waterGoal: 2500, water: [2100, 2600, 1900, 2500, 1500, 2750, 1450], waterBefore: [1500, 1750, 1250, 2000, 1500, 2250, 1500],
                        pulse: 72, resting: 0, restingBefore: 0,
                        trainings: [WeekTraining(day: 0, minute: 1080, sport: "Kraft / Gym", min: 52, meters: 0), WeekTraining(day: 2, minute: 420, sport: "Laufen", min: 46, meters: 8400), WeekTraining(day: 5, minute: 620, sport: "Rad", min: 84, meters: 26_350), WeekTraining(day: 6, minute: 960, sport: "Yoga", min: 31, meters: 0)],
                        trainMinBefore: 175, farBefore: 21_000,
                        lifts: [WeekLift(day: 0, name: "Kniebeuge", kg: 62.5, reps: 8, record: true), WeekLift(day: 0, name: "Bankdrücken", kg: 50, reps: 10, record: false), WeekLift(day: 3, name: "Kreuzheben", kg: 80, reps: 8, record: false)],
                        routeOf: 2, route: ring)
    }
}
#endif

// MARK: - Ansicht zum Durchtippen

/// Vorlesen und Blättern mit VoiceOver: `go` bekommt 1 für weiter, -1 für zurück
private struct StorySteps: ViewModifier {
    let text: String
    let go: (Int) -> Void
    func body(content: Content) -> some View {
        content
            .accessibilityElement().accessibilityLabel(text).accessibilityAddTraits(.isImage)
            .accessibilityAction { go(1) }
            .accessibilityAction(named: "Voriges Bild") { go(-1) }
            .accessibilityScrollAction { edge in go(edge == .leading || edge == .top ? -1 : 1) }
    }
}

@MainActor
struct WeekStoryView: View {
    let story: Story
    @State private var at: Int
    /// Beginn des Bildes. Beim Anhalten rückt er um die Pause nach hinten.
    @State private var began = Date()
    @State private var paused: Date?
    @State private var busy = false
    @State private var shared: Shared?
    @State private var downAt: Date?
    @GestureState private var pull: CGFloat? = nil
    @State private var opened = Date()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityVoiceOverEnabled) private var voice

    private struct Shared: Identifiable { let id = UUID(); let files: [URL] }
    private struct Turn: Equatable { let at: Int, began: Date, waits: Bool }
    private static let seconds = 6.5
    /// Bilder mit hellem Hintergrund
    private static let light: Set<String> = ["schritte", "training", "trinken", "vergleich"]

    init(_ o: WeekUi.Opened) { story = o.story; _at = State(initialValue: o.at) }

    /// Mit VoiceOver oder „Bewegung reduzieren“ steht alles still und nichts blättert von selbst
    private var calm: Bool { reduce || voice || Screenshots.active }
    private var waits: Bool { pull != nil || busy || shared != nil || phase != .active }
    private var last: Int { story.cards.count - 1 }
    private var spoken: String { "Bild \(at + 1) von \(story.cards.count). \(story.cards[at].alt)" }

    private func go(_ to: Int) {
        guard to <= last else { dismiss(); return }
        at = max(0, to); began = Date()
        if paused != nil { paused = began }
        if voice { UIAccessibility.post(notification: .announcement, argument: spoken) }
    }

    // In kleine Stücke geteilt, am Stück schafft es der Übersetzer nicht in seiner Zeit
    var body: some View {
        GeometryReader { area in page(area) }
            .background(Color.black.ignoresSafeArea())
            .environment(\.colorScheme, .dark)
            .statusBarHidden()
            .accessibilityAction(.escape) { dismiss() }
            .onChange(of: waits) { on in hold(on) }
            .task(id: Turn(at: at, began: began, waits: waits)) { await turn() }
            .sheet(item: $shared) { ShareSheet(items: $0.files) }
    }

    /// Beim Anhalten merken, seit wann, danach den Beginn um die Pause nach hinten rücken
    private func hold(_ on: Bool) {
        if on { paused = Date(); return }
        guard let p = paused else { return }
        began = began.addingTimeInterval(Date().timeIntervalSince(p)); paused = nil
    }
    /// Wartet, bis das Bild zu Ende ist, und blättert weiter
    private func turn() async {
        guard !calm, !waits, at < last else { return }
        let rest = max(0, Self.seconds - Date().timeIntervalSince(began))
        try? await Task.sleep(nanoseconds: UInt64(rest * 1e9))
        if !Task.isCancelled { go(at + 1) }
    }

    private func page(_ area: GeometryProxy) -> some View {
        let full: CGFloat = area.size.width
        let w: CGFloat = min(full, (area.size.height - 76) * 9 / 16)
        let left: CGFloat = area.frame(in: .global).minX + (full - w) / 2
        let slim: Bool = w < full
        return VStack(spacing: 0) {
            Spacer(minLength: 0)
            card(w, left: left, slim: slim)
            HStack(spacing: 10) {
                button(busy ? "Einen Moment …" : "Bild teilen", filled: true) { share([at]) }
                button("Alle teilen", filled: false) { share(Array(story.cards.indices)) }
            }
            .padding(.horizontal, slim ? 0 : 14).frame(width: w, height: 76)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    private func card(_ w: CGFloat, left: CGFloat, slim: Bool) -> some View {
        let h: CGFloat = w * 16 / 9, down: CGFloat = pull ?? 0
        let small: CGFloat = min(0.3, down / max(1, h) * 0.4)
        return moving
            .frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: slim ? 22 : 18, style: .continuous))
            .contentShape(Rectangle())
            .gesture(touch(left, w))
            .modifier(StorySteps(text: spoken) { go(at + $0) })
            .overlay(alignment: .topTrailing) { close }
            .scaleEffect(1 - small).offset(y: down)
            .animation(.interactiveSpring(), value: down)
    }

    private var moving: some View {
        TimelineView(.animation(minimumInterval: nil, paused: calm)) { now in
            picture((paused ?? now.date).timeIntervalSince(began), now.date.timeIntervalSince(opened))
        }
    }

    private var close: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark").font(.system(size: 19, weight: .semibold)).foregroundColor(ink).frame(width: 48, height: 48).contentShape(Rectangle())
        }
        .accessibilityLabel("Schließen").padding(.top, 14).padding(.trailing, 4)
    }

    /// Fortschritt und Schließen: auf hellen Bildern dunkel, auf dunklen hell
    private var ink: Color { Self.light.contains(story.cards[at].id) ? .black : .white }

    /// Wie weit der Strich von Bild `i` gefüllt ist, 0 bis 1
    private func part(_ i: Int, _ t: Double) -> CGFloat {
        if i != at { return i < at ? 1 : 0 }
        return calm ? 1 : CGFloat(min(1, max(0, t / Self.seconds)))
    }

    private func picture(_ t: Double, _ sec: Double) -> some View {
        let worn = FluseloBuddy.shared.worn, ops = story.scenes[at], ms = calm ? Double.infinity : max(0, t * 1000)
        return ZStack(alignment: .top) {
            Canvas { ctx, size in StoryPainter.shared.draw(ops, ms: ms, sec: 1 + sec, still: calm, worn: worn, in: ctx, width: size.width) }
            HStack(spacing: 4) {
                ForEach(story.cards.indices, id: \.self) { i in
                    let filled = part(i, t)
                    Capsule().fill(ink.opacity(0.28))
                        .overlay(alignment: .leading) { GeometryReader { g in Rectangle().fill(ink.opacity(0.92)).frame(width: g.size.width * filled) } }
                        .clipShape(Capsule())
                }
            }
            .frame(height: 3.5).padding(.horizontal, 12).padding(.top, 10)
        }
    }

    /// Tippen rechts weiter, links zurück, halten hält an, wischen blättert, nach unten ziehen schließt
    private func touch(_ left: CGFloat, _ w: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($pull) { v, s, _ in let d = v.translation; s = d.height > 12 && d.height > abs(d.width) ? d.height - 12 : 0 }
            .onChanged { v in if downAt == nil { downAt = v.time } }
            .onEnded { v in
                let d = v.translation, held = v.time.timeIntervalSince(downAt ?? v.time)
                downAt = nil
                if d.height > 102 && d.height > abs(d.width) { dismiss() }
                else if abs(d.width) > 48 && abs(d.width) > abs(d.height) { go(at + (d.width < 0 ? 1 : -1)) }
                else if hypot(d.width, d.height) < 18 && held < 0.35 { go(at + (v.startLocation.x - left < w * 0.3 ? -1 : 1)) }
            }
    }

    private func button(_ text: String, filled: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 8) {
                if filled { Image(systemName: "square.and.arrow.up").accessibilityHidden(true) }
                Text(text).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
            }
            .font(.system(size: 15, weight: .semibold)).foregroundColor(filled ? .black : .white)
            .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 50)
            .background(Capsule().fill(filled ? Color.white : Color.white.opacity(0.18)))
        }
        .buttonStyle(.plain).disabled(busy)
    }

    /// Malt die Bilder in voller Größe und öffnet das Teilen-Fenster
    private func share(_ which: [Int]) {
        guard !busy else { return }
        busy = true
        let worn = FluseloBuddy.shared.worn
        Task { @MainActor in
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("woche", isDirectory: true)
            try? FileManager.default.removeItem(at: dir)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var files: [URL] = []
            for i in which {
                guard let img = StoryPainter.shared.image(story.scenes[i], worn: worn) else { continue }
                let url = dir.appendingPathComponent(story.file(i))
                let ok = await Task.detached(priority: .userInitiated) { (try? img.pngData()?.write(to: url)) != nil }.value
                if ok { files.append(url) }
            }
            busy = false
            if files.isEmpty { dismiss(); Router.shared.flash("Das Bild ließ sich nicht speichern.") } else { shared = Shared(files: files) }
        }
    }
}

// MARK: - Startseite

/// Ab Sonntag 19 Uhr über der Startseite: „Deine Woche ist da“. Verschwindet nach dem Ansehen, mit dem Kreuz oder am Mittwoch.
@MainActor
struct WeekBanner: View {
    @ObservedObject private var ui = WeekUi.shared
    @ObservedObject private var buddy = FluseloBuddy.shared
    var body: some View {
        if let s = ui.fresh {
            HStack(spacing: 0) {
                Button { ui.show(s) } label: {
                    HStack(spacing: 12) {
                        StoryPicture(ops: s.scenes[0], worn: buddy.worn).frame(width: 36, height: 64).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Deine Woche ist da").font(HUDFont.ui(17, .bold))
                            Text("\(s.cards.count) Bilder zum Ansehen und Teilen").font(HUDFont.ui(14)).opacity(0.92).lineLimit(2).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 10).padding(.vertical, 8).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint("Öffnet die Story")
                Button { withAnimation { ui.markSeen(s.week.monday) } } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).frame(width: 48, height: 48).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Hinweis ausblenden")
            }
            .foregroundColor(.white)
            .background(LinearGradient(colors: IconFill.deep ? [Color(hex: 0x33265f), Color(hex: 0x191629)] : [Color(hex: 0x3a17c9), Color(hex: 0x8a3ffc)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(ChamferShape())
            .overlay { if IconFill.deep { ChamferShape().stroke(Color.white.opacity(0.14), lineWidth: 1).allowsHitTesting(false) } }
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

// MARK: - Seite „Deine Woche“

@MainActor
struct WeekView: View {
    @EnvironmentObject var w: WatchManager
    @ObservedObject private var ui = WeekUi.shared
    @ObservedObject private var notes = Notifier.shared
    @ObservedObject private var pro = Pro.shared
    @ObservedObject private var buddy = FluseloBuddy.shared
    @Environment(\.pageTab) private var tab

    var body: some View {
        let weeks = WeekStories.shown(), s = ui.stories[WeekStories.key(weeks[0])], old = weeks.dropFirst().compactMap { ui.stories[WeekStories.key($0)] }
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PhotoSpace(.tag)
                    PageHead { EmptyView() }
                    newest(s, WeekStories.key(weeks[0]))
                    if !old.isEmpty {
                        SectionTitle(text: "Frühere Wochen")
                        Panel { VStack(spacing: 0) { ForEach(old, id: \.week.monday) { row($0) } } }
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 10) {
                            Toggle(isOn: $notes.weeklyReport) { Text("Sonntags um 19 Uhr Bescheid sagen").font(HUDFont.body(17)) }
                                .onChange(of: notes.weeklyReport) { on in if on { notes.requestPermission() } }
                            Text("Alles wird auf deinem iPhone gerechnet. Raus geht nur, was du selbst teilst. Gewicht, Kalorien, Blutdruck, Zyklus, Medikamente und Laborwerte kommen nie auf ein Bild. Von einer Strecke siehst du nur die Form, keine Karte.")
                                .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                        }
                    }
                }
                .foregroundColor(Palette.text)
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .navigationTitle(tab == nil ? "Deine Woche" : "")
        .task {
            await ui.refresh(w)
            if ui.play { ui.play = false; if let s = ui.stories[WeekStories.key(WeekStories.latest())] { ui.show(s) } }
        }
        // Die Seite war beim Antippen der Mitteilung schon offen
        .onChange(of: ui.play) { on in
            guard on, ui.ready else { return }
            ui.play = false
            Task { await ui.refresh(w); if let s = ui.stories[WeekStories.key(WeekStories.latest())] { ui.show(s) } }
        }
    }

    @ViewBuilder private func newest(_ s: Story?, _ monday: String) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                Label2(text: WeekStory.range(monday))
                if let s {
                    Text("\(s.cards.count) Bilder mit deinen besten Momenten").font(HUDFont.body(21, bold: true))
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 10) {
                            ForEach(s.cards.indices, id: \.self) { i in
                                Button { ui.show(s, at: i) } label: { StoryPicture(ops: s.scenes[i], worn: buddy.worn).frame(width: 112, height: 112 * 16 / 9).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)) }
                                    .buttonStyle(.plain).accessibilityLabel(s.cards[i].alt).accessibilityHint("Ab hier ansehen")
                            }
                        }
                    }
                    .frame(height: 112 * 16 / 9)
                    Button { ui.show(s) } label: { Label("Story ansehen", systemImage: "play.fill") }.buttonStyle(HUDButtonStyle(filled: true))
                } else {
                    Text(ui.ready ? "Für diese Woche gibt es noch zu wenig Werte. Trag deine Uhr, starte ein Training oder trag dein Wasser ein, dann malt Fluselo dir am Sonntag deine Story." : "Deine Bilder werden gerade gemalt …")
                        .font(HUDFont.body(17)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func row(_ s: Story) -> some View {
        Button { if pro.isPro { ui.show(s) } else { TopPresenter.present(ProView(feature: "Frühere Wochen", showClose: true)) } } label: {
            HStack(spacing: 12) {
                StoryPicture(ops: s.scenes[0], worn: buddy.worn).frame(width: 30, height: 53).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(WeekStory.range(s.week.monday)).font(HUDFont.body(17)).foregroundColor(Palette.text)
                    Text("\(s.cards.count) Bilder").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                Spacer(minLength: 0)
                Image(systemName: pro.isPro ? "chevron.right" : "lock.fill").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim).accessibilityLabel(pro.isPro ? "" : "gehört zu Pro")
            }
            .frame(minHeight: 64).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
