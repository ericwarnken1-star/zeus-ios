import WidgetKit
import SwiftUI

struct Entry: TimelineEntry {
    let date: Date
    let s: DaySnapshot
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), s: DaySnapshot(bpm: 68, steps: 6420, readiness: 72, sleepH: 7.2, kcal: 1450, kcalGoal: 2200, water: 1250))
    }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : Entry(date: Date(), s: DaySnapshot.load().valid(at: Date())))
    }
    /// Auch ohne die App: nach einer Stunde verschwindet der Puls, um Mitternacht beginnt der neue Tag
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let s = DaySnapshot.load(), now = Date()
        let midnight = Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: 1, to: now)!)
        let times = [now, s.updated.addingTimeInterval(3601), midnight].filter { $0 >= now }.sorted()
        completion(Timeline(entries: times.map { Entry(date: $0, s: s.valid(at: $0)) }, policy: .after(now.addingTimeInterval(30 * 60))))
    }
}

/// Ganze Zahl mit Tausenderpunkt, ohne Wert zwei Striche
private func count(_ v: Int?) -> String { v.map { $0.formatted(.number.locale(german)) } ?? "--" }
private func count(_ v: Double?) -> String { count(v.map { Int($0.rounded()) }) }

/// Farbverlauf hinter den Widgets. Vor iOS 17 gehört er samt Rand selbst dazu, sonst stünde weiße Schrift auf Weiß.
struct WidgetBackground: ViewModifier {
    @Environment(\.widgetFamily) private var family
    private let colors = LinearGradient(colors: [Color(red: 0.25, green: 0.18, blue: 0.5), Color(red: 0.75, green: 0.3, blue: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)

    func body(content: Content) -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            content.containerBackground(for: .widget) { colors }
        } else if family == .systemSmall || family == .systemMedium {
            content.padding(16).background(colors)
        } else { content }
    }
}

extension View {
    func widgetBG() -> some View { modifier(WidgetBackground()) }
}

// MARK: Puls & Tagesform

struct PulseView: View {
    @Environment(\.widgetFamily) var family
    let e: Entry
    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "heart.fill").font(.system(size: 11))
                    Text(e.s.bpm.map(String.init) ?? "--").font(.system(size: 20, weight: .bold, design: .rounded))
                }
            }
        case .accessoryInline:
            Label("\(e.s.bpm.map(String.init) ?? "--") BPM · Form \(e.s.readiness.map(String.init) ?? "--")", systemImage: "heart.fill")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label("DigiFit", systemImage: "heart.fill").font(.system(size: 12, weight: .semibold))
                Text("\(e.s.bpm.map(String.init) ?? "--") BPM").font(.system(size: 18, weight: .bold, design: .rounded))
                Text("Tagesform \(e.s.readiness.map(String.init) ?? "--") · Schlaf \(e.s.sleepH.map { String(format: "%.1f h", locale: german, $0) } ?? "--")")
                    .font(.system(size: 11)).lineLimit(1)
            }
        default:
            VStack(alignment: .leading, spacing: 4) {
                Label("Puls", systemImage: "heart.fill").font(.system(size: 13, weight: .semibold)).foregroundColor(.pink)
                Text(e.s.bpm.map(String.init) ?? "--").font(.system(size: 40, weight: .heavy, design: .rounded)).foregroundColor(.white)
                Spacer(minLength: 0)
                Text("Tagesform \(e.s.readiness.map(String.init) ?? "--")").font(.system(size: 13, weight: .semibold)).foregroundColor(.white.opacity(0.85))
                Text("Schlaf \(e.s.sleepH.map { String(format: "%.1f h", locale: german, $0) } ?? "--")").font(.system(size: 12)).foregroundColor(.white.opacity(0.7))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

struct PulseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DigiFitPuls", provider: Provider()) { e in PulseView(e: e).widgetBG() }
            .configurationDisplayName("Puls & Tagesform")
            .description("Letzter Puls, Tagesform und Schlaf.")
            .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .systemSmall])
    }
}

// MARK: Schritte & Essen

struct StepsView: View {
    @Environment(\.widgetFamily) var family
    let e: Entry
    var frac: Double { Double(e.s.steps ?? 0) / Double(max(1, e.s.stepGoal)) }
    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: min(1, frac)) { Image(systemName: "figure.walk") } currentValueLabel: {
                Text(e.s.steps.map { $0 >= 1000 ? String(format: "%.1fk", locale: german, Double($0) / 1000) : "\($0)" } ?? "--").font(.system(size: 12, weight: .bold))
            }
            .gaugeStyle(.accessoryCircular)
        case .accessoryInline:
            Label("\(count(e.s.steps)) Schritte", systemImage: "figure.walk")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("\(count(e.s.steps)) Schritte", systemImage: "figure.walk").font(.system(size: 13, weight: .semibold))
                Gauge(value: min(1, frac)) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
                Text("\(count(e.s.kcal)) kcal gegessen · \(count(e.s.water)) ml").font(.system(size: 11)).lineLimit(1)
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                Label("Schritte", systemImage: "figure.walk").font(.system(size: 13, weight: .semibold)).foregroundColor(.green)
                Text(count(e.s.steps)).font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundColor(.white).minimumScaleFactor(0.6)
                ProgressView(value: min(1, frac)).tint(.green)
                Spacer(minLength: 0)
                Text("\(count(e.s.kcal)) von \(count(e.s.kcalGoal)) kcal").font(.system(size: 12)).foregroundColor(.white.opacity(0.8))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

struct StepsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DigiFitSchritte", provider: Provider()) { e in StepsView(e: e).widgetBG() }
            .configurationDisplayName("Schritte & Essen")
            .description("Schritte zum Tagesziel, Kalorien und Wasser.")
            .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .systemSmall])
    }
}

// MARK: Heute mit Wasser-Knopf (wie das Widget „Heute“ auf Android)

struct DayView: View {
    let e: Entry
    private func cell(_ v: String, _ t: String, _ icon: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(t, systemImage: icon).font(.system(size: 13, weight: .semibold)).foregroundColor(c)
            Text(v).font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundColor(.white)
        }
        .lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 8) {
                HStack { cell(count(e.s.steps), "Schritte", "figure.walk", .green); cell(e.s.bpm.map(String.init) ?? "--", "Puls", "heart.fill", .pink) }
                HStack { cell(count(e.s.kcal), "kcal", "fork.knife", .orange); cell(count(e.s.water), "ml Wasser", "drop.fill", .cyan) }
            }
            Link(destination: URL(string: "digifit://wasser")!) {
                VStack(spacing: 4) {
                    Image(systemName: "drop.fill").font(.system(size: 20))
                    Text("+250 ml").font(.system(size: 14, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                }
                .foregroundColor(.white).frame(width: 78).frame(maxHeight: .infinity)
                .background(Color.white.opacity(0.18)).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityElement(children: .ignore).accessibilityLabel("250 Milliliter Wasser eintragen")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DigiFitHeute", provider: Provider()) { e in DayView(e: e).widgetBG() }
            .configurationDisplayName("Heute")
            .description("Schritte, Puls, Essen und Wasser, mit Knopf für +250 ml.")
            .supportedFamilies([.systemMedium])
    }
}

@main
struct DigiFitWidgets: WidgetBundle {
    var body: some Widget {
        PulseWidget()
        StepsWidget()
        DayWidget()
        if #available(iOSApplicationExtension 16.2, *) { WorkoutLive() }
    }
}
