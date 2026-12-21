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

        progress("Puls…")
        let hrList = await hourly(.heartRate, unit: bpm, from: from, sum: false)
        h.hr = hrList.map { Sample(t: $0.0, v: $0.1.rounded()) }
        progress("Schritte…")
        let distList = await hourly(.distanceWalkingRunning, unit: .meter(), from: from, sum: true)
        let kcalList = await hourly(.activeEnergyBurned, unit: .kilocalorie(), from: from, sum: true)
        let stepList = await hourly(.stepCount, unit: .count(), from: from, sum: true)
        var dist: [Date: Double] = [:], kcal: [Date: Double] = [:]
        for x in distList { dist[x.0] = x.1 }
        for x in kcalList { kcal[x.0] = x.1 }
        h.steps = stepList.map { StepBlock(t: $0.0, seconds: 3600, steps: Int($0.1), meters: dist[$0.0] ?? 0, kcal: kcal[$0.0] ?? 0) }
        progress("Sauerstoff…")
        let spoList = await hourly(.oxygenSaturation, unit: .percent(), from: from, sum: false)
        h.spo2 = spoList.map { Sample(t: $0.0, v: ($0.1 * 100).rounded()) }
        progress("Ruhepuls…")
        let restList = await samples(HKQuantityType(.restingHeartRate), from: from)
        live.restingHR = restList.compactMap {
            ($0 as? HKQuantitySample).map { Sample(t: $0.startDate, v: $0.quantity.doubleValue(for: bpm)) }
        }
        progress("Schlaf…")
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
        progress("Gewicht…")
        let weightList = await samples(HKQuantityType(.bodyMass), from: from)
        let weights = weightList.compactMap { s -> WeightEntry? in
            guard let q = s as? HKQuantitySample else { return nil }
            return WeightEntry(date: q.startDate, kg: q.quantity.doubleValue(for: .gramUnit(with: .kilo)), fatPercent: nil, source: s.sourceRevision.source.name)
        }
        NutritionStore.shared.importWeights(weights)
        progress("Trainings…")
        let workoutList = await samples(HKObjectType.workoutType(), from: from)
        let workouts = workoutList.compactMap { $0 as? HKWorkout }
        for wo in workouts where wo.workoutActivityType == .running || wo.workoutActivityType == .cycling || wo.workoutActivityType == .walking {
            if let m = wo.totalDistance?.doubleValue(for: .meter()), m > 0 { Records.shared.noteRun(meters: m, seconds: wo.duration, splits: []) }
            if wo.endDate > Date().addingTimeInterval(-30 * 86_400) { Badges.shared.record(.workout, on: wo.startDate) }
        }

        r.hr = h.hr.count; r.steps = h.steps.count; r.sleep = h.sleep.count; r.spo2 = h.spo2.count
        r.resting = live.restingHR.count; r.weights = weights.count; r.workouts = workouts.count
        r.firstDate = [h.hr.first?.t, h.steps.first?.t, h.sleep.first?.t].compactMap { $0 }.min()
        progress("Speichern…")
        w.importHistory(h, live: live)
        await Cloud.shared.sync(history: w.history, live: w.live, full: true)
        return r
    }
}

// MARK: - Dateien (GPX / TCX / CSV)

struct ImportedTrack {
    var points: [CLLocation] = []
    var hr: [Sample] = []
    var name = ""
    var kind: WorkoutSession.Kind = .run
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
        if n == "activity", let sport = a["Sport"]?.lowercased() {
            track.kind = sport.contains("bik") ? .cycle : sport.contains("walk") ? .walk : .run
        }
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
                let t = time ?? Date()
                if let lat, let lon {
                    track.points.append(CLLocation(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon), altitude: ele ?? 0,
                                                   horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: t))
                }
                if let hr, let time { track.hr.append(Sample(t: time, v: hr)) }
            default: break
            }
        } else if n == "name" && track.name.isEmpty && path.contains("trk") {
            track.name = v
        } else if n == "type" && path.contains("trk") {
            let l = v.lowercased()
            track.kind = l.contains("rid") || l.contains("cycl") || l.contains("bik") ? .cycle : l.contains("walk") || l.contains("hik") ? .walk : .run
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

    static func number(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".").filter { "0123456789.-".contains($0) }) }

    static func date(_ s: String) -> Date? {
        let fs = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd", "dd.MM.yyyy HH:mm", "dd.MM.yyyy", "MM/dd/yyyy", "dd/MM/yyyy"]
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        for x in fs { f.dateFormat = x; if let d = f.date(from: s) { return d } }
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
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("DATEN IMPORTIEREN").font(HUDFont.display(18, black: true)).foregroundColor(Palette.text)
                        Spacer()
                        Button("FERTIG") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 8) {
                            Label2(text: "AUS APPLE HEALTH")
                            Text("Holt deine ganze Vergangenheit: Puls, Schritte, Schlaf, SpO₂, Ruhepuls, Gewicht und Trainings, auch von Apps und Geräten, die du früher genutzt hast (Apple Watch, Fitbit, Garmin, Samsung, Mi Fit, FitCloudPro …), sofern sie in Apple Health geschrieben haben.")
                                .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                            HStack(spacing: 6) {
                                ForEach([1, 3, 5, 10], id: \.self) { y in
                                    Button("\(y) J.") { years = y }.buttonStyle(HUDButtonStyle(active: years == y))
                                }
                            }
                            Button("JETZT IMPORTIEREN") { importHealth() }.buttonStyle(HUDButtonStyle(filled: true)).disabled(busy)
                        }
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 8) {
                            Label2(text: "AUS DATEIEN")
                            Text("• Läufe und Radtouren als GPX oder TCX: Strava (Aktivität › Exportieren), Garmin Connect, Komoot, Polar, Runtastic, Suunto …\n• Ernährung als CSV: MyFitnessPal (Bericht exportieren), Yazio, Lifesum, FDDB …\n• Gewicht als CSV: Withings, Renpho, Fitdays und andere Waagen-Apps.\nMehrere Dateien auf einmal gehen auch.")
                                .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                            Button("DATEIEN AUSWÄHLEN") { picking = true }.buttonStyle(HUDButtonStyle(filled: true)).disabled(busy)
                            if lastTrack != nil {
                                Button("LETZTE STRECKE ALS ROUTE TEILEN") { shareTrack = true }.buttonStyle(HUDButtonStyle(active: true))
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
                ProGate("Routen teilen") { ShareRouteView(path: t.points, kind: t.kind == .cycle ? "cycle" : t.kind == .walk ? "walk" : "run") }.environment(\.palette, pal)
            }
        }
    }

    private func importHealth() {
        busy = true; status = ""
        Task { @MainActor in
            defer { busy = false }
            do {
                let r = try await HealthImporter.importAll(into: w, years: years) { status = "Lese \($0)" }
                let since = r.firstDate.map { " seit \($0.formatted(date: .abbreviated, time: .omitted))" } ?? ""
                status = "Fertig\(since): \(r.hr) Stunden Puls, \(r.steps) Stunden Schritte, \(r.sleep) Schlafabschnitte, \(r.spo2) SpO₂, \(r.resting) Ruhepuls, \(r.weights) Gewichtswerte, \(r.workouts) Trainings."
            } catch { status = "Apple Health: \(error.localizedDescription)" }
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
                let ext = url.pathExtension.lowercased()
                if ext == "gpx" || ext == "tcx" || (ext == "xml") {
                    guard var t = TrackParser.parse(data), let s = t.start, let e = t.end, e > s else { notes.append("\(url.lastPathComponent): keine Strecke gefunden"); continue }
                    if t.name.isEmpty { t.name = url.deletingPathExtension().lastPathComponent }
                    let met: Double = t.kind == .cycle ? 7.5 : t.kind == .walk ? 3.5 : 9.8
                    let kcal = met * (NutritionStore.shared.latestKg ?? 75) * e.timeIntervalSince(s) / 3600
                    do {
                        try await HealthExporter.shared.saveWorkout(kind: t.kind.hk, start: s, end: e, kcal: kcal, meters: t.meters, hr: t.hr, route: t.points,
                                                                   distanceType: Sports.from(kind: t.kind).distanceType)
                        Records.shared.noteRun(meters: t.meters, seconds: e.timeIntervalSince(s), splits: [])
                        let hrs = t.hr.map(\.v)
                        Cloud.shared.uploadWorkout(kind: t.kind.rawValue, start: s, end: e, kcal: kcal,
                                                   avgHR: hrs.isEmpty ? nil : Int(hrs.reduce(0, +) / Double(hrs.count)), maxHR: hrs.max().map(Int.init), meters: t.meters)
                        w.importHistory(HistoryData(hr: t.hr), live: LiveLog())
                        lastTrack = t.points.count > 10 ? t : lastTrack
                        notes.append(String(format: "%@: %.2f km, %d min gespeichert", t.name, t.meters / 1000, Int(e.timeIntervalSince(s) / 60)))
                    } catch { notes.append("\(t.name): \(error.localizedDescription)") }
                } else if ext == "fit" {
                    notes.append("\(url.lastPathComponent): FIT-Dateien bitte in Garmin Connect oder Strava als GPX/TCX exportieren.")
                } else if let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) {
                    notes.append("\(url.lastPathComponent): " + CSVImporter.importCSV(text))
                }
            }
            status = notes.joined(separator: "\n")
        }
    }
}
