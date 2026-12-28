import Foundation

struct Sample: Codable, Hashable { var t: Date; var v: Double }

struct StepBlock: Codable, Hashable {
    var t: Date
    /// Länge des Blocks in Sekunden
    var seconds: Double
    var steps: Int
    /// Strecke in Metern (Einheit der Uhr noch nicht mit der Anzeige verglichen)
    var meters: Double
    var kcal: Double
}

enum SleepStage: String, Codable, CaseIterable {
    case deep, light, rem, awake
    var label: String {
        switch self { case .deep: return "Tief"; case .light: return "Leicht"; case .rem: return "REM"; case .awake: return "Wach" }
    }
}

struct SleepSegment: Codable, Hashable {
    var start: Date
    var end: Date
    var stage: SleepStage
    var t: Date { start }
    /// Tag, zu dem diese Nacht gehört: der, an dem man aufwacht. Plus 6 Stunden, damit Abschnitte vor Mitternacht
    /// zur selben Nacht zählen (wie auf Android).
    var night: Date { Self.night(end) }
    static func night(_ end: Date) -> Date { Calendar.current.startOfDay(for: end.addingTimeInterval(6 * 3600)) }
}

struct WatchAlarm: Codable, Hashable, Identifiable {
    var id = UUID()
    var hour: Int
    var minute: Int
    var enabled: Bool
    /// Bit 0 = Montag … Bit 6 = Sonntag, 0 = einmalig
    var repeatMask: UInt8

    enum CodingKeys: String, CodingKey { case hour, minute, enabled, repeatMask }

    static let dayNames = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
    var timeText: String { String(format: "%02d:%02d", hour, minute) }
}

protocol Timestamped { var t: Date { get } }
extension Sample: Timestamped {}
extension StepBlock: Timestamped {}
extension SleepSegment: Timestamped {}

extension Array where Element: Timestamped {
    /// Fügt neue Einträge ohne Dubletten (gleicher Zeitpunkt) hinzu und hält die Liste sortiert und begrenzt.
    mutating func merge(_ items: [Element], limit: Int) {
        var seen = Set(map { $0.t.timeIntervalSince1970 })
        for i in items where !seen.contains(i.t.timeIntervalSince1970) {
            append(i); seen.insert(i.t.timeIntervalSince1970)
        }
        sort { $0.t < $1.t }
        if count > limit { removeFirst(count - limit) }
    }
}

struct HistoryData: Codable {
    var hr: [Sample] = []
    var spo2: [Sample] = []
    var stress: [Sample] = []
    var steps: [StepBlock] = []
    var sleep: [SleepSegment] = []

    /// Liefert die Uhr überhaupt Stress? Manche schicken keinen (bei der Zeus 2.0 kam bisher keiner an), dann bliebe die Kachel immer auf „--“.
    /// Ja, sobald live ein Wert kam oder in den letzten 7 Tagen einer gespeichert wurde. Regel gleich auf Android, iPhone und Web.
    func hasStress(live: Int?, now: Date = Date()) -> Bool {
        if live != nil { return true }
        guard let last = stress.last else { return false }
        return last.t > now.addingTimeInterval(-7 * 86400)
    }

    /// Schritte eines Tages. Von hinten gezählt: die Liste ist nach Zeit sortiert und kann Jahre lang sein.
    func steps(on day: Date) -> Int {
        let from = Calendar.current.startOfDay(for: day), to = Calendar.current.date(byAdding: .day, value: 1, to: from) ?? .distantFuture
        var n = 0
        for b in steps.reversed() {
            if b.t < from { break }
            if b.t < to { n += b.steps }
        }
        return n
    }

    /// Schlafstunden je Nacht ohne Wachphasen, seit `from`
    func sleepHours(from: Date = .distantPast) -> [Date: Double] {
        var out: [Date: Double] = [:]
        for s in sleep where s.stage != .awake && s.end >= from { out[s.night, default: 0] += s.end.timeIntervalSince(s.start) / 3600 }
        return out
    }
}

/// Live-Werte, die nur in Echtzeit kommen (Blutdruck, Atmung) und für Health gesammelt werden.
struct LiveLog: Codable {
    var bp: [BloodPressure] = []
    var resp: [Sample] = []
    var restingHR: [Sample] = []
}

struct BloodPressure: Codable, Hashable, Timestamped { var t: Date; var sys: Int; var dia: Int }

/// Speichert den Verlauf als JSON im Dokumente-Ordner der App.
enum Storage {
    private static var dir: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    static func load<T: Decodable>(_ name: String, as: T.Type) -> T? {
        guard let d = try? Data(contentsOf: dir.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }
    /// Nach dem Wiederherstellen einer Sicherung: nichts mehr schreiben bis zum Neustart
    static var frozen = false
    static func save<T: Encodable>(_ value: T, _ name: String) {
        guard !frozen, let d = try? JSONEncoder().encode(value) else { return }
        try? d.write(to: dir.appendingPathComponent(name), options: .atomic)
    }
    static func url(_ name: String) -> URL { dir.appendingPathComponent(name) }
    static func modified(_ name: String) -> Date? { (try? FileManager.default.attributesOfItem(atPath: url(name).path))?[.modificationDate] as? Date }
}


/// Höchstzahl gespeicherter Werte je Datenart (eine Stelle für Uhr-Abgleich und Import)
enum HistoryLimit {
    static let hr = 250_000
    static let spo2 = 100_000
    static let stress = 100_000
    static let steps = 150_000
    static let sleep = 100_000
}

/// Tage, die aus Apple Health importiert wurden (je Datenart). Diese Werte werden nie zurück nach Apple Health geschrieben.
enum ImportedDays {
    static func key(_ d: Date) -> Int { Int(Calendar.current.startOfDay(for: d).timeIntervalSince1970) }
    static func get(_ kind: String) -> Set<Int> { Set(UserDefaults.standard.array(forKey: "import.days.\(kind)") as? [Int] ?? []) }
    static func add(_ kind: String, _ days: Set<Int>) {
        UserDefaults.standard.set(Array(get(kind).union(days)), forKey: "import.days.\(kind)")
    }
    /// Nur Werte von Tagen übernehmen, an denen die Uhr nichts aufgezeichnet hat
    static func fresh<T: Timestamped>(_ items: [T], existing: [T], kind: String) -> [T] {
        let imported = get(kind)
        let watchDays = Set(existing.map { key($0.t) }).subtracting(imported)
        let out = items.filter { !watchDays.contains(key($0.t)) }
        add(kind, Set(out.map { key($0.t) }))
        return out
    }
}
