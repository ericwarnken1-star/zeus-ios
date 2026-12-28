import CoreLocation
import Foundation
import HealthKit

/// Schreibt die Daten der Uhr in Apple Health.
/// Jede Probe bekommt eine feste Sync-ID (Typ + Zeitpunkt). Dadurch ersetzt Health eine
/// erneut gesendete Probe, statt sie doppelt zu zählen. Man kann also gefahrlos öfter exportieren.
final class HealthExporter {
    static let shared = HealthExporter()
    let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private let q = HKQuantityType.self
    var writeTypes: Set<HKSampleType> {
        [q.quantityType(forIdentifier: .heartRate)!,
         q.quantityType(forIdentifier: .restingHeartRate)!,
         q.quantityType(forIdentifier: .stepCount)!,
         q.quantityType(forIdentifier: .distanceWalkingRunning)!,
         q.quantityType(forIdentifier: .distanceCycling)!,
         q.quantityType(forIdentifier: .distanceSwimming)!,
         q.quantityType(forIdentifier: .distanceDownhillSnowSports)!,
         q.quantityType(forIdentifier: .distanceWheelchair)!,
         q.quantityType(forIdentifier: .activeEnergyBurned)!,
         q.quantityType(forIdentifier: .oxygenSaturation)!,
         q.quantityType(forIdentifier: .bloodPressureSystolic)!,
         q.quantityType(forIdentifier: .bloodPressureDiastolic)!,
         q.quantityType(forIdentifier: .respiratoryRate)!,
         HKCategoryType.categoryType(forIdentifier: .sleepAnalysis)!,
         HKObjectType.workoutType(),
         q.quantityType(forIdentifier: .dietaryEnergyConsumed)!,
         q.quantityType(forIdentifier: .dietaryProtein)!,
         q.quantityType(forIdentifier: .dietaryCarbohydrates)!,
         q.quantityType(forIdentifier: .dietaryFatTotal)!,
         q.quantityType(forIdentifier: .dietaryFiber)!,
         q.quantityType(forIdentifier: .dietarySugar)!,
         q.quantityType(forIdentifier: .dietarySodium)!,
         q.quantityType(forIdentifier: .dietaryWater)!,
         q.quantityType(forIdentifier: .bodyMass)!,
         q.quantityType(forIdentifier: .bodyFatPercentage)!,
         HKCategoryType.categoryType(forIdentifier: .mindfulSession)!,
         HKSeriesType.workoutRoute()]
    }

    func requestAuthorization() async throws {
        guard isAvailable else { throw NSError(domain: "Zeus", code: 1, userInfo: [NSLocalizedDescriptionKey: "Apple Health ist auf diesem Gerät nicht verfügbar"]) }
        try await store.requestAuthorization(toShare: writeTypes, read: HealthReader.readTypes)
    }

    /// Meldungen von HealthKit sind englisch, die häufigen deshalb selbst übersetzt
    static func text(_ e: Error) -> String {
        guard let h = e as? HKError else { return e.localizedDescription }
        switch h.code {
        case .errorAuthorizationDenied, .errorAuthorizationNotDetermined: return "Erlaubnis fehlt: App Health › dein Profil › Apps › DigiFit"
        case .errorDatabaseInaccessible: return "das iPhone ist gesperrt"
        case .errorHealthDataUnavailable, .errorHealthDataRestricted: return "auf diesem Gerät nicht verfügbar"
        default: return e.localizedDescription
        }
    }
    static func denied(_ e: Error) -> Bool { (e as? HKError)?.code == .errorAuthorizationDenied }

    // Apple Health speichert ein Paket ganz oder gar nicht. Ist auch nur ein Wert darin nicht erlaubt (z. B. Blutdruck),
    // käme sonst nichts an. Deshalb vorher aussortieren, was nicht erlaubt ist.

    /// Arten, die DigiFit nicht schreiben darf
    private func refusedTypes() -> Set<HKSampleType> { writeTypes.filter { store.authorizationStatus(for: $0) != .sharingAuthorized } }

    /// Was von einem Eintrag gespeichert werden darf. Bei Essen bleiben die erlaubten Nährwerte übrig, Blutdruck geht nur mit beiden Werten.
    private func permitted(_ s: HKSample, _ refused: Set<HKSampleType>) -> HKSample? {
        guard let c = s as? HKCorrelation else { return refused.contains(s.sampleType) ? nil : s }
        let ok = c.objects.filter { !refused.contains($0.sampleType) }
        if ok.count == c.objects.count { return c }
        guard !ok.isEmpty, c.correlationType == HKCorrelationType(.food) else { return nil }
        return HKCorrelation(type: c.correlationType, start: c.startDate, end: c.endDate, objects: ok, metadata: c.metadata)
    }

    /// Speichert alles, was erlaubt ist. Ist gar nichts davon erlaubt, kommt der Fehler „Erlaubnis fehlt“.
    func save(_ list: [HKSample]) async throws {
        try await requestAuthorization()
        let refused = refusedTypes()
        let ok = list.compactMap { permitted($0, refused) }
        if ok.isEmpty { throw HKError(.errorAuthorizationDenied) }
        try await store.save(ok)
    }

    private var lastExportKey = "zeus.health.lastExport"
    var lastExport: Date? {
        get { UserDefaults.standard.object(forKey: lastExportKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: lastExportKey) }
    }

    /// Was beim letzten Export nicht erlaubt war. Wird es später erlaubt, kommen auch die älteren Werte nach.
    private var refusedKey = "zeus.health.refused"

    private let device = HKDevice(name: "Zeus 2.0", manufacturer: "Stahlgear", model: "Zeus 2.0",
                                  hardwareVersion: nil, firmwareVersion: nil, softwareVersion: nil,
                                  localIdentifier: nil, udiDeviceIdentifier: nil)

    private func meta(_ kind: String, _ date: Date) -> [String: Any] {
        [HKMetadataKeySyncIdentifier: "zeus.\(kind).\(Int(date.timeIntervalSince1970))",
         HKMetadataKeySyncVersion: 1]
    }

    private func quantity(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ value: Double,
                          _ start: Date, _ end: Date? = nil, kind: String) -> HKQuantitySample {
        HKQuantitySample(type: q.quantityType(forIdentifier: id)!, quantity: HKQuantity(unit: unit, doubleValue: value),
                         start: start, end: end ?? start, device: device, metadata: meta(kind, start))
    }

    /// Speichert ein Training aus dem Trainings-Modus als Workout.
    func saveWorkout(kind: HKWorkoutActivityType, start: Date, end: Date, kcal: Double, meters: Double?, hr: [Sample], route: [CLLocation] = [],
                     distanceType: HKQuantityTypeIdentifier? = .distanceWalkingRunning, pauses: [DateInterval] = [], manual: Bool = false) async throws {
        try await requestAuthorization()
        let refused = refusedTypes()
        let conf = HKWorkoutConfiguration()
        conf.activityType = kind
        conf.locationType = route.isEmpty ? .unknown : .outdoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: conf, device: manual ? nil : device)
        // Von Hand eingetragen: so gekennzeichnet, und mit fester Kennung zum Löschen
        if manual { try await builder.addMetadata(meta("workout", start).merging([HKMetadataKeyWasUserEntered: true]) { a, _ in a }) }
        try await builder.beginCollection(at: start)
        let bpm = HKUnit.count().unitDivided(by: .minute())
        var samples: [HKSample] = hr.map { quantity(.heartRate, bpm, $0.v, $0.t, kind: "whr") }
        if kcal > 0 { samples.append(quantity(.activeEnergyBurned, .kilocalorie(), kcal, start, end, kind: "wkcal")) }
        if let meters, meters > 0, let dt = distanceType { samples.append(quantity(dt, .meter(), meters, start, end, kind: "wdist")) }
        samples = samples.compactMap { permitted($0, refused) }
        if !samples.isEmpty { try await builder.addSamples(samples) }
        // Pausen mitgeben, sonst zählt Apple Health sie zur Trainingszeit
        let events = pauses.filter { $0.start >= start && $0.end <= end && $0.duration >= 1 }.flatMap {
            [HKWorkoutEvent(type: .pause, dateInterval: DateInterval(start: $0.start, duration: 0), metadata: nil),
             HKWorkoutEvent(type: .resume, dateInterval: DateInterval(start: $0.end, duration: 0), metadata: nil)]
        }
        if !events.isEmpty { try? await builder.addWorkoutEvents(events) }
        try await builder.endCollection(at: end)
        let workout = try await builder.finishWorkout()
        // Das Training ist hier schon gespeichert. Klappt nur die Strecke nicht, ist das kein Fehler.
        if let workout, !route.isEmpty, !refused.contains(HKSeriesType.workoutRoute()) {
            let rb = HKWorkoutRouteBuilder(healthStore: store, device: device)
            if (try? await rb.insertRouteData(route)) != nil { _ = try? await rb.finishRoute(with: workout, metadata: nil) }
        }
    }

    /// Von Hand eingetragenes Training wieder aus Apple Health entfernen (nur, was DigiFit selbst geschrieben hat)
    func deleteManual(start: Date, distanceType: HKQuantityTypeIdentifier?) async {
        guard isAvailable else { return }
        let t = Int(start.timeIntervalSince1970)
        var jobs: [(HKSampleType, String)] = [(HKObjectType.workoutType(), "zeus.workout.\(t)"), (q.quantityType(forIdentifier: .activeEnergyBurned)!, "zeus.wkcal.\(t)")]
        if let distanceType { jobs.append((q.quantityType(forIdentifier: distanceType)!, "zeus.wdist.\(t)")) }
        for (type, id) in jobs {
            _ = try? await store.deleteObjects(of: type, predicate: HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, operatorType: .equalTo, value: id))
        }
    }

    /// Achtsamkeitsminuten (Atemübung)
    func saveMindful(start: Date, end: Date) async throws {
        try await requestAuthorization()
        let s = HKCategorySample(type: HKCategoryType(.mindfulSession), value: HKCategoryValue.notApplicable.rawValue, start: start, end: end)
        try await store.save(s)
    }

    /// Exportiert alles, was seit dem letzten Export (minus 1 Tag Überlappung) dazugekommen ist.
    /// - Returns: kurze Zusammenfassung für die Anzeige
    @discardableResult
    func export(history h: HistoryData, live: LiveLog, full: Bool = false) async throws -> String {
        try await requestAuthorization()
        let refused = refusedTypes(), refusedIDs = Set(refused.map(\.identifier))
        let newlyAllowed = !Set(UserDefaults.standard.stringArray(forKey: refusedKey) ?? []).isSubset(of: refusedIDs)
        let since: Date = full || newlyAllowed ? Date.distantPast : (lastExport ?? Date.distantPast).addingTimeInterval(-86_400)
        let bpm = HKUnit.count().unitDivided(by: .minute())
        var samples: [HKSample] = []
        var counts: [String: Int] = [:]
        var left = false   // etwas blieb liegen, weil es nicht erlaubt ist
        func add(_ s: HKSample, _ name: String) {
            guard let s = permitted(s, refused) else { left = true; return }
            samples.append(s); counts[name, default: 0] += 1
        }
        // Aus Apple Health importierte Tage nie zurückschreiben
        let impHR = ImportedDays.get("hr"), impSpo = ImportedDays.get("spo2"), impSteps = ImportedDays.get("steps"), impSleep = ImportedDays.get("sleep")
        func own(_ d: Date, _ set: Set<Int>) -> Bool { !set.contains(ImportedDays.key(d)) }

        for p in h.hr where p.t > since && own(p.t, impHR) { add(quantity(.heartRate, bpm, p.v, p.t, kind: "hr"), "Puls") }
        for p in live.restingHR where p.t > since { add(quantity(.restingHeartRate, bpm, p.v, p.t, kind: "rhr"), "Ruhepuls") }
        for p in h.spo2 where p.t > since && own(p.t, impSpo) && p.v > 50 && p.v <= 100 {
            add(quantity(.oxygenSaturation, .percent(), p.v / 100, p.t, kind: "spo2"), "SpO₂")
        }
        for p in live.resp where p.t > since { add(quantity(.respiratoryRate, bpm, p.v, p.t, kind: "resp"), "Atmung") }

        for s in h.steps where s.t > since && own(s.t, impSteps) {
            let end = s.t.addingTimeInterval(s.seconds)
            add(quantity(.stepCount, .count(), Double(s.steps), s.t, end, kind: "steps"), "Schritte")
            if s.meters > 0 { add(quantity(.distanceWalkingRunning, .meter(), s.meters, s.t, end, kind: "dist"), "Distanz") }
            if s.kcal > 0 { add(quantity(.activeEnergyBurned, .kilocalorie(), s.kcal, s.t, end, kind: "kcal"), "Kalorien") }
        }

        for b in live.bp where b.t > since {
            let mmHg = HKUnit.millimeterOfMercury()
            let sys = quantity(.bloodPressureSystolic, mmHg, Double(b.sys), b.t, kind: "bpsys")
            let dia = quantity(.bloodPressureDiastolic, mmHg, Double(b.dia), b.t, kind: "bpdia")
            let corr = HKCorrelation(type: HKCorrelationType.correlationType(forIdentifier: .bloodPressure)!,
                                     start: b.t, end: b.t, objects: [sys, dia], device: device, metadata: meta("bp", b.t))
            add(corr, "Blutdruck")
        }

        let sleepType = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis)!
        for s in h.sleep where s.end > since && own(s.t, impSleep) {
            let value: HKCategoryValueSleepAnalysis
            switch s.stage {
            case .deep: value = .asleepDeep
            case .light: value = .asleepCore
            case .rem: value = .asleepREM
            case .awake: value = .awake
            }
            add(HKCategorySample(type: sleepType, value: value.rawValue, start: s.start, end: s.end,
                                 device: device, metadata: meta("sleep", s.start)), "Schlafphasen")
        }

        if samples.isEmpty && left { throw HKError(.errorAuthorizationDenied) }

        // in Paketen speichern, damit große Erst-Exporte nicht scheitern
        var i = 0
        while i < samples.count {
            let chunk = Array(samples[i..<min(i + 2000, samples.count)])
            try await store.save(chunk)
            i += chunk.count
        }
        lastExport = Date()
        UserDefaults.standard.set(refusedIDs.sorted(), forKey: refusedKey)
        if counts.isEmpty { return "nichts Neues" }
        return counts.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }.joined(separator: ", ")
    }
}
