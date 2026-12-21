import SwiftUI

/// Startseite „Heute“: das Wichtigste auf einen Blick und die häufigsten Aktionen mit einem Tipp.
struct HomeTab: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @ObservedObject private var n = NutritionStore.shared
    @AppStorage("zeus.tab") private var tab = 0
    @State private var scores = DayScores()
    @State private var showRun = false
    @State private var showWorkout = false
    @State private var showFood = false
    @State private var showGym = false
    @State private var showProgress = false
    @State private var toast = ""
    @State private var sheet: String?
    @ObservedObject private var xp = XP.shared
    @ObservedObject private var adv = Adventures.shared

    private let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    header
                    readiness
                    LazyVGrid(columns: cols, spacing: 10) {
                        StatTile(title: "PULS", value: w.bpm.map(String.init) ?? "--", unit: "BPM", fraction: Double(w.bpm ?? 0) / 200, live: w.bpm != nil)
                        StatTile(title: "SCHRITTE", value: (w.steps ?? 0).formatted(), unit: "/ 10.000", fraction: Double(w.steps ?? 0) / 10_000)
                        StatTile(title: "GEGESSEN", value: "\(Int(n.totals(on: Date()).kcal))", unit: "/ \(Int(n.goals.kcal)) KCAL", fraction: n.totals(on: Date()).kcal / n.goals.kcal)
                        StatTile(title: "WASSER", value: "\(Int(n.waterMl(on: Date())))", unit: "/ \(Int(n.goals.waterMl)) ML", fraction: n.waterMl(on: Date()) / n.goals.waterMl)
                    }
                    SectionTitle(text: "SCHNELL")
                    LazyVGrid(columns: cols, spacing: 10) {
                        Button("🏃 GPS-TRAINING") { showRun = true }.buttonStyle(HUDButtonStyle(filled: true))
                        Button("⏱ TRAINING") { showWorkout = true }.buttonStyle(HUDButtonStyle(filled: true))
                        Button("🍽 ESSEN +") { showFood = true }.buttonStyle(HUDButtonStyle())
                        Button("💧 +250 ML") { n.addWater(250); flash("250 ml eingetragen") }.buttonStyle(HUDButtonStyle())
                        Button("📷 GERÄT SCANNEN") { showGym = true }.buttonStyle(HUDButtonStyle())
                        Button("✨ COACH FRAGEN") { tab = 3 }.buttonStyle(HUDButtonStyle())
                        Button("🙂 STIMMUNG") { sheet = "mood" }.buttonStyle(HUDButtonStyle())
                        Button("👥 FREUNDE & FEED") { sheet = "social" }.buttonStyle(HUDButtonStyle())
                    }
                    if !toast.isEmpty { Text(toast).font(HUDFont.body(14)).foregroundColor(Palette.green) }
                    levelCard
                    SectionTitle(text: "HEUTE DRAN")
                    PlanCard(readiness: scores.readiness)
                    Button("FORTSCHRITT, SERIEN & REKORDE") { showProgress = true }.buttonStyle(HUDButtonStyle())
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .refreshable { recompute() }
        }
        .onAppear { recompute() }
        .fullScreenCover(isPresented: $showRun) { RunView().environmentObject(w).environment(\.palette, pal) }
        .fullScreenCover(isPresented: $showWorkout) { WorkoutView(session: w.workout).environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $showFood) { AddFoodView(meal: .now(), day: Date()).environment(\.palette, pal) }
        .sheet(isPresented: $showGym) { GymView().environment(\.palette, pal) }
        .sheet(item: Binding(get: { sheet.map { SheetID(id: $0) } }, set: { sheet = $0?.id })) { s in
            NavigationStack {
                Group {
                    switch s.id {
                    case "mood": WellnessView()
                    case "social": SocialView()
                    default: LevelView()
                    }
                }
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { sheet = nil } } }
            }
            .environmentObject(w).environment(\.palette, pal)
        }
        .sheet(isPresented: $showProgress) { ProgressTab().environmentObject(w).environment(\.palette, pal) }
    }

    private struct SheetID: Identifiable { let id: String }

    private var levelCard: some View {
        Button { sheet = "level" } label: {
            Panel {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("⭐️ LEVEL \(xp.level) · \(xp.title.uppercased())").font(HUDFont.display(13)).foregroundColor(.white)
                        Spacer()
                        Text("\(xp.points) XP").font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                    }
                    ProgressView(value: xp.progress).tint(pal.accent)
                    if let a = adv.active {
                        Text(String(format: "%@ %@: %.1f / %.0f km", a.icon, a.name, adv.km, a.km)).font(HUDFont.mono(10)).foregroundColor(pal.accent)
                    } else {
                        Text("Starte eine virtuelle Strecke, z. B. die Alpenüberquerung 🏔").font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                    }
                }
            }
        }.buttonStyle(.plain)
    }

    private func recompute() {
        scores = Recovery.compute(history: w.history, live: w.live, liveHR: w.liveHR, age: w.workout.age, hrv: (today: nil, base: nil), healthResting: [:])
    }

    private func flash(_ s: String) {
        toast = s
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { toast = "" }
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        return h < 11 ? "GUTEN MORGEN" : h < 18 ? "HALLO" : "GUTEN ABEND"
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("DIGIFIT").font(HUDFont.display(20, black: true)).tracking(3).foregroundColor(.white).shadow(color: pal.accent, radius: 6)
                Text("\(greeting) · \(Date().formatted(.dateTime.weekday(.wide).day().month()).uppercased())").font(HUDFont.mono(10, bold: false)).tracking(1).foregroundColor(Palette.dim)
            }
            Spacer()
            Button { tab = 4 } label: {
                VStack(alignment: .trailing, spacing: 2) {
                    StatusPill(status: w.demo ? .connected : w.status)
                    if let b = w.battery { Text("UHR \(b) %").font(HUDFont.mono(9)).foregroundColor(Palette.dim) }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 8)
    }

    private var ringColor: Color {
        guard let r = scores.readiness else { return Palette.dim }
        return r >= 67 ? Palette.green : r >= 34 ? Palette.amber : Palette.red
    }

    private var readiness: some View {
        Button { showProgress = true } label: {
            Panel {
                HStack(spacing: 14) {
                    ZStack {
                        Circle().stroke(ringColor.opacity(0.2), lineWidth: 8)
                        Circle().trim(from: 0, to: CGFloat(scores.readiness ?? 0) / 100)
                            .stroke(ringColor, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90))
                            .shadow(color: ringColor, radius: 5)
                        Text(scores.readiness.map(String.init) ?? "--").font(HUDFont.display(24, black: true)).foregroundColor(.white)
                    }
                    .frame(width: 80, height: 80)
                    VStack(alignment: .leading, spacing: 4) {
                        Label2(text: "TAGESFORM")
                        Text(scores.readiness == nil ? "Trag die Uhr eine Nacht, dann siehst du hier, wie erholt du bist." : scores.readinessText)
                            .font(HUDFont.body(14)).foregroundColor(.white).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 12) {
                            Text(String(format: "BELASTUNG %.1f", scores.strain))
                            if let s = scores.sleepScore { Text("SCHLAF \(s)") }
                        }
                        .font(HUDFont.mono(10)).foregroundColor(pal.accent)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// „Mehr“: alles, was man seltener braucht, übersichtlich als Liste
struct MoreTab: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Binding var style: HeartStyle
    @ObservedObject private var cloud = Cloud.shared

    var body: some View {
        NavigationStack {
            ZStack {
                HUDBackground()
                ScrollView {
                    VStack(spacing: 10) {
                        TabHeader(title: "MEHR", subtitle: "UHR · FORTSCHRITT · KONTO · DATEN")
                        SectionTitle(text: "UHR")
                        link("⌚", "Uhr & Live-Werte", "Zeus 2.0 verbinden, Herz-HUD, Schlaf, Wecker, Erinnerungen") { ContentView(style: $style) }
                        SectionTitle(text: "AUSWERTUNG")
                        link("📈", "Fortschritt", "Tagesform, Belastung, Schlaf-Score, Serien, Rekorde, VO₂max") { ProgressTab() }
                        link("📊", "Statistik", "Woche und Monat, Uhr oder Apple Health") { StatsView() }
                        link("🩺", "Gesundheits-Bericht", "Hinweise, wo etwas auffällig ist") { InsightsView() }
                        link("⭐️", "Level & Abenteuer", "XP, Herz-Stile freischalten, virtuelle Strecken wie die Alpenüberquerung") { LevelView() }
                        SectionTitle(text: "WOHLBEFINDEN")
                        link("🙂", "Stimmung, Zyklus & Medikamente", "Tagebuch, Zyklus-Kalender, Einnahme-Erinnerungen") { WellnessView() }
                        SectionTitle(text: "GEMEINSCHAFT")
                        link("👥", cloud.loggedIn ? "Konto, Freunde & Rangliste" : "Konto erstellen", "Sichern, Freunde, Ranglisten") { AccountView() }
                        link("💬", "Feed, Challenges & Live", "Trainings von Freunden, Kudos, Duelle, wer gerade unterwegs ist") { SocialView() }
                        link("🗺", "Routen-Verzeichnis", "Strecken finden, nachfahren, Rekorde") { RoutesView() }
                        SectionTitle(text: "VERBUNDENE APPS")
                        link("🐝", "Wusel", "Tageszusammenfassung an deine Wusel-App geben") { WuselLinkView() }
                        SectionTitle(text: "DATEN")
                        link("📥", "Daten importieren", "Vergangenheit aus Apple Health, Strava, Garmin, MyFitnessPal …") { ImportView() }
                    }
                    .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func link<D: View>(_ icon: String, _ title: String, _ sub: String, @ViewBuilder dest: @escaping () -> D) -> some View {
        NavigationLink {
            dest().environmentObject(w).environment(\.palette, pal).toolbar(.visible, for: .navigationBar)
        } label: {
            Panel {
                HStack(spacing: 12) {
                    Text(icon).font(.system(size: 24))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title.uppercased()).font(HUDFont.display(13)).foregroundColor(.white)
                        Text(sub).font(HUDFont.body(13)).foregroundColor(Palette.dim).multilineTextAlignment(.leading)
                    }
                    Spacer()
                    Text("›").font(HUDFont.display(20)).foregroundColor(pal.accent)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
