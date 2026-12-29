import SwiftUI
import Charts

/// Welche Karte die Statistik zuerst zeigen soll, z. B. nach einem Tipp in „Meine Werte“
@MainActor enum StatsStart { static var card: String? }

/// Wochen- und Monats-Statistik aus dem Verlauf der Uhr.
struct StatsView: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var days = 7
    @State private var fromHealth = false
    @StateObject private var reader = HealthReader()

    struct DayValue: Identifiable { let day: Date; let value: Double; var id: Date { day } }
    struct DayRange: Identifiable { let day: Date; let lo: Double; let avg: Double; let hi: Double; var id: Date { day } }
    struct SleepDay: Identifiable { let day: Date; let stage: SleepStage; let hours: Double; var id: String { "\(day)\(stage)" } }

    private var cal: Calendar { Calendar.current }
    private var from: Date { cal.date(byAdding: .day, value: -(days - 1), to: cal.startOfDay(for: Date()))! }

    /// Die fertigen Tage. Einmal gerechnet, denn die Seite zeichnet sich mit jedem Puls neu und der Verlauf hat oft Hunderttausende Werte.
    private struct Days {
        var steps: [DayValue] = [], heart: [DayRange] = [], sleep: [SleepDay] = [], resting: [DayValue] = [], spo2: [DayValue] = [], work: [DayValue] = []
    }
    @State private var data = Days()
    /// Angetippter Tag, gilt für alle Karten
    @State private var picked: Date?
    private var steps: [DayValue] { data.steps }
    private var heart: [DayRange] { data.heart }
    private var sleep: [SleepDay] { data.sleep }
    private var resting: [DayValue] { data.resting }
    private var spo2: [DayValue] { data.spo2 }
    private var work: [DayValue] { data.work }
    private func compute() { data = Days(steps: stepDays(), heart: heartDays(), sleep: sleepDays(), resting: restingDays(), spo2: spo2Days(), work: workDays()) }

    /// Trainingsminuten je Tag, ohne Pausen
    private func workDays() -> [DayValue] {
        var sum: [Date: Double] = [:]
        for x in WorkoutLog.all() where x.start >= from { sum[cal.startOfDay(for: x.start), default: 0] += x.seconds / 60 }
        return sum.map { DayValue(day: $0.key, value: $0.value) }.sorted { $0.day < $1.day }
    }

    private func stepDays() -> [DayValue] {
        if fromHealth { return reader.steps.map { DayValue(day: $0.day, value: $0.value) } }
        var sum: [Date: Double] = [:]
        for b in w.history.steps where b.t >= from {
            sum[cal.startOfDay(for: b.t), default: 0] += Double(b.steps)
        }
        return sum.map { DayValue(day: $0.key, value: $0.value) }.sorted { $0.day < $1.day }
    }
    private func heartDays() -> [DayRange] {
        if fromHealth { return reader.heart.map { DayRange(day: $0.day, lo: $0.lo, avg: $0.avg, hi: $0.hi) } }
        var groups: [Date: [Double]] = [:]
        for p in w.history.hr where p.t >= from {
            groups[cal.startOfDay(for: p.t), default: []].append(p.v)
        }
        var out: [DayRange] = []
        for (day, v) in groups where !v.isEmpty {
            let avg = v.reduce(0, +) / Double(v.count)
            out.append(DayRange(day: day, lo: v.min() ?? 0, avg: avg, hi: v.max() ?? 0))
        }
        return out.sorted { $0.day < $1.day }
    }
    /// Schlaf wird der Nacht zugeordnet, an deren Morgen er endet.
    private func sleepDays() -> [SleepDay] {
        if fromHealth { return stacked(reader.sleep.map { SleepDay(day: $0.day, stage: $0.stage, hours: $0.hours) }) }
        var out: [Date: [SleepStage: Double]] = [:]
        for s in w.history.sleep where s.night >= from {
            out[s.night, default: [:]][s.stage, default: 0] += s.end.timeIntervalSince(s.start) / 3600
        }
        return stacked(out.flatMap { d, m in m.map { SleepDay(day: d, stage: $0.key, hours: $0.value) } })
    }
    /// Jeder Balken stapelt gleich: Tief unten, darüber Leicht, REM und Wach
    private func stacked(_ days: [SleepDay]) -> [SleepDay] {
        let order = SleepStage.allCases
        return days.sorted { a, b in a.day != b.day ? a.day < b.day : order.firstIndex(of: a.stage)! < order.firstIndex(of: b.stage)! }
    }
    private func restingDays() -> [DayValue] {
        if fromHealth { return reader.resting.map { DayValue(day: $0.day, value: $0.value) } }
        var last: [Date: Double] = [:]
        for p in w.live.restingHR where p.t >= from { last[cal.startOfDay(for: p.t)] = p.v }
        return last.map { DayValue(day: $0.key, value: $0.value) }.sorted { $0.day < $1.day }
    }
    private func spo2Days() -> [DayValue] {
        if fromHealth { return reader.spo2.map { DayValue(day: $0.day, value: $0.value) } }
        var groups: [Date: [Double]] = [:]
        for p in w.history.spo2 where p.t >= from { groups[cal.startOfDay(for: p.t), default: []].append(p.v) }
        return groups.map { DayValue(day: $0.key, value: $0.value.reduce(0, +) / Double($0.value.count)) }.sorted { $0.day < $1.day }
    }
    private var sleepHoursPerNight: [Double] {
        var per: [Date: Double] = [:]
        for d in sleep where d.stage != .awake { per[d.day, default: 0] += d.hours }
        return Array(per.values)
    }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollViewReader { proxy in ScrollView {
                VStack(spacing: 14) {
                    PhotoSpace(.wohl)
                    PageHead {
                        HStack {
                            Text("Statistik").font(HUDFont.title).tracking(HUDFont.wide(3)).textCase(HUDFont.textCase).foregroundColor(Palette.text)
                            Spacer()
                            Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                        }
                    }
                    Segmented(options: [(false, "Uhr"), (true, "Apple Health")], selection: Binding(get: { fromHealth }, set: { fromHealth = $0; reload() }))
                    Segmented(options: [(7, "Woche"), (30, Pro.shared.isPro ? "Monat" : "Monat 🔒")], selection: Binding(get: { days }, set: { d in
                        if d == 7 || Pro.shared.isPro { days = d; reload() } else { Pro.shared.requirePro() }
                    }))
                    Text("Tippe in einem Diagramm auf einen Tag, dann steht oben sein genauer Wert.").font(HUDFont.body(14)).foregroundColor(Palette.dim).frame(maxWidth: .infinity, alignment: .leading)
                    if fromHealth {
                        HStack {
                            if reader.loading { ProgressView().tint(pal.accent) }
                            Text(reader.info).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                        }
                    }
                    card("Schritte", "figure.walk", Hue.steps, empty: steps.isEmpty, average: avgText(steps.map(\.value)), unit: "Schritte am Tag",
                         best: steps.map(\.value).max().map { ("Bester Tag", number($0)) }, day: { d in value(steps, d).map { (number($0), "Schritte") } }) {
                        Chart {
                            ForEach(steps) { d in
                                BarMark(x: .value("Tag", d.day, unit: .day), y: .value("Schritte", d.value), width: .ratio(0.62))
                                    .foregroundStyle(fill(Hue.steps)).cornerRadius(days > 7 ? 3 : 7).opacity(strength(d))
                            }
                            RuleMark(y: .value("Ziel", Double(StepGoal.value))).lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 5])).foregroundStyle(Palette.text.opacity(0.55))
                        }
                    }
                    card("Training", "figure.run", Hue.training, empty: work.isEmpty, average: workTotal, unit: work.count == 1 ? "an einem Tag" : "an \(work.count) Tagen",
                         best: work.map(\.value).max().map { ("Längster Tag", spanText($0 * 60)) }, day: { d in value(work, d).map { (spanText($0 * 60), "") } }) {
                        Chart(work) { d in
                            BarMark(x: .value("Tag", d.day, unit: .day), y: .value("Minuten", d.value), width: .ratio(0.62))
                                .foregroundStyle(fill(Hue.training)).cornerRadius(days > 7 ? 3 : 7)
                        }
                    }
                    if !fromHealth { SleepNights().id("Nacht") }
                    card("Schlaf", "moon.fill", Hue.sleep, empty: sleep.isEmpty, average: avgText(sleepHoursPerNight, digits: 1), unit: "Stunden pro Nacht",
                         best: sleepHoursPerNight.max().map { ("Längste Nacht", number($0, 1) + " h") }, day: slept) {
                        Chart(sleep) { d in
                            BarMark(x: .value("Nacht", d.day, unit: .day), y: .value("Stunden", d.hours), width: .ratio(0.62))
                                .foregroundStyle(by: .value("Phase", d.stage.label)).cornerRadius(days > 7 ? 1 : 3)
                        }
                        .chartForegroundStyleScale(["Tief": Hypnogram.color(.deep, pal), "Leicht": Hypnogram.color(.light, pal), "REM": Hypnogram.color(.rem, pal), "Wach": Hypnogram.color(.awake, pal)])
                    }
                    card("Puls", "heart.fill", Hue.pulse, empty: heart.isEmpty, average: avgText(heart.map(\.avg)), unit: "BPM im Schnitt",
                         best: heart.map(\.hi).max().map { ("Höchster", number($0)) },
                         day: beats) {
                        Chart(heart) { d in
                            RuleMark(x: .value("Tag", d.day, unit: .day), yStart: .value("Min", d.lo), yEnd: .value("Max", d.hi))
                                .foregroundStyle(fill(Hue.pulse)).lineStyle(StrokeStyle(lineWidth: days > 7 ? 5 : 11, lineCap: .round)).opacity(0.75)
                            PointMark(x: .value("Tag", d.day, unit: .day), y: .value("Ø", d.avg)).foregroundStyle(.white).symbolSize(days > 7 ? 14 : 34)
                        }
                    }
                    card("Ruhepuls", "bed.double.fill", Hue.pressure, empty: resting.isEmpty, average: avgText(resting.map(\.value)), unit: "BPM im Schnitt",
                         best: resting.map(\.value).min().map { ("Tiefster", number($0)) }, day: { d in value(resting, d).map { (number($0), "BPM") } }) { line(resting, Hue.pressure) }
                    card("SpO₂", "lungs.fill", Hue.oxygen, empty: spo2.isEmpty, average: avgText(spo2.map(\.value)), unit: "% im Schnitt",
                         best: spo2.map(\.value).min().map { ("Tiefster", number($0) + " %") }, day: { d in value(spo2, d).map { (number($0) + " %", "") } }) { line(spo2, Hue.oxygen) }
                    ForecastCard()
                    if fromHealth {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            StatTile(title: "Ø Distanz", value: String(format: "%.1f", locale: german, avg(reader.distanceKm)), unit: "km/Tag", fraction: avg(reader.distanceKm) / 8, symbol: "map.fill", color: Hue.distance)
                            StatTile(title: "Ø Aktiv-kcal", value: "\(Int(avg(reader.energy)))", unit: "kcal/Tag", fraction: avg(reader.energy) / 600, symbol: "flame.fill", color: Hue.calories)
                        }
                    }
                    Text(fromHealth ? "Apple Health fasst alle Quellen zusammen, z. B. Schritte vom iPhone und Werte der Uhr."
                                    : "Daten aus „Verlauf holen“. Je öfter du synchronisierst, desto vollständiger.").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                .padding(16)
                .frame(maxWidth: 480).frame(maxWidth: .infinity)
            }.onAppear { start(proxy) } }
        }
        .onAppear { compute() }
        .onChange(of: [w.history.hr.last?.t, w.history.steps.last?.t, w.history.sleep.last?.end, w.history.spo2.last?.t]) { _ in if !fromHealth { compute() } }
    }

    private func value(_ l: [DayValue], _ day: Date) -> Double? { l.first { cal.isDate($0.day, inSameDayAs: day) }?.value }
    private func slept(_ day: Date) -> (String, String)? {
        let l = sleep.filter { cal.isDate($0.day, inSameDayAs: day) && $0.stage != .awake }
        return l.isEmpty ? nil : (spanText(l.reduce(0) { $0 + $1.hours * 3600 }), "")
    }
    private func beats(_ day: Date) -> (String, String)? {
        guard let x = heart.first(where: { cal.isDate($0.day, inSameDayAs: day) }) else { return nil }
        return ("Ø " + number(x.avg), "\(number(x.lo)) bis \(number(x.hi)) BPM")
    }
    private var workTotal: String? { work.isEmpty ? nil : spanText(work.map(\.value).reduce(0, +) * 60) }

    private func start(_ proxy: ScrollViewProxy) {
        guard var card = StatsStart.card else { return }
        StatsStart.card = nil
        if card == "Schlaf", !w.history.sleep.isEmpty { card = "Nacht" }
        // Erst wenn die Seite hereingeschoben und aufgebaut ist
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { withAnimation { proxy.scrollTo(card, anchor: .top) } }
    }
    private func reload() {
        picked = nil
        compute()
        guard fromHealth else { return }
        Task { await loadHealth() }
    }
    private func loadHealth() async {
        let n = days
        await reader.load(days: n)
        // Inzwischen den Zeitraum gewechselt: Diese Werte passen nicht mehr, also noch einmal lesen
        if n == days { compute() } else { await loadHealth() }
    }
    private func avg(_ d: [HealthReader.Day]) -> Double { d.isEmpty ? 0 : d.map(\.value).reduce(0, +) / Double(d.count) }

    private func avgText(_ v: [Double], digits: Int = 0) -> String? { v.isEmpty ? nil : number(v.reduce(0, +) / Double(v.count), digits) }
    private func number(_ v: Double, _ digits: Int = 0) -> String { v.formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: "de_DE"))) }

    /// Tage mit erreichtem Schrittziel und heute leuchten voll, die anderen sind blasser
    private func strength(_ d: DayValue) -> Double { d.value >= Double(StepGoal.value) || cal.isDateInToday(d.day) ? 1 : 0.5 }

    private var axisFormat: Date.FormatStyle { days > 7 ? Date.FormatStyle(locale: german).day().month(.defaultDigits) : Date.FormatStyle(locale: german).weekday(.abbreviated) }

    /// Balkenfüllung: oben heller
    private func fill(_ c: Color) -> LinearGradient {
        let c = Hue.of(c, pal)
        return LinearGradient(colors: [Hue.light(c), c], startPoint: .top, endPoint: .bottom)
    }

    /// Weiche Linie mit Fläche darunter
    private func line(_ v: [DayValue], _ color: Color) -> some View {
        let c = Hue.of(color, pal), lo = v.map(\.value).min() ?? 0, hi = v.map(\.value).max() ?? 1, pad = max(1, (hi - lo) * 0.3)
        return Chart(v) { d in
            AreaMark(x: .value("Tag", d.day, unit: .day), yStart: .value("Boden", lo - pad), yEnd: .value("Wert", d.value))
                .foregroundStyle(LinearGradient(colors: [c.opacity(0.35), c.opacity(0)], startPoint: .top, endPoint: .bottom)).interpolationMethod(.monotone)
            LineMark(x: .value("Tag", d.day, unit: .day), y: .value("Wert", d.value))
                .foregroundStyle(c).lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round)).interpolationMethod(.monotone)
            PointMark(x: .value("Tag", d.day, unit: .day), y: .value("Wert", d.value)).foregroundStyle(c).symbolSize(days > 7 ? 12 : 36)
        }
        .chartYScale(domain: (lo - pad)...(hi + pad))
    }

    /// „Di., 23. Dez. · Schritte“
    private func under(_ d: Date, _ more: String?) -> String {
        let t = d.formatted(Date.FormatStyle(locale: german).weekday(.abbreviated).day().month(.abbreviated))
        guard let more else { return t + " · keine Daten" }
        return more.isEmpty ? t : t + " · " + more
    }

    /// Antippen wählt den Tag, noch einmal antippen hebt es wieder auf
    @ViewBuilder private func touch(_ p: ChartProxy, _ g: GeometryProxy) -> some View {
        let area = g[p.plotAreaFrame], wide = area.width / CGFloat(max(1, days))
        ZStack(alignment: .topLeading) {
            if let d = picked, let i = cal.dateComponents([.day], from: from, to: d).day {
                RoundedRectangle(cornerRadius: AppDesign.current.techy ? 0 : 8).fill(Palette.text.opacity(AppDesign.current.light ? 0.09 : 0.14))
                    .frame(width: wide, height: area.height).offset(x: area.minX + wide * CGFloat(i), y: area.minY)
            }
            Color.clear.contentShape(Rectangle()).onTapGesture { at in
                let i = min(days - 1, max(0, Int((at.x - area.minX) / wide)))
                guard let d = cal.date(byAdding: .day, value: i, to: from) else { return }
                picked = picked == d ? nil : d
            }
        }
        .accessibilityHidden(true)
    }

    private func card<C: View>(_ title: String, _ symbol: String, _ color: Color, empty: Bool, average: String?, unit: String, best: (String, String)?, day: (Date) -> (String, String)?,
                               @ViewBuilder chart: () -> C) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 9) {
                    IconChip(symbol: symbol, color: Hue.of(color, pal), size: 28)
                    Text(title).font(HUDFont.body(18, bold: true)).foregroundColor(Palette.text)
                }
                if let average {
                    HStack(alignment: .bottom) {
                        // Ein angetippter Tag steht an der Stelle des Schnitts, so springt nichts
                        let own = picked.flatMap { day($0) }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(picked == nil ? average : own?.0 ?? "–").font(HUDFont.display(30)).foregroundColor(Palette.text)
                            Text(picked.map { under($0, own?.1) } ?? unit).font(HUDFont.body(13)).foregroundColor(Palette.dim)
                        }
                        Spacer()
                        if let best {
                            VStack(alignment: .trailing, spacing: 0) {
                                Text(best.1).font(HUDFont.display(17)).foregroundColor(Palette.text)
                                Text(best.0).font(HUDFont.body(13)).foregroundColor(Palette.dim)
                            }
                        }
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                } else { Text("Noch keine Daten").font(HUDFont.body(15)).foregroundColor(Palette.dim) }
                // Ohne Werte kein Diagramm. Mit Werten steht der Zeitraum fest, sonst rät das Diagramm die Achse aus den Daten.
                if !empty {
                    chart()
                        .chartXScale(domain: from...cal.date(byAdding: .day, value: days, to: from)!)
                        .chartXAxis { AxisMarks(values: .stride(by: .day, count: days > 7 ? 5 : 1)) { _ in
                            AxisValueLabel(format: axisFormat, centered: days == 7) } }
                        .chartYAxis { AxisMarks { _ in AxisGridLine().foregroundStyle(Palette.dim.opacity(0.2)); AxisValueLabel() } }
                        .chartOverlay { p in GeometryReader { g in touch(p, g) } }
                        .frame(height: 170)
                }
            }
        }.id(title)
    }
}
