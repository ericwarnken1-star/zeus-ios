import SwiftUI

/// Reiter FORTSCHRITT: Tagesform, Belastung, Schlaf-Score, Serien/Abzeichen, Statistik und Bericht.
struct ProgressTab: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @ObservedObject private var notes = Notifier.shared
    @State private var scores = DayScores()
    @State private var hrv: (Double?, Double?) = (nil, nil)
    @State private var healthResting: [Date: Double] = [:]
    @State private var showStats = false
    @State private var showReport = false
    @State private var loaded = false
    @State private var vo2: (value: Double, measured: Bool)?
    @State private var shareImage: UIImage?
    @State private var showShare = false
    @State private var showAccount = false
    @State private var week: [WeeklySummary.Line] = []
    @State private var records: [Records.Item] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HStack(alignment: .top) {
                        TabHeader(title: "Mein Tag", subtitle: "Tagesform · Belastung · Schlaf · Serien")
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100).padding(.top, 8)
                    }
                    if scores.sick { sickCard }
                    HeartGoalsPanel(goals: DayGoals.build(w))
                    readinessCard
                    HStack(spacing: 10) {
                        strainCard
                        sleepCard
                    }
                    bedtimeCard
                    if let v = vo2 { fitnessCard(v) }
                    SectionTitle(text: "Woche im Vergleich")
                    weekCard
                    SectionTitle(text: "Serien & Abzeichen")
                    badgeGrid
                    SectionTitle(text: "Persönliche Rekorde")
                    recordsCard
                    Button("Tageskarte teilen") { share() }.buttonStyle(HUDButtonStyle())
                    SectionTitle(text: "Auswertung")
                    HStack(spacing: 10) {
                        Button("Statistik") { showStats = true }.buttonStyle(HUDButtonStyle(filled: true))
                        Button("Bericht") { showReport = true }.buttonStyle(HUDButtonStyle(filled: true))
                    }
                    Button(Cloud.shared.loggedIn ? "Konto · Freunde · Rangliste" : "Konto erstellen · Freunde · Rangliste") { showAccount = true }
                        .buttonStyle(HUDButtonStyle())
                    Text("Tagesform, Belastung und Schlaf-Score werden auf deinem iPhone aus Puls, Ruhepuls, Schlaf und (falls vorhanden) HRV aus Apple Health berechnet, verglichen mit deinem eigenen Durchschnitt. Das sind Richtwerte, keine Diagnose.")
                        .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .refreshable { await load() }
        }
        .task { if !loaded { loaded = true; await load() } }
        .onReceive(w.$liveHR) { _ in recompute() }
        .sheet(isPresented: $showStats) { StatsView().environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $showReport) { InsightsView().environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $showAccount) { AccountView().environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $showShare) { if let img = shareImage { ShareSheet(items: [img]) } }
    }

    // MARK: Laden

    @MainActor private func load() async {
        hrv = await Recovery.hrv()
        healthResting = await Recovery.healthResting()
        recompute()
        vo2 = await Fitness.vo2max(age: w.workout.age, resting: scores.restingBase ?? scores.restingHR)
    }

    private func recompute() {
        scores = Recovery.compute(history: w.history, live: w.live, liveHR: w.liveHR, age: w.workout.age,
                                  hrv: (today: hrv.0, base: hrv.1), healthResting: healthResting)
        // Einmal je Minute reicht, beide gehen durch den ganzen Verlauf
        week = WeeklySummary.build(history: w.history, live: w.live)
        records = Records.shared.all(history: w.history, live: w.live)
        if (scores.sleepHours ?? 0) >= 7 { Badges.shared.record(.sleep) }
        if notes.bedtime, let b = scores.bedtime {
            let remind = b.addingTimeInterval(-30 * 60)
            Notifier.shared.schedule("Bald Schlafenszeit 🌙", "Für volle Erholung heute um \(b.formatted(date: .omitted, time: .shortened)) ins Bett.", at: remind, id: "bedtime")
        }
    }

    // MARK: Karten

    private func fitnessCard(_ v: (value: Double, measured: Bool)) -> some View {
        let age = w.workout.age
        let fa = Fitness.fitnessAge(vo2: v.value)
        return Panel {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Label2(text: v.measured ? "VO₂max (Apple Health)" : "VO₂max (geschätzt)")
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(String(format: "%.0f", locale: german, v.value)).font(HUDFont.display(26)).foregroundColor(Palette.text)
                        Text("ml/kg/min").font(HUDFont.mono(9)).foregroundColor(Palette.dim)
                    }
                    Text("Für dein Alter: \(Fitness.rating(v.value, age: age))").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Label2(text: "Fitness-Alter")
                    Text("\(fa)").font(HUDFont.display(30, black: true)).foregroundColor(fa <= age ? Palette.green : Palette.amber)
                    Text("echt: \(age)").font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                }
            }
        }
    }

    private var weekCard: some View {
        let lines = week
        return Panel {
            VStack(alignment: .leading, spacing: 6) {
                if lines.isEmpty { Text("Noch keine Daten für einen Wochenvergleich.").font(HUDFont.body(14)).foregroundColor(Palette.dim) }
                ForEach(lines) { l in
                    HStack {
                        Text(l.title).font(HUDFont.body(15))
                        Spacer()
                        Text(l.now).font(HUDFont.mono(12)).foregroundColor(Palette.text)
                        Text(l.change).font(HUDFont.mono(10))
                            .foregroundColor(l.good == nil ? Palette.dim : (l.good! ? Palette.green : Palette.amber))
                            .frame(width: 56, alignment: .trailing)
                    }
                }
                Text("Vergleich mit der Vorwoche. Jeden Sonntag kommt der Bericht auch als Mitteilung.").font(HUDFont.body(12)).foregroundColor(Palette.dim)
            }
        }
    }

    private var recordsCard: some View {
        let items = records
        return Panel {
            VStack(alignment: .leading, spacing: 6) {
                if items.isEmpty { Text("Noch keine Rekorde. Die kommen von selbst.").font(HUDFont.body(14)).foregroundColor(Palette.dim) }
                ForEach(items) { r in
                    HStack {
                        Image(systemName: "trophy.fill").font(.system(size: 14)).foregroundColor(Hue.of(Hue.level, pal)).frame(width: 24)
                        Text(r.title).font(HUDFont.body(15))
                        Spacer()
                        Text(r.value).font(HUDFont.mono(12)).foregroundColor(Palette.text)
                        if let d = r.when { Text(d.formatted(.dateTime.day().month())).font(HUDFont.mono(9)).foregroundColor(Palette.dim) }
                    }
                }
            }
        }
    }

    @MainActor private func share() {
        let card = ShareCard(scores: scores, steps: w.steps, streak: Badges.shared.streak(.workout), accent: pal.accent)
        let r = ImageRenderer(content: card)
        r.scale = 3
        shareImage = r.uiImage
        showShare = shareImage != nil
    }

    private var readinessColor: Color {
        guard let r = scores.readiness else { return Palette.dim }
        if AppDesign.current.techy { return r >= 67 ? Palette.green : r >= 34 ? Palette.amber : Palette.red }
        // Für den Ring kräftige Farben in allen Designs, die dunkleren Töne von „hell“ sind für Text gedacht
        return r >= 67 ? Color(hex: 0x30c55a) : r >= 34 ? Hue.day : Hue.pulse
    }

    private var readinessCard: some View {
        Panel {
            HStack(spacing: 16) {
                GradientRing(fraction: Double(scores.readiness ?? 0) / 100, color: readinessColor, width: 11) {
                    RingValue(value: scores.readiness.map(String.init) ?? "--", label: "von 100", size: 30)
                }
                .frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 6) {
                    Label2(text: "Tagesform")
                    Text(scores.readiness == nil ? "Noch zu wenig Daten. Trag die Uhr eine Nacht und hol den Verlauf, dann rechnet die App deine Tagesform aus." : scores.readinessText)
                        .font(HUDFont.body(15)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 10) {
                        if let r = scores.restingHR {
                            chip("Ruhe \(Int(r))", base: scores.restingBase.map { "Ø \(Int($0))" })
                        }
                        if let v = scores.hrv {
                            chip("HRV \(Int(v))", base: scores.hrvBase.map { "Ø \(Int($0))" })
                        }
                    }
                }
            }
        }
    }

    private func chip(_ t: String, base: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(t).font(HUDFont.mono(11)).foregroundColor(pal.accent)
            if let base { Text(base).font(HUDFont.mono(9, bold: false)).foregroundColor(Palette.dim) }
        }
    }

    private var strainCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                Label2(text: "Belastung")
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(String(format: "%.1f", locale: german, scores.strain)).font(HUDFont.display(26)).foregroundColor(Palette.text)
                    Text("/21").font(HUDFont.mono(11)).foregroundColor(Palette.dim)
                }
                GeometryReader { g in
                    let wd = g.size.width, low = scores.strainTarget.lowerBound / 21, high = scores.strainTarget.upperBound / 21, c = Hue.of(Hue.calories, pal)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Palette.fill)
                        // Bereich, der heute gut wäre
                        Capsule().fill(Palette.green.opacity(0.40)).frame(width: wd * (high - low)).offset(x: wd * low)
                        Capsule().fill(LinearGradient(colors: [c, Hue.light(c)], startPoint: .leading, endPoint: .trailing)).frame(width: wd * min(1, scores.strain / 21), height: 6)
                    }
                }.frame(height: 10)
                Text("Ziel heute: \(Int(scores.strainTarget.lowerBound))–\(Int(scores.strainTarget.upperBound))")
                    .font(HUDFont.body(13)).foregroundColor(Palette.dim)
            }
        }
    }

    private var sleepCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                Label2(text: "Schlaf-Score")
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(scores.sleepScore.map(String.init) ?? "--").font(HUDFont.display(26)).foregroundColor(Palette.text)
                    Text("/100").font(HUDFont.mono(11)).foregroundColor(Palette.dim)
                }
                Text(scores.sleepHours.map { String(format: "%.1f h geschlafen", locale: german, $0) } ?? "keine Nacht")
                    .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                Text(String(format: "Schlafschuld 7 T: %.1f h", locale: german, scores.sleepDebt))
                    .font(HUDFont.body(13)).foregroundColor(scores.sleepDebt > 5 ? Palette.amber : Palette.dim)
            }
        }
    }

    private var bedtimeCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label2(text: "Schlafenszeit heute")
                    Spacer()
                    Text(scores.bedtime.map { $0.formatted(date: .omitted, time: .shortened) } ?? "--:--")
                        .font(HUDFont.display(20)).foregroundColor(Palette.text)
                }
                Text("Berechnet aus deiner üblichen Aufwachzeit, 8 h Schlafbedarf und deiner Schlafschuld.")
                    .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                Toggle(isOn: $notes.bedtime) { Text("30 Minuten vorher erinnern").font(HUDFont.body(15)) }
                    .tint(pal.accent)
                    .onChange(of: notes.bedtime) { _ in recompute() }
            }
        }
    }

    private var sickCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                Text("⚠️ Körper unter Stress").font(HUDFont.display(14)).foregroundColor(Palette.amber)
                Text("Dein Ruhepuls liegt deutlich über deinem Schnitt und deine HRV oder Atmung ist auffällig. Das sieht man oft vor einem Infekt, nach Alkohol oder bei viel Stress. Gönn dir heute Ruhe. Wenn du dich krank fühlst oder das anhält, lass es ärztlich abklären.")
                    .font(HUDFont.body(14)).foregroundColor(Palette.text)
            }
        }
    }

    private var badgeGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(Badges.Kind.allCases, id: \.self) { StreakTile(kind: $0) }
        }
    }
}

/// Bild zum Teilen im HUD-Look
struct ShareCard: View {
    let scores: DayScores
    let steps: Int?
    let streak: Int
    let accent: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("DigiFit").font(HUDFont.display(14, black: true)).tracking(HUDFont.wide(4)).textCase(HUDFont.textCase).foregroundColor(accent)
            Text(Date().formatted(date: .complete, time: .omitted)).font(HUDFont.mono(10)).foregroundColor(Palette.dim)
            HStack(spacing: 18) {
                item("Tagesform", scores.readiness.map(String.init) ?? "--")
                item("Belastung", String(format: "%.1f", locale: german, scores.strain))
                item("Schlaf", scores.sleepScore.map(String.init) ?? "--")
            }
            HStack(spacing: 18) {
                item("Schritte", steps.map { $0.formatted() } ?? "--")
                item("Trainings-Serie", "\(streak) 🔥")
            }
        }
        .padding(24)
        .frame(width: 360, alignment: .leading)
        .background(Palette.bg)
        .overlay(ChamferShape().stroke(accent, lineWidth: 2))
        .clipShape(ChamferShape())
    }
    private func item(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(HUDFont.mono(9)).foregroundColor(Palette.dim)
            Text(v).font(HUDFont.display(24)).foregroundColor(Palette.text)
        }
    }
}
