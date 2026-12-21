import SwiftUI

@main
struct ZeusApp: App {
    @StateObject private var watch = WatchManager()
    @AppStorage("zeus.heartStyle") private var styleRaw = HeartStyle.holo.rawValue
    @AppStorage("zeus.design") private var designRaw = AppDesign.glas.rawValue
    @AppStorage("zeus.bigText") private var big = false
    @AppStorage("zeus.contrast") private var contrast = false
    @AppStorage("zeus.onboarded") private var onboarded = false
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            let style = HeartStyle(rawValue: styleRaw) ?? .holo
            let design = AppDesign(rawValue: designRaw) ?? .glas
            let pal = Palette(style: style, design: design)
            RootTabs(style: Binding(get: { style }, set: { styleRaw = $0.rawValue }))
                .id("\(designRaw)-\(big)-\(contrast)")   // bei Design- oder Schriftwechsel alles neu zeichnen
                .environmentObject(watch)
                .environment(\.palette, pal)
                .preferredColorScheme(design.light ? .light : .dark)
                .tint(pal.accent)
                .fullScreenCover(isPresented: Binding(get: { !onboarded && !Screenshots.active }, set: { if !$0 { onboarded = true } })) {
                    OnboardingView().environment(\.palette, pal)
                }
                .onChange(of: phase) { p in
                    if p == .active {
                        WidgetBridge.push(watch)
                        Task { await Pro.shared.refresh(); Consent.shared.askHealthIfNeeded(); Backup.shared.autoIfDue() }
                    }
                }
                .task { await Pro.shared.refresh(); await Moderation.shared.load() }
        }
    }
}

/// Fünf Bereiche mit eigener Leiste unten: Training, Essen, Home (Herz), Coach, Mehr
struct RootTabs: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Binding var style: HeartStyle
    @ObservedObject private var router = Router.shared
    @ObservedObject private var pro = Pro.shared
    @ObservedObject private var consent = Consent.shared

    var body: some View {
        if let screen = Screenshots.screen { Screenshots.view(screen, style: $style) } else { tabs }
    }

    @ViewBuilder private var current: some View {
        switch router.tab {
        case 1: TrainingTab()
        case 2: NutritionTab()
        case 3: CoachTab()
        case 4: MoreTab(style: $style)
        default: HomeTab(style: $style)
        }
    }

    private var tabs: some View {
        current
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) { BottomBar() }
            .overlay { if router.switcher { SwitcherView().transition(.opacity) } }
            .sheet(isPresented: $pro.paywall) { ProView(showClose: true).environmentObject(w).environment(\.palette, pal) }
            .sheet(item: $consent.ask) { ConsentSheet(kind: $0).environment(\.palette, pal) }
            .fullScreenCover(item: $router.cover) { d in
                Group {
                    switch d {
                    case .gps: RunView()
                    case .training: WorkoutView(session: w.workout)
                    case .essen: AddFoodView(meal: .now(), day: Date())
                    case .fotoEssen: MealPhotoView(meal: .now(), day: Date()) {}
                    default: EmptyView()
                    }
                }
                .environmentObject(w).environment(\.palette, pal)
            }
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
        case "design": NavigationStack { DesignView(style: style) }
        case "suche": SearchView()
        case "level": NavigationStack { LevelView() }
        case "wellness": NavigationStack { WellnessView() }
        case "social": NavigationStack { SocialView() }
        default: Text(s)
        }
    }
}
