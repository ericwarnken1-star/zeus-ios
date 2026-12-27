import Foundation
import HealthKit

/// Liest vorhandene Daten aus Apple Health (auch vom iPhone selbst oder anderen Apps)
/// und fasst sie pro Tag zusammen – für die Statistik.
final class HealthReader: ObservableObject {
    struct Day: Identifiable { let day: Date; let value: Double; var id: Date { day } }
    struct Range: Identifiable { let day: Date; let lo: Double; let avg: Double; let hi: Double; var id: Date { day } }
    struct SleepDay: Identifiable { let day: Date; let stage: SleepStage; let hours: Double; var id: String { "\(day)\(stage)" } }

    @Published var steps: [Day] = []
    @Published var distanceKm: [Day] = []
    @Published var energy: [Day] = []
    @Published var heart: [Range] = []
    @Published var resting: [Day] = []
    @Published var spo2: [Day] = []
    @Published var sleep: [SleepDay] = []
    @Published var loading = false
    @Published var info = ""
    /// false: Das Lesen brach ab, zum Beispiel weil das iPhone gesperrt war. Leere Werte heißen dann nicht „keine Daten“.
    private(set) var complete = false

    private var store: HKHealthStore { HealthExporter.shared.store }
    private let cal = Calendar.current
    private func type(_ id: HKQuantityTypeIdentifier) -> HKQuantityType { HKQuantityType.quantityType(forIdentifier: id)! }

    static var readTypes: Set<HKObjectType> {
        let ids: [HKQuantityTypeIdentifier] = [.stepCount, .distanceWalkingRunning, .activeEnergyBurned, .heartRate,
                                               .restingHeartRate, .oxygenSaturation, .respiratoryRate,
                                               .bloodPressureSystolic, .bloodPressureDiastolic, .bodyMass, .bodyFatPercentage,
                                               .dietaryEnergyConsumed, .heartRateVariabilitySDNN, .vo2Max]
        var s = Set<HKObjectType>(ids.map { HKQuantityType.quantityType(forIdentifier: $0)! })
        s.insert(HKCategoryType.categoryType(forIdentifier: .sleepAnalysis)!)
        s.insert(HKObjectType.workoutType())
        return s
    }

    @MainActor
    func load(days: Int) async {
        loading = true; complete = false; info = "Lese Apple Health …"
        defer { loading = false }
        do {
            try await HealthExporter.shared.requestAuthorization()
            let start = cal.date(byAdding: .day, value: -(days - 1), to: cal.startOfDay(for: Date()))!
            let bpm = HKUnit.count().unitDivided(by: .minute())
            async let st = daily(.stepCount, .count(), .cumulativeSum, from: start)
            async let di = daily(.distanceWalkingRunning, .meterUnit(with: .kilo), .cumulativeSum, from: start)
            async let en = daily(.activeEnergyBurned, .kilocalorie(), .cumulativeSum, from: start)
            async let hr = dailyRange(.heartRate, bpm, from: start)
            async let rh = dailyRange(.restingHeartRate, bpm, from: start)
            async let ox = dailyRange(.oxygenSaturation, .percent(), from: start)
            async let sl = sleepDays(from: start)
            steps = try await st; distanceKm = try await di; energy = try await en
            heart = try await hr
            resting = try await rh.map { Day(day: $0.day, value: $0.avg) }
            spo2 = try await ox.map { Day(day: $0.day, value: $0.avg * 100) }
            sleep = try await sl
            complete = true
            info = steps.isEmpty && heart.isEmpty && sleep.isEmpty
                ? "Keine Daten gefunden. Erlaube das Lesen in der App Health unter Profil › Apps › DigiFit."
                : "Aus Apple Health: alle Quellen (iPhone, Uhr, andere Apps)."
        } catch {
            info = "Apple Health: \(HealthExporter.text(error))"
        }
    }

    private func collection(_ t: HKQuantityType, _ opt: HKStatisticsOptions, from start: Date) async throws -> HKStatisticsCollection {
        try await withCheckedThrowingContinuation { c in
            let q = HKStatisticsCollectionQuery(quantityType: t, quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start, end: nil),
                                                options: opt, anchorDate: start, intervalComponents: DateComponents(day: 1))
            q.initialResultsHandler = { _, res, err in
                if let res { c.resume(returning: res) } else { c.resume(throwing: err ?? NSError(domain: "Zeus", code: 2)) }
            }
            store.execute(q)
        }
    }

    private func daily(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ opt: HKStatisticsOptions, from start: Date) async throws -> [Day] {
        let col = try await collection(type(id), opt, from: start)
        var out: [Day] = []
        col.enumerateStatistics(from: start, to: Date()) { s, _ in
            if let q = s.sumQuantity() { out.append(Day(day: s.startDate, value: q.doubleValue(for: unit))) }
        }
        return out
    }

    private func dailyRange(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, from start: Date) async throws -> [Range] {
        let col = try await collection(type(id), [.discreteMin, .discreteAverage, .discreteMax], from: start)
        var out: [Range] = []
        col.enumerateStatistics(from: start, to: Date()) { s, _ in
            guard let avg = s.averageQuantity() else { return }
            out.append(Range(day: s.startDate,
                             lo: s.minimumQuantity()?.doubleValue(for: unit) ?? 0,
                             avg: avg.doubleValue(for: unit),
                             hi: s.maximumQuantity()?.doubleValue(for: unit) ?? 0))
        }
        return out
    }

    /// Schlafphasen pro Nacht (zugeordnet zum Morgen, an dem sie enden). Überlappende Quellen werden
    /// nicht doppelt gezählt: pro Nacht zählt die Quelle mit den meisten Daten.
    private func sleepDays(from start: Date) async throws -> [SleepDay] {
        let samples: [HKCategorySample] = try await withCheckedThrowingContinuation { c in
            let q = HKSampleQuery(sampleType: HKCategoryType.categoryType(forIdentifier: .sleepAnalysis)!,
                                  predicate: HKQuery.predicateForSamples(withStart: start.addingTimeInterval(-43_200), end: nil),
                                  limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, s, e in
                if let e { c.resume(throwing: e) } else { c.resume(returning: (s as? [HKCategorySample]) ?? []) }
            }
            store.execute(q)
        }
        // Nacht -> Quelle -> Phase -> Stunden
        var nights: [Date: [String: [SleepStage: Double]]] = [:]
        for s in samples {
            let stage: SleepStage?
            switch HKCategoryValueSleepAnalysis(rawValue: s.value) {
            case .asleepDeep: stage = .deep
            case .asleepCore, .asleepUnspecified: stage = .light
            case .asleepREM: stage = .rem
            case .awake: stage = .awake
            default: stage = nil
            }
            guard let stage else { continue }
            let night = SleepSegment.night(s.endDate)
            guard night >= start else { continue }
            let src = s.sourceRevision.source.bundleIdentifier
            nights[night, default: [:]][src, default: [:]][stage, default: 0] += s.endDate.timeIntervalSince(s.startDate) / 3600
        }
        var out: [SleepDay] = []
        for (night, sources) in nights {
            guard let best = sources.values.max(by: { $0.values.reduce(0, +) < $1.values.reduce(0, +) }) else { continue }
            for (stage, h) in best { out.append(SleepDay(day: night, stage: stage, hours: h)) }
        }
        return out.sorted { $0.day < $1.day }
    }
}
