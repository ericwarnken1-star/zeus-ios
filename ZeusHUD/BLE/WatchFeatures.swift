import Foundation

/// Was die Uhr von sich selbst meldet, nur zum Ansehen. Kennungen aus der Bibliothek des Herstellers (sdk-fitcloud 3.0.3.1).
/// Die Liste ist auf Android, iPhone und Web gleich. Ohne Kennung heißt „unbekannt“.
enum WatchFeatures {
    static let list: [(name: String, codes: [Int])] = [
        ("Stress", [13]),
        ("HRV (Herzfrequenz-Schwankung)", [594]),
        ("Puls", [0]),
        ("Ruhepuls", [540]),
        ("Sauerstoff (SpO₂)", [1]),
        ("Blutdruck", [2]),
        ("Atmung", [3]),
        ("EKG", [5]),
        ("Temperatur", [10]),
        ("Schlafphase REM", [523]),
        ("Mittagsschlaf", [522]),
        ("Puls-Alarm", [260]),
        ("Alarm bei niedrigem Puls", [532]),
        ("Blutdruck-Alarm", [261]),
        ("Trainings auf der Uhr", [6]),
        ("Puls im Training", [9]),
        ("GPS", [24, 544]),
        ("Training gemeinsam mit dem Handy", [20]),
        ("Navigation", [521]),
        ("Kontakte", [271]),
        ("100 Kontakte", [525]),
        ("Notfallkontakt", [538]),
        ("Termine", [282]),
        ("Zyklus", [11]),
        ("Helligkeit, Leuchtdauer und Vibration", [17]),
        ("Bildschirmsperre", [280]),
        ("Nicht stören", [264]),
        ("Stromsparen", [302]),
        ("Schrittziel", []),
    ]

    /// Alle Kennungen, die das Protokoll übertragen kann
    private static let codes = Array(0...31) + Array(256...303) + Array(512...615)

    static func read(_ info: [UInt8]) -> Set<Int> { Set(codes.filter { FC.feature($0, info: info) }) }

    static func answer(_ c: [Int], _ on: Set<Int>) -> String { c.isEmpty ? "unbekannt" : c.contains { on.contains($0) } ? "ja" : "nein" }

    /// Zeilen fürs System-Log: lesbar und dazu alle gemeldeten Kennungen
    static func log(_ on: Set<Int>) -> [String] {
        let named = list.map { "\($0.name) \(answer($0.codes, on))" }.joined(separator: ", ")
        return ["Die Uhr meldet: " + named, "Kennungen: " + on.sorted().map(String.init).joined(separator: " ")]
    }
}
