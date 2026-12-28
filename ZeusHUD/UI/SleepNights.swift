import SwiftUI

/// Schlaf: letzte Nacht, mit den Pfeilen auch die Nächte davor. Ohne Pro die letzte Woche, mit Pro 30 Nächte.
struct SleepNights: View {
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var pro = Pro.shared
    @Environment(\.palette) private var pal
    @State private var back = 0

    var body: some View {
        let cal = Calendar.current, today = cal.startOfDay(for: Date()), all = w.history.sleep
        let first = all.first.map { cal.dateComponents([.day], from: $0.night, to: today).day ?? 0 } ?? 0
        let most = min(max(0, first), pro.isPro ? 29 : 6), b = min(back, most)
        let night = cal.date(byAdding: .day, value: -b, to: today) ?? today, s = segments(all, night)
        if !all.isEmpty {
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    if most > 0 {
                        HStack {
                            arrow("chevron.left", "Eine Nacht zurück", b < most) { back = b + 1 }
                            Text(name(b, night)).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                            arrow("chevron.right", "Eine Nacht weiter", b > 0) { back = b - 1 }
                        }.padding(.horizontal, -8)
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Label2(text: most > 0 ? "Gesamt" : "Letzte Nacht")
                        Spacer()
                        Text(s.isEmpty ? "–" : sleepTime(minutes(s) { $0 != .awake })).font(HUDFont.display(24)).foregroundColor(Palette.text)
                    }
                    if let a = s.first, let e = s.last {
                        Hypnogram(segments: s)
                        HStack(alignment: .top, spacing: 6) {
                            ForEach(SleepStage.allCases, id: \.self) { x in
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 5) { Circle().fill(Hypnogram.color(x, pal)).frame(width: 8, height: 8); Text(x.label).font(HUDFont.body(13)).foregroundColor(Palette.dim) }
                                    Text(sleepTime(minutes(s) { $0 == x })).font(HUDFont.body(14, bold: true)).foregroundColor(Palette.text)
                                }.lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        Text("\(clock(a.start)) – \(clock(e.end)) Uhr").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                    } else {
                        Text(b == 0 ? "Noch keine Schlafdaten für die letzte Nacht." : "Für diese Nacht gibt es keine Schlafdaten.").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                    }
                }
            }
        }
    }

    /// Von hinten suchen: Der Verlauf ist sortiert und kann sehr lang sein. Eine Nacht endet zwischen 18 Uhr und 18 Uhr, siehe `SleepSegment.night`.
    private func segments(_ all: [SleepSegment], _ night: Date) -> [SleepSegment] {
        let next = Calendar.current.date(byAdding: .day, value: 1, to: night) ?? night
        let from = night.addingTimeInterval(-6 * 3600), to = next.addingTimeInterval(-6 * 3600)
        var out: [SleepSegment] = []
        for s in all.reversed() where s.end < to {
            if s.end < from { break }
            out.append(s)
        }
        return out.reversed()
    }
    private func minutes(_ s: [SleepSegment], _ which: (SleepStage) -> Bool) -> Double { s.filter { which($0.stage) }.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) } / 60 }
    private func clock(_ d: Date) -> String { d.formatted(Date.FormatStyle(locale: german).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)) }
    private func name(_ b: Int, _ night: Date) -> String {
        b == 0 ? "Letzte Nacht" : b == 1 ? "Vorletzte Nacht" : "Nacht auf " + night.formatted(Date.FormatStyle(locale: german).weekday(.wide).day().month(.abbreviated))
    }
    private func arrow(_ symbol: String, _ label: String, _ on: Bool, _ go: @escaping () -> Void) -> some View {
        Button { Haptic.tap(); go() } label: {
            Image(systemName: symbol).font(.system(size: 17, weight: .bold)).foregroundColor(on ? pal.accent : Palette.dim.opacity(0.4)).frame(width: 44, height: 44).contentShape(Rectangle())
        }.buttonStyle(SoftPress()).disabled(!on).accessibilityLabel(label)
    }
}
