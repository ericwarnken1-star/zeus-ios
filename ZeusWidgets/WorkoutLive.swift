import WidgetKit
import SwiftUI
import ActivityKit

@available(iOSApplicationExtension 16.2, *)
struct WorkoutLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutAttributes.self) { c in
            WorkoutLockView(a: c.attributes, s: c.state, stale: c.isStale && !c.state.finished)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(c.attributes.url)
        } dynamicIsland: { c in
            let s = c.state, stale = c.isStale && !s.finished
            let bpm = stale ? "--" : s.bpm.map(String.init) ?? "--"
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(bpm, systemImage: "heart.fill").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundColor(stale ? .white : s.zoneColor)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(s.km.map { $0 + " km" } ?? "\(s.kcal) kcal").font(.system(size: 20, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text("\(c.attributes.icon) \(c.attributes.sport)").lineLimit(1)
                        Spacer()
                        if s.finished { Text("Gespeichert").foregroundColor(.green) } else if s.paused { Text("Pause").foregroundColor(.orange) }
                        WorkoutClock(s: s).font(.system(size: 24, weight: .bold, design: .rounded)).multilineTextAlignment(.trailing).frame(maxWidth: 110, alignment: .trailing)
                    }
                    .font(.system(size: 14))
                }
            } compactLeading: {
                HStack(spacing: 3) { Image(systemName: "heart.fill"); Text(bpm).monospacedDigit() }
                    .font(.system(size: 14, weight: .semibold)).foregroundColor(stale ? .white : s.zoneColor)
            } compactTrailing: {
                WorkoutClock(s: s).font(.system(size: 14, weight: .semibold)).multilineTextAlignment(.trailing).frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "heart.fill").foregroundColor(stale ? .white : s.zoneColor)
            }
            .widgetURL(c.attributes.url)
        }
    }
}
