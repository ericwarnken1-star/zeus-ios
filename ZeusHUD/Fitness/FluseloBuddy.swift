import Foundation

// Fluselo lebt mit: Bewegung macht ihn fit, schlechter Schlaf müde, erreichte Ziele bringen Outfits.
// Alles wird auf dem iPhone aus vorhandenen Werten berechnet. Die Regeln müssen auf Android, iPhone und Web gleich bleiben.
// Er wird nie krank, traurig oder böse: Ein Ruhetag ist in Ordnung.
// Diese Datei kommt ohne SwiftUI aus, damit tests/fluselo sie ohne iPhone prüfen kann.

enum FluseloMood: String, CaseIterable {
    /// Der Rohwert ist zugleich der Name der Haltung in fluselo.json
    case training, schlaeft, stolz, muede, fit, normal, traege
    var title: String {
        switch self {
        case .training: return "Trainiert mit dir"
        case .schlaeft: return "Schläft"
        case .stolz: return "Stolz auf dich"
        case .muede: return "Müde"
        case .fit: return "Topfit"
        case .normal: return "Gut drauf"
        case .traege: return "Gemütlich"
        }
    }
}

/// Was Fluselo über den Tag weiß
struct FluseloDay {
    /// Minuten seit Mitternacht
    var minute: Int
    var steps: Int
    var stepGoal: Int
    var trainMin: Int
    var sleepHours: Double?
    /// Bewegung der letzten 7 Tage vor heute (je 0 bis 1, gestern zuerst), nil = noch keine Daten
    var week: [Double]?
    var training = false

    /// Bewegung heute, 0 bis 1: Schritte oder Trainingsminuten, das Bessere zählt. Füllt die Scheibe auf seinem Bauch.
    var today: Double { FluseloRules.move(steps, stepGoal, trainMin) }

    /// Kondition, 0 bis 1: Schnitt der letzten 7 Tage. Heute zählt nur mit, wenn es ihn hebt, sonst wäre Fluselo jeden Morgen schlapp.
    var form: Double? {
        guard let w = week, !w.isEmpty else { return today > 0 ? today : nil }
        return max(w.reduce(0, +) / Double(w.count), (w.prefix(6).reduce(0, +) + today) / 7)
    }

    /// Energie, 0 bis 1: ab 8 Stunden Schlaf voll
    var energy: Double? { sleepHours.map { min(1, max(0, $0 / 8)) } }

    var mood: FluseloMood {
        if training { return .training }
        if minute >= 22 * 60 + 30 || minute < 5 * 60 + 30 { return .schlaeft }
        if today >= 1 { return .stolz }
        // Bewegung macht munter: ab gut der Hälfte des Tagesziels ist die kurze Nacht vergessen
        if let s = sleepHours, s < 6, today < 0.6 { return .muede }
        guard let f = form else { return .normal }
        if f >= 0.65 || (f >= 0.35 && today >= 0.6) { return .fit }
        return f >= 0.35 || today >= 0.3 ? .normal : .traege
    }
}

enum FluseloRules {
    /// Bewegungsziel in Minuten, wie bei den Herz-Ringen
    static let trainGoal = 30

    static func move(_ steps: Int, _ stepGoal: Int, _ trainMin: Int) -> Double {
        min(1, max(0, Double(steps) / Double(max(1, stepGoal)), Double(trainMin) / Double(trainGoal)))
    }

    /// Die 7 Tage vor heute, gestern zuerst. Eingetragenes Krafttraining ohne Dauer zählt als gut halber Tag.
    static func week(steps: [(Date, Int)], workouts: [(Date, Int)], stepGoal: Int, now: Date = Date(), trained: (Date) -> Bool) -> [Double]? {
        let cal = Calendar.current, today = cal.startOfDay(for: now)
        let days = (1...7).compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
        guard let first = days.last else { return nil }
        func perDay(_ list: [(Date, Int)]) -> [Date: Int] {
            list.reduce(into: [:]) { if $1.0 >= first && $1.0 < today { $0[cal.startOfDay(for: $1.0), default: 0] += $1.1 } }
        }
        let s = perDay(steps), m = perDay(workouts)
        if s.isEmpty && m.isEmpty && !days.contains(where: trained) { return nil }
        return days.map { max(move(s[$0] ?? 0, stepGoal, m[$0] ?? 0), trained($0) ? 0.6 : 0) }
    }

    // MARK: Sprüche
    private static let short: [FluseloMood: [String]] = [
        .training: ["Los, weiter!", "Wir schaffen das!", "Stark, bleib dran!"],
        .schlaeft: ["Chrrr …", "Gute Nacht!", "Psst …"],
        .stolz: ["Ziel geschafft!", "Wir sind spitze!", "Was für ein Tag!"],
        .muede: ["Uaaah, müde …", "Kurze Nacht, oder?", "Heute mal ruhig."],
        .fit: ["Ich bin topfit!", "Lust auf mehr?", "Läuft bei uns!"],
        .normal: ["Schön, dich zu sehen!", "Kleine Runde?", "Alles gut bei mir!"],
        .traege: ["Gehen wir raus?", "Runde um den Block?", "Nur 5 Minuten?"],
    ]

    /// Kurzer Spruch für die Sprechblase, wechselt täglich und mit der Laune
    static func say(_ m: FluseloMood, on day: Date = Date()) -> String {
        let list = short[m] ?? []
        return list.isEmpty ? "" : list[(Calendar.current.ordinality(of: .day, in: .year, for: day) ?? 0) % list.count]
    }

    /// Ein bis zwei Sätze für seine Seite: warum er so drauf ist und was hilft
    static func explain(_ d: FluseloDay) -> String {
        switch d.mood {
        case .training: return "Du trainierst gerade, also schwitzt Fluselo mit."
        case .schlaeft: return "Fluselo schläft schon. Guter Schlaf macht euch beide morgen fit."
        case .stolz: return "Du hast dein Bewegungsziel für heute geschafft. Fluselo platzt fast vor Stolz."
        case .muede: return "Du hast nur \(hours(d.sleepHours ?? 0)) geschlafen, das merkt auch Fluselo. \(left(d, 0.6)) machen ihn wieder munter. Eine Pause ist heute aber genauso gut."
        case .fit: return "Du warst in den letzten Tagen viel in Bewegung. Das hält Fluselo topfit."
        case .normal:
            return d.form == nil ? "Fluselo lernt dich gerade erst kennen. Mit deinen Schritten, Trainings und deinem Schlaf wird er lebendig."
                : "Fluselo geht es gut. \(left(d, 1)), und ihr habt euer Ziel für heute."
        case .traege: return "Fluselo hat es sich gemütlich gemacht. \(left(d, 0.3)) bringen ihn wieder in Schwung."
        }
    }

    private static let german = Locale(identifier: "de_DE")
    static func hours(_ h: Double) -> String { String(format: "%.1f Stunden", locale: german, h) }

    /// „Noch 1.200 Schritte oder 8 Minuten Training“ bis zum Anteil `f` des Tagesziels, Schritte auf 100 gerundet
    static func left(_ d: FluseloDay, _ f: Double) -> String {
        let s = Int((max(0, Double(d.stepGoal) * f - Double(d.steps)) / 100).rounded(.up)) * 100
        let m = Int(max(0, Double(trainGoal) * f - Double(d.trainMin)).rounded(.up))
        return "Noch \(max(100, s).formatted(.number.locale(german))) Schritte oder \(max(1, m)) \(m <= 1 ? "Minute" : "Minuten") Training"
    }
}

/// Outfit und das Ziel dahinter
struct FluseloOutfit: Identifiable {
    /// Woran das Ziel gemessen wird. `total` = Tage insgesamt, `best` = längste Serie.
    enum Goal { case total(String), best(String), level, routes }
    let id: String, name: String, goal: String
    let need: Int
    let measure: Goal

    static let all: [FluseloOutfit] = [
        .init(id: "stirnband", name: "Stirnband", goal: "Dein erstes Training", need: 1, measure: .total("workout")),
        .init(id: "turnschuhe", name: "Turnschuhe", goal: "Schrittziel einmal schaffen", need: 1, measure: .total("steps")),
        .init(id: "flasche", name: "Trinkflasche", goal: "Wasserziel an 3 Tagen", need: 3, measure: .total("water")),
        .init(id: "schlafmuetze", name: "Schlafmütze", goal: "3 Nächte mit 7 Stunden Schlaf", need: 3, measure: .total("sleep")),
        .init(id: "kopfhoerer", name: "Kopfhörer", goal: "Level 5 erreichen", need: 5, measure: .level),
        .init(id: "sonnenbrille", name: "Sonnenbrille", goal: "Schrittziel 7 Tage in Folge", need: 7, measure: .best("steps")),
        .init(id: "schal", name: "Schal", goal: "Wasserziel 7 Tage in Folge", need: 7, measure: .best("water")),
        .init(id: "hantel", name: "Hantel", goal: "An 10 Tagen trainieren", need: 10, measure: .total("workout")),
        .init(id: "wanderhut", name: "Wanderhut", goal: "Eine virtuelle Strecke schaffen", need: 1, measure: .routes),
        .init(id: "medaille", name: "Medaille", goal: "An 25 Tagen trainieren", need: 25, measure: .total("workout")),
        .init(id: "krone", name: "Krone", goal: "Level 10 erreichen", need: 10, measure: .level),
        .init(id: "umhang", name: "Umhang", goal: "Schrittziel 30 Tage in Folge", need: 30, measure: .best("steps")),
    ]
}

/// Was sich Fluselo merkt (fluselo.json, zieht beim Handywechsel mit um)
struct FluseloSaved: Codable, Equatable {
    /// Platz (kopf, gesicht, hals, hand, fuesse, ruecken) → Outfit
    var worn: [String: String] = [:]
    /// Outfits, die schon gezeigt wurden
    var seen: Set<String> = []
    /// Auf der Startseite neben dem Herz
    var home = true

    init() {}
    /// Fehlt ein Feld (Datei von Android oder aus einer älteren Version), gilt der Vorgabewert
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        worn = try c.decodeIfPresent([String: String].self, forKey: .worn) ?? [:]
        seen = try c.decodeIfPresent(Set<String>.self, forKey: .seen) ?? []
        home = try c.decodeIfPresent(Bool.self, forKey: .home) ?? true
    }

    /// An- oder ausziehen, je Platz ein Teil
    mutating func wear(_ place: String, _ id: String) { worn[place] = worn[place] == id ? nil : id }
}
