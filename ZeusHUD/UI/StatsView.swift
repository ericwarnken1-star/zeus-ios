import SwiftUI
import Charts

/// Wochen- und Monats-Statistik aus dem Verlauf der Uhr.
struct StatsView: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var days = 7

    struct DayValue: Identifiable { let day: Date; let value: Double; var id: Date { day } }
    struct DayRange: Identifiable { let day: Date; let lo: Double; let avg: Double; let hi: Double; var id: Date { day } }
    struct SleepDay: Identifiable { let day: Date; let stage: SleepStage; let hours: Double; var id: String { "\(day)\(stage)" } }

    private var cal: Calendar { Calendar.current }
    private var from: Date { cal.date(byAdding: .day, value: -(days - 1), to: cal.startOfDay(for: Date()))! }

    private var steps: [DayValue] {
        var sum: [Date: Double] = [:]
        for b in w.history.steps where b.t >= from {
            sum[cal.startOfDay(for: b.t), default: 0] += Double(b.steps)
        }
        return sum.map { DayValue(day: $0.key, value: $0.value) }.sorted { $0.day < $1.day }
    }
    private var heart: [DayRange] {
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
        var out: [Date: [SleepStage: Double]] = [:]
        for s in w.history.sleep where s.end >= from {
            out[cal.startOfDay(for: s.end), default: [:]][s.stage, default: 0] += s.end.timeIntervalSince(s.start) / 3600
        }
        return out.flatMap { d, m in m.map { SleepDay(day: d, stage: $0.key, hours: $0.value) } }.sorted { $0.day < $1.day }
    }
    private var resting: [DayValue] {
        var last: [Date: Double] = [:]
        for p in w.live.restingHR where p.t >= from { last[cal.startOfDay(for: p.t)] = p.v }
        return last.map { DayValue(day: $0.key, value: $0.value) }.sorted { $0.day < $1.day }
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
                        Text("STATISTIK").font(HUDFont.display(18, black: true)).tracking(3).foregroundColor(.white)
                        Spacer()
                        Button("FERTIG") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    HStack(spacing: 10) {
                        Button("WOCHE") { days = 7 }.buttonStyle(HUDButtonStyle(active: days == 7))
                        Button("MONAT") { days = 30 }.buttonStyle(HUDButtonStyle(active: days == 30))
                    }
                    card("SCHRITTE", summary: avgText(steps.map(\.value), unit: "Schritte/Tag")) {
                        Chart(steps) { BarMark(x: .value("Tag", $0.day, unit: .day), y: .value("Schritte", $0.value)).foregroundStyle(pal.accent) }
                    }
                    card("SCHLAF", summary: avgText(sleepHoursPerNight, unit: "h/Nacht", digits: 1)) {
                        Chart(sleep) {
                            BarMark(x: .value("Nacht", $0.day, unit: .day), y: .value("Stunden", $0.hours))
                                .foregroundStyle(by: .value("Phase", $0.stage.label))
                        }
                        .chartForegroundStyleScale(["TIEF": Color(hex: 0x5b3cff), "LEICHT": pal.accent, "REM": Color(hex: 0xff2bd6), "WACH": Palette.amber])
                    }
                    card("PULS (MIN · Ø · MAX)", summary: avgText(heart.map(\.avg), unit: "BPM Ø")) {
                        Chart(heart) {
                            RuleMark(x: .value("Tag", $0.day, unit: .day), yStart: .value("Min", $0.lo), yEnd: .value("Max", $0.hi))
                                .foregroundStyle(pal.accent.opacity(0.5)).lineStyle(StrokeStyle(lineWidth: 6, lineCap: .round))
                            PointMark(x: .value("Tag", $0.day, unit: .day), y: .value("Ø", $0.avg)).foregroundStyle(pal.hot)
                        }
                    }
                    card("RUHEPULS", summary: avgText(resting.map(\.value), unit: "BPM Ø")) {
                        Chart(resting) {
                            LineMark(x: .value("Tag", $0.day, unit: .day), y: .value("BPM", $0.value)).foregroundStyle(pal.accent)
                            PointMark(x: .value("Tag", $0.day, unit: .day), y: .value("BPM", $0.value)).foregroundStyle(pal.accent)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                    }
                    Text("Daten aus „VERLAUF HOLEN“. Je öfter du synchronisierst, desto vollständiger.").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                .padding(16)
                .frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
    }

    private func avgText(_ v: [Double], unit: String, digits: Int = 0) -> String {
        guard !v.isEmpty else { return "keine Daten" }
        return String(format: "%.\(digits)f", v.reduce(0, +) / Double(v.count)) + " " + unit
    }

    private func card<C: View>(_ title: String, summary: String, @ViewBuilder chart: () -> C) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Label2(text: title); Spacer(); Text(summary).font(HUDFont.mono(11)).foregroundColor(.white) }
                chart()
                    .chartXAxis { AxisMarks(values: .stride(by: .day, count: days > 7 ? 5 : 1)) { _ in
                        AxisGridLine().foregroundStyle(Palette.dim.opacity(0.2)); AxisValueLabel(format: .dateTime.day().month(.defaultDigits)) } }
                    .chartYAxis { AxisMarks { _ in AxisGridLine().foregroundStyle(Palette.dim.opacity(0.2)); AxisValueLabel() } }
                    .frame(height: 160)
            }
        }
    }
}
