import Foundation

// Übungs-Bibliothek: Einteilung, Suche und Filter. Gleiche Regeln wie Android (fitness/ExerciseLibrary.kt) und Web (js/uebungen.js), gemeinsame Fälle in tests/uebungen/testfaelle.json.

/// Übungen mit dem eigenen Körper zählen nach Wiederholungen, gehaltene nach Sekunden (stehen in reps), Ausdauergeräte gehören nicht ins Kraft-Logbuch.
enum LiftKind: String { case kg, body, time, cardio }

/// Art, Seiten und Muskelgruppen je Übung
enum ExInfo {
    private struct Info { let kind: LiftKind; let side: Bool; let groups: [String] }
    private static let table: [String: Info] = {
        var out: [String: Info] = [:]
        for l in ExerciseData.kinds.split(whereSeparator: { $0 == "," || $0 == "\n" }) {
            let w = l.split(separator: " ").map(String.init)
            guard w.count >= 2 else { continue }
            let kind: LiftKind
            switch w[1].first { case "k": kind = .body; case "z": kind = .time; case "a": kind = .cardio; default: kind = .kg }
            out[w[0]] = Info(kind: kind, side: w[1].hasSuffix("s"), groups: Array(w.dropFirst(2)))
        }
        return out
    }()
    static func kind(_ id: String) -> LiftKind { table[id]?.kind ?? .kg }
    static func side(_ id: String) -> Bool { table[id]?.side ?? false }
    static func groups(_ id: String) -> [String] { table[id]?.groups ?? [] }
}
