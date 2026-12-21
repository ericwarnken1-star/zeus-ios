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
        switch self { case .deep: return "TIEF"; case .light: return "LEICHT"; case .rem: return "REM"; case .awake: return "WACH" }
    }
}

struct SleepSegment: Codable, Hashable {
    var start: Date
    var end: Date
    var stage: SleepStage
    var t: Date { start }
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
    var daysText: String {
        repeatMask == 0 ? "einmalig" : Self.dayNames.enumerated().filter { repeatMask & (1 << $0.offset) != 0 }.map(\.element).joined(separator: " ")
    }
}

protocol Timestamped { var t: Date { get } }
extension Sample: Timestamped {}
extension StepBlock: Timestamped {}
extension SleepSegment: Timestamped {}

extension Array where Element: Timestamped {
    /// Fügt neue Einträge ohne Dubletten (gleicher Zeitpunkt) hinzu und hält die Liste sortiert und begrenzt.
    mutating func merge(_ items: [Element], limit: Int = 40_000) {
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
    static func save<T: Encodable>(_ value: T, _ name: String) {
        guard let d = try? JSONEncoder().encode(value) else { return }
        try? d.write(to: dir.appendingPathComponent(name), options: .atomic)
    }
    static func url(_ name: String) -> URL { dir.appendingPathComponent(name) }
}
