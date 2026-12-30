import SwiftUI
import UserNotifications

@main
struct ZeusApp: App {
    @StateObject private var watch = WatchManager()
    @AppStorage("zeus.heartStyle") private var styleRaw = HeartStyle.holo.rawValue
    @AppStorage("zeus.design") private var designRaw = AppDesign.glas.rawValue
    @AppStorage("zeus.bigText") private var big = false
    @AppStorage("zeus.contrast") private var contrast = false
    @AppStorage("zeus.onboarded") private var onboarded = false
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var transfer = TransferState.shared
    @State private var welcome = false

    init() {
        Transfer.prepare()   // zuerst, bevor jemand Einstellungen liest
        // So früh wie möglich, sonst geht das Antippen einer Mitteilung verloren, wenn die App noch nicht lief
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
        MedReminder.start()
    }

    var body: some Scene {
        WindowGroup {
            let style = HeartStyle(rawValue: styleRaw) ?? .holo
            let design = AppDesign(rawValue: designRaw) ?? .glas
            let pal = Palette(style: style, design: design)
            let _ = HUDFont.applyToNavigationBar()   // vor dem Aufbau, sonst gilt es erst beim nächsten Öffnen
            RootTabs(style: Binding(get: { style }, set: { styleRaw = $0.rawValue }))
                .id("\(designRaw)-\(big)-\(contrast)")   // bei Design- oder Schriftwechsel alles neu zeichnen
                .environmentObject(watch)
                .environment(\.palette, pal)
                .preferredColorScheme(design.light ? .light : .dark)
                .tint(pal.accent)
                .fullScreenCover(isPresented: Binding(get: { !onboarded && !Screenshots.active }, set: { if !$0 { onboarded = true } })) {
                    IntroView(style: style).environment(\.palette, pal)
                }
                .onChange(of: phase) { p in
                    if p == .background { WidgetBridge.push(watch, force: true); Nudges.shared.refresh(watch, force: true) }
                    if p == .active {
                        WidgetBridge.push(watch)
                        Task { await RecoveryHealth.shared.load(); WidgetBridge.push(watch, force: true) }
                        Task { await BPReminder.shared.check(); await MedReminder.check(); await Pantry.shared.check() }
                        Offers.shared.prune()
                        Nudges.shared.refresh(watch, force: true)
                        Task { await WeekUi.shared.refresh(watch) }
                        Task { await MealShare.shared.sync() }   // was zuletzt nicht rausging, nachholen
                        FamilyList.shared.syncIfOn()
                        Task { await AutoImport.shared.run() }
                        Strava.shared.open()
                        RecordCloud.shared.refresh()
                        Task { await Support.shared.check() }
                        Task { await Pro.shared.refresh(); await Consent.shared.syncWithServer(); Consent.shared.askHealthIfNeeded(); Backup.shared.autoIfDue() }
                    }
                }
                .onOpenURL { openWorkout($0) }
                .overlay { if transfer.finished { TransferFinished().environment(\.palette, pal) } }
                .onChange(of: welcome) { if !$0 { Task { await MedReminder.check(ask: true); await BPReminder.shared.check() } } }
                .alert("Deine Daten sind da", isPresented: $welcome) {
                    Button("Uhr verbinden") { Router.shared.open(.uhr) }
                    Button("Später", role: .cancel) {}
                } message: { Text("Verbinde jetzt noch deine Uhr. Wenn du ein Konto hast, melde dich unter Mehr › Konto wieder an.") }
                .task {
                    if Transfer.start() { welcome = true }
                    let rescued = WorkoutRescue.recover()
                    MealShare.shared.start()
                    FamilyList.shared.start()
                    LiveWorkout.clearOld()
                    #if targetEnvironment(simulator)
                    // Prüf-Ablauf „training-pruefen“: beide Trainingsarten starten, danach wird die App hart beendet
                    if UserDefaults.standard.bool(forKey: "rescue.test") {
                        // iOS erlaubt die Sperrbildschirm-Anzeige erst, wenn die App wirklich im Vordergrund ist
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        RunSession.shared.begin()
                        watch.workout.begin(steps: nil, meters: nil)
                        LiveWorkout.logState()
                    }
                    // Bildschirmfotos: Seite nach unten schieben, damit auch der untere Teil zu sehen ist
                    let down = UserDefaults.standard.double(forKey: "scroll.y")
                    if down > 0 {
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        Screenshots.scroll(down)
                    }
                    // Prüf-Ablauf „bedienung-pruefen“: erster Start und „Rückgängig“
                    await StartTest.run(UserDefaults.standard.string(forKey: "start.test"))
                    // Prüf-Ablauf „blutdruck-pruefen“: PDF mit Beispielwerten ablegen, Erinnerung planen
                    if UserDefaults.standard.bool(forKey: "bp.test") { await BPReport.simulatorTest() }
                    #endif
                    GymVision.removeOldKey(); if Pro.salesEnabled { Store.shared.start() }; await Pro.shared.refresh(); await Consent.shared.syncWithServer(); await WorkoutRescue.publish(rescued); await Moderation.shared.load() }
        }
    }
}

/// Antippen der Anzeige auf dem Sperrbildschirm öffnet das laufende Training
@MainActor private func openWorkout(_ url: URL) {
    guard url.scheme == "digifit" else { return }
    // Knopf „+250 ml“ im Widget „Heute“
    if url.host == "wasser" { Router.shared.open(.wasser); return }
    // Ist schon ein Fenster offen (meist das Training selbst), nichts darüberlegen
    let root = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first { $0.isKeyWindow } }.first?.rootViewController
    guard root?.presentedViewController == nil else { return }
    if url.host == "gps", RunSession.shared.running { Router.shared.cover = .gps }
    if url.host == "training", WatchManager.current?.workout.running == true { Router.shared.cover = .training }
}

/// Fünf Bereiche mit eigener Leiste unten: Training, Essen, Home (Herz), Coach, Mehr
struct RootTabs: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Binding var style: HeartStyle
    @ObservedObject private var router = Router.shared
    @ObservedObject private var week = WeekUi.shared

    var body: some View {
        if let screen = Screenshots.screen { Screenshots.view(screen, style: $style) } else { tabs }
    }

    @ViewBuilder private var current: some View {
        switch router.tab {
        case 1: TrainingTab().clockVeil().environment(\.pageTint, Dest.training.pageTint)
        case 2: NutritionTab().clockVeil().environment(\.pageTint, Dest.ernaehrung.pageTint)
        case 3: CoachTab().environment(\.pageTint, Dest.coach.pageTint)
        case 4: MoreTab(style: $style)
        default: HomeTab(style: $style)
        }
    }

    private var tabs: some View {
        current
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .flashBar()
            .safeAreaInset(edge: .bottom, spacing: 0) { BottomBar() }
            .overlay { if router.switcher { SwitcherView().transition(.opacity) } }
            .fullScreenCover(item: $router.cover) { d in
                Group {
                    switch d {
                    case .gps: RunView()
                    case .training: WorkoutView(session: w.workout)
                    case .essen: AddFoodView(meal: .now(), day: Date(), choose: true)
                    case .essenSprache: FoodVoiceView(day: Date())
                    case .fotoEssen: MealPhotoView(meal: .now(), day: Date()) {}
                    default: EmptyView()
                    }
                }
                .clockVeil()
                .environmentObject(w).environment(\.palette, pal).environment(\.pageTint, d.pageTint)
            }
            .fullScreenCover(item: $week.open) { WeekStoryView($0) }
    }
}

/// Bildschirmfotos im Simulator: Start mit „-screenshots YES -screen hud“ usw.
enum Screenshots {
    static var active: Bool { UserDefaults.standard.bool(forKey: "screenshots") }
    static var screen: String? { active ? UserDefaults.standard.string(forKey: "screen") : nil }

    #if targetEnvironment(simulator)
    /// Schiebt die sichtbare Seite nach unten
    @MainActor static func scroll(_ y: Double) {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows.first }).first else { return }
        let middle = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        func find(_ v: UIView) -> UIScrollView? {
            if let s = v as? UIScrollView, s.contentSize.height > s.bounds.height + 20, s.convert(s.bounds, to: nil).contains(middle) { return s }
            for c in v.subviews { if let s = find(c) { return s } }
            return nil
        }
        guard let s = find(window) else { return }
        s.setContentOffset(CGPoint(x: 0, y: min(y, s.contentSize.height - s.bounds.height + s.adjustedContentInset.bottom)), animated: false)
    }
    #endif

    @MainActor @ViewBuilder static func view(_ s: String, style: Binding<HeartStyle>) -> some View {
        switch s {
        case "hud": NavigationStack { DestView(dest: .uhr, style: style) }   // wie in der App, mit Kopfleiste
        case "uhr-protokoll": ZStack { HUDBackground(); ScrollView { LinkPanel(open: true, send: {}).padding(16) } }
        case "start": IntroView(style: style.wrappedValue)
        case "koerper": BodyView()
        case "ziele": GoalsView()
        case "masse": MeasuresView().environment(\.pageTint, Dest.ernaehrung.pageTint)
        case "anleitungen": NavigationStack { GuidesView() }.environment(\.pageTint, Dest.anleitung.pageTint)
        case "geraete": DevicesView().environment(\.pageTint, Dest.waagen.pageTint)
        case "fluselo": NavigationStack { FluseloLinkView() }.environment(\.pageTint, Dest.wusel.pageTint)
        case "progress": NavigationStack { TabbedPage(.tagesform) { _ in ProgressTab() } }
        case "routes": RoutesView()
        case "sports": SportPicker(selected: .constant(Sports.by("sail")))
        case "run": RunView().clockVeil()
        case "sperrbildschirm": LockscreenPreview()
        case "import": ImportView()
        case "account": AccountView()
        #if targetEnvironment(simulator)
        case "support": NavigationStack { SupportView() }.environment(\.pageTint, Dest.support.pageTint)
        case "support-ki": NavigationStack { SupportView() }.environment(\.pageTint, Dest.support.pageTint).onAppear { Support.shared.sample(chat: true) }
        case "support-neu": NewTicketView(d: SupportDraft(kind: "uhr", subject: "Uhr verbindet sich nicht", body: "Auch nach dem Neustart nicht.", files: [], hasChat: true)) { _ in }
        case "support-ticket": TicketView(id: "t1").onAppear { Support.shared.sample(chat: false) }
        #endif
        case "account-post": AccountView().onAppear { Cloud.shared.waiting = .init(mail: "anna@example.org", sent: Date()) }
        case "tageskarte": ZStack { HUDBackground(); ShareCard(scores: DayScores(readiness: 82, strain: 11.4, sleepScore: 76), steps: 8420, streak: 4, accent: Color(hex: HeartStyle.holo.c)) }
        case "gym": GymView()
        case "uebungen": ExercisesView()
        #if targetEnvironment(simulator)
        case "rekorde", "rekorde-freunde", "rekorde-duelle":
            NavigationStack { RecordsView() }.environment(\.pageTint, Dest.rekorde.pageTint).onAppear { RecordCloud.shared.sample(tab: s == "rekorde" ? 0 : s == "rekorde-freunde" ? 1 : 2) }
        case "rekord-neu": NavigationStack { NewRecordView() }.environment(\.pageTint, Dest.rekorde.pageTint)
        case "rekord-form": NavigationStack { NewRecordView(key: "lift:bb_bench:kg") }.environment(\.pageTint, Dest.rekorde.pageTint)
        case "rekord": NavigationStack { RecordView(key: "sport:run:5000") }.environment(\.pageTint, Dest.rekorde.pageTint)
        case "duell-neu": NavigationStack { NewDuelView(key: "sport:run:5000") }.environment(\.pageTint, Dest.rekorde.pageTint).onAppear { RecordCloud.shared.sample(tab: 2) }
        #endif
        case "atmen": BreathView()
        case "gym-geraet": EquipmentDetail(equipment: Catalog.equipment.first { $0.id == "barbell" }!)
        case "gym-mini": MiniPlayer(workout: Catalog.minis[2])
        case "gym-mini-los": MiniPlayer(workout: Catalog.minis[2], demo: true)
        case "uebung": TrainExerciseView(exercise: Catalog.exercise("jab"), log: true)
        case "essen-neu": AddFoodView(meal: .breakfast, day: Date()).environment(\.pageTint, Dest.ernaehrung.pageTint)
        case "essen-ansagen": FoodVoiceView(meal: .breakfast, day: Date()).environment(\.pageTint, Dest.ernaehrung.pageTint)
        case "essen-ansagen-liste": FoodVoiceView(meal: .breakfast, day: Date(), text: "Zwei Brötchen mit Käse, ein Kaffee mit Milch, ein Glas Wasser und ein Flurbi").environment(\.pageTint, Dest.ernaehrung.pageTint)
        case "essen-menge": EditFoodView(food: NutritionStore.shared.foods[0]).environment(\.pageTint, Dest.ernaehrung.pageTint)
        case "stats": NavigationStack { TabbedPage(.statistik) { _ in StatsView() } }
        case "design": NavigationStack { DesignView(style: style) }
        case "suche": SearchView()
        case "einstellungen": NavigationStack { SettingsView() }
        case let a where SettingsArea(rawValue: a) != nil: NavigationStack { SettingsAreaView(area: SettingsArea(rawValue: a) ?? .setApp) }
        case "nachtragen": NavigationStack { AddWorkoutView() }.environment(\.pageTint, Dest.nachtragen.pageTint)
        case "level": NavigationStack { LevelView() }
        case "wellness": NavigationStack { WellnessView(tab: UserDefaults.standard.integer(forKey: "wellness.tab")) }
        case "blutdruck": NavigationStack { BPDiaryView() }
        case "blutdruck-pdf": BPPDFView(list: BPDiary.shared.entries)
        case "blutdruck-erinnerung": ZStack { HUDBackground(); BPReminderPanel().padding(16) }
        case "blutdruck-foto": BPReviewView(draft: BPDraft(photo: UserDefaults.standard.string(forKey: "bp.photo").flatMap { UIImage(contentsOfFile: $0) }))
        case "werte": NavigationStack { ValuesView(tab: UserDefaults.standard.integer(forKey: "werte.tab")) }.environment(\.pageTint, Dest.werte.pageTint)
        case "arzttermin": DoctorView().environment(\.pageTint, Dest.werte.pageTint)
        case "werte-verlauf": LabDetailView(s: LabStore.shared.series.first { $0.last.v.id == "ldl" }!)
        case "werte-pruefen": LabReviewView(d: LabDraft.sample)
        case "buddy": NavigationStack { FluseloBuddyView() }.environment(\.pageTint, Dest.buddy.pageTint)
        case "social": NavigationStack { SocialView() }
        case "pro": ProView()
        #if targetEnvironment(simulator)
        case "woche": NavigationStack { TabbedPage(.woche) { _ in WeekView() } }.onAppear { WeekUi.shared.demo() }
        case "woche-hinweis": HomeTab(style: style).onAppear { WeekUi.shared.demo() }
        case "woche-bild": if let s = Story(.sample) { WeekStoryView(.init(story: s, at: UserDefaults.standard.integer(forKey: "woche.bild"))) }
        case "rennen": RunView().clockVeil().onAppear { RunSession.shared.demoRace() }
        case "training-liste": WorkoutsView()
        case "training-seite": if let r = WorkoutDemo.run { WorkoutDetailView(workout: r) }
        case "schuhe": ShoesView()
        case "routen-zeichnen": OwnRoutesView(page: .draw).onAppear { OwnRoutes.shared.demo(drawing: true) }
        case "routen-eigene": OwnRoutesView(page: .list).onAppear { OwnRoutes.shared.demo() }
        case "routen-eigene-seite": OwnRoutesView(page: .route("demo-a")).onAppear { OwnRoutes.shared.demo() }
        case "schuhe-neu": ShoeEditor(old: ShoeRack.shared.state.shoes.first)
        case "kraft": StrengthView()
        case "kraft-ablauf": StrengthView().onAppear { if let w = WatchManager.current { LiftFlow.shared.demo(w, running: false) } }
        case "kraft-lauf": LiftFlowView().clockVeil().onAppear { if let w = WatchManager.current { LiftFlow.shared.demo(w, running: true) } }
        case "gps-start": RunView(go: true).clockVeil()
        case "kraft-satz": LiftLogger(exercise: Catalog.exercise("bb_bench")).onAppear { RestTimer.shared.start() }
        case "wecker": AlarmEditor(old: nil)
        case "smart-wecker": UhrNeuesDemo()
        case "nachtschutz": NachtschutzDemo()
        case "smart-klingelt": WakeView(reason: .pulse)
        case "umzug": NavigationStack { TransferView() }.environment(\.pageTint, Dest.umzug.pageTint)
        case "trainingsplan-neu": NavigationStack { TrainPrefsView() }.environment(\.pageTint, Dest.kiplan.pageTint)
        case "trainingsplan-ziele": NavigationStack { TrainPrefsView() }.environment(\.pageTint, Dest.kiplan.pageTint).onAppear { TrainPlans.shared.setGoals(["bodybuilding", "halbmarathon"]) }
        case "trainingsplan": NavigationStack { TabbedPage(.kiplan) { _ in TrainPlanView() } }.onAppear { TrainPlans.shared.demo() }
        case "trainingsplan-tag": TrainDayView(ref: TrainPlans.shared.demoDay)
        case "trainingsplan-anpassen": TrainEditView(ref: TrainPlans.shared.demoDay).onAppear { TrainPlans.shared.demo() }
        case "trainingsplan-satz": TrainPlayerView(ref: TrainPlans.shared.demoDay, light: false).onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { TrainRun.shared.demo() } }
        case "essensplan": NavigationStack { MealPlanView() }.environment(\.pageTint, Dest.essensplan.pageTint).onAppear { MealPlans.shared.demo() }
        case "vorlieben": NavigationStack { MealPrefsView() }.environment(\.pageTint, Dest.essensplan.pageTint).onAppear { MealPlans.shared.demo() }
        case "einkauf": NavigationStack { TabbedPage(.einkauf) { _ in ShoppingView() } }.onAppear { MealPlans.shared.demo() }
        case "familie": NavigationStack { FamilyView() }.environment(\.pageTint, Dest.familie.pageTint).onAppear { FamilyList.shared.demo() }
        case "familie-anlegen": NavigationStack { FamilyView() }.environment(\.pageTint, Dest.familie.pageTint).onAppear { FamilyList.shared.demoOut() }
        case "familie-einkauf": NavigationStack { TabbedPage(.einkauf) { _ in ShoppingView() } }.onAppear { MealPlans.shared.demo(); FamilyList.shared.demo() }
        case "familie-dabei": NavigationStack { TabbedPage(.einkauf) { _ in ShoppingView() } }.onAppear { MealPlans.shared.demo(); FamilyList.shared.demo(owner: false, mine: false) }
        case "rezepte-link": NavigationStack { RecipesView(link: true) }.environment(\.pageTint, Dest.essensplan.pageTint).onAppear { MealPlans.shared.demo() }
        case "rezepte": NavigationStack { RecipesView() }.environment(\.pageTint, Dest.essensplan.pageTint).onAppear { MealPlans.shared.demo() }
        case "angebote": NavigationStack { TabbedPage(.angebote) { _ in OffersView(choose: false) } }.onAppear { MealPlans.shared.demo(); Offers.shared.demo() }
        case "angebote-pruefen": NavigationStack { TabbedPage(.angebote) { _ in OffersView(choose: false) } }.onAppear { Offers.shared.demo(draft: true) }
        case "angebote-maerkte": NavigationStack { TabbedPage(.angebote) { _ in OffersView(choose: true) } }
        case "angebote-einkauf": NavigationStack { TabbedPage(.einkauf) { _ in ShoppingView() } }.onAppear { MealPlans.shared.demo(); Offers.shared.demo(); Pantry.shared.demo() }
        case "vorrat": NavigationStack { TabbedPage(.vorrat) { _ in PantryView() } }.onAppear { MealPlans.shared.demo(); Pantry.shared.demo() }
        case "entdecken": NavigationStack { DiscoverView() }.environment(\.pageTint, Dest.entdecken.pageTint).onAppear { Wishes.shared.demo() }
        case "entdecken-ort": PlaceView(place: Place(name: "Physiotherapie Beispiel", kind: "Physiotherapie", street: "Beispielstraße 1", city: "Berlin", lat: 52.53, lon: 13.38, phone: "+49 30 1234567", web: "example.org", hours: "Mo–Fr 8–18 Uhr; Sa 9–12 Uhr")).environment(\.pageTint, Dest.entdecken.pageTint)
        case "vorrat-datum": PantryItemView(item: Pantry.suggest("Milch", "2 l", "kuehl"))
        #endif
        default: Text(s)
        }
    }
}
