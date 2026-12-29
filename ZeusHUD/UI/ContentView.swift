import SwiftUI

struct ContentView: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Binding var style: HeartStyle
    @State private var showScan = false
    @State private var showWorkout = false
    @State private var showStats = false
    @State private var showReport = false
    @State private var shareURL: URL?
    @State private var beatToken = 0
    @ObservedObject private var router = Router.shared
    /// Neues Level: Die Schlösser an den Herz-Stilen gehen sofort auf
    @ObservedObject private var xp = XP.shared

    private let kcalGoal = 600.0
    private let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ZStack {
            HUDBackground()
            GuideScroll {
                VStack(spacing: 14) {
                    PhotoSpace(.uhr)
                    header
                    hero
                    connectButtons
                    if !w.message.isEmpty {
                        Text(w.message).font(HUDFont.body(15)).foregroundColor(Palette.amber).multilineTextAlignment(.center)
                    }
                    if w.status == .needsBind { bind }
                    GuideCard("uhr", "koppeln", "mitteilungen")
                    stylePicker
                    HStack(spacing: 10) {
                        Button("Training") { showWorkout = true }.buttonStyle(HUDButtonStyle(filled: true))
                        Button("Statistik") { showStats = true }.buttonStyle(HUDButtonStyle(filled: true))
                        Button("Bericht") { showReport = true }.buttonStyle(HUDButtonStyle(filled: true))
                    }
                    SectionTitle(text: "Live-Werte")
                    liveGrid
                    chart
                    SectionTitle(text: "Schlaf · letzte Nacht")
                    sleep
                    SectionTitle(text: "Verlauf & Apple Health")
                    GuideCard("health")
                    health
                    SectionTitle(text: "Wecker").id("anleitung-wecker")
                    AlarmPanel()
                    SectionTitle(text: "Smart-Wecker").id("anleitung-smartwecker")
                    SmartWakePanel()
                    SectionTitle(text: "Nachtschutz").id("anleitung-nachtschutz")
                    NightLockPanel()
                    SectionTitle(text: "Zifferblätter").id("anleitung-zifferblatt")
                    FacesPanel()
                    SectionTitle(text: "Erinnerungen & Messung")
                    reminders
                    AskCard(symbol: SettingsArea.setHinweise.symbol, color: SettingsArea.setHinweise.color, text: "Mitteilungen einstellen") { Router.shared.open(.setHinweise) }
                    SectionTitle(text: "Uhr-Funktionen")
                    functions
                    SectionTitle(text: "Verbindung")
                    LinkPanel { shareURL = w.linkReport() }
                    if w.hasLink, let on = w.features { featureView(on) }
                    logView
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
        }
        .sheet(isPresented: $showScan) { scanSheet }
        .fullScreenCover(isPresented: $showWorkout) {
            WorkoutView(session: w.workout).clockVeil().environmentObject(w).environment(\.palette, pal)
        }
        .sheet(isPresented: $showReport) { InsightsView().environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $showStats) { StatsView().environmentObject(w).environment(\.palette, pal) }
        .sheet(item: $shareURL) { ShareSheet(items: [$0]) }
        .onChange(of: w.bpm) { _ in beatToken += 1 }
        .onAppear(perform: scanIfAsked)
        .onChange(of: router.scanWatch) { _ in scanIfAsked() }
    }

    /// „Uhr jetzt verbinden“ aus der Einführung: gleich suchen, aber erst wenn sie ganz zu ist
    private func scanIfAsked() {
        guard router.scanWatch else { return }
        router.scanWatch = false
        guard !w.hasLink, w.status != .connecting else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { w.startScan(); showScan = true }
    }

    // MARK: Kopf
    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("DigiFit").font(HUDFont.largeTitle).tracking(HUDFont.wide(3)).textCase(HUDFont.textCase).foregroundColor(Palette.text).shadow(color: AppDesign.current.techy ? pal.accent : PagePhoto.on ? .black.opacity(0.7) : .clear, radius: 6)
                Text("Uhr · Zeus 2.0").font(HUDFont.mono(10, bold: false)).tracking(HUDFont.wide(2)).textCase(HUDFont.textCase).foregroundColor(PagePhoto.on ? Palette.text : Palette.dim)
            }
            Spacer()
            StatusPill(status: w.demo ? .connected : w.status)
        }
        .padding(.top, 8)
    }

    private var zone: (String, Color) {
        guard let b = w.bpm else {
            if w.noPulse { return ("Kein Puls. Sitzt die Uhr eng?", Palette.amber) }
            return (w.linked ? "Verbunden, warte auf Puls" : "Keine Verbindung", Palette.dim)
        }
        switch b {
        case ..<60: return ("Ruhe", pal.accent)
        case ..<100: return ("Normal", Palette.green)
        case ..<140: return ("Aktiv", Palette.amber)
        default: return ("Hoch", Palette.red)
        }
    }

    private var hero: some View {
        // Der Puls steht unter dem Herz, sonst liegt er auf der Herzspitze und dem Ring
        VStack(spacing: 6) {
            ZStack {
                HUDRings(beatToken: beatToken)
                HeartView(style: style, bpm: w.bpm).padding(50)
            }
            .frame(height: min(UIScreen.main.bounds.width * 0.92, 400))
            VStack(spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(w.bpm.map(String.init) ?? "--").font(HUDFont.display(64, black: true)).foregroundColor(Palette.text)
                        .shadow(color: AppDesign.current.techy ? pal.accent.opacity(0.9) : .clear, radius: 12)
                    Text("BPM").font(HUDFont.display(16)).tracking(HUDFont.wide(2)).textCase(HUDFont.textCase).foregroundColor(pal.accent2)
                }
                Text(zone.0).font(HUDFont.mono(12)).tracking(HUDFont.wide(3)).textCase(HUDFont.textCase).foregroundColor(zone.1)
            }
            .padding(.bottom, 4)
        }
    }

    private var stylePicker: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(HeartStyle.allCases) { s in
                let free = xp.unlocked(s) || s == style
                Button { if free { withAnimation { style = s } } } label: {
                    HStack(spacing: 3) {
                        if !free { Image(systemName: "lock.fill").font(.system(size: TextScale.f * 9)) }
                        Text(s.label).lineLimit(1)
                    }
                }
                    .accessibilityLabel(free ? s.label : "\(s.label), gesperrt")
                    .buttonStyle(HUDButtonStyle(active: s == style))
                    .opacity(free ? 1 : 0.5)
            }
        }
    }

    // MARK: Live
    /// Ohne Stress rückt der Ruhepuls ins Raster, damit keine Lücke bleibt
    private var showStress: Bool { w.history.hasStress(live: w.stress) }
    private var restingTile: some View {
        StatTile(title: "Ruhepuls", value: w.restingHR.map(String.init) ?? "--", unit: "BPM", fraction: Double(w.restingHR ?? 0) / 100, symbol: "heart.fill", color: Hue.pulse)
    }
    private var liveGrid: some View {
        VStack(spacing: 10) {
            tiles
            if showStress { restingTile }
        }
    }
    private var tiles: some View {
        LazyVGrid(columns: cols, spacing: 10) {
            StatTile(title: "SpO₂", value: w.spo2.map(String.init) ?? "--", unit: "%", fraction: Double(w.spo2 ?? 0) / 100, live: true, symbol: "lungs.fill", color: Hue.oxygen)
            StatTile(title: "Blutdruck", value: w.bp.map { "\($0.sys)/\($0.dia)" } ?? "--", unit: "", fraction: Double((w.bp?.sys ?? 80) - 80) / 120, live: true, symbol: "waveform.path.ecg", color: Hue.pressure)
            StatTile(title: "Atmung", value: w.resp.map(String.init) ?? "--", unit: "/min", fraction: Double(w.resp ?? 0) * 3 / 100, live: true, symbol: "wind", color: Hue.breath)
            if showStress {
                StatTile(title: "Stress", value: w.stress.map(String.init) ?? "--", unit: "", fraction: Double(w.stress ?? 0) / 100, live: true, symbol: "brain.head.profile", color: Hue.stress)
            }
            StatTile(title: "Schritte", value: w.stepsToday.map { $0.formatted(.number.locale(german)) } ?? "--", unit: "", fraction: Double(w.stepsToday ?? 0) / Double(max(1, StepGoal.value)), symbol: "figure.walk", color: Hue.steps)
            StatTile(title: "Distanz", value: w.meters.map { String(format: "%.2f", locale: german, $0 / 1000) } ?? "--", unit: "km", fraction: (w.meters ?? 0) / 8000, symbol: "point.topleft.down.curvedto.point.bottomright.up", color: Hue.distance)
            StatTile(title: "Kalorien", value: w.kcal.map { $0.formatted(.number.locale(german)) } ?? "--", unit: "kcal", fraction: Double(w.kcal ?? 0) / kcalGoal, symbol: "flame.fill", color: Hue.calories)
            StatTile(title: "Akku", value: w.battery.map(String.init) ?? "--", unit: w.charging ? "% lädt" : "%", fraction: Double(w.battery ?? 0) / 100, symbol: "battery.75", color: Hue.battery)
            if !showStress { restingTile }
        }
    }

    private var chart: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label2(text: "Puls · letzte 2 min")
                    Spacer()
                    let v = w.hrTrace
                    HStack(spacing: 12) {
                        mini("Min", v.min()); mini("Ø", v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)); mini("Max", v.max())
                    }
                }
                HRChart(values: w.hrTrace, color: Hue.pulse)
            }
        }
    }
    private func mini(_ l: String, _ v: Double?) -> some View {
        HStack(spacing: 4) {
            Text(l).foregroundColor(Palette.dim)
            Text(v.map { String(Int($0.rounded())) } ?? "--").foregroundColor(Palette.text)
        }.font(HUDFont.mono(12))
    }

    // MARK: Schlaf
    private var sleep: some View {
        let seg = w.lastNight
        var mins: [SleepStage: Double] = [:]
        seg.forEach { mins[$0.stage, default: 0] += $0.end.timeIntervalSince($0.start) / 60 }
        if seg.isEmpty, let t = w.todaySleep { mins[.deep] = Double(t.deep); mins[.light] = Double(t.light) }
        let total = (mins[.deep] ?? 0) + (mins[.light] ?? 0) + (mins[.rem] ?? 0)
        let fmt: (Double?) -> String = { m in guard let m, m > 0 else { return "--" }; return sleepTime(m) }
        let df = DateFormatter(); df.dateFormat = "HH:mm"
        return Panel {
            VStack(alignment: .leading, spacing: 10) {
                HStack { Label2(text: "Gesamt"); Spacer(); Text(fmt(total)).font(HUDFont.display(24)).foregroundColor(Palette.text) }
                Hypnogram(segments: seg)
                HStack(alignment: .top, spacing: 6) {
                    ForEach([SleepStage.deep, .light, .rem, .awake], id: \.self) { s in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Circle().fill(Hypnogram.color(s, pal)).frame(width: 8, height: 8)
                                Text(s.label).font(HUDFont.body(13)).foregroundColor(Palette.dim)
                            }
                            Text(fmt(mins[s])).font(HUDFont.body(15, bold: true)).foregroundColor(Palette.text)
                        }
                        .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                Text(seg.isEmpty
                     ? (w.todaySleep == nil ? "Noch keine Schlafdaten. Tippe auf „Verlauf holen“." : "Summe von der Uhr. Für den Phasen-Verlauf tippe auf „Verlauf holen“.")
                     : "\(df.string(from: seg.first!.start)) – \(df.string(from: seg.last!.end)) Uhr · geht als Tief-, Kern-, REM- und Wachphasen in Apple Health")
                    .font(HUDFont.body(14)).foregroundColor(Palette.dim)
            }
        }
    }

    // MARK: Verlauf & Health
    private var health: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: cols, spacing: 10) {
                    Button("Verlauf holen") { w.startHistorySync() }.buttonStyle(HUDButtonStyle()).disabled(!w.isConnected)
                    Button("Jetzt in Health") { w.exportToHealth() }.buttonStyle(HUDButtonStyle())
                    Button("Alles neu in Health") { w.exportToHealth(full: true) }.buttonStyle(HUDButtonStyle())
                    Button("Export (CSV)") { shareURL = w.exportCSV() }.buttonStyle(HUDButtonStyle())
                }
                ProgressView(value: w.syncProgress).tint(pal.accent)
                Toggle(isOn: Binding(get: { w.autoHealth }, set: { w.autoHealth = $0 })) {
                    Text("Nach jedem Sync automatisch in Apple Health speichern").font(HUDFont.body(15))
                }
                Text(w.syncInfo).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                if !w.healthInfo.isEmpty { Text(w.healthInfo).font(HUDFont.body(14)).foregroundColor(Palette.green) }
            }
        }
    }

    // MARK: Erinnerungen
    private var reminders: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                reminderRow("Bewegungs-Erinnerung", on: $w.moveOn, interval: $w.moveInterval, options: [30, 60, 90, 120]) { w.sendSedentary() }
                reminderRow("Trink-Erinnerung", on: $w.drinkOn, interval: $w.drinkInterval, options: [30, 60, 90, 120]) { w.sendDrink() }
                reminderRow("Automatische Pulsmessung", on: $w.hrMonOn, interval: $w.hrMonInterval, options: [5, 10, 30, 60]) { w.sendHrMon() }
                Text("Die Erinnerungen laufen von 8 bis 20 Uhr, die Pulsmessung rund um die Uhr. Änderungen gehen sofort an die Uhr.")
                    .font(HUDFont.body(14)).foregroundColor(Palette.dim)
            }
        }
        .disabled(!w.isConnected)
    }
    private func reminderRow(_ title: String, on: Binding<Bool>, interval: Binding<Int>, options: [Int], send: @escaping () -> Void) -> some View {
        HStack {
            Text(title).font(HUDFont.body(16))
            Spacer()
            Picker("", selection: Binding(get: { options.min(by: { abs($0 - interval.wrappedValue) < abs($1 - interval.wrappedValue) })! },
                                          set: { interval.wrappedValue = $0; send() })) {
                ForEach(options, id: \.self) { Text("\($0) min").tag($0) }
            }.pickerStyle(.menu)
            Toggle("", isOn: Binding(get: { on.wrappedValue }, set: { on.wrappedValue = $0; send() })).labelsHidden()
        }
    }

    // MARK: Uhr-Funktionen
    private var functions: some View {
        VStack(spacing: 10) {
            LazyVGrid(columns: cols, spacing: 10) {
                Button(w.findingWatch ? "Suche stoppen" : "Uhr finden") { w.toggleFindWatch() }.buttonStyle(HUDButtonStyle(active: w.findingWatch)).disabled(!w.hasLink)
                Button("Zeit abgleichen") { w.syncTime() }.buttonStyle(HUDButtonStyle()).disabled(!w.isConnected)
                Button("Live-Messung: \(w.liveOn ? "an" : "aus")") { w.toggleLive() }.buttonStyle(HUDButtonStyle(active: w.liveOn)).disabled(!w.hasLink)
                Button("Anheben: \(w.wristOn ? "an" : "aus")") { w.toggleWrist() }.buttonStyle(HUDButtonStyle(active: w.wristOn)).disabled(!w.isConnected)
                Button("Nicht stören: \(w.dndOn ? "an" : "aus")") { w.toggleDND() }.buttonStyle(HUDButtonStyle(active: w.dndOn)).disabled(!w.isConnected)
                Button("Werte holen") { w.refreshValues() }.buttonStyle(HUDButtonStyle()).disabled(!w.hasLink)
            }
            Text("Nachrichten und Anrufe schickt das iPhone selbst an die Uhr. Wie du das einschaltest, steht oben in „Nachrichten auf der Uhr sehen“.")
                .font(HUDFont.body(14)).foregroundColor(Palette.dim)
        }
    }

    private var bind: some View {
        VStack(spacing: 10) {
            Button("Mit Uhr koppeln") { w.bindWatch() }.buttonStyle(HUDButtonStyle(filled: true))
            Text("Für Schlaf, Verlauf und Wecker. Bestätige danach die Frage auf der Uhr. Nutzt du auch FitCloudPro, musst du die Uhr dort vielleicht neu koppeln.")
                .font(HUDFont.body(14)).foregroundColor(Palette.amber)
        }
    }

    private var connectButtons: some View {
        HStack(spacing: 10) {
            if w.hasLink || w.status == .connecting {
                Button("Trennen") { w.disconnect() }.buttonStyle(HUDButtonStyle(filled: true)).frame(maxWidth: .infinity)
            } else {
                Button("Verbinden") { w.startScan(); showScan = true }.buttonStyle(HUDButtonStyle(filled: true)).frame(maxWidth: .infinity)
            }
            // Ausprobieren ohne Uhr (auch für Apples App-Prüfung): zeigt Beispielwerte, speichert nichts in Apple Health
            if w.demo || !w.hasLink {
                Button(w.demo ? "Demo aus" : "Demo") { w.toggleDemo() }.buttonStyle(HUDButtonStyle(active: w.demo)).frame(width: 120)
            }
        }
        .padding(.top, 6)
    }

    /// Nur ansehen: was die Uhr selbst als Funktion angibt
    private func featureView(_ on: Set<Int>) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 6) {
                Text("Diese Funktionen gibt die Uhr selbst an. DigiFit nutzt nicht alle davon.").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                ForEach(WatchFeatures.list, id: \.name) { f in
                    let a = WatchFeatures.answer(f.codes, on)
                    HStack {
                        Text(f.name).foregroundColor(Palette.text)
                        Spacer(minLength: 8)
                        Text(a).foregroundColor(a == "ja" ? Palette.green : Palette.dim)
                    }
                    .font(HUDFont.body(15)).accessibilityElement(children: .combine)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text("Was deine Uhr meldet").font(HUDFont.mono(11)).tracking(HUDFont.wide(2)).textCase(HUDFont.textCase).foregroundColor(Palette.dim)
        }
    }

    private var logView: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(w.log.suffix(120).enumerated()), id: \.offset) { Text($0.element).font(HUDFont.mono(10, bold: false)).foregroundColor(Palette.dim) }
                Button("Log teilen") {
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("zeus-log.txt")
                    try? w.log.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
                    shareURL = url
                }.buttonStyle(HUDButtonStyle()).padding(.top, 8)
            }.frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text("System-Log").font(HUDFont.mono(11)).tracking(HUDFont.wide(2)).textCase(HUDFont.textCase).foregroundColor(Palette.dim)
        }
    }

    // MARK: Suche
    private var scanSheet: some View {
        ZStack {
            HUDBackground()
            VStack(alignment: .leading, spacing: 12) {
                Text("Uhr suchen").font(HUDFont.title).foregroundColor(Palette.text)
                Text("Leg die Uhr neben das iPhone. Tippe dann in der Liste auf „Zeus 2.0“ oder auf den Namen deiner Uhr.").font(HUDFont.body(15)).foregroundColor(Palette.dim)
                if w.status == .scanning { ProgressView().tint(pal.accent) } else {
                    if !w.message.isEmpty { Text(w.message).font(HUDFont.body(16)).foregroundColor(Palette.amber) }
                    Button("Noch einmal suchen") { w.startScan() }.buttonStyle(HUDButtonStyle())
                }
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(w.found) { f in
                            Button {
                                w.connect(f.peripheral); showScan = false
                            } label: {
                                HStack { Text(f.name); Spacer(); Text(f.rssi == 0 ? "" : "\(f.rssi) dBm").font(HUDFont.mono(10)) }.padding(.horizontal, 10)
                            }.buttonStyle(HUDButtonStyle(active: f.name.localizedCaseInsensitiveContains("zeus")))
                        }
                    }
                }
                Button("Schließen") { showScan = false }.buttonStyle(HUDButtonStyle())
            }
            .padding(20)
        }
        .environment(\.palette, pal)
        .presentationDetents([.medium, .large])
    }
}

/// „Hier bin ich!“ über allem, wenn die Uhr das iPhone sucht
struct PhoneAlarmView: View {
    @Environment(\.palette) var pal
    var body: some View {
        ZStack {
            Color.black.opacity(0.9).ignoresSafeArea()
            VStack(spacing: 20) {
                Text("Hier bin ich!").font(HUDFont.display(30, black: true)).foregroundColor(pal.hot).shadow(color: pal.hot, radius: 12)
                Text("Deine Uhr sucht dieses iPhone.").font(HUDFont.body(18)).foregroundColor(.white)
                Button("Stopp") { WatchManager.current?.setPhoneAlarm(false); TopPresenter.close(tag: "alarm") }
                    .buttonStyle(HUDButtonStyle(filled: true)).frame(width: 160)
            }
        }
    }
}

extension URL: Identifiable { public var id: String { absoluteString } }

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
