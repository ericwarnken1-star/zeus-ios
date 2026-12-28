import SwiftUI
import HealthKit
import CoreLocation
import UniformTypeIdentifiers

/// Import der Vergangenheit: alles aus Apple Health (auch von früher genutzten Apps und Geräten)
/// und Dateien aus anderen Apps (GPX/TCX von Strava, Garmin, Komoot …; CSV von MyFitnessPal, Yazio …).
enum HealthImporter {
    private static var store: HKHealthStore { HealthExporter.shared.store }
    private static let own = Bundle.main.bundleIdentifier ?? ""

    /// Stündliche Statistik einer Größe über den ganzen Zeitraum, ohne Werte, die diese App selbst geschrieben hat
    private static func hourly(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, sum: Bool) async -> [(Date, Double)] {
        let type = HKQuantityType(id)
        // eigene Quelle ausschließen
        let sources: Set<HKSource> = await withCheckedContinuation { c in
            let q = HKSourceQuery(sampleType: type, samplePredicate: nil) { _, s, _ in c.resume(returning: s ?? []) }
            store.execute(q)
        }
        let others = sources.filter { $0.bundleIdentifier != own }
        guard !others.isEmpty else { return [] }
        let pred = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: from, end: Date()),
            HKQuery.predicateForObjects(from: others),
        ])
        return await withCheckedContinuation { c in
            let q = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: pred,
                                                options: sum ? .cumulativeSum : .discreteAverage,
                                                anchorDate: Calendar.current.startOfDay(for: from), intervalComponents: DateComponents(hour: 1))
            q.initialResultsHandler = { _, res, _ in
                var out: [(Date, Double)] = []
                res?.enumerateStatistics(from: from, to: Date()) { st, _ in
                    let qn = sum ? st.sumQuantity() : st.averageQuantity()
                    if let v = qn?.doubleValue(for: unit), v > 0 { out.append((st.startDate, v)) }
                }
                c.resume(returning: out)
            }
            store.execute(q)
        }
    }

    private static func samples(_ type: HKSampleType, from: Date) async -> [HKSample] {
        await withCheckedContinuation { c in
            let q = HKSampleQuery(sampleType: type, predicate: HKQuery.predicateForSamples(withStart: from, end: Date()),
                                  limit: HKObjectQueryNoLimit, sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, s, _ in
                c.resume(returning: (s ?? []).filter { $0.sourceRevision.source.bundleIdentifier != own })
            }
            store.execute(q)
        }
    }

    struct Result { var hr = 0, steps = 0, sleep = 0, spo2 = 0, resting = 0, weights = 0, workouts = 0, firstDate: Date? }

    /// Liest bis zu `years` Jahre zurück
    @MainActor static func importAll(into w: WatchManager, years: Int = 10, progress: @escaping (String) -> Void) async throws -> Result {
        try await HealthExporter.shared.requestAuthorization()
        let from = Calendar.current.date(byAdding: .year, value: -years, to: Date())!
        var h = HistoryData()
        var live = LiveLog()
        var r = Result()
        let bpm = HKUnit.count().unitDivided(by: .minute())

        progress("Puls")
        let hrList = await hourly(.heartRate, unit: bpm, from: from, sum: false)
        h.hr = hrList.map { Sample(t: $0.0, v: $0.1.rounded()) }
        progress("Schritte")
        let distList = await hourly(.distanceWalkingRunning, unit: .meter(), from: from, sum: true)
        let kcalList = await hourly(.activeEnergyBurned, unit: .kilocalorie(), from: from, sum: true)
        let stepList = await hourly(.stepCount, unit: .count(), from: from, sum: true)
        var dist: [Date: Double] = [:], kcal: [Date: Double] = [:]
        for x in distList { dist[x.0] = x.1 }
        for x in kcalList { kcal[x.0] = x.1 }
        h.steps = stepList.map { StepBlock(t: $0.0, seconds: 3600, steps: Int($0.1), meters: dist[$0.0] ?? 0, kcal: kcal[$0.0] ?? 0) }
        progress("Sauerstoff")
        let spoList = await hourly(.oxygenSaturation, unit: .percent(), from: from, sum: false)
        h.spo2 = spoList.map { Sample(t: $0.0, v: ($0.1 * 100).rounded()) }
        progress("Ruhepuls")
        let restList = await samples(HKQuantityType(.restingHeartRate), from: from)
        live.restingHR = restList.compactMap {
            ($0 as? HKQuantitySample).map { Sample(t: $0.startDate, v: $0.quantity.doubleValue(for: bpm)) }
        }
        progress("Schlaf")
        // Mehrere Schlafquellen (Uhr, iPhone, Ringe …) nicht addieren: pro Nacht nur die Quelle mit dem meisten Schlaf
        let allSleep = await samples(HKCategoryType(.sleepAnalysis), from: from).compactMap { $0 as? HKCategorySample }
        func night(_ c: HKCategorySample) -> Int { ImportedDays.key(c.startDate.addingTimeInterval(12 * 3600)) }
        var best: [Int: (String, Double)] = [:]
        var totals: [Int: [String: Double]] = [:]
        for c in allSleep where c.value != HKCategoryValueSleepAnalysis.inBed.rawValue {
            totals[night(c), default: [:]][c.sourceRevision.source.bundleIdentifier, default: 0] += c.endDate.timeIntervalSince(c.startDate)
        }
        for (n, m) in totals { if let top = m.max(by: { $0.value < $1.value }) { best[n] = (top.key, top.value) } }
        let sleepList = allSleep.filter { best[night($0)]?.0 == $0.sourceRevision.source.bundleIdentifier }
        h.sleep = sleepList.compactMap { s -> SleepSegment? in
            guard let c = s as? HKCategorySample else { return nil }
            let stage: SleepStage
            switch HKCategoryValueSleepAnalysis(rawValue: c.value) {
            case .asleepDeep: stage = .deep
            case .asleepREM: stage = .rem
            case .awake: stage = .awake
            case .asleepCore, .asleepUnspecified: stage = .light
            default: return nil   // „im Bett“ überspringen
            }
            return SleepSegment(start: c.startDate, end: c.endDate, stage: stage)
        }
        progress("Gewicht")
        let weightList = await samples(HKQuantityType(.bodyMass), from: from)
        let weights = weightList.compactMap { s -> WeightEntry? in
            guard let q = s as? HKQuantitySample else { return nil }
            return WeightEntry(date: q.startDate, kg: q.quantity.doubleValue(for: .gramUnit(with: .kilo)), fatPercent: nil, source: s.sourceRevision.source.name)
        }
        NutritionStore.shared.importWeights(weights)
        progress("Trainings")
        let workoutList = await samples(HKObjectType.workoutType(), from: from)
        let workouts = workoutList.compactMap { $0 as? HKWorkout }
        let kg = NutritionStore.shared.latestKg ?? 75
        let logged = Self.logged(workouts, kg: kg)
        // Nur neue zählen, sonst wüchsen Rekorde und Kilometer mit jedem Import
        let fresh = WorkoutLog.addMany(logged)
        credit(fresh)

        r.hr = h.hr.count; r.steps = h.steps.count; r.sleep = h.sleep.count; r.spo2 = h.spo2.count
        r.resting = live.restingHR.count; r.weights = weights.count; r.workouts = fresh.count
        r.firstDate = [h.hr.first?.t, h.steps.first?.t, h.sleep.first?.t].compactMap { $0 }.min()
        w.importHistory(h, live: live)
        await Cloud.shared.sync(history: w.history, live: w.live, full: true)
        return r
    }

    private static func logged(_ workouts: [HKWorkout], kg: Double) -> [LoggedWorkout] {
        let bpm = HKUnit.count().unitDivided(by: .minute())
        return workouts.filter { $0.duration >= 60 }.map { wo -> LoggedWorkout in
            let sport = Sports.from(hk: wo.workoutActivityType), pulse = wo.statistics(for: HKQuantityType(.heartRate))
            let burned = (wo.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity() ?? wo.totalEnergyBurned)?.doubleValue(for: .kilocalorie()) ?? 0
            let pause = wo.endDate.timeIntervalSince(wo.startDate) - wo.duration
            return LoggedWorkout(kind: sport.id, start: wo.startDate, end: wo.endDate, kcal: burned > 0 ? burned : sport.met * kg * wo.duration / 3600,
                                 meters: wo.totalDistance?.doubleValue(for: .meter()),
                                 avgHR: pulse?.averageQuantity()?.doubleValue(for: bpm), maxHR: pulse?.maximumQuantity()?.doubleValue(for: bpm), paused: pause >= 1 ? pause : nil)
        }
    }

    /// Neue Trainings zählen auch für Rekorde und Abzeichen
    @MainActor private static func credit(_ fresh: [LoggedWorkout]) {
        for x in fresh {
            if let m = x.meters, m > 0, ["run", "cycle", "walk"].contains(x.kind) { Records.shared.noteRun(meters: m, seconds: x.seconds, splits: [], quiet: true) }
            if x.end > Date().addingTimeInterval(-30 * 86_400) { Badges.shared.record(.workout, on: x.start) }
        }
    }

    /// Nur Trainings und Gewicht seit `since`, für den automatischen Abruf. `gone`: Beginn gelöschter Trainings, die nicht wiederkommen sollen.
    /// nil: Apple Health antwortet nicht, zum Beispiel weil das iPhone gerade gesperrt wird.
    @MainActor static func importRecent(since: Date, gone: Set<Int>) async -> (workouts: Int, weights: Int)? {
        guard let found = await recent(HKObjectType.workoutType(), from: since), let scales = await recent(HKQuantityType(.bodyMass), from: since) else { return nil }
        let list = found.compactMap { $0 as? HKWorkout }.filter { !gone.contains(Int($0.startDate.timeIntervalSince1970)) }
        let running = [RunSession.shared.running ? RunSession.shared.start : nil, WatchManager.current?.workout.running == true ? WatchManager.current?.workout.start : nil].compactMap { $0 }.min()
        func ms(_ d: Date) -> Int { Int(d.timeIntervalSince1970 * 1000) }
        var fresh: [LoggedWorkout] = []
        // Dieselbe Runde zeichnen Uhr und DigiFit oft beide auf, sie zählt dann nur einmal. Läuft gerade ein Training, wartet der Rest bis zum nächsten Mal.
        for x in logged(list, kg: NutritionStore.shared.latestKg ?? 75).sorted(by: { $0.end.timeIntervalSince($0.start) > $1.end.timeIntervalSince($1.start) }) {
            if let running, x.end >= running { continue }
            if FlowRules.twin(ms(x.start), ms(x.end), WorkoutLog.all().map { (ms($0.start), ms($0.end)) }) { continue }
            fresh += WorkoutLog.addMany([x])
        }
        credit(fresh)
        let before = NutritionStore.shared.weights.count
        NutritionStore.shared.importWeights(scales.compactMap { $0 as? HKQuantitySample }.map {
            WeightEntry(date: $0.startDate, kg: $0.quantity.doubleValue(for: .gramUnit(with: .kilo)), fatPercent: nil, source: $0.sourceRevision.source.name)
        })
        return (fresh.count, NutritionStore.shared.weights.count - before)
    }

    /// Wie `samples`, unterscheidet aber „nichts da“ von „keine Antwort“ (nil)
    private static func recent(_ type: HKSampleType, from: Date) async -> [HKSample]? {
        await withCheckedContinuation { c in
            let q = HKSampleQuery(sampleType: type, predicate: HKQuery.predicateForSamples(withStart: from, end: Date()), limit: HKObjectQueryNoLimit,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, s, _ in
                c.resume(returning: s?.filter { $0.sourceRevision.source.bundleIdentifier != own })
            }
            store.execute(q)
        }
    }
}

// MARK: - Dateien (GPX / TCX / CSV)

struct ImportedTrack {
    var points: [CLLocation] = []
    var hr: [Sample] = []
    var name = ""
    var sport: Sport = Sports.by("run")
    var meters: Double { RouteMath.length(points) }
    var start: Date? { points.first?.timestamp ?? hr.first?.t }
    var end: Date? { points.last?.timestamp ?? hr.last?.t }
}

/// Liest GPX (Strava, Komoot, Garmin …) und TCX (Garmin, Polar …)
final class TrackParser: NSObject, XMLParserDelegate {
    private var track = ImportedTrack()
    private var lat: Double?, lon: Double?, time: Date?, hr: Double?, ele: Double?
    private var text = ""
    private var inPoint = false
    private var path: [String] = []
    private let iso1: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
    private let iso2 = ISO8601DateFormatter()

    static func parse(_ data: Data) -> ImportedTrack? {
        let p = TrackParser()
        let x = XMLParser(data: data); x.delegate = p
        guard x.parse(), !(p.track.points.isEmpty && p.track.hr.isEmpty) else { return nil }
        p.track.points.sort { $0.timestamp < $1.timestamp }
        p.track.hr.sort { $0.t < $1.t }
        return p.track
    }

    private func date(_ s: String) -> Date? { iso1.date(from: s) ?? iso2.date(from: s) }
    private func local(_ n: String) -> String { n.split(separator: ":").last.map(String.init)?.lowercased() ?? n.lowercased() }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String] = [:]) {
        let n = local(name)
        path.append(n); text = ""
        if n == "trkpt" || n == "trackpoint" {
            inPoint = true; lat = a["lat"].flatMap(Double.init); lon = a["lon"].flatMap(Double.init); time = nil; hr = nil; ele = nil
        }
        if n == "activity", let sport = a["Sport"] { track.sport = Sports.from(text: sport) }
    }

    func parser(_ parser: XMLParser, foundCharacters s: String) { text += s }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let n = local(name)
        let v = text.trimmingCharacters(in: .whitespacesAndNewlines)
        defer { path.removeLast(); text = "" }
        if inPoint {
            switch n {
            case "time": time = date(v)
            case "ele", "altitudemeters": ele = Double(v)
            case "hr": hr = Double(v)
            case "value" where path.dropLast().last == "heartratebpm": hr = Double(v)
            case "latitudedegrees": lat = Double(v)
            case "longitudedegrees": lon = Double(v)
            case "trkpt", "trackpoint":
                inPoint = false
                // Geplante Strecken ohne Zeiten sind kein Training
                guard let t = time else { break }
                if let lat, let lon {
                    track.points.append(CLLocation(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon), altitude: ele ?? 0,
                                                   horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: t))
                }
                if let hr, hr > 20 { track.hr.append(Sample(t: t, v: hr)) }
            default: break
            }
        } else if n == "name" && track.name.isEmpty && path.contains("trk") {
            track.name = v
        } else if n == "type" && path.contains("trk") {
            track.sport = Sports.from(text: v)
        }
    }
}

enum CSVImporter {
    /// Teilt eine CSV-Zeile (Komma oder Semikolon, Anführungszeichen erlaubt)
    static func split(_ line: String, sep: Character) -> [String] {
        var out: [String] = [], cur = "", quoted = false
        for ch in line {
            if ch == "\"" { quoted.toggle() } else if ch == sep && !quoted { out.append(cur); cur = "" } else { cur.append(ch) }
        }
        out.append(cur)
        return out.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// „1.234,5“ und „1,234.5“: Kommen Punkt und Komma vor, ist das hintere Zeichen das Komma
    static func number(_ s: String) -> Double? {
        var t = s.filter { "0123456789.,-".contains($0) }
        if let dot = t.lastIndex(of: "."), let comma = t.lastIndex(of: ",") { let drop: Character = dot < comma ? "." : ","; t.removeAll { $0 == drop } }
        return Double(t.replacingOccurrences(of: ",", with: "."))
    }

    static func date(_ s: String) -> Date? {
        let fs = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd", "dd.MM.yyyy HH:mm", "dd.MM.yyyy", "MM/dd/yyyy HH:mm", "MM/dd/yyyy", "dd/MM/yyyy"]
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        // Nur ein Tag ohne Uhrzeit: mittags eintragen
        for x in fs { f.dateFormat = x; if let d = f.date(from: s) { return x.contains("HH") ? d : d.addingTimeInterval(12 * 3600) } }
        return ISO8601DateFormatter().date(from: s)
    }

    /// Erkennt Ernährung (MyFitnessPal, Yazio, Lifesum …) oder Gewicht (Waagen-Apps, Withings …)
    static func importCSV(_ text: String) -> String {
        let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard lines.count > 1 else { return "Datei ist leer." }
        let sep: Character = lines[0].filter { $0 == ";" }.count > lines[0].filter { $0 == "," }.count ? ";" : ","
        let head = split(lines[0], sep: sep).map { $0.lowercased() }
        func col(_ keys: [String]) -> Int? { head.firstIndex { h in keys.contains { h.contains($0) } } }
        guard let di = col(["date", "datum", "time", "zeit"]) else { return "Keine Datums-Spalte gefunden." }
        let kcalI = col(["calories", "kalorien", "kcal", "energy", "energie"])
        let weightI = col(["weight", "gewicht", "body mass", "kg"])
        let fatPctI = col(["fat %", "fat mass %", "körperfett", "body fat"])
        let protI = col(["protein", "eiweiß", "eiweiss"])
        let carbI = col(["carbohydrates", "carbs", "kohlenhydrate"])
        let fatI = col(["fat (g)", "fat", "fett"])
        let mealI = col(["meal", "mahlzeit"])
        let nameI = col(["food", "name", "lebensmittel", "produkt"])
        var foods: [FoodEntry] = [], weights: [WeightEntry] = []
        for l in lines.dropFirst() {
            let c = split(l, sep: sep)
            guard di < c.count, let d = date(c[di]) else { continue }
            func v(_ i: Int?) -> Double? { i.flatMap { $0 < c.count ? number(c[$0]) : nil } }
            if let k = v(kcalI), k > 0 {
                let mealText = mealI.flatMap { $0 < c.count ? c[$0].lowercased() : nil } ?? ""
                let meal: FoodEntry.Meal = mealText.contains("break") || mealText.contains("früh") ? .breakfast
                    : mealText.contains("lunch") || mealText.contains("mittag") ? .lunch
                    : mealText.contains("dinner") || mealText.contains("abend") ? .dinner : .snack
                let name = nameI.flatMap { $0 < c.count && !c[$0].isEmpty ? c[$0] : nil } ?? (mealText.isEmpty ? "Import" : mealText.capitalized)
                foods.append(FoodEntry(date: d, meal: meal, name: name, grams: 100, kcal100: k,
                                       protein100: v(protI) ?? 0, carbs100: v(carbI) ?? 0, fat100: fatPctI == fatI ? 0 : (v(fatI) ?? 0)))
            } else if let kg = v(weightI), kg > 20, kg < 400 {
                weights.append(WeightEntry(date: d, kg: kg, fatPercent: v(fatPctI), source: "Import"))
            }
        }
        if !foods.isEmpty { NutritionStore.shared.importFoods(foods) }
        if !weights.isEmpty { NutritionStore.shared.importWeights(weights) }
        if foods.isEmpty && weights.isEmpty { return "Nichts erkannt. Unterstützt: Ernährung (Datum, Kalorien, Protein …) oder Gewicht (Datum, Gewicht)." }
        return "Importiert: \(foods.count) Mahlzeiten, \(weights.count) Gewichtswerte."
    }
}

struct ImportView: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var busy = false
    @State private var status = ""
    @State private var years = 5
    @State private var picking = false
    @State private var lastTrack: ImportedTrack?
    @State private var shareTrack = false

    var body: some View {
        ZStack {
            HUDBackground()
            GuideScroll {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Daten importieren").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    GuideCard("andere", "strecken", "essen")
                    Panel { AutoImportSwitch() }
                    Panel {
                        VStack(alignment: .leading, spacing: 8) {
                            Label2(text: "Aus Apple Health")
                            Text("Holt Puls, Schritte, Schlaf, Gewicht und Trainings aus anderen Apps, zum Beispiel Apple Watch, Garmin oder Fitbit.")
                                .font(HUDFont.body(15)).foregroundColor(Palette.text)
                            Text("Wie viele Jahre zurück?").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                            HStack(spacing: 6) {
                                ForEach([1, 3, 5, 10], id: \.self) { y in
                                    Button("\(y) J.") { years = y }.buttonStyle(HUDButtonStyle(active: years == y))
                                }
                            }
                            Button("Jetzt importieren") { importHealth() }.buttonStyle(HUDButtonStyle(filled: true)).disabled(busy)
                        }
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 8) {
                            Label2(text: "Aus Dateien")
                            Text("Läufe und Radtouren (GPX oder TCX), Essen und Gewicht (CSV). Du kannst mehrere Dateien auf einmal nehmen.")
                                .font(HUDFont.body(15)).foregroundColor(Palette.text)
                            Button("Dateien auswählen") { picking = true }.buttonStyle(HUDButtonStyle(filled: true)).disabled(busy)
                            if lastTrack != nil {
                                Button("Letzte Strecke als Route teilen") { shareTrack = true }.buttonStyle(HUDButtonStyle(active: true))
                            }
                        }
                    }
                    if busy { ProgressView().tint(pal.accent) }
                    if !status.isEmpty { Text(status).font(HUDFont.body(15)).foregroundColor(Palette.green) }
                }
                .padding(16)
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.xml, .commaSeparatedText, .plainText, .data, .item], allowsMultipleSelection: true) { res in
            if case .success(let urls) = res { importFiles(urls) }
        }
        .sheet(isPresented: $shareTrack) {
            if let t = lastTrack {
                ProGate("Routen teilen") { ShareRouteView(path: t.points, kind: t.sport.id) }.environment(\.palette, pal)
            }
        }
    }

    private func importHealth() {
        busy = true; status = ""
        Task { @MainActor in
            defer { busy = false }
            do {
                let r = try await HealthImporter.importAll(into: w, years: years) { status = "Lese \($0) …" }
                let since = r.firstDate.map { " seit \($0.formatted(date: .abbreviated, time: .omitted))" } ?? ""
                status = "Fertig\(since): \(r.hr) Stunden Puls, \(r.steps) Stunden Schritte, \(r.sleep) Schlafabschnitte, \(r.spo2) SpO₂, \(r.resting) Ruhepuls, \(r.weights) Gewichtswerte, \(r.workouts) neue Trainings."
            } catch { status = "Apple Health: \(HealthExporter.text(error))" }
        }
    }

    private func importFiles(_ urls: [URL]) {
        busy = true
        Task { @MainActor in
            defer { busy = false }
            var notes: [String] = []
            for url in urls {
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url) else { notes.append("\(url.lastPathComponent): nicht lesbar"); continue }
                guard data.count <= 40_000_000 else { notes.append("\(url.lastPathComponent): zu groß"); continue }
                let ext = url.pathExtension.lowercased()
                if ext == "gpx" || ext == "tcx" || (ext == "xml") {
                    guard var t = TrackParser.parse(data), let s = t.start, let e = t.end, e > s else { notes.append("\(url.lastPathComponent): keine Strecke gefunden"); continue }
                    if t.name.isEmpty { t.name = url.deletingPathExtension().lastPathComponent }
                    if t.points.count > 10 { lastTrack = t }
                    let kcal = t.sport.met * (NutritionStore.shared.latestKg ?? 75) * e.timeIntervalSince(s) / 3600
                    let hrs = t.hr.map(\.v), avg = hrs.isEmpty ? nil : hrs.reduce(0, +) / Double(hrs.count), meters = t.meters
                    guard !WorkoutLog.addMany([LoggedWorkout(kind: t.sport.id, start: s, end: e, kcal: kcal, meters: meters > 0 ? meters : nil, avgHR: avg, maxHR: hrs.max())]).isEmpty else {
                        notes.append("\(t.name): war schon da"); continue
                    }
                    RaceStore.add(start: s, sport: t.sport.id, route: t.points.map { RacePoint($0) })
                    WorkoutTraces.keep(kind: t.sport.id, start: s, hr: t.hr, route: t.points.map { TrackPoint($0) })
                    if meters > 0, ["run", "cycle", "walk"].contains(t.sport.id) { Records.shared.noteRun(meters: meters, seconds: e.timeIntervalSince(s), splits: [], quiet: true) }
                    if e > Date().addingTimeInterval(-30 * 86_400) { Badges.shared.record(.workout, on: s) }
                    Cloud.shared.uploadWorkout(kind: t.sport.id, start: s, end: e, kcal: kcal, avgHR: avg.map { Int($0) }, maxHR: hrs.max().map { Int($0) }, meters: meters)
                    w.importHistory(HistoryData(hr: t.hr), live: LiveLog())
                    var note = String(format: "%@: %.2f km, %d min gespeichert", locale: german, t.name, meters / 1000, Int(e.timeIntervalSince(s) / 60))
                    do {
                        try await HealthExporter.shared.saveWorkout(kind: t.sport.hk, start: s, end: e, kcal: kcal, meters: meters, hr: t.hr, route: t.points, distanceType: t.sport.distanceType)
                    } catch { note += ", aber nicht in Apple Health (\(HealthExporter.text(error)))" }
                    notes.append(note)
                } else if ext == "fit" {
                    notes.append("\(url.lastPathComponent): FIT-Dateien bitte in Garmin Connect oder Strava als GPX oder TCX exportieren.")
                } else if let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) {
                    notes.append("\(url.lastPathComponent): " + CSVImporter.importCSV(text))
                }
            }
            status = notes.joined(separator: "\n")
        }
    }
}
