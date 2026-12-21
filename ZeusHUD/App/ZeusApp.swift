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

/// Fünf Reiter: Heute, Training, Ernährung, Coach, Mehr (Uhr, Fortschritt, Konto, Routen, Import)
struct RootTabs: View {
    @Binding var style: HeartStyle
    @AppStorage("zeus.tab") private var tab = 0

    var body: some View {
        if let screen = Screenshots.screen { Screenshots.view(screen, style: $style) } else { tabs }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            HomeTab()
                .tabItem { Label("Heute", systemImage: "sun.max") }.tag(0)
            TrainingTab()
                .tabItem { Label("Training", systemImage: "figure.run") }.tag(1)
            NutritionTab()
                .tabItem { Label("Ernährung", systemImage: "fork.knife") }.tag(2)
            CoachTab()
                .tabItem { Label("Coach", systemImage: "sparkles") }.tag(3)
            MoreTab(style: $style)
                .tabItem { Label("Mehr", systemImage: "square.grid.2x2") }.tag(4)
        }
        .toolbarBackground(.visible, for: .tabBar)
        .toolbarBackground(.ultraThinMaterial, for: .tabBar)
    }
}

/// Bildschirmfotos im Simulator: Start mit „-screenshots YES -screen hud“ usw.
enum Screenshots {
    static var active: Bool { UserDefaults.standard.bool(forKey: "screenshots") }
    static var screen: String? { active ? UserDefaults.standard.string(forKey: "screen") : nil }

    @ViewBuilder static func view(_ s: String, style: Binding<HeartStyle>) -> some View {
        switch s {
        case "hud": ContentView(style: style)
        case "progress": ProgressTab()
        case "routes": RoutesView()
        case "sports": SportPicker(selected: .constant(Sports.by("sail")))
        case "run": RunView()
        case "import": ImportView()
        case "account": AccountView()
        case "gym": GymView()
        case "stats": StatsView()
        case "level": NavigationStack { LevelView() }
        case "wellness": NavigationStack { WellnessView() }
        case "social": NavigationStack { SocialView() }
        default: Text(s)
        }
    }
}
