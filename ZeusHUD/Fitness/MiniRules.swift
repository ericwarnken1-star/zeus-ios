import Foundation

/// Ansagen im Kurz-Training. Reine Regeln, im Web (js/uebungen.js) und auf Android (MiniRules.kt) gleich.
enum MiniRules {
    static let calls: [String: [String]] = {
        var out: [String: [String]] = [:]
        for l in ExerciseData.calls.split(separator: "\n") { let f = l.components(separatedBy: "|"); if f.count > 1 { out[f[0]] = f[1].components(separatedBy: "~") } }
        return out
    }()

    /// Welche Seite gerade dran ist: 0 = ohne Seiten, 1 = erste, 2 = zweite Seite
    static func side(_ step: MiniStep, _ left: Int) -> Int { !ExInfo.side(step.exercise) ? 0 : left > step.seconds / 2 ? 1 : 2 }

    /// Der Rat aus „Häufiger Fehler“, ohne den Fehler selbst
    static func advice(_ e: Exercise) -> String { e.fault.range(of: ". ").map { String(e.fault[$0.upperBound...]) } ?? "" }

    /// Was bei dieser Restzeit gesagt wird. `left` = volle Dauer heißt: Der Schritt beginnt gerade.
    static func cue(_ steps: [MiniStep], _ i: Int, _ left: Int) -> String {
        let step = steps[i], secs = step.seconds, gone = secs - left, e = Catalog.exercise(step.exercise)
        if step.exercise == "rest" {
            guard gone == 0, i + 1 < steps.count else { return "" }
            let n = Catalog.exercise(steps[i + 1].exercise).name
            return i == 0 ? "Mach dich bereit. Erste Übung: \(n)" : secs >= 20 ? "Pause. Danach: \(n)" : "Gleich: \(n)"
        }
        if gone == 0 { return i > 0 && steps[i - 1].exercise == "rest" ? "Los" : e.name }
        let half = secs / 2, side = ExInfo.side(step.exercise)
        if side && left == half { return "Seite wechseln" }
        if let c = calls[step.exercise], !side { return gone % 5 == 3 && left > 4 ? c[gone / 5 % c.count] : "" }
        if secs >= 25 && gone == 8 && left != half { return advice(e) }
        return secs >= 35 && left == 10 ? "Noch zehn Sekunden" : ""
    }
}
