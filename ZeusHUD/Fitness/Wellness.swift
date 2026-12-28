import SwiftUI
import HealthKit
import UserNotifications

// MARK: Stimmung & Energie

struct MoodEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var mood: Int      // 1…5
    var energy: Int    // 1…5, 0 = nicht angegeben
    var note: String = ""
}

// MARK: Zyklus

struct CycleDay: Codable, Hashable {
    var date: Date     // Tagesbeginn
    var flow: Int      // 1 leicht, 2 mittel, 3 stark
}

// MARK: Medikamente

struct Medication: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var dose: String = ""
    var minutes: [Int]          // Uhrzeiten als Minuten seit Mitternacht
    var on = true
    /// Stück in der Packung, nil = wird nicht mitgezählt
    var stock: Double?
    /// Stück je Einnahme, nil = 1
    var per: Double?
    /// Ab wann der Verlauf zählt
    var since: Date?
}

@MainActor
final class Wellness: ObservableObject {
    static let shared = Wellness()

    @Published private(set) var moods: [MoodEntry] = Storage.load("mood.json", as: [MoodEntry].self) ?? []
    @Published private(set) var cycle: [CycleDay] = Storage.load("cycle.json", as: [CycleDay].self) ?? []
    @Published private(set) var meds: [Medication] = Storage.load("meds.json", as: [Medication].self) ?? []
    /// Genommen: Tag („2026-12-21“) → „Medikament-Minuten“
    @Published private(set) var log: [String: Set<String>] = Storage.load("meds-log.json", as: [String: Set<String>].self) ?? Wellness.firstLog()
    @Published var cycleOn: Bool = UserDefaults.standard.bool(forKey: "cycle.on") {
        didSet { UserDefaults.standard.set(cycleOn, forKey: "cycle.on") }
    }
    private let cal = Calendar.current

    /// Vorher stand in meds-taken.json nur die letzte Einnahme
    private static func firstLog() -> [String: Set<String>] {
        var out: [String: Set<String>] = [:]
        for (k, d) in Storage.load("meds-taken.json", as: [String: Date].self) ?? [:] { out[dayKey(d), default: []].insert(k) }
        return out
    }

    private init() {
        // Bei älteren Einträgen zählt der Verlauf ab heute
        if meds.contains(where: { $0.since == nil }) {
            for i in meds.indices where meds[i].since == nil { meds[i].since = cal.startOfDay(for: Date()) }
            Storage.save(meds, "meds.json")
        }
    }

    // Stimmung
    /// `energy` 0 = nicht angegeben. Wahr, wenn es dafür Punkte gab: Ändern oder neu Eintragen am selben Tag zählt nicht noch einmal.
    @discardableResult
    func addMood(_ m: Int, energy e: Int, note: String) -> Bool {
        moods.removeAll { cal.isDateInToday($0.date) }
        moods.append(MoodEntry(date: Date(), mood: m, energy: e, note: String(note.prefix(200))))
        moods.sort { $0.date < $1.date }
        Storage.save(moods, "mood.json")
        let day = Self.dayKey(Date()), first = UserDefaults.standard.string(forKey: "xp.mood") != day
        if first { UserDefaults.standard.set(day, forKey: "xp.mood"); XP.shared.add(5, "Stimmung eingetragen") }
        return first
    }
    func removeMood(_ m: MoodEntry) { moods.removeAll { $0.id == m.id }; Storage.save(moods, "mood.json") }
    func setNote(_ m: MoodEntry, _ note: String) {
        guard let i = moods.firstIndex(where: { $0.id == m.id }) else { return }
        moods[i].note = String(note.prefix(200))
        Storage.save(moods, "mood.json")
    }
    var todayMood: MoodEntry? { moods.last { cal.isDateInToday($0.date) } }

    /// Einfache Zusammenhänge: Stimmung/Energie an Tagen mit gutem vs. schlechtem Schlaf und mit/ohne Training
    func insights(history h: HistoryData) -> [String] {
        guard moods.count >= 5 else { return ["Trag ein paar Tage deine Stimmung ein, dann zeigt dir DigiFit Zusammenhänge mit Schlaf und Training."] }
        var out: [String] = []
        let nights = h.sleepHours(from: (moods.map(\.date).min() ?? Date()).addingTimeInterval(-2 * 86_400))
        func sleepH(_ d: Date) -> Double { nights[cal.startOfDay(for: d)] ?? 0 }
        let rated = moods.filter { $0.energy > 0 }, good = rated.filter { sleepH($0.date) >= 7 }, bad = rated.filter { let s = sleepH($0.date); return s > 0 && s < 6.5 }
        func avg(_ l: [MoodEntry], _ k: KeyPath<MoodEntry, Int>) -> Double { l.isEmpty ? 0 : Double(l.map { $0[keyPath: k] }.reduce(0, +)) / Double(l.count) }
        if good.count >= 2 && bad.count >= 2 {
            let d = avg(good, \.energy) - avg(bad, \.energy)
            if abs(d) >= 0.4 {
                out.append(String(format: "Nach 7+ Stunden Schlaf ist deine Energie im Schnitt %.1f Punkte %@.", locale: german, abs(d), d > 0 ? "höher" : "niedriger"))
            }
        }
        let trained = Badges.shared.days["workout"] ?? []
        func k(_ d: Date) -> String { let c = cal.dateComponents([.year, .month, .day], from: d); return "\(c.year!)-\(c.month!)-\(c.day!)" }
        let withW = moods.filter { trained.contains(k($0.date)) }, without = moods.filter { !trained.contains(k($0.date)) }
        if withW.count >= 2 && without.count >= 2 {
            let d = avg(withW, \.mood) - avg(without, \.mood)
            if abs(d) >= 0.4 {
                out.append(String(format: "An Trainingstagen ist deine Stimmung im Schnitt %.1f Punkte %@.", locale: german, abs(d), d > 0 ? "besser" : "schlechter"))
            }
        }
        let last7 = moods.suffix(7)
        if last7.count >= 5 && avg(Array(last7), \.mood) <= 2.2 {
            out.append("Deine Stimmung war die letzten Tage oft niedrig. Wenn das länger anhält, sprich gern mit jemandem, dem du vertraust, oder mit deiner Hausärztin bzw. deinem Hausarzt.")
        }
        return out.isEmpty ? ["Noch kein deutlicher Zusammenhang. Weiter eintragen!"] : out
    }

    // Zyklus
    func setFlow(_ flow: Int, on day: Date) {
        let d = cal.startOfDay(for: day)
        cycle.removeAll { $0.date == d }
        if flow > 0 { cycle.append(CycleDay(date: d, flow: flow)) }
        cycle.sort { $0.date < $1.date }
        Storage.save(cycle, "cycle.json")
    }
    func flow(on day: Date) -> Int { cycle.first { $0.date == cal.startOfDay(for: day) }?.flow ?? 0 }

    /// Erste Tage jeder Periode (Lücke von mehr als 2 Tagen = neue Periode)
    var periodStarts: [Date] {
        var out: [Date] = []
        var last: Date?
        for c in cycle {
            if let l = last, c.date.timeIntervalSince(l) <= 2.5 * 86_400 { last = c.date; continue }
            out.append(c.date); last = c.date
        }
        return out
    }
    var cycleLength: Int {
        let s = periodStarts
        guard s.count >= 2 else { return 28 }
        let gaps = zip(s, s.dropFirst()).map { daysBetween($0, $1) }.filter { (18...45).contains($0) }
        return gaps.isEmpty ? 28 : Int((Double(gaps.suffix(6).reduce(0, +)) / Double(gaps.suffix(6).count)).rounded())
    }
    var cycleDay: Int? {
        guard let s = periodStarts.last else { return nil }
        return daysBetween(s, Date()) + 1
    }
    /// Kalendertage: Bei der Zeitumstellung fehlt oder doppelt sich sonst einer
    private func daysBetween(_ a: Date, _ b: Date) -> Int { cal.dateComponents([.day], from: cal.startOfDay(for: a), to: cal.startOfDay(for: b)).day ?? 0 }
    var nextPeriod: Date? { periodStarts.last.map { cal.date(byAdding: .day, value: cycleLength, to: $0)! } }
    var phase: (name: String, tip: String)? {
        guard let d = cycleDay else { return nil }
        let len = cycleLength
        switch d {
        case ...5: return ("Menstruation", "Energie oft niedriger. Lockeres Training, Mobility und genug Eisen tun gut.")
        case ...(len / 2 - 2): return ("Follikelphase", "Viele fühlen sich jetzt kräftig. Guter Zeitpunkt für harte Einheiten und Kraftrekorde.")
        case ...(len / 2 + 1): return ("Eisprung (geschätzt)", "Leistung oft hoch. Achte auf gutes Aufwärmen.")
        default: return ("Lutealphase", "Puls und Temperatur können etwas höher sein, Erholung braucht länger. Etwas mehr Schlaf einplanen.")
        }
    }

    /// Periodentage aus Apple Health übernehmen (nur lesen)
    func importCycleFromHealth() async -> Int {
        guard HKHealthStore.isHealthDataAvailable(), let t = HKCategoryType.categoryType(forIdentifier: .menstrualFlow) else { return 0 }
        let store = HealthExporter.shared.store
        try? await store.requestAuthorization(toShare: [], read: [t])
        let start = cal.date(byAdding: .year, value: -2, to: Date())!
        let samples: [HKCategorySample] = await withCheckedContinuation { c in
            let q = HKSampleQuery(sampleType: t, predicate: HKQuery.predicateForSamples(withStart: start, end: Date()),
                                  limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, s, _ in c.resume(returning: (s as? [HKCategorySample]) ?? []) }
            store.execute(q)
        }
        var n = 0
        for s in samples where s.value != 5 {  // 5 = keine Blutung
            let flow: Int
            switch s.value {
            case 4: flow = 3   // stark
            case 3: flow = 2   // mittel
            default: flow = 1
            }
            if self.flow(on: s.startDate) == 0 { setFlow(flow, on: s.startDate); n += 1 }
        }
        return n
    }

    // Medikamente & Supplements
    func saveMed(_ new: Medication) {
        var m = new
        if m.since == nil { m.since = cal.startOfDay(for: Date()) }
        // Entfernte Uhrzeiten oder ausgeschaltete Erinnerung: nichts Offenes stehen lassen
        if let old = meds.first(where: { $0.id == m.id }) { old.minutes.filter { !m.on || !m.minutes.contains($0) }.forEach { MedReminder.clear(old, $0) } }
        if let i = meds.firstIndex(where: { $0.id == m.id }) { meds[i] = m } else { meds.append(m) }
        Storage.save(meds, "meds.json")
        MedReminder.plan(m)
    }
    func deleteMed(_ m: Medication) {
        meds.removeAll { $0.id == m.id }
        Storage.save(meds, "meds.json")
        MedReminder.remove(m)
    }
    private func key(_ m: Medication, _ mins: Int) -> String { "\(m.id)-\(mins)" }
    private static func dayKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    /// Am Tag von `day` genommen?
    func isTaken(_ m: Medication, _ mins: Int, day: Date = Date()) -> Bool { log[Self.dayKey(day)]?.contains(key(m, mins)) ?? false }
    func markTaken(_ m: Medication, _ mins: Int) { setTaken(m, mins, !isTaken(m, mins)) }

    /// `due`: für wann die Einnahme geplant war. Liegt das am Vortag, bleibt die Einnahme von heute offen.
    func setTaken(_ m: Medication, _ mins: Int, _ on: Bool, due: Date = Date()) {
        if on { MedReminder.clear(m, mins) }
        guard isTaken(m, mins, day: due) != on else { return }
        let k = key(m, mins), day = Self.dayKey(due), first = Self.dayKey(cal.date(byAdding: .day, value: -60, to: Date()) ?? .distantPast)
        var l = log
        if on { l[day, default: []].insert(k) } else { l[day]?.remove(k) }
        log = l.filter { $0.key >= first && !$0.value.isEmpty }
        Storage.save(log, "meds-log.json")
        // Die Packung zählt mit, Zurücknehmen legt die Tabletten wieder hinein
        guard let i = meds.firstIndex(where: { $0.id == m.id }), let stock = meds[i].stock else { return }
        let left = on ? stock - (meds[i].per ?? 1) : stock + (meds[i].per ?? 1)
        meds[i].stock = max(0, (left * 1000).rounded() / 1000)
        Storage.save(meds, "meds.json")
        // Die Mitteilungen wiederholen sich mit festem Text, deshalb neu planen, sobald er sich ändert
        MedReminder.plan(meds[i])
    }

    /// Vorrat, nil = wird nicht mitgezählt
    func stock(_ m: Medication) -> MedStock.Info? {
        m.stock.map { MedStock.info(stock: $0, per: m.per ?? 1, times: m.minutes.count, open: m.minutes.filter { !isTaken(m, $0) }.count) }
    }

    /// Die letzten 7 Tage, der älteste zuerst: genommen und geplant. nil = da gab es das Medikament hier noch nicht.
    /// Heute zählt nur, was schon fällig oder genommen ist.
    func week(_ m: Medication, now: Date = Date()) -> [(had: Int, planned: Int)?] {
        let today = cal.startOfDay(for: now), minute = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        return (0..<7).map { i -> (had: Int, planned: Int)? in
            let day = cal.date(byAdding: .day, value: i - 6, to: today) ?? today
            let had = min(m.minutes.count, (log[Self.dayKey(day)] ?? []).filter { $0.hasPrefix("\(m.id)-") }.count)
            if day < m.since ?? .distantPast && had == 0 { return nil }
            return (had: had, planned: i < 6 ? m.minutes.count : m.minutes.filter { $0 <= minute || isTaken(m, $0, day: now) }.count)
        }
    }

    #if targetEnvironment(simulator)
    /// Beispieltage für die Bilder, ohne etwas zu speichern
    func demo() {
        let today = cal.startOfDay(for: Date())
        func day(_ back: Int) -> Date { cal.date(byAdding: .day, value: -back, to: today) ?? today }
        let notes = [1: "Guter Lauf mit Jana", 4: "Viel Stress bei der Arbeit"]
        moods = [3, 4, 2, 3, 4, 5, 2, 4, 4, 5].enumerated().map { i, m in
            MoodEntry(date: day(9 - i).addingTimeInterval(8 * 3600), mood: m, energy: max(1, m - i % 2), note: notes[9 - i] ?? "")
        }
        meds = [Medication(name: "Magnesium", dose: "300 mg", minutes: [480, 1200], stock: 9, since: day(5)),
                Medication(name: "Vitamin D", dose: "1 Tablette", minutes: [480], stock: 46, since: day(20))]
        log = [:]
        for n in 0..<7 {
            for m in meds { for t in m.minutes where (n > 0 || t < 720) && !(n == 3 && t > 720) && !(n == 0 && m.minutes.count == 1) { log[Self.dayKey(day(n)), default: []].insert(key(m, t)) } }
        }
    }
    #endif
}

// MARK: Level & XP

@MainActor
final class XP: ObservableObject {
    static let shared = XP()
    @Published private(set) var points: Int = UserDefaults.standard.integer(forKey: "xp.points")
    @Published private(set) var log: [String] = UserDefaults.standard.stringArray(forKey: "xp.log") ?? []

    /// Level n braucht insgesamt 100·n·(n−1)/2 XP (1: 0, 2: 100, 3: 300, 4: 600 …)
    static func need(_ level: Int) -> Int { 100 * level * (level - 1) / 2 }
    /// Chef-Konto (Admin im Backoffice): höchstes Level und alles frei. Nur Anzeige auf diesem iPhone, die echten XP zählen darunter normal weiter.
    @Published private(set) var boss = UserDefaults.standard.bool(forKey: "pro.boss")
    func setBoss(_ on: Bool) {
        guard on != boss, !Screenshots.active else { return }
        boss = on
        UserDefaults.standard.set(on, forKey: "pro.boss")
    }
    static let maxLevel = 100
    var levelText: String { boss ? "MAX" : "\(level)" }
    var pointsText: String { boss ? "∞ XP" : points.formatted(.number.locale(german)) + " XP" }
    /// „Noch 120 XP bis Level 5“
    var nextText: String { boss ? "Alles freigeschaltet, Chef" : "Noch \((Self.need(level + 1) - points).formatted(.number.locale(german))) XP bis Level \(level + 1)" }
    var level: Int { if boss { return Self.maxLevel }; var l = 1; while points >= Self.need(l + 1) { l += 1 }; return l }
    var progress: Double {
        if boss { return 1 }
        let a = Self.need(level), b = Self.need(level + 1)
        return Double(points - a) / Double(max(1, b - a))
    }
    var title: String {
        switch level {
        case ..<3: return "Einsteiger"
        case ..<6: return "Aktiv"
        case ..<10: return "Athlet"
        case ..<15: return "Profi"
        case ..<25: return "Elite"
        default: return "Legende"
        }
    }

    func add(_ n: Int, _ why: String) {
        let before = level
        points += n
        UserDefaults.standard.set(points, forKey: "xp.points")
        log.insert("+\(n) XP · \(why)", at: 0); log = Array(log.prefix(30))
        UserDefaults.standard.set(log, forKey: "xp.log")
        if level > before {
            let unlocked = HeartStyle.allCases.filter { Self.unlockLevel($0) == level }.map(\.label)
            Notifier.shared.post("⭐️ Level \(level): \(title)", unlocked.isEmpty ? "Weiter so!" : "Neuer Herz-Stil freigeschaltet: \(unlocked.joined(separator: ", "))", id: "xp")
        }
    }

    func workout(minutes: Double, meters: Double) {
        let n = Int(minutes * 2) + Int(meters / 1000 * 5)
        if n > 0 { add(min(n, 400), "Training") }
        Adventures.shared.addMeters(meters)
    }

    /// Einmal am Tag: Ziele erreicht
    func daily(steps: Int?, goal: Int) {
        let key = "xp.day.\(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970)"
        guard let s = steps, s >= goal, !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        add(30, "Schrittziel")
        let streak = Badges.shared.streak(.steps)
        if streak >= 3 { add(min(streak, 30) * 2, "Serie \(streak) Tage") }
    }

    static func unlockLevel(_ s: HeartStyle) -> Int {
        switch s {
        case .mech, .circuit, .real, .classic: return 1
        case .holo: return 3
        case .grid: return 5
        case .neon: return 8
        case .shatter: return 12
        }
    }
    func unlocked(_ s: HeartStyle) -> Bool { level >= Self.unlockLevel(s) }
    /// Tipp auf ein gesperrtes Herz: sagen, wie weit es noch ist
    func tellLocked(_ s: HeartStyle) {
        let need = Self.unlockLevel(s)
        Router.shared.flash("Ab Level \(need). Dir fehlen noch \((Self.need(need) - points).formatted(.number.locale(german))) XP.")
    }
}

// MARK: Virtuelle Strecken

struct Adventure: Identifiable, Hashable {
    let id: String
    let name: String
    let icon: String
    let km: Double
    let stops: [(Double, String)]
    static func == (a: Adventure, b: Adventure) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

@MainActor
final class Adventures: ObservableObject {
    static let shared = Adventures()
    static let all: [Adventure] = [
        Adventure(id: "alpen", name: "Alpenüberquerung", icon: "🏔", km: 245,
                  stops: [(0, "Oberstdorf"), (35, "Memminger Hütte"), (70, "Zams"), (110, "Braunschweiger Hütte"), (150, "Vent"), (185, "Similaunhütte"), (215, "Meran"), (245, "Bozen")]),
        Adventure(id: "jakob", name: "Jakobsweg (Camino Francés)", icon: "🐚", km: 780,
                  stops: [(0, "Saint-Jean-Pied-de-Port"), (70, "Pamplona"), (180, "Logroño"), (300, "Burgos"), (480, "León"), (600, "Ponferrada"), (700, "Sarria"), (780, "Santiago de Compostela")]),
        Adventure(id: "rhein", name: "Rhein: Quelle bis Nordsee", icon: "🌊", km: 1230,
                  stops: [(0, "Tomasee"), (180, "Bodensee"), (380, "Basel"), (560, "Mannheim"), (690, "Mainz"), (860, "Köln"), (1000, "Duisburg"), (1230, "Hoek van Holland")]),
        Adventure(id: "zugspitze", name: "Zugspitze in Höhenmetern ×10", icon: "⛰", km: 30,
                  stops: [(0, "Garmisch"), (10, "Partnachklamm"), (20, "Reintalangerhütte"), (30, "Gipfel 2962 m")]),
        Adventure(id: "berlin", name: "Berlin bis München", icon: "🚴", km: 585,
                  stops: [(0, "Berlin"), (150, "Leipzig"), (280, "Hof"), (390, "Nürnberg"), (480, "Ingolstadt"), (585, "München")]),
    ]

    @Published var activeID: String? = UserDefaults.standard.string(forKey: "adv.id") { didSet { UserDefaults.standard.set(activeID, forKey: "adv.id") } }
    @Published private(set) var meters: Double = UserDefaults.standard.double(forKey: "adv.m")
    @Published private(set) var done: [String] = UserDefaults.standard.stringArray(forKey: "adv.done") ?? []
    private var stepMetersCounted: Double = UserDefaults.standard.double(forKey: "adv.steps")
    private var stepDay: Double = UserDefaults.standard.double(forKey: "adv.stepday")

    var active: Adventure? { Self.all.first { $0.id == activeID } }
    var km: Double { meters / 1000 }

    func start(_ a: Adventure) {
        activeID = a.id; meters = 0; stepMetersCounted = 0
        stepDay = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        save()
    }

    /// GPS-/Trainingsstrecke
    func addMeters(_ m: Double) { guard m > 0, active != nil else { return }; advance(m) }

    /// Schritte der Uhr: Zuwachs des Tages zählt (Meter aus den Schritt-Blöcken)
    func syncSteps(todayMeters: Double) {
        guard active != nil else { return }
        let today = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        if today != stepDay { stepDay = today; stepMetersCounted = 0 }
        let delta = todayMeters - stepMetersCounted
        if delta > 0 { stepMetersCounted = todayMeters; advance(delta) }
    }

    private func advance(_ m: Double) {
        guard let a = active else { return }
        let before = km
        meters += m
        for s in a.stops where s.0 > before && s.0 <= km {
            Notifier.shared.post("\(a.icon) \(s.1) erreicht!", String(format: "%.0f von %.0f km auf „%@“.", locale: german, s.0, a.km, a.name), id: "adv")
            XP.shared.add(25, "Etappe \(s.1)")
        }
        if km >= a.km && !done.contains(a.id) {
            done.append(a.id)
            Notifier.shared.post("🏁 \(a.name) geschafft!", "Alle \(Int(a.km)) km. Wahnsinn!", id: "adv")
            XP.shared.add(200, a.name)
        }
        save()
    }

    private func save() {
        let d = UserDefaults.standard
        d.set(meters, forKey: "adv.m"); d.set(done, forKey: "adv.done")
        d.set(stepMetersCounted, forKey: "adv.steps"); d.set(stepDay, forKey: "adv.stepday")
    }
}

// MARK: Ansichten

struct WellnessView: View {
    @EnvironmentObject var w: WatchManager
    @ObservedObject private var well = Wellness.shared
    @Environment(\.palette) var pal
    @State var tab: Int = 0
    init(tab: Int = 0) { _tab = State(initialValue: tab) }

    var body: some View {
        ZStack {
            HUDBackground()
            VStack(spacing: 10) {
                Picker("", selection: $tab) {
                    Text("Stimmung").tag(0); Text("Zyklus").tag(1); Text("Medikamente").tag(2)
                }.pickerStyle(.segmented).padding(.horizontal, 16).padding(.top, 8)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        switch tab {
                        case 0: MoodPanel()
                        case 1: CyclePanel()
                        default: MedsPanel()
                        }
                    }.padding(16)
                }
            }
        }
        .navigationTitle("Wohlbefinden")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private let faces = ["😞", "🙁", "😐", "🙂", "😄"]

struct MoodPanel: View {
    @EnvironmentObject var w: WatchManager
    @ObservedObject private var well = Wellness.shared
    @Environment(\.palette) var pal
    // Energie und Notiz warten hier, bis ein Gesicht gewählt ist. Dann speichert jeder Tipp sofort.
    @State private var energy = 0
    @State private var note = ""
    private let bolts = ["🪫", "😴", "⚡️", "⚡️⚡️", "🚀"]

    var body: some View {
        let today = well.todayMood, text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 12) {
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    Label2(text: today == nil ? "Wie geht’s dir heute? Ein Tipp genügt." : "Heute eingetragen. Zum Ändern neu tippen.")
                    scale("Stimmung", faces, today?.mood ?? 0) { save($0) }
                    scale("Energie", bolts, energy) { energy = $0; if let today { save(today.mood) } }
                    TextField("Notiz (optional)", text: $note).textFieldStyle(HUDFieldStyle())
                    if let today {
                        if text != today.note {
                            Button("Notiz speichern") { save(today.mood); hideKeyboard(); Router.shared.flash("Gespeichert") }.buttonStyle(HUDButtonStyle(filled: true))
                        }
                    } else if energy > 0 || !text.isEmpty {
                        Text("Tippe noch auf ein Gesicht, dann wird alles gespeichert.").font(HUDFont.body(14)).foregroundColor(Palette.amber)
                    }
                }
            }
            Panel {
                VStack(alignment: .leading, spacing: 6) {
                    Label2(text: "Letzte 14 Tage")
                    if well.moods.isEmpty { Text("Noch keine Einträge. Ein Tipp am Tag reicht.").font(HUDFont.body(15)).foregroundColor(Palette.dim) }
                    else { MoodChart(moods: well.moods) }
                }
            }
            GoodPanel()
            MoodNotes { m in if m.id == well.todayMood?.id { note = "" } }
            Panel {
                VStack(alignment: .leading, spacing: 6) {
                    Label2(text: "Zusammenhänge")
                    ForEach(well.insights(history: w.history), id: \.self) { Text("• " + $0).font(HUDFont.body(14)) }
                    Text("Hinweise, keine Diagnose.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                }
            }
        }
        .onAppear { if let t = well.todayMood { energy = t.energy; note = t.note } }
    }

    private func save(_ mood: Int) {
        let new = well.todayMood == nil, xp = well.addMood(mood, energy: energy, note: note.trimmingCharacters(in: .whitespacesAndNewlines))
        if new { Router.shared.flash(xp ? "Gespeichert. +5 XP" : "Gespeichert") { if let t = well.todayMood { well.removeMood(t) }; energy = 0 } } else { Haptic.tap() }
    }

    private func scale(_ title: String, _ icons: [String], _ value: Int, _ pick: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(HUDFont.body(14)).foregroundColor(Palette.dim)
            HStack(spacing: 6) {
                ForEach(1...5, id: \.self) { i in
                    Button { pick(i) } label: {
                        Text(icons[i - 1]).font(HUDFont.ui(24)).frame(maxWidth: .infinity, minHeight: 44)
                            .background(RoundedRectangle(cornerRadius: 12).fill(value == i ? pal.accent.opacity(0.35) : Palette.fill))
                    }
                    .buttonStyle(SoftPress()).accessibilityLabel("\(title) \(i) von 5").accessibilityAddTraits(value == i ? .isSelected : [])
                }
            }
        }
    }
}

/// Frühere Notizen zum Nachlesen, die neueste zuerst
private struct MoodNotes: View {
    let cleared: (MoodEntry) -> Void
    @ObservedObject private var well = Wellness.shared
    @State private var shown = 5

    var body: some View {
        let list = Array(well.moods.filter { !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.reversed())
        if !list.isEmpty {
            Panel {
                VStack(alignment: .leading, spacing: 4) {
                    Label2(text: "Deine Notizen")
                    ForEach(list.prefix(shown)) { m in
                        HStack(spacing: 12) {
                            Text(faces[min(4, max(0, m.mood - 1))]).font(.system(size: 24)).accessibilityLabel("Stimmung \(m.mood) von 5")
                            VStack(alignment: .leading, spacing: 1) {
                                Text(day(m.date)).font(HUDFont.body(13)).foregroundColor(Palette.dim)
                                Text(m.note).font(HUDFont.body(15)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                            DeleteCross("Notiz löschen") { well.setNote(m, ""); cleared(m); Router.shared.flash("Notiz gelöscht") { well.setNote(m, m.note) } }
                        }
                    }
                    if list.count > shown { Button("Mehr zeigen") { shown += 20 }.buttonStyle(HUDButtonStyle()) }
                }
            }
        }
    }
    private func day(_ d: Date) -> String {
        let cal = Calendar.current, f = Date.FormatStyle(locale: german).day().month(.abbreviated)
        return cal.isDateInToday(d) ? "Heute" : d.formatted(cal.isDate(d, equalTo: Date(), toGranularity: .year) ? f.weekday(.abbreviated) : f.year())
    }
}

struct CyclePanel: View {
    @ObservedObject private var well = Wellness.shared
    @Environment(\.palette) var pal
    @State private var info = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Panel {
                Toggle(isOn: $well.cycleOn) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Zyklus-Tracking nutzen").font(HUDFont.body(16))
                        Text("Bleibt nur auf deinem iPhone und wird nicht hochgeladen. Auf ein neues Handy kommt es nur mit deiner eigenen Umzugsdatei.").font(HUDFont.body(12)).foregroundColor(Palette.dim)
                    }
                }.tint(pal.accent)
            }
            if well.cycleOn {
                Panel {
                    VStack(alignment: .leading, spacing: 6) {
                        if let d = well.cycleDay, let p = well.phase {
                            Text("Zyklustag \(d) · \(p.name)").font(HUDFont.display(16)).foregroundColor(pal.accent)
                            Text(p.tip).font(HUDFont.body(14))
                            if let n = well.nextPeriod, n < Calendar.current.startOfDay(for: Date()) {
                                Text("Deine Periode war etwa am \(n.formatted(.dateTime.day().month(.wide))) erwartet (Ø \(well.cycleLength) Tage). Ist sie da, trag unten den ersten Tag ein.")
                                    .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                            } else if let n = well.nextPeriod {
                                Text("Nächste Periode etwa am \(n.formatted(.dateTime.weekday(.wide).day().month())) (Ø \(well.cycleLength) Tage)")
                                    .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                            }
                        } else {
                            Text("Trag den ersten Tag deiner Periode ein oder übernimm sie aus Apple Health.").font(HUDFont.body(14))
                        }
                        Text("Schätzung, keine Verhütungsmethode und keine Diagnose.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    }
                }
                Panel {
                    VStack(alignment: .leading, spacing: 8) {
                        Label2(text: "Heute")
                        HStack(spacing: 6) {
                            ForEach([(0, "Keine"), (1, "Leicht"), (2, "Mittel"), (3, "Stark")], id: \.0) { f in
                                Button(f.1) { well.setFlow(f.0, on: Date()) }.buttonStyle(HUDButtonStyle(active: well.flow(on: Date()) == f.0))
                            }
                        }
                        Label2(text: "Letzte 5 Wochen")
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                            ForEach((0..<35).reversed(), id: \.self) { i in
                                let d = Calendar.current.date(byAdding: .day, value: -i, to: Date())!
                                let f = well.flow(on: d)
                                Button { well.setFlow(f == 0 ? 2 : 0, on: d) } label: {
                                    Text(d.formatted(.dateTime.day())).font(HUDFont.mono(10)).frame(maxWidth: .infinity, minHeight: 38)
                                        .background(RoundedRectangle(cornerRadius: 8).fill(f > 0 ? Palette.red.opacity(0.25 + Double(f) * 0.2) : Palette.fill))
                                        .foregroundColor(Palette.text)
                                }
                                .buttonStyle(SoftPress()).accessibilityLabel(d.formatted(.dateTime.day().month(.wide))).accessibilityValue(f > 0 ? "Periodentag" : "")
                            }
                        }
                        Text("Tippe einen Tag an, um ihn als Periodentag zu markieren.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    }
                }
                Button("Aus Apple Health übernehmen") {
                    Task { let n = await well.importCycleFromHealth(); info = n > 0 ? "\(n) Tage übernommen." : "Keine neuen Einträge in Apple Health gefunden." }
                }.buttonStyle(HUDButtonStyle())
                if !info.isEmpty { Text(info).font(HUDFont.body(14)).foregroundColor(Palette.green) }
            }
        }
    }
}

/// Stimmung und Energie der letzten 14 Tage: je Tag zwei schmale Balken von 1 bis 5, Tage ohne Eintrag bleiben als Punkt sichtbar
private struct MoodChart: View {
    let moods: [MoodEntry]
    @Environment(\.palette) private var pal
    private var days: [(date: Date, mood: MoodEntry?)] {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        return (0..<14).compactMap { cal.date(byAdding: .day, value: $0 - 13, to: today) }
            .map { d in (d, moods.last { cal.isDate($0.date, inSameDayAs: d) }) }
    }
    var body: some View {
        let mood = Hue.of(Hue.stress, pal), energy = Hue.day
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(days, id: \.date) { day in
                    VStack(spacing: 6) {
                        HStack(alignment: .bottom, spacing: 2) {
                            if let m = day.mood { bar(m.mood, mood); if m.energy > 0 { bar(m.energy, energy) } }
                            else { Circle().fill(Palette.fill).frame(width: 6, height: 6) }
                        }
                        .frame(height: 80, alignment: .bottom)
                        Text(day.date.formatted(.dateTime.day().locale(german))).font(HUDFont.mono(8)).foregroundColor(Palette.dim).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken(day.date, day.mood))
                }
            }
            HStack(spacing: 16) { key("Stimmung", mood); key("Energie", energy) }
        }
        .padding(.top, 4)
    }
    private func bar(_ v: Int, _ c: Color) -> some View {
        Capsule().fill(LinearGradient(colors: [Hue.light(c), c], startPoint: .top, endPoint: .bottom)).frame(width: 7, height: CGFloat(v) * 16)
    }
    private func key(_ t: String, _ c: Color) -> some View {
        HStack(spacing: 6) { Circle().fill(c).frame(width: 8, height: 8); Text(t).font(HUDFont.body(13)).foregroundColor(Palette.dim) }
    }
    private func spoken(_ d: Date, _ m: MoodEntry?) -> String {
        let day = d.formatted(.dateTime.day().month(.wide).locale(german))
        return m.map { "\(day): Stimmung \($0.mood) von 5" + ($0.energy > 0 ? ", Energie \($0.energy) von 5" : "") } ?? "\(day): kein Eintrag"
    }
}

struct MedsPanel: View {
    @ObservedObject private var well = Wellness.shared
    @Environment(\.palette) var pal
    @State private var editing: Medication?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if well.meds.isEmpty {
                Text("Zum Beispiel Vitamin D, Magnesium oder deine Tabletten. DigiFit erinnert dich zur eingestellten Uhrzeit, auch auf der Uhr.")
                    .font(HUDFont.body(15)).foregroundColor(Palette.dim)
            } else {
                // Jede Minute neu, damit Überfälliges auffällt
                TimelineView(.everyMinute) { t in MedsToday(now: t.date) }
                if well.meds.contains(where: \.on) { NotesOff() }
                ForEach(well.meds) { m in MedCard(med: m) { editing = m } }
            }
            Button { editing = Medication(name: "", minutes: [8 * 60]) } label: { Label("Medikament oder Supplement", systemImage: "plus") }.buttonStyle(HUDButtonStyle(filled: well.meds.isEmpty))
            Text("Erinnerungen ersetzen keine ärztliche Beratung. Dosis und Einnahme bitte mit Arzt oder Apotheke abklären.")
                .font(HUDFont.body(13)).foregroundColor(Palette.dim)
        }
        .sheet(item: $editing) { MedEditor(med: $0).environment(\.palette, pal) }
    }
}

/// Alles, was heute dran ist, nach Uhrzeit. Ein Tipp hakt ab.
private struct MedsToday: View {
    let now: Date
    @ObservedObject private var well = Wellness.shared
    @Environment(\.palette) private var pal
    private struct Dose: Identifiable { let med: Medication, minute: Int; var id: String { "\(med.id)-\(minute)" } }

    var body: some View {
        let all = well.meds.flatMap { m in m.minutes.map { Dose(med: m, minute: $0) } }.sorted { ($0.minute, $0.med.name.lowercased()) < ($1.minute, $1.med.name.lowercased()) }
        let done = all.filter { well.isTaken($0.med, $0.minute) }.count, minute = Calendar.current.component(.hour, from: now) * 60 + Calendar.current.component(.minute, from: now)
        Panel {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Label2(text: "Heute")
                    Spacer()
                    Text(done == all.count ? "Alles genommen" : "\(done) von \(all.count) genommen").font(HUDFont.body(14, bold: true)).foregroundColor(done == all.count ? Palette.green : Palette.dim)
                }.padding(.bottom, 4)
                ForEach(all) { row($0, on: well.isTaken($0.med, $0.minute), late: $0.minute < minute) }
            }
        }
    }

    private func row(_ d: Dose, on: Bool, late: Bool) -> some View {
        Button { Haptic.tap(); well.markTaken(d.med, d.minute) } label: {
            HStack(spacing: 12) {
                // Was schon dran war und noch offen ist, fällt auf
                Text(Today.clock(d.minute)).font(HUDFont.display(16)).monospacedDigit().foregroundColor(!on && late ? Palette.amber : Palette.dim).lineLimit(1).fixedSize()
                VStack(alignment: .leading, spacing: 1) {
                    Text(d.med.name).font(HUDFont.body(16, bold: true)).foregroundColor(on ? Palette.dim : Palette.text)
                    if !d.med.dose.isEmpty { Text(d.med.dose).font(HUDFont.body(13)).foregroundColor(Palette.dim) }
                }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 28)).foregroundColor(on ? pal.accent : Palette.dim)
            }.frame(minHeight: 52).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(Today.clock(d.minute)) Uhr, \(d.med.name) \(d.med.dose)").accessibilityValue(on ? "genommen" : "noch nicht genommen")
    }
}

private struct MedCard: View {
    let med: Medication
    let edit: () -> Void
    @ObservedObject private var well = Wellness.shared
    @Environment(\.palette) private var pal

    var body: some View {
        let times = med.minutes.sorted().map(Today.clock).joined(separator: ", ")
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    IconChip(symbol: "pills.fill", color: Hue.of(Dest.medis.color, pal), size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(med.name).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text)
                        Text([med.dose, times].filter { !$0.isEmpty }.joined(separator: " · ")).font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    }
                    Spacer(minLength: 0)
                    Button("Ändern", action: edit).buttonStyle(HUDButtonStyle()).frame(width: 100).accessibilityLabel("\(med.name) ändern")
                }
                MedWeek(week: well.week(med))
                if let s = well.stock(med) { Text(s.text).font(HUDFont.body(15)).foregroundColor(s.low ? Palette.amber : Palette.dim) }
                if !med.on { Text("Erinnerung aus").font(HUDFont.body(13)).foregroundColor(Palette.amber) }
            }
        }
    }
}

/// Die letzten 7 Tage: voll = alles genommen, halb = ein Teil, Ring = nichts, Strich = noch nicht eingetragen
private struct MedWeek: View {
    let week: [(had: Int, planned: Int)?]
    @Environment(\.palette) private var pal

    var body: some View {
        let had = week.reduce(0) { $0 + ($1?.had ?? 0) }, planned = week.reduce(0) { $0 + ($1?.planned ?? 0) }
        HStack(spacing: 0) {
            ForEach(week.indices, id: \.self) { i in
                VStack(spacing: 4) {
                    dot(week[i]).frame(width: 26, height: 26)
                    Text(name(i)).font(HUDFont.body(13, bold: i == 6)).foregroundColor(i == 6 ? Palette.text : Palette.dim)
                }.frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Letzte 7 Tage: \(had) von \(planned) Einnahmen genommen")
    }

    @ViewBuilder private func dot(_ d: (had: Int, planned: Int)?) -> some View {
        let color = Hue.of(Dest.medis.color, pal)
        if let d, d.planned > 0 {
            if d.had >= d.planned {
                Circle().fill(color).overlay(Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundColor(.white))
            } else {
                Circle().strokeBorder(d.had > 0 ? color : Palette.dim.opacity(0.6), lineWidth: 2).overlay(Circle().fill(d.had > 0 ? color : .clear).frame(width: 12, height: 12))
            }
        } else { Capsule().fill(Palette.dim.opacity(0.5)).frame(width: 10, height: 2) }
    }
    private func name(_ i: Int) -> String {
        let d = Calendar.current.date(byAdding: .day, value: i - 6, to: Date()) ?? Date()
        return String(d.formatted(Date.FormatStyle(locale: german).weekday(.abbreviated)).prefix(2))
    }
}

struct MedEditor: View {
    @State var med: Medication
    @ObservedObject private var well = Wellness.shared
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var newTime = Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: Date())!
    // Zahlen bleiben Text, bis gespeichert wird
    @State private var count: Bool
    @State private var stock: String
    @State private var per: String

    init(med m: Medication) {
        func text(_ v: Double) -> String { MedStock.num(v).replacingOccurrences(of: ".", with: "") }
        _med = State(initialValue: m); _count = State(initialValue: m.stock != nil)
        _stock = State(initialValue: m.stock.map(text) ?? ""); _per = State(initialValue: text(m.per ?? 1))
    }
    /// Zahl aus dem Feld, nil, wenn sie fehlt oder nicht passt
    private func number(_ s: String, _ fits: (Double) -> Bool) -> Double? {
        guard let v = Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")), fits(v) else { return nil }
        return v
    }

    var body: some View {
        let left = number(stock) { $0 >= 0 && $0 < 10_000 }, each = number(per) { $0 > 0 && $0 < 100 }
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Erinnerung").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Abbrechen") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                    }
                    TextField("Name, z. B. Vitamin D", text: $med.name).textFieldStyle(HUDFieldStyle())
                    TextField("Dosis, z. B. 1 Tablette", text: $med.dose).textFieldStyle(HUDFieldStyle())
                    Toggle("Erinnerung an", isOn: $med.on).tint(pal.accent).font(HUDFont.body(16))
                    Label2(text: "Uhrzeiten")
                    ForEach(med.minutes.sorted(), id: \.self) { t in
                        HStack {
                            Text(String(format: "%02d:%02d Uhr", t / 60, t % 60)).font(HUDFont.display(16))
                            Spacer()
                            Button("Entfernen") { med.minutes.removeAll { $0 == t } }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                        }
                    }
                    HStack {
                        DatePicker("", selection: $newTime, displayedComponents: .hourAndMinute).labelsHidden()
                        Button {
                            let c = Calendar.current.dateComponents([.hour, .minute], from: newTime)
                            let v = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                            if !med.minutes.contains(v) { med.minutes.append(v) }
                        } label: { Label("Uhrzeit", systemImage: "plus") }.accessibilityLabel("Uhrzeit hinzufügen").buttonStyle(HUDButtonStyle())
                    }
                    Group {
                        Toggle("Packung mitzählen", isOn: $count).tint(pal.accent).font(HUDFont.body(16))
                        if count {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) { Label2(text: "Stück noch da"); TextField("Z. B. 50", text: $stock).textFieldStyle(HUDFieldStyle()).keyboardType(.decimalPad).accessibilityLabel("Stück noch da") }
                                VStack(alignment: .leading, spacing: 4) { Label2(text: "Je Einnahme"); TextField("1", text: $per).textFieldStyle(HUDFieldStyle()).keyboardType(.decimalPad).accessibilityLabel("Stück je Einnahme") }
                            }
                            Text("Beim Abhaken zählt DigiFit herunter und sagt dir, bis wann die Packung reicht. Bei einer neuen Packung trägst du hier die neue Zahl ein.")
                                .font(HUDFont.body(13)).foregroundColor(Palette.dim).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    let ready = !med.name.trimmingCharacters(in: .whitespaces).isEmpty && !med.minutes.isEmpty && (!count || (left != nil && each != nil))
                    Button("Speichern") {
                        med.name = String(med.name.trimmingCharacters(in: .whitespaces).prefix(60)); med.dose = String(med.dose.trimmingCharacters(in: .whitespaces).prefix(60))
                        med.stock = count ? left : nil
                        if count { med.per = each }
                        well.saveMed(med); dismiss()
                    }
                    .buttonStyle(HUDButtonStyle(filled: true)).disabled(!ready)
                    if let old = well.meds.first(where: { $0.id == med.id }) {
                        Button("Löschen") { well.deleteMed(old); dismiss(); Router.shared.flash("\(old.name) entfernt") { well.saveMed(old) } }.buttonStyle(HUDButtonStyle(active: true))
                    }
                }.padding(16)
            }
        }
    }
}

struct LevelView: View {
    @EnvironmentObject var w: WatchManager
    @ObservedObject private var xp = XP.shared
    @ObservedObject private var adv = Adventures.shared
    @AppStorage("zeus.heartStyle") private var heart = HeartStyle.holo.rawValue
    @Environment(\.palette) var pal

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Panel {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline) {
                                Text("Level \(xp.levelText)").font(HUDFont.display(28, black: true)).foregroundColor(pal.accent)
                                Text(xp.title).font(HUDFont.display(14)).foregroundColor(Palette.text)
                                Spacer()
                                Text(xp.pointsText).font(HUDFont.mono(12)).foregroundColor(Palette.dim)
                            }
                            ProgressView(value: xp.progress).tint(pal.accent)
                            Text(xp.nextText).font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                            Text("XP gibt es für Trainings (2 pro Minute, 5 pro km), erreichte Schrittziele, Serien, Stimmungseinträge und Etappen.")
                                .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                        }
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 6) {
                            Label2(text: "Herz-Stile")
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) { ForEach(HeartStyle.allCases) { heartButton($0) } }
                            Text("Tipp auf ein Herz, um es zu nehmen.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                        }
                    }
                    SectionTitle(text: "Virtuelle Strecken")
                    if let a = adv.active { activeCard(a) }
                    ForEach(Adventures.all.filter { $0.id != adv.activeID }) { a in
                        Panel {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(a.icon) \(a.name)").font(HUDFont.body(16, bold: true))
                                    Text("\(Int(a.km)) km · \(a.stops.first!.1) → \(a.stops.last!.1)").font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                                    if adv.done.contains(a.id) { Label("geschafft", systemImage: "checkmark.circle.fill").font(HUDFont.mono(10)).foregroundColor(Palette.green) }
                                }
                                Spacer()
                                if let now = adv.active, adv.meters > 0, adv.km < now.km {
                                    AskButton(title: "Strecke wechseln?", text: "Dein Fortschritt auf „\(now.name)“ geht verloren.", yes: "Wechseln") { adv.start(a) } label: { Text("Starten") }
                                        .buttonStyle(HUDButtonStyle()).frame(width: 110)
                                } else { Button("Starten") { adv.start(a) }.buttonStyle(HUDButtonStyle()).frame(width: 110) }
                            }
                        }
                    }
                    if !xp.log.isEmpty {
                        SectionTitle(text: "Zuletzt")
                        ForEach(Array(xp.log.prefix(10).enumerated()), id: \.offset) { Text($0.element).font(HUDFont.mono(11)).foregroundColor(Palette.dim) }
                    }
                }.padding(16)
            }
        }
        .navigationTitle("Level & Abenteuer")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Ein Herz, das schon benutzt wird, bleibt auch unter seinem Level benutzbar
    private func heartButton(_ s: HeartStyle) -> some View {
        let used = s.rawValue == heart, free = used || xp.unlocked(s), need = XP.unlockLevel(s)
        return Button {
            if free { heart = s.rawValue } else { xp.tellLocked(s) }
        } label: {
            VStack(spacing: 4) {
                Circle().fill(Color(hex: s.c)).frame(width: 34, height: 34).opacity(free ? 1 : 0.35)
                    .overlay { if !free { Image(systemName: "lock.fill").font(.system(size: 13)).foregroundColor(Palette.text).accessibilityLabel("Gesperrt") } }
                    .overlay(Circle().inset(by: -4).stroke(Palette.text, lineWidth: used ? 2.5 : 0)).padding(4)
                Text(free ? s.label.capitalized : "Level \(need)").font(HUDFont.ui(12, .semibold)).foregroundColor(free ? Palette.text : Palette.dim).lineLimit(1).minimumScaleFactor(0.7)
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(PressScale()).accessibilityAddTraits(used ? .isSelected : [])
    }

    private func activeCard(_ a: Adventure) -> some View {
        let next = a.stops.first { $0.0 > adv.km }
        return Panel {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(a.icon) \(a.name)").font(HUDFont.display(15)).foregroundColor(pal.accent)
                ProgressView(value: min(1, adv.km / a.km)).tint(pal.accent)
                Text(String(format: "%.1f von %.0f km", locale: german, adv.km, a.km)).font(HUDFont.display(18)).foregroundColor(Palette.text)
                if let n = next { Text(String(format: "Nächste Etappe: %@ in %.1f km", locale: german, n.1, n.0 - adv.km)).font(HUDFont.body(14)) }
                HStack(spacing: 4) {
                    ForEach(a.stops, id: \.0) { s in
                        Circle().fill(s.0 <= adv.km ? pal.accent : Palette.dim.opacity(0.3)).frame(width: 10, height: 10)
                        if s.0 != a.stops.last!.0 { Rectangle().fill(s.0 < adv.km ? pal.accent.opacity(0.6) : Palette.dim.opacity(0.2)).frame(height: 2) }
                    }
                }
                Text("Schritte der Uhr und GPS-Trainings bringen dich voran.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                Button(adv.km >= a.km ? "Fertig" : "Abbrechen") {
                    let id = adv.activeID
                    adv.activeID = nil; Router.shared.flash("Strecke beendet") { adv.activeID = id }
                }.buttonStyle(HUDButtonStyle())
            }
        }
    }
}
