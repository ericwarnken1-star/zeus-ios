import SwiftUI

/// Fluselo zeichnen: fluselo.json, dieselbe Datei wie auf Android und im Web, erzeugt mit fluselo/werkzeug/figur.py.
/// Eine Haltung (`FluseloPose`) besteht nur aus Zahlen, die Bewegung rechnet jede Plattform nach denselben Formeln.
final class FluseloPart: Decodable {
    let g: String, d: String
    let f: String?, f2: String?
    let y0: CGFloat?, y1: CGFloat?
    let s: String?
    let w: CGFloat?
    let a: Double?
    let n: String?
    private enum CodingKeys: String, CodingKey { case g, d, f, f2, y0, y1, s, w, a, n }

    private(set) lazy var path = Self.parse(d)
    private(set) lazy var fill: GraphicsContext.Shading? = f.map { c in
        let top = y0 ?? 0, bottom = max(y1 ?? 0, top + 1)
        return .linearGradient(Gradient(colors: [Color(fluselo: c), Color(fluselo: f2 ?? c)]), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: bottom))
    }
    private(set) lazy var line: GraphicsContext.Shading? = s.map { .color(Color(fluselo: $0)) }
    private lazy var tag = n?.split(separator: ":").first.map(String.init)
    private lazy var states: [String] = n.flatMap { $0.contains(":") ? $0.split(separator: ":").last : nil }?.split(separator: ",").map(String.init) ?? []
    var eye: Bool { tag == "auge" }

    func shows(eyes: String, mouth: String, hidden: Set<String>) -> Bool {
        guard let t = tag else { return true }
        if hidden.contains(t) { return false }
        return states.isEmpty || states.contains(eye ? eyes : mouth)
    }

    /// Die Pfade bestehen nur aus M, L, C und Z mit festen Koordinaten
    private static func parse(_ d: String) -> Path {
        var p = Path(), v: [CGFloat] = [], op = ""
        func flush() {
            let q = stride(from: 0, to: v.count - 1, by: 2).map { CGPoint(x: v[$0], y: v[$0 + 1]) }
            switch op {
            case "M": if let a = q.first { p.move(to: a); q.dropFirst().forEach { p.addLine(to: $0) } }
            case "L": q.forEach { p.addLine(to: $0) }
            case "C": for i in stride(from: 0, to: q.count - 2, by: 3) { p.addCurve(to: q[i + 2], control1: q[i], control2: q[i + 1]) }
            case "Z": p.closeSubpath()
            default: break
            }
            v = []
        }
        for t in d.split(separator: " ") {
            if let x = Double(t) { v.append(CGFloat(x)) } else { flush(); op = String(t) }
        }
        flush()
        return p
    }
}

private extension Color {
    init(fluselo s: String) { self.init(hex: UInt32(s.dropFirst(), radix: 16) ?? 0) }
}

struct FluseloItem: Decodable {
    let id: String, platz: String
    let teile: [FluseloPart]
    let ohne: String?
}

struct FluseloPose: Decodable {
    let augen: String, mund: String, extra: String
    let dauer: Double, hub: Double, atem: Double, hoch: Double, breit: Double, neig: Double, schwank: Double
    let armL: Double, armR: Double, schwung: Double, schritt: Double
}

struct FluseloBook: Decodable {
    struct Belly: Decodable { let x: CGFloat, y: CGFloat, r: CGFloat; let grund: String, fuellung: String, rand: String }
    let w: CGFloat, h: CGFloat, oben: CGFloat, boden: CGFloat
    let schulterL: [CGFloat], schulterR: [CGFloat]
    let bauch: Belly
    let ebenen: [String]
    let teile: [FluseloPart]
    let outfits: [FluseloItem]
    let posen: [String: FluseloPose]

    /// Wird beim ersten Bild einmal gelesen und bleibt dann im Speicher
    static let shared: FluseloBook? = {
        guard let url = Bundle.main.url(forResource: "fluselo", withExtension: "json"), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(FluseloBook.self, from: data)
    }()

    func place(_ id: String) -> String? { outfits.first { $0.id == id }?.platz }

    func draw(_ pose: String, time t: Double, full: Double, worn: [String], still: Bool, in ctx: GraphicsContext, size: CGSize) {
        guard let q = posen[pose] else { return }
        let on = worn.compactMap { id in outfits.first { $0.id == id } }
        let hidden = Set(on.compactMap(\.ohne))
        // Hinter einer Brille sieht man die Augen nicht
        let glasses = on.contains { $0.platz == "gesicht" }
        let mid = w / 2
        let p = still ? 0 : 2 * Double.pi * (t / q.dauer).truncatingRemainder(dividingBy: 2), sn = sin(p)
        let hop = still ? 0 : CGFloat(-q.hub * abs(sin(p / 2)))
        let sy = CGFloat(q.hoch * (1 + q.atem * sn)), sx = CGFloat(q.breit * (1 - q.atem * 0.6 * sn))
        let eyes = !still && t.truncatingRemainder(dividingBy: 4.3) < 0.13 && q.augen != "froh" ? "zu" : q.augen

        var base = ctx
        base.scaleBy(x: size.width / w, y: size.width / w)
        base.translateBy(x: 0, y: oben)
        func paint(_ part: FluseloPart, _ c: GraphicsContext, _ alpha: Double = 1) {
            var c = c
            c.opacity = (part.a ?? 1) * alpha
            if let f = part.fill { c.fill(part.path, with: f) }
            if let l = part.line { c.stroke(part.path, with: l, style: StrokeStyle(lineWidth: part.w ?? 1, lineCap: .round, lineJoin: .round)) }
        }
        func parts(_ g: String) -> [FluseloPart] {
            teile.filter { $0.g == g && !(glasses && (g == "blick" || $0.eye)) } + on.flatMap { $0.teile.filter { $0.g == g } }
        }
        func turn(_ c: inout GraphicsContext, _ deg: Double, _ x: CGFloat, _ y: CGFloat) {
            c.translateBy(x: x, y: y); c.rotate(by: .degrees(deg)); c.translateBy(x: -x, y: -y)
        }
        for g in ebenen {
            var c = base
            if g == "schatten" {
                let r = 52 * (1 + hop / 60)
                c.fill(Path(ellipseIn: CGRect(x: mid - r, y: boden - 4.5, width: 2 * r, height: 13)), with: .color(.black.opacity(0.22)))
                continue
            }
            // Drumherum: Z beim Schlafen, Funken vor Stolz, Schweiß beim Training
            if g.count == 2, let kind = g.first, "zfs".contains(kind), let no = g.last?.wholeNumberValue {
                guard q.extra == String(kind) else { continue }
                let f = still ? 0.45 : (t / (kind == "z" ? 3.2 : 1.5) + Double(no) * 0.31).truncatingRemainder(dividingBy: 1)
                let rise: Double = kind == "z" ? -10 : kind == "s" ? 16 : 0
                c.translateBy(x: 0, y: CGFloat(rise * f))
                for part in parts(g) { paint(part, c, sin(.pi * f)) }
                continue
            }
            if g == "beinL" || g == "beinR" {
                c.translateBy(x: 0, y: hop - CGFloat(q.schritt * max(0, g == "beinL" ? sn : -sn)))
            } else {
                c.translateBy(x: 0, y: hop)
                c.translateBy(x: mid, y: boden); c.rotate(by: .degrees(q.neig + q.schwank * sn)); c.scaleBy(x: sx, y: sy); c.translateBy(x: -mid, y: -boden)
            }
            if g == "armL" { turn(&c, q.armL + q.schwung * sn, schulterL[0], schulterL[1]) }
            if g == "armR" || g == "hand" { turn(&c, -(q.armR - q.schwung * sn), schulterR[0], schulterR[1]) }
            if g == "blick" && !still { c.translateBy(x: CGFloat(1.6 * sin(t * 0.7)), y: 0) }
            if g == "bauch" { belly(full, c); continue }
            for part in parts(g) where part.shows(eyes: eyes, mouth: q.mund, hidden: hidden) { paint(part, c) }
        }
    }

    /// Die Scheibe aus dem Fluselo-Logo, gefüllt nach der Bewegung von heute
    private func belly(_ full: Double, _ c: GraphicsContext) {
        func disc(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: bauch.x - r, y: bauch.y - r, width: 2 * r, height: 2 * r)) }
        let r = bauch.r - 2.5, m = CGPoint(x: bauch.x, y: bauch.y), red = GraphicsContext.Shading.color(Color(fluselo: bauch.fuellung))
        c.fill(disc(bauch.r), with: .color(Color(fluselo: bauch.grund)))
        if full >= 1 { c.fill(disc(r), with: red) } else if full > 0 {
            var p = Path()
            p.move(to: m)
            p.addArc(center: m, radius: r, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * full), clockwise: false)
            p.closeSubpath()
            c.fill(p, with: red)
        }
        c.stroke(disc(bauch.r), with: .color(Color(fluselo: bauch.rand)), lineWidth: 2.2)
    }
}

/// Fluselo in einer Haltung. `still` oder „Bewegung reduzieren“: Standbild.
struct FluseloFigure: View {
    let pose: String
    var full: Double = 0
    var worn: [String] = []
    var still = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var start = Date()

    var body: some View {
        Group {
            if still || reduce { canvas(1, still: true) } else {
                // 30 Bilder pro Sekunde reichen für ihn und schonen den Akku
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { canvas(1 + $0.date.timeIntervalSince(start), still: false) }
            }
        }
        .aspectRatio(240 / 256, contentMode: .fit)
        .accessibilityHidden(true)
    }
    private func canvas(_ t: Double, still: Bool) -> some View {
        Canvas { ctx, size in FluseloBook.shared?.draw(pose, time: t, full: full, worn: worn, still: still, in: ctx, size: size) }
    }
}

// MARK: - Was er weiß und trägt

@MainActor
final class FluseloBuddy: ObservableObject {
    static let shared = FluseloBuddy()
    private static let file = "fluselo.json"
    @Published private(set) var saved = Storage.load("fluselo.json", as: FluseloSaved.self) ?? FluseloSaved()
    private func change(_ edit: (inout FluseloSaved) -> Void) { edit(&saved); Storage.save(saved, Self.file) }

    var worn: [String] { saved.worn.values.sorted() }
    func wear(_ place: String, _ id: String) { change { $0.wear(place, id) } }
    func showOnHome(_ on: Bool) { change { $0.home = on } }

    func have(_ o: FluseloOutfit) -> Int {
        switch o.measure {
        case .total(let k): return Badges.Kind(rawValue: k).map(Badges.shared.total) ?? 0
        case .best(let k): return Badges.Kind(rawValue: k).map(Badges.shared.best) ?? 0
        case .level: return XP.shared.level
        case .routes: return Adventures.shared.done.count
        }
    }
    func earned(_ o: FluseloOutfit) -> Bool { have(o) >= o.need }
    /// Freigeschaltet, aber noch nicht angesehen
    var fresh: [FluseloOutfit] { FluseloOutfit.all.filter { !saved.seen.contains($0.id) && earned($0) } }
    func markSeen() { let f = fresh.map(\.id); if !f.isEmpty { change { $0.seen.formUnion(f) } } }

    /// Fluselos Tag aus Uhr, Trainings und Schlaf
    func day(_ w: WatchManager, _ scores: DayScores) -> FluseloDay {
        let cal = Calendar.current, now = Date(), run = RunSession.shared, goal = StepGoal.value
        let stored = w.demo ? 0 : w.history.steps.filter { cal.isDateInToday($0.t) }.reduce(0) { $0 + $1.steps }
        var minutes = WorkoutLog.today().reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) / 60 }
        if run.running { minutes += run.elapsed / 60 }
        if w.workout.running { minutes += w.workout.elapsed / 60 }
        let c = cal.dateComponents([.hour, .minute], from: now)
        return FluseloDay(minute: (c.hour ?? 12) * 60 + (c.minute ?? 0), steps: max(w.steps ?? 0, stored), stepGoal: goal, trainMin: Int(minutes),
                          sleepHours: scores.sleepHours, week: week(w.history, goal, now), training: (run.running && !run.paused) || w.workout.running)
    }

    /// Die Woche ändert sich selten, der Puls jede Sekunde: nur neu rechnen, wenn neue Schritte, Trainings oder ein neuer Tag da sind
    private struct WeekKey: Equatable { let day: Date, goal: Int, blocks: Int, last: Date?, log: Date?, badges: Int }
    private var weekCache: (key: WeekKey, week: [Double]?)?
    private func week(_ h: HistoryData, _ goal: Int, _ now: Date) -> [Double]? {
        let key = WeekKey(day: Calendar.current.startOfDay(for: now), goal: goal, blocks: h.steps.count, last: h.steps.last?.t, log: Storage.modified("workouts.json"), badges: Badges.shared.total(.workout))
        if let c = weekCache, c.key == key { return c.week }
        let list = WorkoutLog.all().map { ($0.start, Int($0.end.timeIntervalSince($0.start) / 60)) }
        let v = FluseloRules.week(steps: h.steps.map { ($0.t, $0.steps) }, workouts: list, stepGoal: goal, now: now) { Badges.shared.has(.workout, on: $0) }
        weekCache = (key, v)
        return v
    }

    #if targetEnvironment(simulator)
    /// Beispiel für die Bilder: Outfits an, ohne etwas zu speichern
    func demo() { saved.worn = ["kopf": "stirnband", "fuesse": "turnschuhe"] }
    #endif
}

// MARK: - Bausteine

/// Sprechblase mit Spitze nach unten
struct FluseloBubble: View {
    let text: String
    var size: CGFloat = 13
    var body: some View {
        let bg = AppDesign.current.light ? Color(hex: 0x1c1c1e) : .white
        VStack(spacing: 0) {
            Text(text).font(HUDFont.body(size, bold: true)).foregroundColor(AppDesign.current.light ? .white : Color(hex: 0x15171a))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(bg))
            Rectangle().fill(bg).frame(width: 9, height: 9).rotationEffect(.degrees(45)).offset(y: -5)
        }
    }
}

/// Kleiner Fluselo auf der Startseite: steht neben dem Herz und sagt, wie es ihm geht. Ein Tipp öffnet seine Seite.
struct FluseloAtHeart: View {
    let scores: DayScores
    let height: CGFloat
    var bubble = true
    @EnvironmentObject var w: WatchManager
    @ObservedObject private var buddy = FluseloBuddy.shared
    @ObservedObject private var badges = Badges.shared
    init(scores: DayScores, height: CGFloat, bubble: Bool = true) { self.scores = scores; self.height = height; self.bubble = bubble }

    var body: some View {
        if buddy.saved.home && height > 40 {
            let d = buddy.day(w, scores), fresh = buddy.fresh.count
            Button { Router.shared.open(.buddy) } label: {
                VStack(spacing: 0) {
                    // Über dem Kopf ist im Bild Platz für Hut und Sprung, die Blase rückt dort hinein
                    if bubble { FluseloBubble(text: fresh > 1 ? "Neue Outfits!" : fresh == 1 ? "Neues Outfit!" : FluseloRules.say(d.mood)).offset(y: height * 0.08) }
                    FluseloFigure(pose: d.mood.rawValue, full: d.today, worn: buddy.worn).frame(width: height * 240 / 256, height: height)
                }
            }
            .buttonStyle(PressScale())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Fluselo: \(d.mood.title)")
            .accessibilityAddTraits(.isButton)
        }
    }
}

/// Inhalt des Widgets „Mein Fluselo“
struct FluseloWidget: View {
    let scores: DayScores
    let size: WidgetSize
    @EnvironmentObject var w: WatchManager
    @ObservedObject private var buddy = FluseloBuddy.shared
    init(scores: DayScores, size: WidgetSize) { self.scores = scores; self.size = size }

    var body: some View {
        let d = buddy.day(w, scores), says = "„\(FluseloRules.say(d.mood))“"
        let figure = FluseloFigure(pose: d.mood.rawValue, full: d.today, worn: buddy.worn)
        switch size {
        case .small: figure.frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityHidden(false).accessibilityLabel(d.mood.title)
        case .medium:
            HStack(spacing: 14) {
                figure
                VStack(alignment: .leading, spacing: 4) { title(d, 19); line(says, 12) }
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
        case .large:
            VStack(spacing: 4) { figure.frame(maxHeight: .infinity); title(d, 22); line(says, 15) }.frame(maxWidth: .infinity)
        }
    }
    private func title(_ d: FluseloDay, _ s: CGFloat) -> some View { Text(d.mood.title).font(.system(size: TextScale.f * s, weight: .bold)).foregroundColor(Palette.text) }
    private func line(_ t: String, _ s: CGFloat) -> some View { Text(t).font(.system(size: TextScale.f * s)).foregroundColor(Palette.onGlass).multilineTextAlignment(.leading) }
}

/// Großer Fluselo zum Antippen: hüpft, jubelt und sagt etwas
private struct FluseloStage: View {
    let day: FluseloDay
    let worn: [String]
    let height: CGFloat
    @State private var taps = 0
    @State private var happy = false
    private static let cheer = ["Hihi, das kitzelt!", "Juhu!", "Nochmal!", "Du bist super!"]

    var body: some View {
        let m = day.mood
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            taps += 1; happy = true
        } label: {
            VStack(spacing: 0) {
                FluseloBubble(text: !happy ? FluseloRules.say(m) : m == .schlaeft ? "Hm? Oh, hallo!" : Self.cheer[(taps - 1) % Self.cheer.count], size: 17).offset(y: height * 0.06)
                FluseloFigure(pose: happy ? "jubel" : m.rawValue, full: day.today, worn: worn).frame(width: height * 240 / 256, height: height)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fluselo: \(m.title)").accessibilityHint("Knuddeln").accessibilityAddTraits(.isButton)
        .task(id: taps) {
            guard taps > 0 else { return }
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if !Task.isCancelled { happy = false }
        }
    }
}

// MARK: - Seite „Mein Fluselo“

/// Wie es ihm geht, warum, und sein Kleiderschrank
struct FluseloBuddyView: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @ObservedObject private var buddy = FluseloBuddy.shared
    @ObservedObject private var badges = Badges.shared
    @ObservedObject private var xp = XP.shared
    @ObservedObject private var adv = Adventures.shared
    @State private var scores = DayScores()

    var body: some View {
        let d = buddy.day(w, scores), fresh = buddy.fresh
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Panel {
                        VStack(spacing: 8) {
                            FluseloStage(day: d, worn: buddy.worn, height: 230)
                            Text(d.mood.title).font(HUDFont.display(22)).foregroundColor(Palette.text)
                            Text(FluseloRules.explain(d)).font(HUDFont.body(17)).foregroundColor(Palette.text).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 14) {
                            meter("Heute", "Schritte oder Training, füllt die Scheibe auf seinem Bauch", d.today, Hue.steps)
                            meter("Kondition", "Deine Bewegung der letzten 7 Tage", d.form, Hue.training)
                            meter("Energie", d.sleepHours.map { "Letzte Nacht \(FluseloRules.hours($0)) geschlafen" } ?? "Kommt mit deinem Schlaf von der Uhr", d.energy, Hue.sleep)
                        }
                    }
                    SectionTitle(text: "Kleiderschrank")
                    Text(wardrobe(fresh)).font(HUDFont.body(16)).foregroundColor(Palette.text).padding(.horizontal, 4)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: 3), spacing: 10) {
                        ForEach(FluseloOutfit.all) { o in tile(o, new: fresh.contains { $0.id == o.id }) }
                    }
                    Panel {
                        Toggle("Auf der Startseite neben dem Herz zeigen", isOn: Binding(get: { buddy.saved.home }, set: { buddy.showOnHome($0) }))
                            .tint(pal.accent).font(HUDFont.body(16)).foregroundColor(Palette.text)
                    }
                    Text("Fluselos Laune wird nur auf deinem iPhone berechnet. Er ist zum Spaß da und kein Urteil über deine Gesundheit: Bist du krank oder brauchst eine Pause, ruh dich aus.")
                        .font(HUDFont.body(14)).foregroundColor(Palette.dim).padding(.horizontal, 4)
                }
                .padding(16)
            }
        }
        .navigationTitle("Mein Fluselo")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            scores = Recovery.compute(history: w.history, live: w.live, liveHR: w.liveHR, age: w.workout.age, hrv: (today: nil, base: nil), healthResting: [:])
            #if targetEnvironment(simulator)
            if UserDefaults.standard.bool(forKey: "screenshots") { buddy.demo() }
            #endif
        }
        // Beim Verlassen der Seite gelten die neuen Outfits als gesehen
        .onDisappear { buddy.markSeen() }
    }

    private func wardrobe(_ fresh: [FluseloOutfit]) -> String {
        if fresh.count > 1 { return "\(fresh.count) neue Outfits freigeschaltet. Tipp eins an, dann zieht Fluselo es an." }
        if let f = fresh.first { return "Neu freigeschaltet: \(f.name). Tipp darauf, dann zieht Fluselo es an." }
        return "\(FluseloOutfit.all.filter { buddy.earned($0) }.count) von \(FluseloOutfit.all.count) freigeschaltet. Für jedes erreichte Ziel bekommt Fluselo etwas Neues."
    }

    private func meter(_ title: String, _ info: String, _ v: Double?, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(HUDFont.body(17, bold: true))
                Spacer()
                Text(v.map { "\(Int(($0 * 100).rounded())) %" } ?? "--").font(HUDFont.body(17, bold: true)).monospacedDigit()
            }
            .foregroundColor(Palette.text)
            ValueBar(fraction: v ?? 0, color: Hue.of(c, pal), height: 9)
            Text(info).font(HUDFont.body(14)).foregroundColor(Palette.dim)
        }
        .accessibilityElement(children: .combine)
    }

    private func tile(_ o: FluseloOutfit, new: Bool) -> some View {
        let have = min(buddy.have(o), o.need), earned = have >= o.need
        let place = FluseloBook.shared?.place(o.id) ?? "kopf", on = buddy.saved.worn[place] == o.id
        return Button { buddy.wear(place, o.id) } label: {
            VStack(spacing: 4) {
                FluseloFigure(pose: "normal", worn: [o.id], still: true).frame(width: 72, height: 77).opacity(earned ? 1 : 0.45)
                    .overlay(alignment: .topTrailing) {
                        if on { badge("checkmark", pal.onAccent, pal.accent) } else if !earned { badge("lock.fill", Palette.text, Palette.fill) }
                    }
                Text(o.name).font(HUDFont.body(15, bold: true)).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.7)
                if new { Text("Neu").font(HUDFont.body(14, bold: true)).foregroundColor(pal.onAccent).padding(.horizontal, 9).padding(.vertical, 2).background(Capsule().fill(pal.accent)) }
                else { Text(on ? "Angezogen" : o.goal).font(HUDFont.body(14)).foregroundColor(Palette.dim).multilineTextAlignment(.center).minimumScaleFactor(0.8) }
                if !earned {
                    Spacer(minLength: 2)
                    ValueBar(fraction: Double(have) / Double(o.need), color: pal.accent)
                    Text("\(have) von \(o.need)").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: TextScale.f * 196, alignment: .top)
            .background(CardBackground(shape: ChamferShape(cut: 12)))
            .overlay { if on { ChamferShape(cut: 12).stroke(pal.accent, lineWidth: 2) } }
        }
        .buttonStyle(PressScale())
        .disabled(!earned)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(o.name), \(on ? "angezogen" : earned ? "freigeschaltet" : "noch gesperrt, \(o.goal), \(have) von \(o.need)")")
        .accessibilityAddTraits(.isButton)
    }
    private func badge(_ symbol: String, _ fg: Color, _ bg: Color) -> some View {
        Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundColor(fg).frame(width: 22, height: 22).background(Circle().fill(bg))
    }
}
