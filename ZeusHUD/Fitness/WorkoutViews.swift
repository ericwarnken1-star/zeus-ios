import SwiftUI
import CoreLocation

// Trainings-Liste und die Seite zu einem einzelnen Training. Gegenstücke: Android ui/WorkoutScreens.kt, Web js/ui-workout.js

/// Datum im festen deutschen Muster
private enum Stamp {
    private static var made: [String: DateFormatter] = [:]
    static func text(_ format: String, _ d: Date) -> String {
        if let f = made[format] { return f.string(from: d) }
        let f = DateFormatter()
        f.locale = german; f.dateFormat = format
        made[format] = f
        return f.string(from: d)
    }
}

private func km(_ m: Double, _ digits: Int = 2) -> String { (m / 1000).formatted(.number.precision(.fractionLength(digits)).locale(german)) }
private func whole(_ v: Double) -> String { Int(v.rounded()).formatted(.number.locale(german)) }
/// „45 min“ oder „1 h 20 min“
func spanText(_ secs: Double) -> String { let m = Int(secs / 60); return m < 60 ? "\(m) min" : "\(m / 60) h \(m % 60) min" }

extension Sport {
    /// Tempo aus Sekunden pro km, wie es zur Sportart passt: Wert und Einheit
    func tempo(_ p: Double?) -> (value: String, unit: String) {
        switch speed {
        case .pace: return (paceText(p), p == nil ? "" : "/km")
        case .pace100m: return (paceText(p.map { $0 / 10 }), p == nil ? "" : "/100 m")
        case .knots: return (p.map { String(format: "%.1f", locale: german, 3600 / $0 / 1.852) } ?? "--", "kn")
        case .kmh, .none: return (p.map { String(format: "%.1f", locale: german, 3600 / $0) } ?? "--", "km/h")
        }
    }
    /// Zeit pro Strecke statt Geschwindigkeit
    var paced: Bool { speed == .pace || speed == .pace100m }
}

extension LoggedWorkout {
    fileprivate var effort: WorkoutDetail.Effort { .init(secs: seconds, meters: meters ?? 0, hr: avgHR ?? 0) }

    /// Free zeigt die letzten 7 Tage, wie in der Statistik. Neueste zuerst.
    static func visible(_ l: [LoggedWorkout], pro: Bool) -> [LoggedWorkout] {
        let cut = pro ? Date.distantPast : Date().addingTimeInterval(-7 * 86_400)
        return l.filter { $0.start >= cut }.sorted { $0.start > $1.start }
    }
    /// „3 Trainings · 2 h 10 min · 14,2 km“
    static func total(_ l: [LoggedWorkout]) -> String {
        let m = l.reduce(0) { $0 + ($1.meters ?? 0) }
        let parts = [l.count == 1 ? "1 Training" : "\(l.count) Trainings", spanText(l.reduce(0) { $0 + $1.seconds }), m >= 100 ? km(m, 1) + " km" : nil]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: - Liste

private struct WorkoutRow: View {
    let w: LoggedWorkout
    let open: () -> Void
    @Environment(\.palette) private var pal
    var body: some View {
        let sp = Sports.by(w.kind), m = w.meters ?? 0
        Button(action: open) {
            HStack(spacing: 12) {
                IconChip(symbol: sp.symbol, color: Hue.of(sp.colors[1], pal), size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sp.name).font(HUDFont.body(18, bold: true)).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.7)
                    Text(Stamp.text("ccc dd.MM.", w.start) + " · " + (w.manual == true ? "von Hand" : Stamp.text("HH:mm", w.start))).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(m > 0 ? km(m) + " km" : spanText(w.seconds)).font(HUDFont.display(16)).foregroundColor(Palette.text)
                    Text(m > 0 ? spanText(w.seconds) : w.avgHR.map { "Ø \(Int($0.rounded())) BPM" } ?? "\(whole(w.kcal)) kcal").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                .lineLimit(1).fixedSize()
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim)
            }
            .frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine)
    }
}

private struct WorkoutCard: View {
    let list: [LoggedWorkout]
    let open: (LoggedWorkout) -> Void
    var body: some View {
        Panel {
            VStack(spacing: 6) {
                ForEach(list) { w in
                    if w.id != list.first?.id { Divider() }
                    WorkoutRow(w: w) { open(w) }
                }
            }
        }
    }
}

private struct OlderNote: View {
    let count: Int
    var body: some View {
        if count > 0 {
            Text("\(count == 1 ? "Ein älteres Training siehst" : "\(count) ältere Trainings siehst") du mit Pro (Free zeigt die letzten 7 Tage).").font(HUDFont.body(14)).foregroundColor(Palette.dim)
        }
    }
}

/// Im Reiter „Training“: diese Woche und die letzten fünf
struct RecentWorkouts: View {
    @ObservedObject private var pro = Pro.shared
    @Environment(\.palette) private var pal
    @State private var all: [LoggedWorkout] = []
    @State private var open: LoggedWorkout?
    @State private var list = false

    var body: some View {
        let show = LoggedWorkout.visible(all, pro: pro.isPro), monday = WeekStories.monday(Date()), week = all.filter { $0.start >= monday }
        VStack(alignment: .leading, spacing: 10) {
            if all.isEmpty { Text("Noch keine Trainings. Eigene Dateien (GPX, TCX) holst du unter Mehr › Import.").font(HUDFont.body(15)).foregroundColor(Palette.dim) }
            if !week.isEmpty { Text("Diese Woche: " + LoggedWorkout.total(week)).font(HUDFont.body(16)).foregroundColor(Palette.text).padding(.horizontal, 4) }
            if !show.isEmpty { WorkoutCard(list: Array(show.prefix(5))) { open = $0 } }
            OlderNote(count: all.count - show.count)
            if show.count > 5 { Button("Alle \(show.count) Trainings") { list = true }.buttonStyle(HUDButtonStyle()) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { all = WorkoutLog.all() }
        .onReceive(NotificationCenter.default.publisher(for: WorkoutLog.changed).receive(on: RunLoop.main)) { _ in all = WorkoutLog.all() }
        .sheet(item: $open) { WorkoutDetailView(workout: $0).environment(\.palette, pal) }
        .sheet(isPresented: $list) { WorkoutsView().environment(\.palette, pal) }
    }
}

/// Alle Trainings nach Monaten, auf Wunsch nur eine Sportart
struct WorkoutsView: View {
    @ObservedObject private var pro = Pro.shared
    @Environment(\.palette) private var pal
    @Environment(\.dismiss) private var dismiss
    @State private var all: [LoggedWorkout] = []
    @State private var open: LoggedWorkout?
    @State private var only = ""
    @State private var count = 40

    private struct Month: Identifiable { let id: String; let list: [LoggedWorkout] }
    private func months(_ l: [LoggedWorkout]) -> [Month] {
        var out: [Month] = []
        for (k, v) in Dictionary(grouping: l, by: { Stamp.text("yyyy-MM", $0.start) }) { out.append(Month(id: k, list: v.sorted { $0.start > $1.start })) }
        return out.sorted { $0.id > $1.id }
    }

    var body: some View {
        let list = LoggedWorkout.visible(all, pro: pro.isPro), sorts = kinds(list)
        let show = sorts.contains(only) ? list.filter { $0.kind == only } : list
        let sums = Dictionary(uniqueKeysWithValues: months(show).map { ($0.id, LoggedWorkout.total($0.list)) })
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Meine Trainings").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    if sorts.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Chip(text: "Alle", on: show.count == list.count) { only = ""; count = 40 }
                                ForEach(sorts, id: \.self) { k in Chip(text: Sports.by(k).name, on: only == k) { only = only == k ? "" : k; count = 40 } }
                            }
                            .padding(.horizontal, 16)
                        }
                        .padding(.horizontal, -16)
                    }
                    OlderNote(count: all.count - list.count)
                    if show.isEmpty { Text("Hier steht noch nichts.").font(HUDFont.body(15)).foregroundColor(Palette.dim) }
                    ForEach(months(Array(show.prefix(count)))) { m in
                        SectionTitle(text: Stamp.text("LLLL yyyy", m.list[0].start))
                        Text(sums[m.id] ?? "").font(HUDFont.body(15)).foregroundColor(Palette.dim).padding(.horizontal, 4)
                        WorkoutCard(list: m.list) { open = $0 }
                    }
                    if show.count > count { Button("Mehr anzeigen") { count += 60 }.buttonStyle(HUDButtonStyle()) }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .flashBar()
        .onAppear { all = WorkoutLog.all() }
        .onReceive(NotificationCenter.default.publisher(for: WorkoutLog.changed).receive(on: RunLoop.main)) { _ in all = WorkoutLog.all() }
        .sheet(item: $open) { WorkoutDetailView(workout: $0).environment(\.palette, pal) }
    }

    /// Sportarten, die häufigste zuerst
    private func kinds(_ l: [LoggedWorkout]) -> [String] {
        var n: [String: Int] = [:]
        for w in l { n[w.kind, default: 0] += 1 }
        return n.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
    }
}

// MARK: - Einzelnes Training

struct ValueTile: Identifiable {
    let name, value, unit: String
    var id: String { name }
    init(_ name: String, _ value: String, _ unit: String = "") { self.name = name; self.value = value; self.unit = unit }
}

/// Werte in Kacheln, bei großer Schrift nur zwei nebeneinander
struct ValueTiles: View {
    let tiles: [ValueTile]
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: TextScale.big ? 2 : 3), spacing: 10) {
            ForEach(tiles) { t in
                Panel {
                    VStack(alignment: .leading, spacing: 2) {
                        Label2(text: t.name).lineLimit(1).minimumScaleFactor(0.6)
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(t.value).font(HUDFont.display(18)).monospacedDigit().foregroundColor(Palette.text).minimumScaleFactor(0.6).lineLimit(1)
                            Text(t.unit).font(HUDFont.mono(10)).foregroundColor(Palette.dim).lineLimit(1).fixedSize()
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct WorkoutDetailView: View {
    let workout: LoggedWorkout
    @Environment(\.palette) private var pal
    @Environment(\.dismiss) private var dismiss
    @State private var x = WorkoutInsight()
    @State private var line: String?
    @State private var sharing = false

    private var sport: Sport { Sports.by(workout.kind) }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(sport.name).font(HUDFont.title).foregroundColor(Palette.text).lineLimit(2).minimumScaleFactor(0.7)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    HStack(spacing: 12) {
                        IconChip(symbol: sport.symbol, color: Hue.of(sport.colors[1], pal), size: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Stamp.text("EEEE, d. MMMM", workout.start)).font(HUDFont.body(20, bold: true)).foregroundColor(Palette.text)
                            Text("\(Stamp.text("HH:mm", workout.start)) bis \(Stamp.text("HH:mm", workout.end)) Uhr" + (workout.manual == true ? " · von Hand eingetragen" : "")).font(HUDFont.body(15)).foregroundColor(Palette.dim)
                        }
                    }
                    if x.route.count > 1 {
                        RouteMap(route: [], color: UIColor(pal.accent), guide: x.route.map(\.location), follow: false)
                            .frame(height: 280).clipShape(ChamferShape()).accessibilityLabel("Karte mit deiner Strecke")
                    }
                    if let line {
                        Panel {
                            HStack(spacing: 12) {
                                IconChip(symbol: "chart.line.uptrend.xyaxis", color: Hue.of(Hue.training, pal), size: 34)
                                Text(line).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text)
                            }
                        }
                    }
                    ValueTiles(tiles: tiles)
                    RecordsFrom(workout: workout)
                    SplitRows(route: x.route, meters: workout.meters ?? 0, sport: sport)
                    PulsePanel(workout: workout, hr: x.hr, zones: x.zones)
                    ShoeOfWorkout(workout: workout)
                    WorkoutFileButton(workout: workout, insight: x)
                    StravaOfWorkout(workout: workout)
                    if x.route.count > 10 { Button("Als Route teilen") { sharing = true }.buttonStyle(HUDButtonStyle()) }
                    AskButton(title: "Training löschen?", text: "Es verschwindet aus der Liste und aus der Statistik." + (workout.manual == true ? "" : " In Apple Health bleibt es stehen."), yes: "Löschen") {
                        if workout.manual == true { LateWorkout.remove(workout) } else {
                            WorkoutLog.remove(workout)
                            Cloud.shared.deleteWorkout(kind: workout.kind, start: workout.start)
                        }
                        dismiss()
                        Router.shared.flash("Training gelöscht")
                    } label: { Text("Training löschen") }
                        .buttonStyle(HUDButtonStyle())
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .task {
            let old = WorkoutLog.all().filter { $0.kind == workout.kind && $0.start < workout.start }.sorted { $0.start < $1.start }
            line = WorkoutDetail.compare(workout.effort, old.map(\.effort), pace: sport.speed == .pace)
            x = await WorkoutTraces.load(workout, watch: WatchManager.current?.history.hr ?? [])
        }
        .sheet(isPresented: $sharing) {
            ProGate("Routen teilen") { ShareRouteView(path: x.route.map(\.location), kind: workout.kind) }.environment(\.palette, pal)
        }
    }

    private var tiles: [ValueTile] {
        let m = workout.meters ?? 0, s = workout.seconds, climb = x.climb
        var out = [ValueTile("Zeit", durationText(Int(s)))]
        if m > 0 { out.append(ValueTile("Strecke", km(m), "km")) }
        if m > 500, s > 0 { let t = sport.tempo(s / m * 1000); out.append(ValueTile("Ø Tempo", t.value, t.unit)) }
        if let v = workout.avgHR, v > 0 { out.append(ValueTile("Ø Puls", whole(v), "BPM")) }
        if let v = workout.maxHR, v > 0 { out.append(ValueTile("Max. Puls", whole(v), "BPM")) }
        out.append(ValueTile("Kalorien", whole(workout.kcal), "kcal"))
        if climb >= 10 { out.append(ValueTile("Anstieg", whole(climb), "m")) }
        if let p = workout.paused, p >= 60 { out.append(ValueTile("Pausen", durationText(Int(p)))) }
        return out
    }
}

/// Zeit für jeden Kilometer, der schnellste ist hervorgehoben. Längere Balken sind schneller.
private struct SplitRows: View {
    let route: [TrackPoint]
    let meters: Double
    let sport: Sport
    @Environment(\.palette) private var pal

    var body: some View {
        if let sp = WorkoutDetail.splits(route, meters: meters), !sp.km.isEmpty {
            let r = WorkoutDetail.rows(sp.km), wide = r.rows.contains { $0.to > $0.from }, fast = r.rows.map(\.s).min() ?? 1
            Panel {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Label2(text: wide ? "Tempo unterwegs" : "Kilometerzeiten")
                        Spacer()
                        Text(sport.speed == .pace ? "min pro km" : sport.tempo(300).unit).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                    }
                    ForEach(r.rows.indices, id: \.self) { i in
                        row(r.rows[i].from == r.rows[i].to ? "km \(r.rows[i].from)" : "km \(r.rows[i].from)–\(r.rows[i].to)", r.rows[i].s, fast, wide, good: i == r.best)
                    }
                    if let e = sp.rest { row("+ \(Int((e.m / 10).rounded()) * 10) m", e.s / e.m * 1000, fast, wide, rest: true) }
                    if r.best >= 0 {
                        let b = r.rows[r.best]
                        Text("Am schnellsten warst du " + (b.from == b.to ? "auf Kilometer \(b.from)." : "zwischen Kilometer \(b.from) und \(b.to).")).font(HUDFont.body(15)).foregroundColor(Palette.dim)
                    }
                }
            }
        }
    }

    private func row(_ name: String, _ s: Double, _ fast: Double, _ wide: Bool, good: Bool = false, rest: Bool = false) -> some View {
        HStack(spacing: 10) {
            Text(name).font(HUDFont.body(16)).foregroundColor(Palette.dim).lineLimit(1).minimumScaleFactor(0.8).frame(width: (wide ? 84 : 64) * TextScale.f, alignment: .leading)
            GeometryReader { g in
                RoundedRectangle(cornerRadius: AppDesign.current.techy ? 0 : 6).fill(good ? Palette.green : pal.accent.opacity(rest ? 0.25 : 0.5))
                    .frame(width: g.size.width * min(1, max(0.08, fast / s)))
            }
            .frame(height: 12)
            Text(sport.tempo(s).value).font(HUDFont.display(15)).monospacedDigit().foregroundColor(good ? Palette.green : rest ? Palette.dim : Palette.text)
                .lineLimit(1).frame(minWidth: 46 * TextScale.f, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Pulskurve in den Farben der Pulszonen, Lücken bleiben leer. Darunter die Zeit in jeder Zone.
private struct PulsePanel: View {
    let workout: LoggedWorkout
    let hr: [Sample]
    let zones: [Double]
    @Environment(\.palette) private var pal
    @State private var about = false

    var body: some View {
        let v = WorkoutDetail.curve(hr.map { (t: Int64($0.t.timeIntervalSince1970 * 1000), v: $0.v) }, start: Int64(workout.start.timeIntervalSince1970 * 1000), end: Int64(workout.end.timeIntervalSince1970 * 1000), n: 90)
        let has = v.compactMap { $0 }
        if has.count > 1 {
            let avg = Int((workout.avgHR ?? has.reduce(0, +) / Double(has.count)).rounded()), top = Int((workout.maxHR ?? has.max() ?? 0).rounded())
            let age = UserDefaults.standard.object(forKey: "zeus.age") as? Int ?? 30, mins = workout.end.timeIntervalSince(workout.start) / 60
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label2(text: "Puls")
                        Spacer()
                        Text("Ø \(avg) · Max \(top) BPM").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                    }
                    curve(v, age).frame(height: 120).accessibilityElement().accessibilityLabel("Pulskurve, im Schnitt \(avg), höchstens \(top)")
                    HStack {
                        Text("0 min")
                        Spacer()
                        Text("\(Int((mins / 2).rounded())) min")
                        Spacer()
                        Text("\(Int(mins.rounded())) min")
                    }
                    .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                    if zones.reduce(0, +) > 0 { ZoneBars(seconds: zones) }
                    HStack {
                        Text("Zonen aus deinem Maximalpuls von etwa \(220 - age)").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                        Spacer()
                        Button("Ändern") { about = true }.font(HUDFont.body(15, bold: true)).foregroundColor(pal.accent).frame(minHeight: 44)
                    }
                }
            }
            .sheet(isPresented: $about) { BodyView().environment(\.palette, pal) }
        }
    }

    private func curve(_ v: [Double?], _ age: Int) -> some View {
        Canvas { ctx, size in
            let has = v.compactMap { $0 }, lo = (has.min() ?? 0) - 6, hi = (has.max() ?? 1) + 6
            var pts: [(i: Int, at: CGPoint, z: Int)] = []
            for (i, x) in v.enumerated() {
                guard let x else { continue }
                let up = CGFloat((x - lo) / (hi - lo))
                pts.append((i, CGPoint(x: size.width * (CGFloat(i) + 0.5) / CGFloat(v.count), y: 3 + (size.height - 6) * (1 - up)), PulseMath.zone(Int(x), age: age)))
            }
            guard let first = pts.first, let last = pts.last else { return }
            var area = Path()
            area.move(to: CGPoint(x: first.at.x, y: size.height))
            for p in pts { area.addLine(to: p.at) }
            area.addLine(to: CGPoint(x: last.at.x, y: size.height)); area.closeSubpath()
            ctx.fill(area, with: .color(Palette.fill))
            for (a, b) in zip(pts, pts.dropFirst()) where b.i - a.i <= 3 {
                var l = Path()
                l.move(to: a.at); l.addLine(to: b.at)
                ctx.stroke(l, with: .color(WorkoutView.zoneColors[b.z] ?? Palette.dim), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
        }
    }
}

/// Zeit in den Pulszonen, die höchste oben
struct ZoneBars: View {
    /// Sekunden in Zone 1 bis 5
    let seconds: [Double]
    var body: some View {
        let total = max(1, seconds.reduce(0, +))
        VStack(spacing: 6) {
            ForEach([5, 4, 3, 2, 1], id: \.self) { z in
                let s = z <= seconds.count ? seconds[z - 1] : 0, c = WorkoutView.zoneColors[z] ?? Palette.dim
                HStack(spacing: 8) {
                    Text("Z\(z)").font(HUDFont.mono(11)).foregroundColor(c).frame(width: 26 * TextScale.f, alignment: .leading)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: AppDesign.current.techy ? 0 : 4).fill(Palette.fill)
                            RoundedRectangle(cornerRadius: AppDesign.current.techy ? 0 : 4).fill(c).frame(width: g.size.width * s / total)
                        }
                    }
                    .frame(height: 8)
                    Text(durationText(Int(s))).font(HUDFont.mono(11)).foregroundColor(Palette.dim).frame(width: 60 * TextScale.f, alignment: .trailing)
                }
                .accessibilityElement(children: .ignore).accessibilityLabel("Zone \(z), \(WorkoutSession.zoneNames[z] ?? ""): \(spanText(s))")
            }
        }
    }
}

/// Nach dem Speichern: ein Knopf, der das Training gleich zeigt
struct SavedWorkoutButton: View {
    let id: String?
    @Environment(\.palette) private var pal
    @State private var open: LoggedWorkout?
    var body: some View {
        if let id {
            Button { open = WorkoutLog.all().first { $0.id == id } } label: { Label("Training ansehen", systemImage: "chart.bar.fill") }
                .buttonStyle(HUDButtonStyle())
                .sheet(item: $open) { WorkoutDetailView(workout: $0).environment(\.palette, pal) }
        }
    }
}

// MARK: - Leiste beim Training

/// Start, Pause und Beenden stehen beim Training immer unten, auch wenn man blättert.
struct TrainDock: View {
    let running: Bool
    let paused: Bool
    /// „3,20 km in 18:05“
    let soFar: String
    let start: () -> Void
    let pause: () -> Void
    let finish: () -> Void
    let discard: () -> Void
    @State private var ending = false

    var body: some View {
        HStack(spacing: 10) {
            if running {
                Button { Haptic.firm(); pause() } label: { Label(paused ? "Weiter" : "Pause", systemImage: paused ? "play.fill" : "pause.fill") }.buttonStyle(HUDButtonStyle(filled: true))
                Button { ending = true } label: { Label("Beenden", systemImage: "stop.fill") }.buttonStyle(HUDButtonStyle())
            } else {
                Button { Haptic.firm(); start() } label: { Label("Start", systemImage: "play.fill") }.buttonStyle(HUDButtonStyle(filled: true))
            }
        }
        .padding(8)
        .background(GlassBackground(shape: ChamferShape(cut: 17), veil: 0.6).shadow(color: .black.opacity(0.25), radius: 12, y: 4))
        .frame(maxWidth: 480).padding(.horizontal, 16).padding(.bottom, 6).frame(maxWidth: .infinity)
        // Beenden fragt kurz nach, weil der Knopf beim Laufen leicht zu treffen ist
        .alert("Training beenden?", isPresented: $ending) {
            Button("Beenden und speichern") { Haptic.success(); finish() }
            Button("Verwerfen, nichts speichern", role: .destructive, action: discard)
            Button("Weiter trainieren", role: .cancel) {}
        } message: { Text(soFar) }
    }
}
