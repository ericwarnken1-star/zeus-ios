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
    @State private var newAlarm = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: Date())!
    @State private var newDays: UInt8 = 0
    @State private var beatToken = 0
    @ObservedObject private var notes = Notifier.shared

    private let stepGoal = 10_000.0, kcalGoal = 600.0
    private let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    header
                    hero
                    stylePicker
                    HStack(spacing: 10) {
                        Button("TRAINING") { showWorkout = true }.buttonStyle(HUDButtonStyle(filled: true))
                        Button("STATISTIK") { showStats = true }.buttonStyle(HUDButtonStyle(filled: true))
                        Button("BERICHT") { showReport = true }.buttonStyle(HUDButtonStyle(filled: true))
                    }
                    SectionTitle(text: "LIVE-WERTE")
                    liveGrid
                    chart
                    SectionTitle(text: "SCHLAF · LETZTE NACHT")
                    sleep
                    SectionTitle(text: "VERLAUF & APPLE HEALTH")
                    health
                    SectionTitle(text: "WECKER")
                    alarms
                    SectionTitle(text: "ERINNERUNGEN & MESSUNG")
                    reminders
                    SectionTitle(text: "MITTEILUNGEN")
                    notifications
                    SectionTitle(text: "UHR-FUNKTIONEN")
                    functions
                    connectButtons
                    if !w.message.isEmpty {
                        Text(w.message).font(HUDFont.body(15)).foregroundColor(Palette.amber).multilineTextAlignment(.center)
                    }
                    logView
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
        }
        .sheet(isPresented: $showScan) { scanSheet }
        .fullScreenCover(isPresented: $showWorkout) {
            WorkoutView(session: w.workout).environmentObject(w).environment(\.palette, pal)
        }
        .sheet(isPresented: $showReport) { InsightsView().environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $showStats) { StatsView().environmentObject(w).environment(\.palette, pal) }
        .sheet(item: $shareURL) { ShareSheet(items: [$0]) }
        .onChange(of: w.bpm) { _ in beatToken += 1 }
    }

    // MARK: Kopf
    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("DIGIFIT").font(HUDFont.display(18, black: true)).tracking(3).foregroundColor(Palette.text).shadow(color: pal.accent, radius: 6)
                Text("UHR · ZEUS 2.0").font(HUDFont.mono(10, bold: false)).tracking(2).foregroundColor(Palette.dim)
            }
            Spacer()
            StatusPill(status: w.demo ? .connected : w.status)
        }
        .padding(.top, 8)
    }

    private var zone: (String, Color) {
        guard let b = w.bpm else { return ("WARTE AUF SIGNAL", Palette.dim) }
        switch b {
        case ..<60: return ("RUHE", pal.accent)
        case ..<100: return ("NORMAL", Palette.green)
        case ..<140: return ("AKTIV", Palette.amber)
        default: return ("HOCH", Palette.red)
        }
    }

    private var hero: some View {
        ZStack {
            HUDRings(beatToken: beatToken)
            HeartView(style: style, bpm: w.bpm).padding(50)
            VStack(spacing: 4) {
                Spacer()
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(w.bpm.map(String.init) ?? "--").font(HUDFont.display(64, black: true)).foregroundColor(Palette.text)
                        .shadow(color: pal.accent.opacity(0.9), radius: 12)
                    Text("BPM").font(HUDFont.display(16)).tracking(2).foregroundColor(pal.accent2)
                }
                Text(zone.0).font(HUDFont.mono(12)).tracking(3).foregroundColor(zone.1)
            }
            .padding(.bottom, 4)
        }
        .frame(height: min(UIScreen.main.bounds.width * 0.92, 400))
    }

    private var stylePicker: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(HeartStyle.allCases) { s in
                let free = XP.shared.unlocked(s) || s == style
                Button(free ? s.label : "🔒 \(s.label)") { if free { withAnimation { style = s } } }
                    .buttonStyle(HUDButtonStyle(active: s == style))
                    .opacity(free ? 1 : 0.5)
            }
        }
    }

    // MARK: Live
    private var liveGrid: some View {
        LazyVGrid(columns: cols, spacing: 10) {
            StatTile(title: "SPO₂", value: w.spo2.map(String.init) ?? "--", unit: "%", fraction: Double(w.spo2 ?? 0) / 100, live: true)
            StatTile(title: "BLUTDRUCK", value: w.bp.map { "\($0.sys)/\($0.dia)" } ?? "--", unit: "", fraction: Double((w.bp?.sys ?? 80) - 80) / 120, live: true)
            StatTile(title: "ATMUNG", value: w.resp.map(String.init) ?? "--", unit: "/min", fraction: Double(w.resp ?? 0) * 3 / 100, live: true)
            StatTile(title: "STRESS", value: w.stress.map(String.init) ?? "--", unit: "", fraction: Double(w.stress ?? 0) / 100, live: true)
            StatTile(title: "SCHRITTE", value: w.steps.map { $0.formatted(.number.locale(Locale(identifier: "de_DE"))) } ?? "--", unit: "", fraction: Double(w.steps ?? 0) / stepGoal)
            StatTile(title: "DISTANZ", value: w.meters.map { String(format: "%.2f", $0 / 1000) } ?? "--", unit: "km", fraction: (w.meters ?? 0) / 8000)
            StatTile(title: "KALORIEN", value: w.kcal.map(String.init) ?? "--", unit: "kcal", fraction: Double(w.kcal ?? 0) / kcalGoal)
            StatTile(title: "AKKU", value: w.battery.map(String.init) ?? "--", unit: w.charging ? "% ⚡" : "%", fraction: Double(w.battery ?? 0) / 100)
            StatTile(title: "RUHEPULS", value: w.restingHR.map(String.init) ?? "--", unit: "bpm", fraction: Double(w.restingHR ?? 0) / 100)
        }
    }

    private var chart: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label2(text: "PULS · LETZTE 2 MIN")
                    Spacer()
                    let v = w.hrTrace
                    HStack(spacing: 12) {
                        mini("MIN", v.min()); mini("Ø", v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)); mini("MAX", v.max())
                    }
                }
                HRChart(values: w.hrTrace)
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
        let fmt: (Double?) -> String = { m in guard let m, m > 0 else { return "--" }; return "\(Int(m) / 60)h \(String(format: "%02d", Int(m) % 60))m" }
        let df = DateFormatter(); df.dateFormat = "HH:mm"
        return Panel {
            VStack(alignment: .leading, spacing: 10) {
                HStack { Label2(text: "GESAMT"); Spacer(); Text(fmt(total)).font(HUDFont.display(24)).foregroundColor(Palette.text) }
                Hypnogram(segments: seg)
                HStack(spacing: 10) {
                    ForEach([SleepStage.deep, .light, .rem, .awake], id: \.self) { s in
                        HStack(spacing: 4) {
                            Rectangle().fill(Hypnogram.color(s, pal)).frame(width: 10, height: 10)
                            Text(s.label).foregroundColor(Palette.dim)
                            Text(fmt(mins[s])).foregroundColor(Palette.text)
                        }.font(HUDFont.mono(10))
                    }
                }
                Text(seg.isEmpty
                     ? (w.todaySleep == nil ? "Noch keine Schlafdaten. Tippe auf VERLAUF HOLEN." : "Summe von der Uhr. Für den Phasen-Verlauf tippe auf VERLAUF HOLEN.")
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
                    Button("VERLAUF HOLEN") { w.startHistorySync() }.buttonStyle(HUDButtonStyle()).disabled(!w.isConnected)
                    Button("JETZT IN HEALTH") { w.exportToHealth() }.buttonStyle(HUDButtonStyle())
                    Button("ALLES NEU IN HEALTH") { w.exportToHealth(full: true) }.buttonStyle(HUDButtonStyle())
                    Button("EXPORT (CSV)") { shareURL = w.exportCSV() }.buttonStyle(HUDButtonStyle())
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

    // MARK: Wecker
    private var alarms: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                if w.alarms.isEmpty { Text("Keine Wecker auf der Uhr.").font(HUDFont.body(14)).foregroundColor(Palette.dim) }
                ForEach($w.alarms) { $a in
                    HStack {
                        Text(a.timeText).font(HUDFont.display(20)).foregroundColor(Palette.text)
                        Text(a.daysText).font(HUDFont.mono(11)).foregroundColor(Palette.dim)
                        Spacer()
                        Button(a.enabled ? "AN" : "AUS") { a.enabled.toggle() }.buttonStyle(HUDButtonStyle(active: a.enabled)).frame(width: 70)
                        Button("LÖSCHEN") { w.alarms.removeAll { $0.id == a.id } }.buttonStyle(HUDButtonStyle()).frame(width: 90)
                    }
                }
                Label2(text: "NEUE ZEIT")
                DatePicker("", selection: $newAlarm, displayedComponents: .hourAndMinute).labelsHidden().datePickerStyle(.compact)
                HStack(spacing: 6) {
                    ForEach(0..<7) { i in
                        let on = newDays & (1 << i) != 0
                        Button(WatchAlarm.dayNames[i]) { newDays ^= (1 << i) }.buttonStyle(HUDButtonStyle(active: on))
                    }
                }
                LazyVGrid(columns: cols, spacing: 10) {
                    Button("HINZUFÜGEN") {
                        guard w.alarms.count < 8 else { return }
                        let c = Calendar.current.dateComponents([.hour, .minute], from: newAlarm)
                        w.alarms.append(WatchAlarm(hour: c.hour ?? 7, minute: c.minute ?? 0, enabled: true, repeatMask: newDays))
                    }.buttonStyle(HUDButtonStyle()).disabled(w.alarms.count >= 8)
                    Button("AN UHR SENDEN") { w.sendAlarms() }.buttonStyle(HUDButtonStyle()).disabled(!w.isConnected)
                }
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
                Text("Aktiv von 08:00 bis 20:00 (Pulsmessung rund um die Uhr). Änderungen gehen sofort an die Uhr.")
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

    // MARK: Mitteilungen
    private var notifications: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                noteToggle("Hoher Puls", $notes.highHR)
                if notes.highHR {
                    Stepper(value: $notes.highHRLimit, in: 90...200, step: 5) {
                        Text("Grenze: \(notes.highHRLimit) BPM").font(HUDFont.body(15)).foregroundColor(Palette.dim)
                    }
                }
                noteToggle("Uhr-Akku unter 20 %", $notes.lowBattery)
                noteToggle("Ruhepuls auffällig", $notes.restingWarn)
                noteToggle("Schlafbericht am Morgen", $notes.sleepReport)
                noteToggle("Wochenbericht am Sonntag", $notes.weeklyReport)
                noteToggle("Schrittziel erreicht", $notes.stepGoal)
                noteToggle("Uhr getrennt", $notes.disconnect)
                noteToggle("Apple Health aktualisiert", $notes.healthDone)
                Button("TEST-MITTEILUNG") { notes.test() }.buttonStyle(HUDButtonStyle())
                Text("Die Mitteilungen erscheinen auf dem iPhone und, wenn die Uhr iPhone-Mitteilungen anzeigen darf, auch auf der Uhr. WhatsApp, Anrufe usw. zeigt die Uhr direkt über iOS an, dafür braucht es diese App nicht.")
                    .font(HUDFont.body(14)).foregroundColor(Palette.dim)
            }
        }
    }
    private func noteToggle(_ t: String, _ b: Binding<Bool>) -> some View {
        Toggle(isOn: b) { Text(t).font(HUDFont.body(16)) }
    }

    // MARK: Uhr-Funktionen
    private var functions: some View {
        VStack(spacing: 10) {
            LazyVGrid(columns: cols, spacing: 10) {
                Button(w.findingWatch ? "SUCHE STOPPEN" : "UHR FINDEN") { w.toggleFindWatch() }.buttonStyle(HUDButtonStyle(active: w.findingWatch)).disabled(!w.hasLink)
                Button("ZEIT SYNC") { w.syncTime() }.buttonStyle(HUDButtonStyle()).disabled(!w.isConnected)
                Button("LIVE-MESSUNG: \(w.liveOn ? "AN" : "AUS")") { w.toggleLive() }.buttonStyle(HUDButtonStyle(active: w.liveOn)).disabled(!w.hasLink)
                Button("ANHEBEN: \(w.wristOn ? "AN" : "AUS")") { w.toggleWrist() }.buttonStyle(HUDButtonStyle(active: w.wristOn)).disabled(!w.isConnected)
                Button("NICHT STÖREN: \(w.dndOn ? "AN" : "AUS")") { w.toggleDND() }.buttonStyle(HUDButtonStyle(active: w.dndOn)).disabled(!w.isConnected)
                Button("WERTE HOLEN") { w.refreshValues() }.buttonStyle(HUDButtonStyle()).disabled(!w.hasLink)
            }
            if w.status == .needsBind {
                Button("MIT UHR KOPPELN") { w.bindWatch() }.buttonStyle(HUDButtonStyle(filled: true))
                Text("Nötig für Verlauf, Schlaf, Wecker und Einstellungen. Die Uhr fragt nach einer Bestätigung. Danach ist sie eventuell nicht mehr mit der FitCloudPro-App gekoppelt.")
                    .font(HUDFont.body(14)).foregroundColor(Palette.amber)
            }
            Text("Benachrichtigungen, Anrufe und Musik laufen über die direkte Bluetooth-Verbindung der Uhr mit dem iPhone (Einstellungen → Bluetooth), nicht über diese App.")
                .font(HUDFont.body(14)).foregroundColor(Palette.dim)
        }
    }

    private var connectButtons: some View {
        HStack(spacing: 10) {
            if w.hasLink || w.status == .connecting {
                Button("TRENNEN") { w.disconnect() }.buttonStyle(HUDButtonStyle(filled: true)).frame(maxWidth: .infinity)
            } else {
                Button("VERBINDEN") { w.startScan(); showScan = true }.buttonStyle(HUDButtonStyle(filled: true)).frame(maxWidth: .infinity)
            }
            // Ausprobieren ohne Uhr (auch für Apples App-Prüfung): zeigt Beispielwerte, speichert nichts in Apple Health
            if w.demo || !w.hasLink {
                Button(w.demo ? "DEMO AUS" : "DEMO") { w.toggleDemo() }.buttonStyle(HUDButtonStyle(active: w.demo)).frame(width: 120)
            }
        }
        .padding(.top, 6)
    }

    private var logView: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(w.log.suffix(120).enumerated()), id: \.offset) { Text($0.element).font(HUDFont.mono(10, bold: false)).foregroundColor(Palette.dim) }
                Button("LOG TEILEN") {
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("zeus-log.txt")
                    try? w.log.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
                    shareURL = url
                }.buttonStyle(HUDButtonStyle()).padding(.top, 8)
            }.frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text("SYSTEM-LOG").font(HUDFont.mono(11)).tracking(2).foregroundColor(Palette.dim)
        }
    }

    // MARK: Suche
    private var scanSheet: some View {
        ZStack {
            HUDBackground()
            VStack(alignment: .leading, spacing: 12) {
                Text("UHR SUCHEN").font(HUDFont.display(18, black: true)).foregroundColor(Palette.text)
                Text("Uhr in die Nähe legen. Die Zeus 2.0 erscheint als „Zeus 2.0“.").font(HUDFont.body(15)).foregroundColor(Palette.dim)
                if w.status == .scanning { ProgressView().tint(pal.accent) }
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
                Button("SCHLIESSEN") { showScan = false }.buttonStyle(HUDButtonStyle())
            }
            .padding(20)
        }
        .environment(\.palette, pal)
        .presentationDetents([.medium, .large])
    }

    // MARK: Uhr sucht Handy
}

/// „Hier bin ich!“ über allem, wenn die Uhr das iPhone sucht
struct PhoneAlarmView: View {
    @Environment(\.palette) var pal
    var body: some View {
        ZStack {
            Color.black.opacity(0.9).ignoresSafeArea()
            VStack(spacing: 20) {
                Text("HIER BIN ICH!").font(HUDFont.display(30, black: true)).foregroundColor(pal.hot).shadow(color: pal.hot, radius: 12)
                Text("Deine Uhr sucht dieses iPhone.").font(HUDFont.body(18)).foregroundColor(.white)
                Button("STOPP") { WatchManager.current?.setPhoneAlarm(false); TopPresenter.close(tag: "alarm") }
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
