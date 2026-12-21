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

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    TabHeader(title: "FORTSCHRITT", subtitle: "TAGESFORM · BELASTUNG · SCHLAF · SERIEN")
                    if scores.sick { sickCard }
                    readinessCard
                    HStack(spacing: 10) {
                        strainCard
                        sleepCard
                    }
                    bedtimeCard
                    SectionTitle(text: "SERIEN & ABZEICHEN")
                    badgeGrid
                    SectionTitle(text: "AUSWERTUNG")
                    HStack(spacing: 10) {
                        Button("STATISTIK") { showStats = true }.buttonStyle(HUDButtonStyle(filled: true))
                        Button("BERICHT") { showReport = true }.buttonStyle(HUDButtonStyle(filled: true))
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
    }

    // MARK: Laden

    @MainActor private func load() async {
        hrv = await Recovery.hrv()
        healthResting = await Recovery.healthResting()
        recompute()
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
                        Text(scores.readiness.map(String.init) ?? "--").font(HUDFont.display(30, black: true)).foregroundColor(.white)
                        Text("/100").font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                    }
                }
                .frame(width: 110, height: 110)
                .animation(.easeOut(duration: 0.8), value: scores.readiness)
                VStack(alignment: .leading, spacing: 6) {
                    Label2(text: "TAGESFORM")
                    Text(scores.readiness == nil ? "Noch zu wenig Daten. Trag die Uhr eine Nacht und hol den Verlauf, dann rechnet die App deine Tagesform aus." : scores.readinessText)
                        .font(HUDFont.body(15)).foregroundColor(.white).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 10) {
                        if let r = scores.restingHR {
                            chip("RUHE \(Int(r))", base: scores.restingBase.map { "Ø \(Int($0))" })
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
                Label2(text: "BELASTUNG")
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(String(format: "%.1f", scores.strain)).font(HUDFont.display(26)).foregroundColor(.white)
                    Text("/21").font(HUDFont.mono(11)).foregroundColor(Palette.dim)
                }
                GeometryReader { g in
                    let wd = g.size.width
                    ZStack(alignment: .leading) {
                        Rectangle().fill(pal.accent.opacity(0.12))
                        Rectangle().fill(Palette.green.opacity(0.35))
                            .frame(width: wd * (scores.strainTarget.upperBound - scores.strainTarget.lowerBound) / 21)
                            .offset(x: wd * scores.strainTarget.lowerBound / 21)
                        Rectangle().fill(pal.accent).frame(width: wd * min(1, scores.strain / 21)).shadow(color: pal.accent, radius: 4)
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
                Label2(text: "SCHLAF-SCORE")
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(scores.sleepScore.map(String.init) ?? "--").font(HUDFont.display(26)).foregroundColor(.white)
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
                    Label2(text: "SCHLAFENSZEIT HEUTE")
                    Spacer()
                    Text(scores.bedtime.map { $0.formatted(date: .omitted, time: .shortened) } ?? "--:--")
                        .font(HUDFont.display(20)).foregroundColor(.white)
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
                Text("⚠️ KÖRPER UNTER STRESS").font(HUDFont.display(14)).foregroundColor(Palette.amber)
                Text("Dein Ruhepuls liegt deutlich über deinem Schnitt und deine HRV oder Atmung ist auffällig. Das sieht man oft vor einem Infekt, nach Alkohol oder bei viel Stress. Gönn dir heute Ruhe. Wenn du dich krank fühlst oder das anhält, lass es ärztlich abklären.")
                    .font(HUDFont.body(14)).foregroundColor(.white)
            }
        }
    }

    private var badgeGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(Badges.Kind.allCases, id: \.self) { k in
                Panel {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(badges.icon(k)).font(.system(size: 22))
                            Spacer()
                            Text("\(badges.streak(k))").font(HUDFont.display(24)).foregroundColor(.white)
                        }
                        Text(badges.label(k).uppercased()).font(HUDFont.mono(10)).foregroundColor(pal.accent)
                        Text("Serie · Rekord \(badges.best(k)) · gesamt \(badges.total(k))").font(HUDFont.body(12)).foregroundColor(Palette.dim)
                        HStack(spacing: 3) {
                            ForEach(Badges.levels, id: \.self) { l in
                                Text("\(l)")
                                    .font(HUDFont.mono(8))
                                    .padding(.horizontal, 3).padding(.vertical, 1)
                                    .foregroundColor(badges.earned(k).contains(l) ? Color(hex: 0x001018) : Palette.dim)
                                    .background(badges.earned(k).contains(l) ? pal.accent : Color.clear)
                            }
                        }
                    }
                }
            }
        }
    }
}
