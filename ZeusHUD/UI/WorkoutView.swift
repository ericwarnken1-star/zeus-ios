import SwiftUI

struct WorkoutView: View {
    @EnvironmentObject var w: WatchManager
    @ObservedObject var session: WorkoutSession
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @ObservedObject private var notes = Notifier.shared
    @State private var pickSport = false
    @State private var about = false
    @ObservedObject private var me = BodyStore.shared

    /// Im hellen Design kräftigere Töne, das Neon ist auf Weiß nicht zu lesen
    static var zoneColors: [Int: Color] {
        AppDesign.current.light ? [1: Color(hex: 0x5c6f7d), 2: Color(hex: 0x0071e3), 3: Palette.green, 4: Palette.amber, 5: Palette.red]
                                : [1: Color(hex: 0x7fa6bd), 2: Color(hex: 0x29d9ff), 3: Color(hex: 0x3dffa2), 4: Color(hex: 0xffb23d), 5: Color(hex: 0xff2e4d)]
    }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HStack {
                        Text("Training").font(HUDFont.title).tracking(HUDFont.wide(3)).textCase(HUDFont.textCase).foregroundColor(Palette.text)
                        Spacer()
                        Button(session.running ? "Minimieren" : "Zurück") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: session.running ? 130 : 110)
                    }
                    if session.running { live }
                    if !session.result.isEmpty {
                        Text(session.result).font(HUDFont.body(16)).foregroundColor(Palette.green).multilineTextAlignment(.center)
                    }
                    if !session.running { SavedWorkoutButton(id: session.saved); setup }
                }
                .padding(16)
                .frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom) {
                TrainDock(running: session.running, paused: session.paused, soFar: "\(session.sport.name), " + timeString(session.elapsed),
                          start: { session.begin(steps: w.steps, meters: w.meters) }, pause: { session.togglePause() },
                          finish: { session.finish(steps: w.steps, meters: w.meters, notify: notes.healthDone) }, discard: { session.discard() })
            }
        }
        .flashBar()
    }

    private var setup: some View {
        VStack(spacing: 14) {
            if session.sport.gps { WeatherCard(sport: session.sport) }
            SectionTitle(text: "Sportart")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(Sports.recent) { sp in
                    Button("\(sp.icon) \(sp.name)") { session.sport = sp }.buttonStyle(HUDButtonStyle(active: session.sport.id == sp.id))
                }
            }
            Button("Alle Sportarten (\(Sports.all.count))") { pickSport = true }.buttonStyle(HUDButtonStyle())
                .sheet(isPresented: $pickSport) { SportPicker(selected: $session.sport).environment(\.palette, pal) }
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    LockscreenToggle()
                    if me.unknown {
                        Text("DigiFit rechnet noch mit Durchschnittswerten. Trag deine Daten ein, dann passen Pulszonen und Kalorien zu dir.").font(HUDFont.body(16)).foregroundColor(Palette.amber)
                        Button("Daten eintragen") { about = true }.buttonStyle(HUDButtonStyle(active: true))
                    } else {
                        HStack {
                            Text("\(session.age) Jahre, \(session.weight) kg, max. Puls \(session.maxHR)").font(HUDFont.body(16)).foregroundColor(Palette.text)
                            Spacer()
                            Button("Ändern") { about = true }.font(HUDFont.body(16, bold: true)).foregroundColor(pal.accent).frame(minHeight: 44)
                        }
                    }
                    Text("Daraus berechnet die App Pulszonen und Kalorien. Das Training wird mit Pulsverlauf als Workout in Apple Health gespeichert.")
                        .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
            }
            .sheet(isPresented: $about) { BodyView().environment(\.palette, pal) }
            if !w.hasLink && !w.demo {
                Text("Erst mit der Uhr verbinden, damit der Live-Puls kommt.").font(HUDFont.body(15)).foregroundColor(Palette.amber)
            }
        }
    }

    private var live: some View {
        let bpm = w.bpm ?? 0
        let z = bpm > 0 ? session.zone(bpm) : 0
        let zc = Self.zoneColors[z] ?? Palette.dim
        return VStack(spacing: 14) {
            Text("\(session.sport.icon) \(session.sport.name)").font(HUDFont.mono(12)).tracking(HUDFont.wide(3)).textCase(HUDFont.textCase).foregroundColor(Palette.dim)
            Text(timeString(session.elapsed)).font(HUDFont.display(54, black: true)).foregroundColor(Palette.text).monospacedDigit()
                .shadow(color: AppDesign.current.techy ? pal.accent : .clear, radius: 10)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(bpm > 0 ? "\(bpm)" : "--").font(HUDFont.display(64, black: true)).foregroundColor(zc).shadow(color: AppDesign.current.techy ? zc : .clear, radius: 12)
                Text("BPM").font(HUDFont.display(16)).foregroundColor(Palette.dim)
            }
            Text(z > 0 ? "Zone \(z) · \(WorkoutSession.zoneNames[z]!)" : bpm > 0 ? "Unter Zone 1" : "Warte auf Puls").font(HUDFont.mono(13)).tracking(HUDFont.wide(2)).textCase(HUDFont.textCase).foregroundColor(zc)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                StatTile(title: "Ø Puls", value: session.avgHR.map(String.init) ?? "--", unit: "", fraction: Double(session.avgHR ?? 0) / Double(session.maxHR))
                StatTile(title: "Max", value: session.maxSeen.map(String.init) ?? "--", unit: "", fraction: Double(session.maxSeen ?? 0) / Double(session.maxHR))
                StatTile(title: "kcal", value: "\(Int(session.kcal))", unit: "", fraction: session.kcal / 600)
            }
            Panel {
                VStack(alignment: .leading, spacing: 6) {
                    Label2(text: "Zeit in Zonen")
                    ZoneBars(seconds: (1...5).map { session.zoneSeconds[$0] ?? 0 })
                }
            }
            HRChart(values: session.samples.suffix(300).map(\.v))
        }
    }

    private func timeString(_ t: TimeInterval) -> String {
        let s = Int(t)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%02d:%02d", s / 60, s % 60)
    }
}
