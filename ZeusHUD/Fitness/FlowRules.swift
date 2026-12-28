import Foundation

/// Regeln für kürzere Abläufe: letztes Krafttraining wiederholen, Eingekauftes in den Vorrat, Start mit einem Tipp, Neues aus anderen Apps.
/// Auf Web (js/ablauf.js), Android (fitness/FlowRules.kt) und hier gleich, gemeinsame Testfälle: tests/ablaeufe/testfaelle.json
enum FlowRules {
    /// Sekunden bis zum Start des GPS-Trainings
    static let count = 3

    // MARK: Krafttraining

    /// Ein Satz aus dem Logbuch. `day` ist eine Zahl, die mit jedem Kalendertag wächst
    struct Done { let exercise: String; let day: Int; let set: LiftRules.Work }
    struct Item: Equatable { let exercise: String; let sets: [LiftRules.Work] }
    /// Übung `at` im Plan, Satz `set`, beide ab 0
    struct Step: Equatable { let at: Int; let set: Int }

    /// Das letzte Training vor heute, Übungen in der Reihenfolge von damals. `sets`: ältester zuerst
    static func plan(_ sets: [Done], today: Int) -> [Item] {
        let old = sets.filter { $0.day < today }
        guard let day = old.map(\.day).max() else { return [] }
        var order: [String] = [], by: [String: [LiftRules.Work]] = [:]
        for s in old where s.day == day {
            if by[s.exercise] == nil { order.append(s.exercise) }
            by[s.exercise, default: []].append(s.set)
        }
        return order.map { Item(exercise: $0, sets: by[$0]!) }
    }

    /// Was als Nächstes dran ist, nil wenn alles geschafft ist. `done`: gemachte Sätze je Übung
    static func step(_ plan: [Item], _ done: [String: Int], skip: [String] = []) -> Step? {
        plan.firstIndex { !skip.contains($0.exercise) && (done[$0.exercise] ?? 0) < $0.sets.count }.map { Step(at: $0, set: done[plan[$0].exercise] ?? 0) }
    }

    /// Womit die Eingabe anfängt: wie letztes Mal. Wer heute mehr oder weniger auflegt, behält den Unterschied für die nächsten Sätze.
    static func prefill(_ sets: [LiftRules.Work], _ done: [LiftRules.Work]) -> LiftRules.Work {
        let n = done.count, s = sets[min(n, sets.count - 1)]
        return n == 0 ? s : LiftRules.Work(kg: max(0, s.kg + done[n - 1].kg - sets[min(n, sets.count) - 1].kg), reps: s.reps)
    }

    static func exercises(_ n: Int) -> String { n == 1 ? "1 Übung" : "\(n) Übungen" }
    static func setCount(_ n: Int) -> String { n == 1 ? "1 Satz" : "\(n) Sätze" }
    static func about(_ plan: [Item]) -> String { "\(exercises(plan.count)), \(setCount(plan.reduce(0) { $0 + $1.sets.count }))" }
    static func finished(_ exercises: Int, _ sets: Int) -> String { sets > 0 ? "Geschafft: \(self.exercises(exercises)), \(setCount(sets))" : "Beendet, ohne einen Satz." }

    // MARK: Einkauf in den Vorrat

    /// Kommt das von selbst in den Vorrat? Klopapier nicht, Gewürze und Öl auch nicht. `left`: Tage, die derselbe Vorrat noch hält, nil = keiner da
    static func stocks(aisle: String, cat: String, left: Int?) -> Bool { aisle != "haus" && cat != "gewuerz" && !((left ?? 0) > 3) }

    /// „In den Vorrat gelegt: Milch und Brot“
    static func stocked(_ names: [String]) -> String {
        let n = names.count
        return "In den Vorrat gelegt: " + (n > 3 ? "\(names.prefix(2).joined(separator: ", ")) und \(n - 2) mehr" : n < 2 ? names.joined() : names.dropLast().joined(separator: ", ") + " und " + names[n - 1])
    }

    // MARK: Neues aus anderen Apps (nur auf dem Handy), Zeiten in Millisekunden

    private static let minute = 60_000, day = 86_400_000

    /// Höchstens alle 15 Minuten nachsehen. `last` = 0: noch nie
    static func importDue(now: Int, last: Int) -> Bool { last > now || now - last >= 15 * minute }
    /// Ab wann gelesen wird: beim ersten Mal 30 Tage, danach drei Tage vor dem letzten Mal, weil Uhren oft verspätet abgleichen
    static func importFrom(now: Int, last: Int) -> Int { last <= 0 ? now - 30 * day : max(now - 30 * day, min(last, now) - 3 * day) }
    /// Dasselbe Training, das DigiFit schon aufgezeichnet hat? Dann liegt es mindestens zur Hälfte in einem vorhandenen.
    static func twin(_ start: Int, _ end: Int, _ have: [(Int, Int)]) -> Bool { have.contains { (min(end, $0.1) - max(start, $0.0)) * 2 >= end - start } }
    /// „Neu aus anderen Apps: 2 Trainings und 1 Gewichtswert“, leer wenn nichts Neues dabei ist
    static func imported(_ workouts: Int, _ weights: Int) -> String {
        let l = [workouts == 0 ? nil : workouts == 1 ? "1 Training" : "\(workouts) Trainings", weights == 0 ? nil : weights == 1 ? "1 Gewichtswert" : "\(weights) Gewichtswerte"].compactMap { $0 }
        return l.isEmpty ? "" : "Neu aus anderen Apps: " + l.joined(separator: " und ")
    }
}
