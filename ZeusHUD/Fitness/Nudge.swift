import Foundation

// Fluselo stupst an: höchstens eine Mitteilung am Tag, nur wenn sie gerade passt. Nie vorwurfsvoll, eine Pause ist immer in Ordnung.
// Regeln und Texte müssen auf Android (fitness/Nudge.kt), iPhone und Web (app/js/anstupser.js) gleich bleiben.
// Diese Datei kommt ohne SwiftUI aus, damit tests/anstupser sie ohne iPhone prüfen kann.

enum NudgeKind: String, CaseIterable, Codable {
    case serie = "SERIE", schritte = "SCHRITTE", wasser = "WASSER", ruhig = "RUHIG", schlaf = "SCHLAF"
    /// Haltung aus fluselo.json
    var pose: String {
        switch self {
        case .serie, .schritte: return "fit"
        case .wasser: return "normal"
        case .ruhig: return "traege"
        case .schlaf: return "muede"
        }
    }
}

struct NudgeText: Codable, Equatable {
    var kind: NudgeKind
    var title: String, body: String
}

/// Was Fluselo weiß, wenn er nachsieht
struct NudgeDay {
    /// Minuten seit Mitternacht
    var minute: Int
    /// nil = unbekannt
    var steps: Int?
    /// So viele Minuten ist der Schrittstand alt
    var age: Int?
    var goal: Int
    /// Trainingsminuten heute
    var train: Int
    /// Tage in Folge mit Schrittziel, bis gestern
    var streak: Int
    var water: Double, waterGoal: Double
    var sleep: Double?
    /// Bewegung der letzten Tage (je 0 bis 1, gestern zuerst), nil = noch keine Daten
    var week: [Double]?
    var training = false
    /// Die Erinnerung an die Schlafenszeit ist an
    var bedtime = false
    /// Tag im Jahr, damit die Sprüche wechseln
    var day = 1
    /// Je Art: Tage seit dem letzten Mal
    var ago: [NudgeKind: Int] = [:]
}

enum Nudge {
    /// Um diese Uhrzeit sieht Fluselo nach (einstellbar zwischen `first` und `last`), um `late` noch einmal wegen des Schlafs
    static let time = 18 * 60 + 30, first = 15 * 60, last = 20 * 60 + 30, late = 21 * 60
    private static let end = 22 * 60 + 30
    private static let german = Locale(identifier: "de_DE")

    /// Was passt gerade? nil = Fluselo bleibt still.
    static func pick(_ d: NudgeDay) -> NudgeText? {
        func since(_ k: NudgeKind) -> Int { d.ago[k] ?? 999 }
        if d.training || d.ago.values.contains(where: { $0 < 1 }) { return nil }
        let short = d.sleep.map { $0 < 6 } ?? false
        if d.minute >= late && d.minute < end {
            guard short, let h = d.sleep, !d.bedtime, since(.schlaf) >= 2 else { return nil }
            let hours = String(format: "%.1f", locale: german, (h * 10).rounded(.down) / 10)
            return NudgeText(kind: .schlaf, title: "Fluselo: Heute früher ins Bett?", body: "Letzte Nacht waren es nur \(hours) Stunden. Ich mache auch bald die Augen zu.")
        }
        if d.minute < first || d.minute >= late { return nil }
        // Ein Schrittstand, der älter als 3 Stunden ist, sagt nichts mehr über heute
        let age = d.age ?? 9999, known = (d.steps ?? 0) > 0 && age <= 180, steps = d.steps ?? 0
        let left = known ? d.goal - steps : 0
        if left > 0 {
            let m = (left + 99) / 100, n = (m * 100).formatted(.number.locale(german))
            let walk = m < 5 ? "keine 5 Minuten" : "etwa \(m) Minuten", now = age <= 10, maybe = "Vorhin fehlten noch rund \(n) Schritte"
            if d.streak >= 3 && left * 2 <= d.goal && left <= 5000 {
                let rest = short || d.train >= 30 ? " Brauchst du eine Pause, ist das auch in Ordnung." : ""
                return now ? NudgeText(kind: .serie, title: "Fluselo: Noch \(n) Schritte",
                                       body: "Dein Schrittziel hast du \(d.streak) Tage in Folge geschafft. \(walk.prefix(1).uppercased() + walk.dropFirst()) gehen, und es sind \(d.streak + 1).\(rest)")
                    : NudgeText(kind: .serie, title: "Fluselo: \(d.streak) Tage in Folge",
                                body: "\(maybe) bis zum Ziel. Vielleicht hast du sie schon? Sonst machen wir die \(d.streak + 1) zusammen voll.\(rest)")
            }
            // Wer schon trainiert hat, darf die Füße hochlegen
            if left * 10 <= d.goal * 3 && left <= 3000 && d.train < 30 {
                let say = ["Das sind \(walk) zu Fuß, dann haben wir unser Ziel. Kommst du mit?", "Eine Runde raus, \(walk). Ich bin dabei!",
                           "Fast geschafft! Das sind \(walk). Drehen wir noch eine kleine Runde?"]
                return now ? NudgeText(kind: .schritte, title: "Fluselo: Noch \(n) Schritte", body: say[d.day % 3])
                    : NudgeText(kind: .schritte, title: "Fluselo: Fast am Ziel", body: "\(maybe). Vielleicht hast du sie schon? Sonst drehen wir noch eine kleine Runde.")
            }
        }
        let ml = d.waterGoal - d.water
        if d.water > 0 && ml > 0 && ml <= 500 {
            return NudgeText(kind: .wasser, title: ml <= 250 ? "Fluselo: Noch ein Glas Wasser" : "Fluselo: Noch zwei Gläser Wasser", body: "Dann hast du dein Trinkziel für heute. Prost!")
        }
        // Mehrere gemütliche Tage: höchstens alle 3 Tage fragen und nicht nach einer kurzen Nacht. Tage ganz ohne Werte zählen nicht als gemütlich.
        let w = (d.week ?? []).prefix(3), calm = w.count == 3 && w.allSatisfy { $0 < 0.3 } && w.contains { $0 > 0 }
        if known && age <= 120 && calm && !short && since(.ruhig) >= 3 && max(Double(steps) / Double(max(1, d.goal)), Double(d.train) / 30) < 0.3 {
            let say = ["Ich würde mir gern kurz die Beine vertreten. Kommst du mit?", "Die letzten Tage waren gemütlich. Eine kleine Runde tut uns beiden gut.",
                       "Einmal frische Luft schnappen? Danach machen wir es uns wieder gemütlich."]
            return NudgeText(kind: .ruhig, title: "Fluselo: Nur 5 Minuten?", body: say[d.day % 3])
        }
        return nil
    }
}

/// Anders als Android darf das iPhone zur Uhrzeit selbst nichts nachrechnen. Die Mitteilung wird deshalb vorgemerkt und bei jedem neuen Stand
/// ersetzt oder gestrichen. Ist ihre Zeit vorbei, gilt sie als gezeigt.
struct NudgePlan: Codable, Equatable {
    struct Next: Codable, Equatable { var at: Date; var text: NudgeText }
    /// Art → wann zuletzt gezeigt
    var sent: [String: Date] = [:]
    var next: Next?

    /// Rechnet neu, was als Nächstes heute kommt. `day` liefert Fluselos Wissen für den Zeitpunkt, an dem die Mitteilung erscheinen würde.
    mutating func update(now: Date, minute: Int, cal: Calendar = .current, day: (Date) -> NudgeDay) {
        if let n = next, n.at <= now { sent[n.text.kind.rawValue] = n.at; next = nil }
        next = nil
        for m in [min(Nudge.last, max(Nudge.first, minute)), Nudge.late] {
            guard let at = cal.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: now), at > now else { continue }
            var d = day(at)
            d.minute = m
            for k in NudgeKind.allCases {
                if let s = sent[k.rawValue] { d.ago[k] = cal.dateComponents([.day], from: cal.startOfDay(for: s), to: cal.startOfDay(for: at)).day ?? 0 }
            }
            if let t = Nudge.pick(d) { next = Next(at: at, text: t); return }
        }
    }
}
