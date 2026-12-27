import WidgetKit
import SwiftUI

/// Werte, die die App für die Widgets ablegt (App-Gruppe)
struct Snapshot: Codable {
    var bpm: Int?
    var steps: Int?
    var stepGoal: Int = 10_000
    var readiness: Int?
    var sleepH: Double?
    var kcal: Double?
    var kcalGoal: Double?
    var water: Double?
    var updated: Date = .distantPast

    static func load() -> Snapshot {
        guard let d = UserDefaults(suiteName: "group.de.zeushud.app")?.data(forKey: "widget.snapshot"),
              let s = try? JSONDecoder().decode(Snapshot.self, from: d) else { return Snapshot() }
        return s
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let s: Snapshot
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), s: Snapshot(bpm: 68, steps: 6420, readiness: 72, sleepH: 7.2, kcal: 1450, kcalGoal: 2200, water: 1250))
    }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : Entry(date: Date(), s: Snapshot.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let e = Entry(date: Date(), s: Snapshot.load())
        completion(Timeline(entries: [e], policy: .after(Date().addingTimeInterval(15 * 60))))
    }
}

extension View {
    @ViewBuilder func widgetBG() -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            containerBackground(for: .widget) { LinearGradient(colors: [Color(red: 0.25, green: 0.18, blue: 0.5), Color(red: 0.75, green: 0.3, blue: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing) }
        } else { self }
    }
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
            Label("\(e.s.bpm.map(String.init) ?? "--") bpm · Form \(e.s.readiness.map(String.init) ?? "--")", systemImage: "heart.fill")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label("DigiFit", systemImage: "heart.fill").font(.system(size: 12, weight: .semibold))
                Text("\(e.s.bpm.map(String.init) ?? "--") bpm").font(.system(size: 18, weight: .bold, design: .rounded))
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
            Label("\(e.s.steps ?? 0) Schritte", systemImage: "figure.walk")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("\(e.s.steps ?? 0) Schritte", systemImage: "figure.walk").font(.system(size: 13, weight: .semibold))
                Gauge(value: min(1, frac)) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
                Text("\(Int(e.s.kcal ?? 0).formatted()) kcal gegessen · \(Int(e.s.water ?? 0).formatted()) ml").font(.system(size: 11)).lineLimit(1)
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                Label("Schritte", systemImage: "figure.walk").font(.system(size: 13, weight: .semibold)).foregroundColor(.green)
                Text("\(e.s.steps ?? 0)").font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundColor(.white).minimumScaleFactor(0.6)
                ProgressView(value: min(1, frac)).tint(.green)
                Spacer(minLength: 0)
                Text("\(Int(e.s.kcal ?? 0).formatted()) / \(Int(e.s.kcalGoal ?? 0).formatted()) kcal").font(.system(size: 12)).foregroundColor(.white.opacity(0.8))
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

@main
struct DigiFitWidgets: WidgetBundle {
    var body: some Widget {
        PulseWidget()
        StepsWidget()
        if #available(iOSApplicationExtension 16.2, *) { WorkoutLive() }
    }
}
