import SwiftUI

/// Einträge zu „Was tut mir gut?“ (habits.json). Bleiben wie die Stimmung nur auf dem iPhone: nie hochgeladen, nicht in der Sicherungsliste, nicht an die KI.
@MainActor
final class GoodStore: ObservableObject {
    static let shared = GoodStore()
    @Published private(set) var log: [Good.Evening] = Storage.load("habits.json", as: [Good.Evening].self) ?? []

    /// Fortlaufende Nummer des Kalendertags, unabhängig von Zeitzone und Sommerzeit
    nonisolated static func number(_ t: Date) -> Int {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: t)
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return Int(((utc.date(from: c) ?? t).timeIntervalSince1970 / 86_400).rounded(.down))
    }
    /// Der Abend, der gerade läuft
    static func tonight(_ now: Date = Date()) -> Int { Good.day(number(now), hour: Calendar.current.component(.hour, from: now)) }

    func tags(_ d: Int) -> [String]? { log.first { $0.d == d }?.tags }

    /// nil löscht den Eintrag, eine leere Liste heißt „Nichts davon“
    func put(_ d: Int, _ tags: [String]?) {
        log = Array((log.filter { $0.d != d } + (tags.map { [Good.Evening(d: d, tags: $0)] } ?? [])).sorted { $0.d < $1.d }.suffix(400))
        Storage.save(log, "habits.json")
    }
    func toggle(_ d: Int, _ tag: String) {
        let old = tags(d) ?? [], new = old.contains(tag) ? old.filter { $0 != tag } : old + [tag]
        put(d, new.isEmpty ? nil : new)
    }

    /// Schlaf, Ruhepuls, Stimmung und Energie je Tag. Eine Nacht zählt zu dem Tag, an dem man aufwacht.
    static func next(history: HistoryData, live: LiveLog, health: HealthReader?, moods: [MoodEntry]) -> [Int: Good.Next] {
        let x = InsightEngine.input(history: history, live: live, health: health)
        var out: [Int: Good.Next] = [:]
        // Unter 2 Stunden fehlt meist der größte Teil der Nacht
        for (t, v) in x.sleepHours where v >= 2 { out[number(t), default: .init()].sleep = v * 60 }
        for (t, v) in x.resting where v > 0 { out[number(t), default: .init()].pulse = v }
        // Energie 0 heißt nicht angegeben
        for m in moods { let d = number(m.date); out[d, default: .init()].mood = Double(m.mood); if m.energy > 0 { out[d, default: .init()].energy = Double(m.energy) } }
        return out
    }

    #if targetEnvironment(simulator)
    /// Für Bilder (Startwert -neues.demo YES): fünf Wochen, in denen Alkohol den Schlaf verkürzt und ein Tag draußen die Stimmung hebt
    static let demo = UserDefaults.standard.bool(forKey: "neues.demo")
    static func demoFindings() -> [Good.Finding] {
        let today = number(Date()), log = (1...35).map { i in Good.Evening(d: today - i, tags: (i % 4 == 0 ? ["alcohol"] : []) + (i % 3 == 0 ? ["out"] : [])) }
        var next: [Int: Good.Next] = [:]
        for e in log { let b = Double(e.d % 5), a = e.tags.contains("alcohol"); next[e.d + 1] = .init(sleep: (a ? 385 : 440) + b * 6, pulse: (a ? 62 : 56) + b / 2, mood: e.tags.contains("out") ? 4.4 : 3.2, energy: nil) }
        return Good.findings(log, next)
    }
    #endif
}
