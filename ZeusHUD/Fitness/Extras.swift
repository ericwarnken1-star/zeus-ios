import SwiftUI
import HealthKit

// MARK: - Persönliche Rekorde

final class Records: ObservableObject {
    static let shared = Records()
    struct Run: Codable { var meters: Double = 0; var fastestKm: Double?; var longestMeters: Double = 0; var fastest5k: Double? }
    @Published private(set) var run: Run = Storage.load("records.json", as: Run.self) ?? Run()

    /// `quiet`: ohne Mitteilung, für importierte Trainings von früher
    func noteRun(meters: Double, seconds: TimeInterval, splits: [TimeInterval], quiet: Bool = false) {
        var r = run
        r.meters += meters
        if let f = splits.min(), f < (r.fastestKm ?? .infinity) {
            r.fastestKm = f
            Notifier.shared.post("🏆 Neuer Rekord: schnellster Kilometer", paceText(f) + " min", id: "pr.km")
        }
        if meters > r.longestMeters {
            if r.longestMeters > 0, !quiet { Notifier.shared.post("🏆 Neuer Rekord: längste Strecke", String(format: "%.2f km", locale: german, meters / 1000), id: "pr.dist") }
            r.longestMeters = meters
        }
        if splits.count >= 5 {
            let t = splits.prefix(5).reduce(0, +)
            if t < (r.fastest5k ?? .infinity) { r.fastest5k = t }
        }
        run = r
        Storage.save(r, "records.json")
    }

    struct Item: Identifiable { let id = UUID(); let title: String; let value: String; let when: Date? }

    /// Rekorde aus Uhr-Verlauf, Lauf-Daten und Kraft-Logbuch
    func all(history h: HistoryData, live: LiveLog) -> [Item] {
        let cal = Calendar.current
        var out: [Item] = []
        var stepsByDay: [Date: Int] = [:]
        for b in h.steps { stepsByDay[cal.startOfDay(for: b.t), default: 0] += b.steps }
        if let m = stepsByDay.max(by: { $0.value < $1.value }) { out.append(Item(title: "Meiste Schritte", value: m.value.formatted(.number.locale(german)), when: m.key)) }
        if let r = live.restingHR.min(by: { $0.v < $1.v }) { out.append(Item(title: "Tiefster Ruhepuls", value: "\(Int(r.v)) BPM", when: r.t)) }
        var sleepByNight: [Date: Double] = [:]
        for s in h.sleep where s.stage != .awake { sleepByNight[s.night, default: 0] += s.end.timeIntervalSince(s.start) / 3600 }
        if let m = sleepByNight.max(by: { $0.value < $1.value }) { out.append(Item(title: "Längster Schlaf", value: String(format: "%.1f h", locale: german, m.value), when: m.key)) }
        if let f = run.fastestKm { out.append(Item(title: "Schnellster km", value: paceText(f) + " min", when: nil)) }
        if let f = run.fastest5k { out.append(Item(title: "Schnellste 5 km", value: String(format: "%d:%02d min", Int(f) / 60, Int(f) % 60), when: nil)) }
        if run.longestMeters > 0 { out.append(Item(title: "Längste GPS-Strecke", value: String(format: "%.2f km", locale: german, run.longestMeters / 1000), when: nil)) }
        if run.meters > 0 { out.append(Item(title: "GPS-Kilometer gesamt", value: String(format: "%.1f km", locale: german, run.meters / 1000), when: nil)) }
        let lifts = StrengthLog.shared.sets
        let byEx = Dictionary(grouping: lifts, by: \.exercise)
        for (ex, sets) in byEx.sorted(by: { $0.key < $1.key }) {
            let kind = LiftRules.kind(ex), reps = LiftRules.byReps(kind, sets.map(\.work))
            if let b = sets.filter({ !reps || $0.kg <= 0 }).max(by: { reps ? $0.reps < $1.reps : $0.oneRM < $1.oneRM }) {
                out.append(Item(title: Catalog.exercise(ex).name, value: LiftRules.set(kind, b.work), when: b.date))
            }
        }
        return out
    }
}

// MARK: - Fitness-Alter und VO₂max

enum Fitness {
    /// VO₂max: aus Apple Health (falls ein Gerät sie misst), sonst Schätzung nach Uth-Sørensen (15,3 × HFmax / Ruhepuls)
    static func vo2max(age: Int, resting: Double?) async -> (value: Double, measured: Bool)? {
        let store = HealthExporter.shared.store
        let measured: Double? = await withCheckedContinuation { c in
            let q = HKSampleQuery(sampleType: HKQuantityType(.vo2Max), predicate: nil, limit: 1,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]) { _, s, _ in
                let unit = HKUnit(from: "ml/kg*min")
                c.resume(returning: (s?.first as? HKQuantitySample)?.quantity.doubleValue(for: unit))
            }
            store.execute(q)
        }
        if let m = measured { return (m, true) }
        guard let r = resting, r > 30 else { return nil }
        return (15.3 * Double(220 - age) / r, false)
    }

    /// Fitness-Alter: das Alter, für das dein VO₂max dem Durchschnitt entspricht (grobe Näherung, gemittelt über Männer und Frauen)
    static func fitnessAge(vo2: Double) -> Int {
        // Durchschnitt fällt etwa von 45 (20 J.) um 0,35 pro Jahr
        let age = 20 + (45 - vo2) / 0.35
        return Int(max(18, min(90, age)).rounded())
    }

    static func rating(_ vo2: Double, age: Int) -> String {
        let avg = 45 - 0.35 * Double(max(0, age - 20))
        switch vo2 - avg {
        case 8...: return "hervorragend"
        case 3..<8: return "gut"
        case -3..<3: return "durchschnittlich"
        default: return "ausbaufähig"
        }
    }
}

// MARK: - Fasten-Timer

final class Fasting: ObservableObject {
    static let shared = Fasting()
    static let plans: [(name: String, hours: Int)] = [("13:11", 13), ("16:8", 16), ("18:6", 18), ("20:4", 20), ("36 h", 36)]
    @Published var hours: Int = UserDefaults.standard.object(forKey: "zeus.fast.hours") as? Int ?? 16 {
        didSet { UserDefaults.standard.set(hours, forKey: "zeus.fast.hours") }
    }
    @Published private(set) var start: Date? = UserDefaults.standard.object(forKey: "zeus.fast.start") as? Date
    @Published private(set) var log: [Sample] = Storage.load("fasts.json", as: [Sample].self) ?? []   // t = Ende, v = Stunden

    var end: Date? { start?.addingTimeInterval(Double(hours) * 3600) }
    var progress: Double { guard let s = start else { return 0 }; return min(1, Date().timeIntervalSince(s) / (Double(hours) * 3600)) }

    func begin() {
        start = Date()
        UserDefaults.standard.set(start, forKey: "zeus.fast.start")
        if let e = end {
            Notifier.shared.schedule("Fasten geschafft 🎉", "\(hours) Stunden sind um. Guten Appetit!", at: e, id: "fast")
        }
    }
    func stop() {
        if let s = start {
            let h = Date().timeIntervalSince(s) / 3600
            if h > 1 { log.append(Sample(t: Date(), v: h)); Storage.save(log, "fasts.json") }
        }
        start = nil
        UserDefaults.standard.removeObject(forKey: "zeus.fast.start")
        Notifier.shared.cancel("fast")
    }

    /// Phase des Fastens (vereinfachte Richtwerte)
    var phase: String {
        guard let s = start else { return "Kein Fasten aktiv" }
        let h = Date().timeIntervalSince(s) / 3600
        switch h {
        case ..<4: return "Verdauung läuft"
        case 4..<12: return "Blutzucker sinkt, Körper nutzt Speicher"
        case 12..<18: return "Fettverbrennung steigt"
        default: return "Tiefe Fastenphase"
        }
    }
}

struct FastingPanel: View {
    @ObservedObject private var f = Fasting.shared
    @Environment(\.palette) var pal
    @State private var now = Date()
    private let tick = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                if let s = f.start {
                    let h = now.timeIntervalSince(s) / 3600
                    HStack(spacing: 18) {
                        GradientRing(fraction: f.progress, color: Hue.of(Hue.breath, pal), width: 11) {
                            RingValue(value: String(format: "%d:%02d", Int(h), Int(h * 60) % 60), label: "von \(f.hours) h", size: 24)
                        }
                        .frame(width: 112, height: 112)
                        VStack(alignment: .leading, spacing: 5) {
                            Label2(text: "Fasten-Timer")
                            Text(f.phase).font(HUDFont.body(15)).foregroundColor(Palette.text)
                        }
                    }
                    .padding(.bottom, 4)
                } else {
                    Label2(text: "Fasten-Timer")
                    Text(f.phase).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                if f.start == nil {
                    Segmented(options: Fasting.plans.map { ($0.hours, $0.name) }, selection: $f.hours)
                    Button("Fasten starten") { f.begin() }.buttonStyle(HUDButtonStyle(filled: true))
                } else {
                    if let e = f.end { Text("Ende: \(e.formatted(date: .abbreviated, time: .shortened))").font(HUDFont.body(14)) }
                    Button("Fasten beenden") { f.stop() }.buttonStyle(HUDButtonStyle(active: true))
                }
            }
        }
        .onReceive(tick) { now = $0 }
    }
}

// MARK: - Atemübung

struct BreathView: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var phase = 0          // 0 ein, 1 halten, 2 aus
    @State private var scale: CGFloat = 0.5
    @State private var running = false
    @State private var start = Date()
    @State private var startBPM: Int?
    @State private var minutes = 3
    @State private var timer: Timer?
    @State private var result = ""
    private let pattern: [(String, Double)] = [("Einatmen", 4), ("Halten", 2), ("Ausatmen", 6)]

    var body: some View {
        ZStack {
            HUDBackground()
            PhotoBackdrop(photo: .wohl)
            VStack(spacing: 18) {
                HStack {
                    Text("Atmen").font(HUDFont.title).foregroundColor(Palette.text)
                    Spacer()
                    Button("Fertig") { stop(); dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                }
                Spacer()
                ZStack {
                    Circle().fill(pal.accent.opacity(0.12)).frame(width: 260, height: 260)
                    Circle().stroke(pal.accent, lineWidth: 3).frame(width: 260, height: 260).scaleEffect(scale).shadow(color: pal.accent, radius: 12)
                    VStack {
                        Text(running ? pattern[phase].0 : "Bereit").font(HUDFont.display(18)).foregroundColor(Palette.text)
                        Text(w.bpm.map { "\($0) BPM" } ?? "-- BPM").font(HUDFont.mono(14)).foregroundColor(pal.accent)
                        if let s = startBPM, let b = w.bpm, running { Text("Start: \(s) BPM (\(b - s >= 0 ? "+" : "")\(b - s))").font(HUDFont.mono(11)).foregroundColor(Palette.dim) }
                    }
                }
                Spacer()
                if !running {
                    HStack(spacing: 8) {
                        ForEach([1, 3, 5, 10], id: \.self) { m in Button("\(m) min") { minutes = m }.buttonStyle(HUDButtonStyle(active: minutes == m)) }
                    }
                    Button("Starten") { begin() }.buttonStyle(HUDButtonStyle(filled: true))
                } else {
                    Text(remaining).font(HUDFont.mono(14)).foregroundColor(Palette.dim)
                    Button("Beenden") { stop() }.buttonStyle(HUDButtonStyle(active: true))
                }
                if !result.isEmpty { Text(result).font(HUDFont.body(15)).foregroundColor(Palette.green).multilineTextAlignment(.center) }
                Text("4 s ein, 2 s halten, 6 s aus. Langes Ausatmen beruhigt Puls und Nerven. Wird als Achtsamkeitsminuten in Apple Health gespeichert.")
                    .font(HUDFont.body(13)).foregroundColor(Palette.dim).multilineTextAlignment(.center)
            }
            .padding(16)
        }
        .onDisappear { timer?.invalidate(); UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var remaining: String {
        let left = max(0, Double(minutes * 60) - Date().timeIntervalSince(start))
        return String(format: "noch %d:%02d", Int(left) / 60, Int(left) % 60)
    }

    private func begin() {
        running = true; start = Date(); startBPM = w.bpm; result = ""; phase = 2
        UIApplication.shared.isIdleTimerDisabled = true   // sonst geht nach 30 Sekunden der Bildschirm aus
        next()
    }

    private func next() {
        guard running else { return }
        if Date().timeIntervalSince(start) >= Double(minutes * 60) { stop(); return }
        phase = (phase + 1) % 3
        let d = pattern[phase].1
        withAnimation(.easeInOut(duration: d)) { scale = phase == 0 ? 1 : phase == 1 ? 1 : 0.5 }
        let h = UIImpactFeedbackGenerator(style: .soft); h.impactOccurred()
        timer = Timer.scheduledTimer(withTimeInterval: d, repeats: false) { _ in next() }
    }

    private func stop() {
        timer?.invalidate()
        guard running else { return }
        running = false
        UIApplication.shared.isIdleTimerDisabled = false
        let s = start, e = Date()
        guard e.timeIntervalSince(s) > 30 else { return }
        let diff: String = {
            guard let a = startBPM, let b = w.bpm else { return "" }
            return " Puls: \(a) → \(b) BPM."
        }()
        Task { @MainActor in
            do {
                try await HealthExporter.shared.saveMindful(start: s, end: e)
                let min = Int((e.timeIntervalSince(s) / 60).rounded())
                result = (min == 1 ? "1 Achtsamkeitsminute gespeichert." : "\(max(1, min)) Achtsamkeitsminuten gespeichert.") + diff
            } catch { result = "Apple Health: \(HealthExporter.text(error))" + diff }
        }
    }
}

// MARK: - Wochenbericht (Sonntag)

enum WeeklySummary {
    struct Line: Identifiable { let id = UUID(); let title: String; let now: String; let change: String; let good: Bool? }

    static func build(history h: HistoryData, live: LiveLog) -> [Line] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let w1 = cal.date(byAdding: .day, value: -7, to: today)!, w2 = cal.date(byAdding: .day, value: -14, to: today)!
        func avg(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }
        func perDay<T>(_ items: [T], date: (T) -> Date, value: (T) -> Double, from: Date, to: Date) -> Double? {
            var d: [Date: Double] = [:]
            for i in items { let t = date(i); if t >= from && t < to { d[cal.startOfDay(for: t), default: 0] += value(i) } }
            return avg(Array(d.values))
        }
        var out: [Line] = []
        func add(_ title: String, _ unit: String, _ a: Double?, _ b: Double?, fmt: String, higherIsGood: Bool?) {
            guard let a else { return }
            let ch: String = b.map { String(format: abs(a - $0) >= 100 ? "%+.0f" : "%+.1f", locale: german, a - $0) } ?? "neu"
            let good: Bool? = { guard let b, let hig = higherIsGood, abs(a - b) > 0.01 else { return nil }; return (a > b) == hig }()
            out.append(Line(title: title, now: (fmt == "%.0f" ? Int(a.rounded()).formatted(.number.locale(german)) : String(format: fmt, locale: german, a)) + (unit.isEmpty ? "" : " " + unit), change: ch, good: good))
        }
        add("Schritte pro Tag", "", perDay(h.steps, date: { $0.t }, value: { Double($0.steps) }, from: w1, to: today.addingTimeInterval(86_400)),
            perDay(h.steps, date: { $0.t }, value: { Double($0.steps) }, from: w2, to: w1), fmt: "%.0f", higherIsGood: true)
        let asleep = h.sleep.filter { $0.stage != .awake }
        add("Schlaf pro Nacht", "h", perDay(asleep, date: { $0.night }, value: { $0.end.timeIntervalSince($0.start) / 3600 }, from: w1, to: today.addingTimeInterval(86_400)),
            perDay(asleep, date: { $0.night }, value: { $0.end.timeIntervalSince($0.start) / 3600 }, from: w2, to: w1), fmt: "%.1f", higherIsGood: true)
        add("Ruhepuls", "BPM", avg(live.restingHR.filter { $0.t >= w1 }.map(\.v)), avg(live.restingHR.filter { $0.t >= w2 && $0.t < w1 }.map(\.v)), fmt: "%.0f", higherIsGood: false)
        let n = NutritionStore.shared
        let k1 = (0..<7).map { n.totals(on: cal.date(byAdding: .day, value: -$0, to: today)!).kcal }.filter { $0 > 0 }
        let k2 = (7..<14).map { n.totals(on: cal.date(byAdding: .day, value: -$0, to: today)!).kcal }.filter { $0 > 0 }
        add("Gegessen pro Tag", "kcal", avg(k1), avg(k2), fmt: "%.0f", higherIsGood: nil)
        let wt1 = avg(n.weights.filter { $0.date >= w1 }.map(\.kg)), wt2 = avg(n.weights.filter { $0.date >= w2 && $0.date < w1 }.map(\.kg))
        let losing = (n.goals.targetKg ?? 0) < (n.latestKg ?? 0)
        add("Gewicht", "kg", wt1, wt2, fmt: "%.1f", higherIsGood: n.goals.targetKg == nil ? nil : !losing)
        let b = Badges.shared
        let trainDays = (0..<7).filter { b.days[Badges.Kind.workout.rawValue]?.contains(dayKey(cal.date(byAdding: .day, value: -$0, to: today)!)) ?? false }.count
        out.append(Line(title: "Trainingstage", now: "\(trainDays) von 7", change: "", good: trainDays >= 3))
        return out
    }

    static func dayKey(_ d: Date) -> String { let c = Calendar.current.dateComponents([.year, .month, .day], from: d); return "\(c.year!)-\(c.month!)-\(c.day!)" }

    static func notificationText(_ lines: [Line]) -> String {
        lines.prefix(5).map { "\($0.title): \($0.now)" + ($0.change.isEmpty || $0.change == "neu" ? "" : " (\($0.change))") }.joined(separator: " · ")
    }
}
