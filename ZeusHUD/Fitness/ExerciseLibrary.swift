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

/// Wie man atmet und wie viel man macht, je nach Art der Übung (Web: exBreath und exDose, Android: ExAdvice)
enum ExAdvice {
    /// Flotte Übungen: auf Zeit statt auf Wiederholungen
    private static let tempo = Set("jumpingjack highknees buttkick march stepjack sealjack jumprope mountain skater flutter bicycle swimmer crabwalk band_walk".split(separator: " ").map(String.init))
    static func breath(_ id: String) -> String {
        let g = ExInfo.groups(id)
        if g.contains("dehnen") { return "Tief einatmen, beim Ausatmen etwas weiter in die Dehnung." }
        if g.contains("kampf") { return "Bei jedem Schlag oder Tritt kurz und kräftig ausatmen." }
        if tempo.contains(id) { return "Ruhig weiteratmen, nie die Luft anhalten." }
        switch ExInfo.kind(id) {
        case .time: return "Ruhig weiteratmen, nie die Luft anhalten."
        case .cardio: return "Gleichmäßig atmen. Kannst du noch sprechen, passt das Tempo."
        default: return "Beim Anstrengen ausatmen, beim Zurückgehen einatmen."
        }
    }
    static func dose(_ id: String) -> String {
        let g = ExInfo.groups(id), k = ExInfo.kind(id), s = ExInfo.side(id) ? " je Seite" : ""
        if g.contains("dehnen") { return k == .body ? "8 bis 10 langsame Wiederholungen\(s)." : "2 Mal 30 Sekunden\(s)." }
        if g.contains("kampf") { return "3 Runden zu 1 bis 2 Minuten, dazwischen 1 Minute Pause." }
        if tempo.contains(id) { return "3 Mal 30 bis 45 Sekunden." }
        switch k {
        case .time: return "3 Mal 20 bis 45 Sekunden\(s)."
        case .cardio: return ""
        case .kg: return "3 Sätze mit 8 bis 12 Wiederholungen\(s), 60 bis 90 Sekunden Pause."
        case .body: return "3 Sätze mit 8 bis 15 Wiederholungen\(s)."
        }
    }
}
