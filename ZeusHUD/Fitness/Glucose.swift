import Foundation
import HealthKit

// Blutzucker: Werte vom Sensor aus Apple Health, aus einer Datei (LibreView, Dexcom Clarity, andere CSV) oder von Hand.
// Ohne eigene Grenzwerte und ohne Alarme. Einen Bereich gibt es nur, wenn der Nutzer selbst einen einträgt.
// Gegenstück auf Android: fitness/Glucose.kt

@MainActor
final class GlucoseStore: ObservableObject {
    static let shared = GlucoseStore()
    static let file = "glucose.json"
    private static let limit = 120_000

    /// Von Hand und aus Dateien. Werte aus Apple Health werden nur angezeigt, nicht kopiert.
    @Published private(set) var own: [Glucose]
    @Published var mmol: Bool { didSet { UserDefaults.standard.set(mmol, forKey: "glucose.mmol") } }
    /// Eigener Bereich in mg/dl
    @Published private(set) var range: ClosedRange<Double>?
    /// Apple Health verrät nicht, ob das Lesen erlaubt ist. Deshalb merkt sich DigiFit nur, dass schon gefragt wurde.
    @Published private(set) var asked: Bool

    private init() {
        let d = UserDefaults.standard
        own = Screenshots.active ? GlucoseStore.demo : Storage.load(GlucoseStore.file, as: [Glucose].self) ?? []
        mmol = d.bool(forKey: "glucose.mmol")
        let lo = d.double(forKey: "glucose.lo"), hi = d.double(forKey: "glucose.hi")
        range = Screenshots.active ? 70...140 : lo > 0 && hi > lo ? lo...hi : nil
        asked = d.bool(forKey: "glucose.asked")
    }

    /// Beispielwerte nur für Bildschirmfotos im Simulator
    private static var demo: [Glucose] {
        let now = Date(), cal = Calendar.current
        return (0..<(14 * 96)).map { i in
            let t = now.addingTimeInterval(Double(-i) * 900)
            let h = Double(cal.component(.hour, from: t)) + Double(cal.component(.minute, from: t)) / 60
            func peak(_ at: Double, _ size: Double, _ wide: Double) -> Double { size * exp(-(h - at) * (h - at) / wide) }
            return Glucose(t: t, mg: 98 + peak(8.5, 34, 1) + peak(13.5, 41, 1.4) + peak(19.5, 38, 1) + 4 * sin(Double(i) * 1.7), src: .file)
        }.reversed()
    }

    func setRange(_ r: ClosedRange<Double>?) {
        range = r
        UserDefaults.standard.set(r?.lowerBound ?? 0, forKey: "glucose.lo")
        UserDefaults.standard.set(r?.upperBound ?? 0, forKey: "glucose.hi")
    }

    private func set(_ l: [Glucose]) {
        own = Array(l.sorted { $0.t < $1.t }.suffix(Self.limit))
        Storage.save(own, Self.file)
    }
    func add(_ g: Glucose) { set(own + [g]) }
    func delete(_ g: Glucose) { if let i = own.firstIndex(of: g) { var l = own; l.remove(at: i); set(l) } }
    /// Gerade Gelöschtes zurückholen
    func restore(_ g: Glucose) { if !own.contains(g) { set(own + [g]) } }
    func deleteFiles() { set(own.filter { $0.src != .file }) }

    /// Fügt Werte aus einer Datei hinzu, ohne Dubletten. Liefert die Zahl der neuen.
    func addFile(_ l: [Glucose]) -> Int {
        var have = Set(own.map(\.minute))
        let new = l.filter { have.insert($0.minute).inserted }
        if !new.isEmpty { set(own + new) }
        return new.count
    }

    /// Beide Quellen zusammen, pro Minute ein Wert. Von Hand gemessene bleiben immer.
    static func merged(_ own: [Glucose], _ health: [Glucose], from: Date) -> [Glucose] {
        let mine = own.filter { $0.t >= from }, have = Set(mine.map(\.minute))
        return (mine + health.filter { $0.t >= from && !have.contains($0.minute) }).sorted { $0.t < $1.t }
    }

    func show(_ mg: Double) -> String { mmol ? String(format: "%.1f", locale: german, mg / Glucose.mmolFactor) : "\(Int(mg.rounded()))" }
    var unit: String { mmol ? "mmol/l" : "mg/dl" }
    /// Eingabe in der gewählten Einheit → mg/dl
    func parse(_ s: String, in limits: ClosedRange<Double>) -> Double? {
        guard let v = LabParser.number(s.trimmingCharacters(in: .whitespaces))?.value else { return nil }
        let mg = mmol ? v * Glucose.mmolFactor : v
        return limits.contains(mg) ? mg : nil
    }

    struct Stats {
        let count: Int, avg: Double, lo: Double, hi: Double, below: Int, above: Int
        init?(_ l: [Glucose], _ r: ClosedRange<Double>?) {
            guard let a = l.map(\.mg).min(), let b = l.map(\.mg).max() else { return nil }
            count = l.count; avg = l.reduce(0) { $0 + $1.mg } / Double(l.count); lo = a; hi = b
            below = r.map { r in l.filter { $0.mg < r.lowerBound }.count } ?? 0
            above = r.map { r in l.filter { $0.mg > r.upperBound }.count } ?? 0
        }
    }

    // MARK: Apple Health (nur lesen)

    private static let type = HKQuantityType(.bloodGlucose)

    /// Fragt nach der Erlaubnis. Liefert einen Fehlertext, wenn es nicht geht.
    func askHealth() async -> String? {
        let h = HealthExporter.shared
        guard h.isAvailable else { return "Apple Health ist auf diesem Gerät nicht verfügbar." }
        do { try await h.store.requestAuthorization(toShare: [], read: [Self.type]) } catch { return "Apple Health: \(HealthExporter.text(error))" }
        asked = true
        UserDefaults.standard.set(true, forKey: "glucose.asked")
        return nil
    }

    func readHealth(days: Int) async -> [Glucose] {
        let h = HealthExporter.shared
        guard asked, h.isAvailable, !Screenshots.active else { return [] }
        let from = Date().addingTimeInterval(Double(-days) * 86_400)
        return await withCheckedContinuation { c in
            let q = HKSampleQuery(sampleType: Self.type, predicate: HKQuery.predicateForSamples(withStart: from, end: nil), limit: Self.limit,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]) { _, s, _ in
                let unit = HKUnit(from: "mg/dL")
                c.resume(returning: ((s as? [HKQuantitySample]) ?? []).map { Glucose(t: $0.startDate, mg: $0.quantity.doubleValue(for: unit), src: .health) })
            }
            h.store.execute(q)
        }
    }
}
