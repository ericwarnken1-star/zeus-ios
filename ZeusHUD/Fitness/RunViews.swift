import SwiftUI
import UIKit

// Schuhe (Kilometer je Paar), Zeitprognose für Läufe und der Knopf „Als Datei teilen“. Gegenstücke: Android ui/RunCards.kt, Web js/ui-lauf.js

private func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded()) }
private func number(_ v: Double, _ digits: Int = 0) -> String { v.formatted(.number.precision(.fractionLength(digits)).locale(german)) }
private func date(_ t: Int64, _ format: String) -> String {
    let f = DateFormatter()
    f.locale = german; f.dateFormat = format
    return f.string(from: Date(timeIntervalSince1970: Double(t) / 1000))
}
private let shoeSymbol = UIImage(systemName: "shoeprints.fill") == nil ? "figure.walk" : "shoeprints.fill"

/// Eigene Schuhe, nur auf dem iPhone. Die Kilometer kommen aus den Trainings und werden nirgends mitgezählt.
final class ShoeRack: ObservableObject {
    static let shared = ShoeRack()
    @Published private(set) var state = Storage.load("shoes.json", as: ShoeState.self) ?? ShoeState()

    func set(_ s: ShoeState) { state = s; Storage.save(s, "shoes.json") }
    func put(_ x: Shoe) {
        var s = state
        if let i = s.shoes.firstIndex(where: { $0.id == x.id }) { s.shoes[i] = x } else { s.shoes.append(x) }
        set(s)
    }
    /// Ab jetzt dieses Paar
    func use(_ x: Shoe) {
        var n = x
        n.gone = nil; n.uses = Array((x.uses + [ms(Date())]).suffix(60))
        put(n)
    }
    func remove(_ x: Shoe) { set(ShoeState(shoes: state.shoes.filter { $0.id != x.id }, worn: state.worn.filter { $0.value != x.id })) }
    /// Bei einem Training andere Schuhe, leer = keine von den eingetragenen
    func wear(_ w: LoggedWorkout, _ id: String) { var s = state; s.worn[Shoes.key(ms(w.start))] = id; set(s) }

    /// Paare, die gerade dran sind: beim Laufen, beim Gehen
    var current: [Shoe] {
        let t = ms(Date()), run = Shoes.at(state.shoes, "run", t), walk = Shoes.at(state.shoes, "walk", t)
        return [run, walk == run ? nil : walk].compactMap { $0 }
    }
    static func onFoot(_ l: [LoggedWorkout]) -> [Shoes.Walk] {
        l.compactMap { w in
            guard let m = w.meters, m > 0, Shoes.kind(w.kind) != nil else { return nil }
            return Shoes.Walk(sport: w.kind, start: ms(w.start), meters: m)
        }
    }
}

private func shoeColor(_ km: Double, _ x: Shoe) -> Color { [Palette.green, Palette.amber, Palette.red][Shoes.level(km, x.limit)] }

private struct ShoeBar: View {
    let km: Double
    let shoe: Shoe
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.fill)
                Capsule().fill(shoeColor(km, shoe)).frame(width: g.size.width * CGFloat(min(1, max(0, km / shoe.limit))))
            }
        }
        .frame(height: 6).accessibilityHidden(true)
    }
}

/// Im Reiter „Training“: eine Zeile, erst wenn es ein Training zu Fuß gibt
struct ShoeLine: View {
    @ObservedObject private var rack = ShoeRack.shared
    @Environment(\.palette) private var pal
    @State private var walks: [Shoes.Walk] = []
    @State private var open = false

    var body: some View {
        Group {
            if rack.state.shoes.isEmpty {
                if !walks.isEmpty { AskCard(symbol: shoeSymbol, color: Hue.distance, text: "Kilometer je Schuhpaar zählen") { open = true } }
            } else if rack.current.isEmpty {
                AskCard(symbol: shoeSymbol, color: Hue.distance, text: "Schuhe") { open = true }
            } else { card }
        }
        .onAppear { walks = ShoeRack.onFoot(WorkoutLog.all()) }
        .onReceive(NotificationCenter.default.publisher(for: WorkoutLog.changed).receive(on: RunLoop.main)) { _ in walks = ShoeRack.onFoot(WorkoutLog.all()) }
        .sheet(isPresented: $open) { ShoesView().environment(\.palette, pal) }
    }

    private var card: some View {
        let km = Shoes.km(rack.state, walks)
        return Button { open = true } label: {
            VStack(spacing: 14) {
                ForEach(rack.current) { x in
                    let k = km[x.id] ?? x.start
                    HStack(spacing: 12) {
                        IconChip(symbol: shoeSymbol, color: Hue.of(Hue.distance, pal), size: 38)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(x.name).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text).lineLimit(2).minimumScaleFactor(0.8)
                            Text(Shoes.note(k, x.limit)).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                            ShoeBar(km: k, shoe: x)
                        }
                        .multilineTextAlignment(.leading)
                        Text(number(k) + " km").font(HUDFont.display(16)).foregroundColor(Palette.text).lineLimit(1).fixedSize()
                    }
                }
            }
            .padding(14).modifier(TileSurface())
        }
        .buttonStyle(SoftPress()).accessibilityElement(children: .combine)
    }
}

/// Alle Paare mit ihren Kilometern
struct ShoesView: View {
    @ObservedObject private var rack = ShoeRack.shared
    @Environment(\.palette) private var pal
    @Environment(\.dismiss) private var dismiss
    @State private var walks: [Shoes.Walk] = []
    @State private var edit: Shoe?
    @State private var fresh = false

    var body: some View {
        let km = Shoes.km(rack.state, walks), now = rack.current.map(\.id)
        let on = rack.state.shoes.filter { $0.gone == nil }, off = rack.state.shoes.filter { $0.gone != nil }.sorted { ($0.gone ?? 0) > ($1.gone ?? 0) }
        let worn = on.filter { now.contains($0.id) }, rest = on.filter { !now.contains($0.id) }
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Schuhe").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    if on.isEmpty { hint("Trag ein, welche Schuhe du anhast. DigiFit zählt dann die Kilometer deiner Trainings mit und sagt dir, wann es Zeit für neue ist.") }
                    ForEach(worn) { x in card(x, km[x.id] ?? x.start, now: true) }
                    ForEach(rest) { x in card(x, km[x.id] ?? x.start, now: false) }
                    Button("Schuhe hinzufügen") { fresh = true }.buttonStyle(HUDButtonStyle(filled: on.isEmpty))
                    if on.count > 1 { hint("Hattest du bei einem Training andere Schuhe an, änderst du das im Training selbst.") }
                    if !off.isEmpty {
                        SectionTitle(text: "Weggelegt")
                        ForEach(off) { x in card(x, km[x.id] ?? x.start, now: false) }
                    }
                    hint("Viele Laufschuhe halten etwa 500 bis 800 km. Danach dämpfen sie schlechter. Die Grenze stellst du bei jedem Paar selbst ein.")
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .flashBar()
        .onAppear { walks = ShoeRack.onFoot(WorkoutLog.all()) }
        .sheet(item: $edit) { ShoeEditor(old: $0).environment(\.palette, pal) }
        .sheet(isPresented: $fresh) { ShoeEditor(old: nil).environment(\.palette, pal) }
    }

    private func hint(_ t: String) -> some View { Text(t).font(HUDFont.body(15)).foregroundColor(Palette.dim).padding(.horizontal, 4) }

    private func under(_ x: Shoe, _ now: Bool) -> String {
        if let g = x.gone { return "Weggelegt am " + date(g, "dd.MM.yyyy") }
        return (x.kind == "run" ? "Zum Laufen" : x.kind == "walk" ? "Zum Gehen" : "Zum Laufen und Gehen") + (now ? " · gerade dran" : "")
    }

    private func card(_ x: Shoe, _ km: Double, now: Bool) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 9) {
                Button { edit = x } label: {
                    HStack(spacing: 12) {
                        IconChip(symbol: shoeSymbol, color: x.gone == nil ? Hue.of(Hue.distance, pal) : Palette.dim, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(x.name).font(HUDFont.body(18, bold: true)).foregroundColor(Palette.text).lineLimit(2).minimumScaleFactor(0.8)
                            Text(under(x, now)).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(number(km) + " km").font(HUDFont.display(16)).foregroundColor(Palette.text)
                            Text("von " + number(x.limit)).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                        }
                        .lineLimit(1).fixedSize()
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim)
                    }
                    .frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityHint("Schuhe ändern")
                if x.gone == nil {
                    ShoeBar(km: km, shoe: x)
                    HStack {
                        Text(Shoes.note(km, x.limit)).font(HUDFont.body(14)).foregroundColor(Shoes.level(km, x.limit) > 0 ? shoeColor(km, x) : Palette.dim)
                        Spacer()
                        if !now {
                            Button("Ab jetzt tragen") { rack.use(x); Router.shared.flash("Ab jetzt zählt \(x.name).") }.font(HUDFont.body(15, bold: true)).foregroundColor(pal.accent).lineLimit(1).fixedSize()
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }
                    }
                }
            }
        }
    }
}

/// Paar anlegen oder ändern
struct ShoeEditor: View {
    let old: Shoe?
    @ObservedObject private var rack = ShoeRack.shared
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var kind: String
    @State private var start: Double
    @State private var limit: Double

    init(old: Shoe?) {
        self.old = old
        _name = State(initialValue: old?.name ?? "")
        _kind = State(initialValue: old?.kind ?? (Shoes.at(ShoeRack.shared.state.shoes, "run", ms(Date())) == nil ? "run" : "walk"))
        _start = State(initialValue: old?.start ?? 0)
        _limit = State(initialValue: old?.limit ?? Shoes.limit)
    }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HStack {
                        Text(old == nil ? "Neue Schuhe" : "Schuhe ändern").font(HUDFont.title).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer()
                        Button("Abbrechen") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 120)
                    }
                    TextField("Name, z. B. Pegasus 40", text: $name).textFieldStyle(HUDFieldStyle())
                    Segmented(options: Shoes.kinds, selection: $kind)
                    Stepper(value: $start, in: 0...3000, step: 10) { row("Schon gelaufen", start) }
                    Stepper(value: $limit, in: Shoes.limits, step: 50) { row("Neue Schuhe ab", limit) }
                    Button("Speichern") { save() }.buttonStyle(HUDButtonStyle(filled: true))
                    if let old {
                        HStack(spacing: 10) {
                            Button(old.gone == nil ? "Weglegen" : "Wieder tragen") { away(old) }.buttonStyle(HUDButtonStyle())
                            Button("Löschen") { remove(old) }.buttonStyle(HUDButtonStyle())
                        }
                    }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
    }

    private func row(_ title: String, _ km: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(HUDFont.body(15)).foregroundColor(Palette.dim)
            Text(number(km) + " km").font(HUDFont.body(18, bold: true)).foregroundColor(Palette.text)
        }
    }

    private func save() {
        let today = ms(Calendar.current.startOfDay(for: Date())), t = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        var x = old ?? Shoe(id: UUID().uuidString, name: "", kind: kind, start: 0, limit: Shoes.limit, uses: [today], gone: nil)
        x.name = t.isEmpty ? (kind == "walk" ? "Schuhe" : "Laufschuhe") : t
        x.kind = kind; x.start = start; x.limit = limit
        rack.put(x)
        dismiss()
        if old == nil { Router.shared.flash("Gespeichert. Kilometer ab heute zählen mit.") }
    }
    private func away(_ x: Shoe) {
        dismiss()
        guard x.gone == nil else { rack.use(x); Router.shared.flash("Ab jetzt zählt \(x.name)."); return }
        var n = x
        n.gone = ms(Date())
        rack.put(n)
        Router.shared.flash("\(x.name) weggelegt") { ShoeRack.shared.put(x) }
    }
    private func remove(_ x: Shoe) {
        let all = rack.state
        dismiss()
        rack.remove(x)
        Router.shared.flash("\(x.name) gelöscht") { ShoeRack.shared.set(all) }
    }
}

/// Auf der Seite eines Trainings: welche Schuhe dabei waren
struct ShoeOfWorkout: View {
    let workout: LoggedWorkout
    @ObservedObject private var rack = ShoeRack.shared
    @Environment(\.palette) private var pal

    var body: some View {
        if !rack.state.shoes.isEmpty, (workout.meters ?? 0) > 0, Shoes.kind(workout.kind) != nil {
            let start = ms(workout.start), x = Shoes.of(rack.state, workout.kind, start)
            let choice = rack.state.shoes.filter { $0.gone == nil || $0.id == x?.id || ($0.gone ?? 0) > start }
            Panel {
                HStack(spacing: 12) {
                    IconChip(symbol: shoeSymbol, color: Hue.of(Hue.distance, pal), size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Schuhe").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                        Text(x?.name ?? "Nicht gezählt").font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text).lineLimit(2).minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 4)
                    Menu {
                        ForEach(choice) { y in
                            Button { rack.wear(workout, y.id) } label: { if y.id == x?.id { Label(y.name, systemImage: "checkmark") } else { Text(y.name) } }
                        }
                        Button("Andere Schuhe") { rack.wear(workout, "") }
                    } label: { Text("Ändern").font(HUDFont.body(16, bold: true)).foregroundColor(pal.accent).lineLimit(1).fixedSize().frame(minHeight: 44).contentShape(Rectangle()) }
                }
            }
        }
    }
}

/// Datei für Strava und andere: GPX mit Strecke und Puls, ohne GPS TCX mit Puls
@MainActor struct WorkoutFileButton: View {
    let workout: LoggedWorkout
    let insight: WorkoutInsight
    @State private var file: SharedFile?
    private struct SharedFile: Identifiable { let url: URL; var id: String { url.path } }

    var body: some View {
        let beats = insight.hr.filter { $0.v > 0 }
        if let kind = RunFile.kind(points: insight.route.count, beats: beats.count) {
            VStack(alignment: .leading, spacing: 8) {
                Button("Als Datei teilen") { file = write(kind, beats).map { SharedFile(url: $0) } }.buttonStyle(HUDButtonStyle())
                Text(kind == "gpx" ? "Die Datei kannst du bei Strava, Komoot oder Garmin hochladen. Darin steht deine genaue Strecke mit Start und Ziel."
                                   : "Die Datei mit Zeit und Puls kannst du bei Strava oder Garmin hochladen.")
                    .font(HUDFont.body(14)).foregroundColor(Palette.dim).padding(.horizontal, 4)
            }
            .sheet(item: $file) { ShareSheet(items: [$0.url]) }
        }
    }

    private func write(_ kind: String, _ beats: [Sample]) -> URL? {
        let hr = beats.map { RunFile.Beat(t: ms($0.t), v: $0.v) }, start = ms(workout.start)
        let text = kind == "gpx" ? RunFile.gpx(name: Sports.by(workout.kind).name, sport: workout.kind, route: insight.route, hr: hr)
            : RunFile.tcx(sport: workout.kind, start: start, secs: workout.seconds, meters: workout.meters ?? 0, kcal: workout.kcal, hr: hr)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("DigiFit-" + date(start, "yyyy-MM-dd-HHmm") + "." + kind)
        do { try Data(text.utf8).write(to: url, options: .atomic); return url } catch {
            Router.shared.flash("Die Datei konnte nicht erstellt werden.")
            return nil
        }
    }
}

/// In der Statistik: welche Zeit gerade drin ist. Erst wenn es Läufe gibt.
struct ForecastCard: View {
    @ObservedObject private var pro = Pro.shared
    @Environment(\.palette) private var pal
    @State private var runs: [RunForecast.Effort] = []

    var body: some View {
        let day: Int64 = 86_400_000, end = ms(Date()), from = end - Int64(pro.isPro ? RunForecast.days : 7) * day
        let now = RunForecast.of(runs, from: from, to: end)
        let trend = pro.isPro ? RunForecast.trend(now, RunForecast.of(runs, from: from - Int64(RunForecast.days) * day, to: from)) : nil
        VStack(spacing: 0) {   // keine Group: Ohne Inhalt bekäme sie kein onAppear, und die Läufe würden nie geladen
            if !runs.isEmpty {
                Panel {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 9) {
                            IconChip(symbol: "stopwatch.fill", color: Hue.of(Hue.training, pal), size: 28)
                            Text("Zeitprognose").font(HUDFont.body(18, bold: true)).foregroundColor(Palette.text)
                        }
                        if now.isEmpty { note("Lauf mindestens 3 km am Stück. Dann steht hier, welche Zeit du auf 5 km, 10 km und mehr schaffen kannst.", 15) }
                        ForEach(now) { p in
                            if p.id != now.first?.id { Divider() }
                            row(p)
                        }
                        if let trend { Text(trend).font(HUDFont.body(15)).foregroundColor(Palette.text) }
                        if !now.isEmpty {
                            note("Hochgerechnet aus deinem besten Lauf (Formel von Riegel). Bist du im Training gemütlich unterwegs, geht im Wettkampf meist mehr."
                                 + (now.contains { $0.goal == RunForecast.marathon } ? " Den Marathon laufen viele langsamer als berechnet, wenn lange Läufe im Training fehlen." : ""), 14)
                        }
                        if !pro.isPro { note("Free rechnet mit den Läufen der letzten 7 Tage, Pro mit den letzten 90 Tagen.", 14) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .onAppear(perform: load)
        .onReceive(NotificationCenter.default.publisher(for: WorkoutLog.changed).receive(on: RunLoop.main)) { _ in load() }
    }

    private func load() {
        runs = WorkoutLog.all().compactMap { w in
            guard let m = w.meters, m > 0, Shoes.kind(w.kind) == "run" else { return nil }
            return RunForecast.Effort(start: ms(w.start), secs: w.seconds, meters: m)
        }
    }
    private func note(_ t: String, _ size: CGFloat) -> some View { Text(t).font(HUDFont.body(size)).foregroundColor(Palette.dim) }

    private func row(_ p: RunForecast.Goal) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(p.label).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.7)
                Text("aus \(number(p.run.meters / 1000, 1)) km am " + date(p.run.start, "d.M.")).font(HUDFont.body(14)).foregroundColor(Palette.dim)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text(RunForecast.text(p.secs)).font(HUDFont.display(18)).foregroundColor(Palette.text)
                Text(RunForecast.pace(p.pace) + " pro km").font(HUDFont.body(14)).foregroundColor(Palette.dim)
            }
            .lineLimit(1).fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}
