import SwiftUI

/// Reiter FORTSCHRITT: Tagesform, Belastung, Schlaf-Score, Serien/Abzeichen, Statistik und Bericht.
struct ProgressTab: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @ObservedObject private var badges = Badges.shared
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
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HStack(alignment: .top) {
                        TabHeader(title: "Fortschritt", subtitle: "Tagesform · Belastung · Schlaf · Serien")
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100).padding(.top, 8)
                    }
                    Button(Cloud.shared.loggedIn ? "Konto · Freunde · Rangliste" : "Konto erstellen · Freunde · Rangliste") { showAccount = true }
                        .buttonStyle(HUDButtonStyle(active: true))
                    if scores.sick { sickCard }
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
                        Text(String(format: "%.0f", v.value)).font(HUDFont.display(26)).foregroundColor(Palette.text)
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
        let lines = WeeklySummary.build(history: w.history, live: w.live)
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
        let items = Records.shared.all(history: w.history, live: w.live)
        return Panel {
            VStack(alignment: .leading, spacing: 6) {
                if items.isEmpty { Text("Noch keine Rekorde. Die kommen von selbst.").font(HUDFont.body(14)).foregroundColor(Palette.dim) }
                ForEach(items) { r in
                    HStack {
                        Text("🏆 " + r.title).font(HUDFont.body(15))
                        Spacer()
                        Text(r.value).font(HUDFont.mono(12)).foregroundColor(pal.accent)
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
        return r >= 67 ? Palette.green : r >= 34 ? Palette.amber : Palette.red
    }

    private var readinessCard: some View {
        Panel {
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(readinessColor.opacity(0.18), lineWidth: 10)
                    Circle().trim(from: 0, to: CGFloat(scores.readiness ?? 0) / 100)
                        .stroke(readinessColor, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .shadow(color: readinessColor, radius: 6)
                    VStack(spacing: 0) {
                        Text(scores.readiness.map(String.init) ?? "--").font(HUDFont.display(30, black: true)).foregroundColor(Palette.text)
                        Text("/100").font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                    }
                }
                .frame(width: 110, height: 110)
                .animation(.easeOut(duration: 0.8), value: scores.readiness)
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
                    Text(String(format: "%.1f", scores.strain)).font(HUDFont.display(26)).foregroundColor(Palette.text)
                    Text("/21").font(HUDFont.mono(11)).foregroundColor(Palette.dim)
                }
                GeometryReader { g in
                    let wd = g.size.width
                    ZStack(alignment: .leading) {
                        Capsule().fill(pal.accent.opacity(0.12))
                        Capsule().fill(Palette.green.opacity(0.35))
                            .frame(width: wd * (scores.strainTarget.upperBound - scores.strainTarget.lowerBound) / 21)
                            .offset(x: wd * scores.strainTarget.lowerBound / 21)
                        Capsule().fill(pal.accent).frame(width: wd * min(1, scores.strain / 21)).shadow(color: AppDesign.current.techy ? pal.accent : .clear, radius: 4)
                    }
                }.frame(height: 6)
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
                Text(scores.sleepHours.map { String(format: "%.1f h geschlafen", $0) } ?? "keine Nacht")
                    .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                Text(String(format: "Schlafschuld 7 T: %.1f h", scores.sleepDebt))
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
            ForEach(Badges.Kind.allCases, id: \.self) { k in
                Panel {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(badges.icon(k)).font(.system(size: TextScale.f * 22))
                            Spacer()
                            Text("\(badges.streak(k))").font(HUDFont.display(24)).foregroundColor(Palette.text)
                        }
                        Text(badges.label(k)).font(HUDFont.mono(10)).foregroundColor(pal.accent)
                        Text("Serie · Rekord \(badges.best(k)) · gesamt \(badges.total(k))").font(HUDFont.body(12)).foregroundColor(Palette.dim)
                        HStack(spacing: 3) {
                            ForEach(Badges.levels, id: \.self) { l in
                                Text("\(l)")
                                    .font(HUDFont.mono(8))
                                    .padding(.horizontal, 3).padding(.vertical, 1)
                                    .foregroundColor(badges.earned(k).contains(l) ? pal.onAccent : Palette.dim)
                                    .background(badges.earned(k).contains(l) ? pal.accent : Color.clear)
                            }
                        }
                    }
                }
            }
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
                item("Belastung", String(format: "%.1f", scores.strain))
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
