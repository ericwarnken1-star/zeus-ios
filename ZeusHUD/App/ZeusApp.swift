import SwiftUI

@main
struct ZeusApp: App {
    @StateObject private var watch = WatchManager()
    @AppStorage("zeus.heartStyle") private var styleRaw = HeartStyle.holo.rawValue

    var body: some Scene {
        WindowGroup {
            let style = HeartStyle(rawValue: styleRaw) ?? .holo
            RootTabs(style: Binding(get: { style }, set: { styleRaw = $0.rawValue }))
                .environmentObject(watch)
                .environment(\.palette, Palette(style: style))
                .preferredColorScheme(.dark)
                .tint(Color(hex: style.c))
        }
    }
}

/// Fünf Reiter: Uhr-HUD, Training, Ernährung, Fortschritt, Coach
struct RootTabs: View {
    @Binding var style: HeartStyle
    @AppStorage("zeus.tab") private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            ContentView(style: $style)
                .tabItem { Label("Uhr", systemImage: "heart.circle") }.tag(0)
            TrainingTab()
                .tabItem { Label("Training", systemImage: "figure.run") }.tag(1)
            NutritionTab()
                .tabItem { Label("Ernährung", systemImage: "fork.knife") }.tag(2)
            ProgressTab()
                .tabItem { Label("Fortschritt", systemImage: "chart.line.uptrend.xyaxis") }.tag(3)
            CoachTab()
                .tabItem { Label("Coach", systemImage: "sparkles") }.tag(4)
        }
        .toolbarBackground(.visible, for: .tabBar)
        .toolbarBackground(Palette.bg.opacity(0.92), for: .tabBar)
    }
}
