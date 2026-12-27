import SwiftUI

struct InsightsView: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @StateObject private var reader = HealthReader()
    @State private var items: [Insight] = []
    @State private var useHealth = true

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    PageHead {
                        HStack {
                            Text("Bericht").font(HUDFont.title).tracking(HUDFont.wide(3)).textCase(HUDFont.textCase).foregroundColor(Palette.text)
                            Spacer()
                            Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                        }
                    }
                    Toggle(isOn: $useHealth) { Text("Apple-Health-Daten mit einbeziehen").font(HUDFont.body(15)) }
                        .onChange(of: useHealth) { _ in refresh() }
                    if reader.loading { ProgressView().tint(pal.accent) }
                    ForEach(items) { i in card(i) }
                    Text("Diese Hinweise werden auf deinem iPhone aus deinen Daten berechnet und ersetzen keine ärztliche Untersuchung. Uhren messen ungenauer als medizinische Geräte. Bei Beschwerden oder anhaltend auffälligen Werten bitte zum Arzt.")
                        .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                }
                .padding(16)
                .frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .task { refresh() }
    }

    private func refresh() {
        Task { @MainActor in
            if useHealth { await reader.load(days: 30) }
            items = InsightEngine.build(InsightEngine.input(history: w.history, live: w.live, health: useHealth ? reader : nil))
        }
    }

    private func color(_ l: Insight.Level) -> Color {
        switch l { case .good: return Palette.green; case .info: return pal.accent; case .warn: return Palette.amber; case .alert: return Palette.red }
    }

    private func card(_ i: Insight) -> some View {
        Panel {
            HStack(alignment: .top, spacing: 12) {
                Capsule().fill(color(i.level)).frame(width: 3).shadow(color: AppDesign.current.techy ? color(i.level) : .clear, radius: 4)
                VStack(alignment: .leading, spacing: 4) {
                    Label2(text: i.area)
                    Text(i.title).font(HUDFont.body(18, bold: true)).foregroundColor(color(i.level))
                    Text(i.text).font(HUDFont.body(15)).foregroundColor(Palette.text.opacity(0.85))
                }
            }
        }
    }
}
