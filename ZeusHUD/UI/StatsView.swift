import SwiftUI
import Charts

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

    private var steps: [DayValue] {
        if fromHealth { return reader.steps.map { DayValue(day: $0.day, value: $0.value) } }
        var sum: [Date: Double] = [:]
        for b in w.history.steps where b.t >= from {
            sum[cal.startOfDay(for: b.t), default: 0] += Double(b.steps)
        }
        return sum.map { DayValue(day: $0.key, value: $0.value) }.sorted { $0.day < $1.day }
    }
    private var heart: [DayRange] {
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
    private var sleep: [SleepDay] {
        if fromHealth { return reader.sleep.map { SleepDay(day: $0.day, stage: $0.stage, hours: $0.hours) } }
        var out: [Date: [SleepStage: Double]] = [:]
        for s in w.history.sleep where s.end >= from {
            out[cal.startOfDay(for: s.end), default: [:]][s.stage, default: 0] += s.end.timeIntervalSince(s.start) / 3600
        }
        return out.flatMap { d, m in m.map { SleepDay(day: d, stage: $0.key, hours: $0.value) } }.sorted { $0.day < $1.day }
    }
    private var resting: [DayValue] {
        if fromHealth { return reader.resting.map { DayValue(day: $0.day, value: $0.value) } }
        var last: [Date: Double] = [:]
        for p in w.live.restingHR where p.t >= from { last[cal.startOfDay(for: p.t)] = p.v }
        return last.map { DayValue(day: $0.key, value: $0.value) }.sorted { $0.day < $1.day }
    }
    private var spo2: [DayValue] {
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
            ScrollView {
                VStack(spacing: 14) {
                    HStack {
                        Text("Statistik").font(HUDFont.title).tracking(HUDFont.wide(3)).textCase(HUDFont.textCase).foregroundColor(Palette.text)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    HStack(spacing: 10) {
                        Button("Uhr") { fromHealth = false }.buttonStyle(HUDButtonStyle(active: !fromHealth))
                        Button("Apple Health") { fromHealth = true; reload() }.buttonStyle(HUDButtonStyle(active: fromHealth))
                    }
                    HStack(spacing: 10) {
                        Button("Woche") { days = 7; reload() }.buttonStyle(HUDButtonStyle(active: days == 7))
                        Button(Pro.shared.isPro ? "Monat" : "Monat 🔒") { if Pro.shared.isPro { days = 30; reload() } else { Pro.shared.requirePro() } }.buttonStyle(HUDButtonStyle(active: days == 30))
                    }
                    if fromHealth {
                        HStack {
                            if reader.loading { ProgressView().tint(pal.accent) }
                            Text(reader.info).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                        }
                    }
                    card("Schritte", empty: steps.isEmpty, summary: avgText(steps.map(\.value), unit: "Schritte/Tag")) {
                        Chart(steps) { BarMark(x: .value("Tag", $0.day, unit: .day), y: .value("Schritte", $0.value)).foregroundStyle(pal.accent) }
                    }
                    card("Schlaf", empty: sleep.isEmpty, summary: avgText(sleepHoursPerNight, unit: "h/Nacht", digits: 1)) {
                        Chart(sleep) {
                            BarMark(x: .value("Nacht", $0.day, unit: .day), y: .value("Stunden", $0.hours))
                                .foregroundStyle(by: .value("Phase", $0.stage.label))
                        }
                        .chartForegroundStyleScale(["Tief": Color(hex: 0x5b3cff), "Leicht": pal.accent, "REM": Color(hex: 0xff2bd6), "Wach": Palette.amber])
                    }
                    card("Puls (Min · Ø · Max)", empty: heart.isEmpty, summary: avgText(heart.map(\.avg), unit: "BPM Ø")) {
                        Chart(heart) {
                            RuleMark(x: .value("Tag", $0.day, unit: .day), yStart: .value("Min", $0.lo), yEnd: .value("Max", $0.hi))
                                .foregroundStyle(pal.accent.opacity(0.5)).lineStyle(StrokeStyle(lineWidth: 6, lineCap: .round))
                            PointMark(x: .value("Tag", $0.day, unit: .day), y: .value("Ø", $0.avg)).foregroundStyle(pal.hot)
                        }
                    }
                    card("Ruhepuls", empty: resting.isEmpty, summary: avgText(resting.map(\.value), unit: "BPM Ø")) {
                        Chart(resting) {
                            LineMark(x: .value("Tag", $0.day, unit: .day), y: .value("BPM", $0.value)).foregroundStyle(pal.accent)
                            PointMark(x: .value("Tag", $0.day, unit: .day), y: .value("BPM", $0.value)).foregroundStyle(pal.accent)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                    }
                    card("SpO₂ (Ø pro Tag)", empty: spo2.isEmpty, summary: avgText(spo2.map(\.value), unit: "%")) {
                        Chart(spo2) {
                            LineMark(x: .value("Tag", $0.day, unit: .day), y: .value("%", $0.value)).foregroundStyle(pal.accent)
                            PointMark(x: .value("Tag", $0.day, unit: .day), y: .value("%", $0.value)).foregroundStyle(pal.accent)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                    }
                    if fromHealth {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            StatTile(title: "Ø Distanz", value: String(format: "%.1f", avg(reader.distanceKm)), unit: "km/Tag", fraction: avg(reader.distanceKm) / 8)
                            StatTile(title: "Ø Aktiv-kcal", value: "\(Int(avg(reader.energy)))", unit: "kcal/Tag", fraction: avg(reader.energy) / 600)
                        }
                    }
                    Text(fromHealth ? "Apple Health fasst alle Quellen zusammen, z. B. Schritte vom iPhone und Werte der Uhr."
                                    : "Daten aus „Verlauf holen“. Je öfter du synchronisierst, desto vollständiger.").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                .padding(16)
                .frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
    }

    private func reload() { if fromHealth { Task { await reader.load(days: days) } } }
    private func avg(_ d: [HealthReader.Day]) -> Double { d.isEmpty ? 0 : d.map(\.value).reduce(0, +) / Double(d.count) }

    private func avgText(_ v: [Double], unit: String, digits: Int = 0) -> String {
        guard !v.isEmpty else { return "keine Daten" }
        return String(format: "%.\(digits)f", v.reduce(0, +) / Double(v.count)) + " " + unit
    }

    private func card<C: View>(_ title: String, empty: Bool, summary: String, @ViewBuilder chart: () -> C) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Label2(text: title); Spacer(); Text(summary).font(HUDFont.mono(11)).foregroundColor(Palette.text) }
                // Ohne Werte kein Diagramm. Mit Werten steht der Zeitraum fest, sonst rät das Diagramm die Achse aus den Daten.
                if !empty {
                    chart()
                        .chartXScale(domain: from...cal.date(byAdding: .day, value: days, to: from)!)
                        .chartXAxis { AxisMarks(values: .stride(by: .day, count: days > 7 ? 5 : 1)) { _ in
                            AxisGridLine().foregroundStyle(Palette.dim.opacity(0.2)); AxisValueLabel(format: .dateTime.day().month(.defaultDigits)) } }
                        .chartYAxis { AxisMarks { _ in AxisGridLine().foregroundStyle(Palette.dim.opacity(0.2)); AxisValueLabel() } }
                        .frame(height: 160)
                }
            }
        }
    }
}
