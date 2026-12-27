import Foundation

// Wochen-Story: Sonntags kommen die besten Momente der Woche als bunte Bilder zum Durchtippen und Teilen.
// Alles wird auf dem iPhone aus vorhandenen Werten berechnet, verschickt wird nichts, außer man teilt ein Bild selbst.
// Regeln, Texte und Bildaufbau müssen auf Android (fitness/WeekStory.kt), iPhone und Web (js/wochenstory.js) gleich bleiben,
// gemeinsame Testfälle: tests/wochenstory/testfaelle.json.
// Die Story lobt nur: Was schlechter lief als letzte Woche, kommt nicht vor. Gewicht, Kalorien, Blutdruck, Zyklus, Medikamente und Laborwerte nie.
// Diese Datei kommt ohne SwiftUI aus, damit tests/wochenstory sie ohne iPhone prüfen kann.

/// Ein Training der Woche. `day` 0 = Montag, `minute` Beginn in Minuten seit Mitternacht.
struct WeekTraining: Codable, Equatable { let day: Int, minute: Int; let sport: String; let min: Int; let meters: Double }
/// Ein Satz aus dem Kraft-Logbuch. `record`: war beim Eintragen der beste für diese Übung
struct WeekLift: Codable, Equatable { let day: Int; let name: String; let kg: Double; let reps: Int; let record: Bool }

/// Rohwerte einer Woche, Montag bis Sonntag. 0 heißt überall „kein Wert“.
struct WeekData: Codable, Equatable {
    var monday: String
    /// So viele Minuten der Woche sind schon vorbei
    var minutes: Int
    var stepGoal: Int, steps: [Int], stepsBefore: [Int]
    /// Bester Tag vor dieser Woche
    var stepsBest: Int
    /// Stunden, die Nacht zählt zum Tag des Aufwachens
    var sleep: [Double], sleepBefore: [Double]
    var waterGoal: Double, water: [Double], waterBefore: [Double]
    var pulse: Double, resting: Double, restingBefore: Double
    var trainings: [WeekTraining], trainMinBefore: Int, farBefore: Double
    var lifts: [WeekLift]
    /// Training, dessen Strecke gezeigt wird, −1 = keins
    var routeOf: Int, route: [[Double]]
}

/// Eine Zeile auf einem Bild. `share` nur für Balken.
struct StoryRow: Equatable { let name: String, value: String; var share = 0.0 }

struct StoryCard: Equatable {
    let id: String, top: String, big: String
    var unit: String?, text: String?
    /// Zahl hinter `big`, zählt beim Einblenden hoch
    var value: Double?, digits = 0
    var rows: [StoryRow] = [], bars: [Double] = [], goal = 0.0, level = 0.0, route: [[Double]] = []

    /// Zum Vorlesen
    var alt: String {
        let l = [top, big + (unit.map { " " + $0 } ?? ""), text ?? ""] + rows.map { "\($0.name): \($0.value)" }
        return l.filter { !$0.isEmpty }.map { $0.hasSuffix(".") ? String($0.dropLast()) : $0 }.joined(separator: ". ") + "."
    }
}

/// Bewegung beim Einblenden: aufsteigen, aufploppen, nach oben wachsen, nach rechts wachsen, Linie zeichnen
enum StoryMove: String { case rise, pop, grow, wide, draw }

/// Ein Zeichenschritt in 1080 × 1920 Punkten. `i` = Reihenfolge beim Einblenden, nil = gleich da. Farben als „#RRGGBB“.
struct StoryOp {
    enum Kind {
        case back(from: String, to: String)
        case circle(x: Double, y: Double, r: Double)
        case rect(x: Double, y: Double, w: Double, h: Double, r: Double)
        /// Pfad in SVG-Schreibweise, gefüllt oder als Linie mit der Breite `width`
        case shape(d: String, stroke: Bool, width: Double)
        /// `y` = Oberkante, `align` l, c oder r im Feld der Breite `w`
        case words(text: String, x: Double, y: Double, w: Double, size: Double, weight: Int, align: Character, lines: Int, value: Double?, digits: Int)
        /// Fluselo: `x` Mitte, `y` Boden
        case figure(pose: String, x: Double, y: Double, h: Double)
    }
    let kind: Kind
    var color = "", alpha = 1.0
    var i: Int?
    var move = StoryMove.rise
}

enum WeekStory {
    static let w = 1080.0, h = 1920.0
    private static let days = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"], short = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
    private static let months = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]

    private static func round(_ v: Double) -> Int { Int((v + 0.5).rounded(.down)) }
    fileprivate static func r1(_ v: Double) -> Double { (v * 10 + 0.5).rounded(.down) / 10 }
    private static func sum(_ l: [Double]) -> Double { l.reduce(0, +) }
    private static func mean(_ l: [Double]) -> Double { l.isEmpty ? 0 : sum(l) / Double(l.count) }

    /// 12345.6 → „12.345,6“
    static func num(_ v: Double, _ digits: Int = 0) -> String {
        var p = 1; for _ in 0..<digits { p *= 10 }
        let n = round(v * Double(p)), s = Array(String(n / p))
        var g = ""
        for (i, c) in s.enumerated() { if i > 0 && (s.count - i) % 3 == 0 { g += "." }; g.append(c) }
        guard digits > 0 else { return g }
        let rest = String(n % p)
        return g + "," + String(repeating: "0", count: digits - rest.count) + rest
    }
    private static func num(_ v: Int) -> String { num(Double(v)) }
    private static func clock(_ hours: Double) -> String { let m = round(hours * 60); return "\(m / 60):\(m % 60 < 10 ? "0" : "")\(m % 60)" }
    /// Zahl und Wort mit festem Leerzeichen, damit „7 Sätze“ nie getrennt wird
    private static func many(_ n: Int, _ one: String, _ more: String) -> String { "\(num(n))\u{00a0}\(n == 1 ? one : more)" }

    // Gerechnet wird mit reinen Kalendertagen, unabhängig von Zeitzone und Sommerzeit
    private static let calendar: Calendar = { var c = Calendar(identifier: .iso8601); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    private static func date(_ monday: String, plus n: Int = 0) -> Date {
        let p = monday.split(separator: "-").compactMap { Int($0) }
        let d = calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))!
        return calendar.date(byAdding: .day, value: n, to: d)!
    }
    /// „21. bis 27. Dezember“
    static func range(_ monday: String) -> String {
        let a = calendar.dateComponents([.day, .month], from: date(monday)), b = calendar.dateComponents([.day, .month], from: date(monday, plus: 6))
        return "\(a.day!).\(a.month == b.month ? "" : " " + months[a.month! - 1]) bis \(b.day!). \(months[b.month! - 1])"
    }
    /// Kalenderwoche nach ISO: Der Donnerstag entscheidet, zu welchem Jahr sie zählt
    static func weekNo(_ monday: String) -> Int { (calendar.ordinality(of: .day, in: .year, for: date(monday, plus: 3))! - 1) / 7 + 1 }

    // MARK: - Auswertung

    /// Alles, was mehrere Karten brauchen
    private struct Facts {
        let steps: Int, stepDays: Int, goalDays: Int, trainMin: Int, trainDays: Int, meters: Double
        let nights: [Double], sleep: Double, water: Double, drinkDays: Int, waterDays: Int, lifted: Double, liftDays: Int
        /// Sportart und Minuten, die längste zuerst
        let sports: [(name: String, min: Int)]
        let best: Int, activeDays: Int

        init(_ w: WeekData) {
            steps = w.steps.reduce(0, +); stepDays = w.steps.filter { $0 > 0 }.count; goalDays = w.steps.filter { $0 >= w.stepGoal }.count
            trainMin = w.trainings.reduce(0) { $0 + $1.min }; trainDays = Set(w.trainings.map(\.day)).count; meters = sum(w.trainings.map(\.meters))
            nights = w.sleep.filter { $0 > 0 }; sleep = mean(nights)
            water = sum(w.water); drinkDays = w.water.filter { $0 > 0 }.count; waterDays = w.water.filter { $0 >= w.waterGoal }.count
            lifted = sum(w.lifts.map { $0.kg * Double($0.reps) }); liftDays = Set(w.lifts.map(\.day)).count
            var l: [(name: String, min: Int)] = []
            for t in w.trainings { if let i = l.firstIndex(where: { $0.name == t.sport }) { l[i].min += t.min } else { l.append((t.sport, t.min)) } }
            // Gleich lange bleiben in der Reihenfolge der Woche
            sports = l.enumerated().sorted { ($1.element.min, $0.offset) < ($0.element.min, $1.offset) }.map(\.element)
            // Bester Tag: Schritte und Training zählen beide, je Tagesziel ein Punkt
            let day = w.steps.enumerated().map { i, s in Double(s) / Double(max(1, w.stepGoal)) + Double(w.trainings.filter { $0.day == i }.reduce(0) { $0 + $1.min }) / 30 }
            best = day.firstIndex(of: day.max()!)!; activeDays = day.filter { $0 > 0 }.count
        }
    }

    private static let heavies: [(kg: Double, one: String, more: String)] = [(150_000, "ein Blauwal", "Blauwale"), (40_000, "ein voller Lkw", "volle Lkw"), (12_000, "ein Linienbus", "Linienbusse"),
        (5000, "ein Elefant", "Elefanten"), (1500, "ein Auto", "Autos"), (500, "ein Pferd", "Pferde"), (200, "ein Motorrad", "Motorräder")]
    private static func heavy(_ kg: Double) -> String {
        guard let h = heavies.first(where: { kg >= $0.kg }) else { return "" }
        let n = (kg / h.kg).rounded(.down)
        return n == 1 ? "Das ist so schwer wie \(h.one)." : "Das ist so schwer wie \(num(n)) \(h.more)."
    }
    private static func walked(_ steps: Int) -> String {
        let km = Double(steps) * 0.7 / 1000, m = (km / 42.195).rounded(.down), t = "Das sind ungefähr \(num(km)) km"
        return m >= 2 ? "\(t), also \(num(m)) Marathons." : m == 1 ? "\(t), mehr als ein Marathon." : km >= 21.0975 ? "\(t), mehr als ein Halbmarathon." : "\(t)."
    }

    /// Was sich gegenüber der Vorwoche verbessert hat. Tage ohne Uhr verfälschen nichts: verglichen werden nur Tage mit Werten.
    private static func better(_ w: WeekData) -> [StoryRow] {
        var out: [StoryRow] = []
        func on(_ l: [Int]) -> [Double] { l.filter { $0 >= 500 }.map(Double.init) }
        func some(_ l: [Double]) -> [Double] { l.filter { $0 > 0 } }
        let a = on(w.steps), b = on(w.stepsBefore)
        if a.count >= 4 && b.count >= 4 { let p = round((mean(a) / mean(b) - 1) * 100); if p >= 3 { out.append(StoryRow(name: "Schritte am Tag", value: "+\(num(p)) %")) } }
        let m = w.trainings.reduce(0) { $0 + $1.min } - w.trainMinBefore
        if w.trainMinBefore > 0 && m >= 10 { out.append(StoryRow(name: "Training", value: "+\(num(m)) Min.")) }
        let s = some(w.sleep), t = some(w.sleepBefore)
        if s.count >= 3 && t.count >= 3 { let d = round((mean(s) - mean(t)) * 60); if d >= 10 { out.append(StoryRow(name: "Schlaf pro Nacht", value: "+\(num(d)) Min.")) } }
        if w.resting > 0 && w.restingBefore > 0 { let d = round(w.restingBefore) - round(w.resting); if d >= 1 { out.append(StoryRow(name: "Ruhepuls", value: "\(num(d)) tiefer")) } }
        let x = some(w.water), y = some(w.waterBefore)
        if x.count >= 3 && y.count >= 3 { let p = round((mean(x) / mean(y) - 1) * 100); if p >= 5 { out.append(StoryRow(name: "Trinken am Tag", value: "+\(num(p)) %")) } }
        return Array(out.prefix(4))
    }

    private static func records(_ w: WeekData) -> [StoryRow] {
        var out: [StoryRow] = [], seen = Set<String>()
        let top = w.steps.max() ?? 0, far = w.trainings.map(\.meters).max() ?? 0
        if w.stepsBest > 0 && top > w.stepsBest { out.append(StoryRow(name: "Schritte an einem Tag", value: num(top))) }
        if w.farBefore > 0 && far > w.farBefore { out.append(StoryRow(name: "Längste Strecke", value: "\(num(far / 1000, 2)) km")) }
        let l = w.lifts.filter(\.record).enumerated().sorted { ($1.element.kg, $0.offset) < ($0.element.kg, $1.offset) }.map(\.element)
        for x in l where out.count < 4 && seen.insert(x.name).inserted {
            out.append(StoryRow(name: x.name, value: "\(num(x.kg, x.kg == x.kg.rounded() ? 0 : 1)) kg × \(x.reps)"))
        }
        return out
    }

    /// Wochentyp: der erste, der passt
    private static func kind(_ w: WeekData, _ f: Facts) -> (name: String, why: String) {
        let n = w.trainings.count
        if f.liftDays >= 3 { return ("Kraftpaket", "An \(f.liftDays) Tagen hast du Gewichte bewegt.") }
        if f.meters >= 25_000 { return ("Dauerbrenner", "\(num(f.meters / 1000)) km hast du beim Training zurückgelegt.") }
        if f.trainDays >= 5 { return ("Dauerbrenner", "An \(f.trainDays) Tagen hast du trainiert.") }
        if f.goalDays >= 5 { return ("Energiebündel", "An \(f.goalDays) Tagen hast du dein Schrittziel geschafft.") }
        if f.sports.count >= 3 { return ("Multitalent", "\(f.sports.count) verschiedene Sportarten in einer Woche.") }
        if n >= 2 && w.trainings.allSatisfy({ $0.minute < 540 }) { return ("Früher Vogel", "Alle deine Trainings waren vor 9 Uhr.") }
        if n >= 2 && w.trainings.allSatisfy({ $0.minute >= 1200 }) { return ("Nachteule", "Alle deine Trainings waren nach 20 Uhr.") }
        if f.waterDays >= 5 { return ("Wasserratte", "An \(f.waterDays) Tagen hast du dein Wasserziel geschafft.") }
        if f.nights.count >= 4 && f.sleep >= 8 { return ("Murmeltier", "\(clock(f.sleep)) Stunden Schlaf pro Nacht.") }
        if n >= 2 || (f.stepDays >= 4 && Double(f.steps) / Double(f.stepDays) >= 7000) { return ("Wirbelwind", "Du warst diese Woche viel in Bewegung.") }
        return ("Ruhepol", "Eine ruhige Woche tut auch mal gut.")
    }

    /// Inhalt aller Bilder; leer, wenn die Woche zu wenig hergibt
    static func cards(_ w: WeekData) -> [StoryCard] {
        let f = Facts(w)
        var out: [StoryCard] = []
        if f.steps > 0 && f.stepDays >= 2 {
            out.append(StoryCard(id: "schritte", top: "Deine Schritte", big: num(f.steps), unit: "Schritte",
                text: walked(f.steps) + (f.goalDays > 0 ? " An \(many(f.goalDays, "Tag", "Tagen")) hast du dein Ziel geschafft." : ""),
                value: Double(f.steps), bars: w.steps.map(Double.init), goal: Double(w.stepGoal)))
        }
        if f.activeDays >= 3 {
            let min = w.trainings.filter { $0.day == f.best }.reduce(0) { $0 + $1.min }
            var rows: [StoryRow] = []
            if w.steps[f.best] > 0 { rows.append(StoryRow(name: "Schritte", value: num(w.steps[f.best]))) }
            if min > 0 { rows.append(StoryRow(name: "Training", value: "\(num(min)) Min.")) }
            if w.sleep[f.best] > 0 { rows.append(StoryRow(name: "Schlaf davor", value: "\(clock(w.sleep[f.best])) Std.")) }
            out.append(StoryCard(id: "tag", top: "Dein bester Tag", big: days[f.best], rows: rows))
        }
        if f.trainMin >= 5 {
            var l = f.sports
            if l.count > 3 { l = Array(l.prefix(2)) + [("Weitere", l.dropFirst(2).reduce(0) { $0 + $1.min })] }
            out.append(StoryCard(id: "training", top: "Dein Training", big: num(f.trainMin), unit: f.trainMin == 1 ? "Minute trainiert" : "Minuten trainiert",
                text: "\(many(w.trainings.count, "Training", "Trainings")) an \(many(f.trainDays, "Tag", "Tagen")).", value: Double(f.trainMin),
                rows: l.map { StoryRow(name: $0.name, value: "\(num($0.min)) Min.", share: Double($0.min)) }))
        }
        if w.trainings.indices.contains(w.routeOf), w.route.count >= 8, w.trainings[w.routeOf].meters >= 500 {
            let far = w.trainings[w.routeOf]
            out.append(StoryCard(id: "strecke", top: "Deine längste Strecke", big: num(far.meters / 1000, 2), unit: "km",
                text: "\(far.sport) am \(days[far.day]), \(many(far.min, "Minute", "Minuten")).", value: far.meters / 1000, digits: 2, route: w.route))
        }
        if f.lifted >= 200 {
            out.append(StoryCard(id: "kraft", top: "Deine Kraft", big: num(f.lifted), unit: "kg bewegt",
                text: "\(heavy(f.lifted)) \(many(w.lifts.count, "Satz", "Sätze")) an \(many(f.liftDays, "Tag", "Tagen")).", value: f.lifted))
        }
        if f.nights.count >= 2 {
            let b = w.sleep.firstIndex(of: w.sleep.max()!)!
            out.append(StoryCard(id: "schlaf", top: "Dein Schlaf", big: clock(f.sleep), unit: "Stunden pro Nacht",
                text: "Am längsten in der Nacht auf \(days[b]): \(clock(w.sleep[b])) Stunden.", bars: w.sleep))
        }
        if f.drinkDays >= 2 {
            out.append(StoryCard(id: "trinken", top: "Getrunken", big: num(f.water / 1000, 1), unit: "Liter",
                text: "Das sind ungefähr \(num(f.water / 250)) Gläser." + (f.waterDays > 0 ? " An \(many(f.waterDays, "Tag", "Tagen")) hast du dein Ziel geschafft." : ""),
                value: f.water / 1000, digits: 1, level: min(1, f.water / max(1, w.waterGoal * 7))))
        }
        if w.pulse > 0 {
            let beats = Double(round(w.pulse * Double(w.minutes) / 1000) * 1000)
            out.append(StoryCard(id: "herz", top: "Dein Herz", big: num(beats), unit: "Herzschläge",
                text: "So oft hat dein Herz diese Woche ungefähr geschlagen." + (w.resting > 0 ? " In Ruhe waren es \(num(w.resting)) pro Minute." : ""), value: beats))
        }
        let rec = records(w)
        if !rec.isEmpty { out.append(StoryCard(id: "rekorde", top: "Neue Bestwerte", big: num(rec.count), unit: rec.count == 1 ? "neuer Rekord" : "neue Rekorde", rows: rec)) }
        let up = better(w)
        if !up.isEmpty { out.append(StoryCard(id: "vergleich", top: "Im Vergleich zur letzten Woche", big: "Es geht bergauf", rows: up)) }
        guard out.count >= 2 else { return [] }

        let k = kind(w, f)
        var tiles: [StoryRow] = []
        if f.steps > 0 { tiles.append(StoryRow(name: "Schritte", value: num(f.steps))) }
        if f.trainMin >= 5 { tiles.append(StoryRow(name: "Min. Training", value: num(f.trainMin))) }
        if !f.nights.isEmpty { tiles.append(StoryRow(name: "Schlaf pro Nacht", value: clock(f.sleep))) }
        if f.water > 0 { tiles.append(StoryRow(name: "Liter getrunken", value: num(f.water / 1000, 1))) }
        if f.meters >= 500 { tiles.append(StoryRow(name: "km beim Training", value: num(f.meters / 1000, 1))) }
        if f.lifted >= 200 { tiles.append(StoryRow(name: "kg bewegt", value: num(f.lifted))) }
        out.insert(StoryCard(id: "start", top: "KW \(weekNo(w.monday))", big: "Deine Woche", text: range(w.monday)), at: 0)
        out.append(StoryCard(id: "typ", top: "Dein Wochentyp", big: k.name, text: k.why))
        out.append(StoryCard(id: "finale", top: range(w.monday), big: "Meine Woche", rows: tiles))
        return out
    }

    /// Eine Zeile für die Mitteilung, leer ohne Story
    static func headline(_ w: WeekData) -> String {
        guard !cards(w).isEmpty else { return "" }
        let f = Facts(w)
        var p: [String] = []
        if f.steps > 0 { p.append("\(num(f.steps)) Schritte") }
        if !w.trainings.isEmpty { p.append(many(w.trainings.count, "Training", "Trainings")) }
        if f.activeDays >= 3 { p.append("bester Tag: \(days[f.best])") }
        if p.isEmpty && !f.nights.isEmpty { p.append("\(clock(f.sleep)) Stunden Schlaf pro Nacht") }
        if p.isEmpty { p.append("deine besten Momente") }
        return p.joined(separator: ", ") + ". Tippe für deine Story."
    }
}

// MARK: - Bildaufbau

extension WeekStory {
    /// Verlauf oben links und unten rechts, Schrift, Schmuck
    private static let look: [String: (from: String, to: String, ink: String, pop: String)] = [
        "start": ("#3A17C9", "#8A3FFC", "#FFFFFF", "#FFD23F"), "schritte": ("#FFD83D", "#FFAE1F", "#2B1800", "#F0403A"), "tag": ("#0055CC", "#0F84E0", "#FFFFFF", "#FFE05C"),
        "training": ("#C6F750", "#6FD63A", "#0F2B05", "#0F2B05"), "strecke": ("#0A0F2C", "#1F2E78", "#FFFFFF", "#4DFFB4"), "kraft": ("#005F63", "#008574", "#FFFFFF", "#FFD23F"),
        "schlaf": ("#120C44", "#4430A8", "#FFFFFF", "#FFE9A8"), "trinken": ("#D9F7FF", "#8ADFFF", "#04294A", "#1177DE"), "herz": ("#6A0838", "#D01C56", "#FFFFFF", "#FFFFFF"),
        "rekorde": ("#2B1703", "#8A5200", "#FFE9B0", "#FFC93C"), "vergleich": ("#E6FFF1", "#9CF0C4", "#04331F", "#00894F"), "typ": ("#C81E4A", "#F0502B", "#FFFFFF", "#FFF3E0"),
        "finale": ("#180B3D", "#5A2BE8", "#FFFFFF", "#FFD23F"),
    ]
    private static let white = "#FFFFFF"
    private static let heartBig = "M540 1590C540 1590 140 1340 140 1090C140 950 245 860 355 860C440 860 505 905 540 970C575 905 640 860 725 860C835 860 940 950 940 1090C940 1340 540 1590 540 1590Z"
    private static let heart = "M540 1510C540 1510 220 1305 220 1100C220 995 295 930 375 930C445 930 505 975 540 1045C575 975 635 930 705 930C785 930 860 995 860 1100C860 1305 540 1510 540 1510Z"
    private static let beat = "M60 1200L380 1200L425 1075L490 1335L550 1140L590 1200L1020 1200"
    private static let moon = "M930 214A130 130 0 1 0 1010 400A106 106 0 0 1 930 214Z"
    private static let hill = "M-10 1930L-10 1800L300 1690L560 1740L820 1560L1090 1420L1090 1930Z"
    private static let logo = "M108 1862C108 1862 90 1850 90 1838C90 1831 95 1827 100 1827C104 1827 107 1829 108 1832C109 1829 112 1827 116 1827C121 1827 126 1831 126 1838C126 1850 108 1862 108 1862Z"

    /// Zahl im Pfad, ohne „.0“
    private static func n(_ v: Double) -> String { v == v.rounded(.down) ? String(Int(v)) : String(v) }
    private static func rays(_ x: Double, _ y: Double, _ r: Double, _ count: Int) -> String {
        (0..<count).map { i in
            let a = (Double(i) - 0.25) * 2 * .pi / Double(count), b = (Double(i) + 0.25) * 2 * .pi / Double(count)
            return "M\(n(x)) \(n(y))L\(n(r1(x + r * cos(a)))) \(n(r1(y + r * sin(a))))L\(n(r1(x + r * cos(b)))) \(n(r1(y + r * sin(b))))Z"
        }.joined()
    }
    private static func wave(_ y: Double, _ h: Double, _ len: Double, _ off: Double) -> String {
        var d = "M\(n(-len + off)) \(n(y))", x = -len + off
        while x < w + len {
            d += "Q\(n(x + len / 4)) \(n(y - h)) \(n(x + len / 2)) \(n(y))Q\(n(x + len * 3 / 4)) \(n(y + h)) \(n(x + len)) \(n(y))"
            x += len
        }
        return d + "L\(n(w + len)) 1930L\(n(-len)) 1930Z"
    }

    /// Strecke ohne Karte: nur die Form, eingepasst in ein Feld, höchstens 160 Punkte
    private static func routePoints(_ pts: [[Double]], _ x0: Double, _ y0: Double, _ w: Double, _ h: Double) -> [(x: Double, y: Double)] {
        let step = max(1, Int((Double(pts.count) / 160).rounded(.up)))
        let l = pts.enumerated().filter { $0.offset % step == 0 || $0.offset == pts.count - 1 }.map(\.element), k = cos(l[0][0] * .pi / 180)
        let xs = l.map { $0[1] * k }, ys = l.map { -$0[0] }, ax = xs.min()!, ay = ys.min()!, bw = xs.max()! - ax, bh = ys.max()! - ay
        let s = min(w / max(bw, 1e-9), h / max(bh, 1e-9))
        return l.indices.map { (r1(x0 + (w - bw * s) / 2 + (xs[$0] - ax) * s), r1(y0 + (h - bh * s) / 2 + (ys[$0] - ay) * s)) }
    }

    /// Baut ein Bild aus einfachen Zeichenschritten
    private struct Pen {
        let c: StoryCard, ink: String, pop: String
        var ops: [StoryOp]

        mutating func circle(_ x: Double, _ y: Double, _ r: Double, _ color: String, _ a: Double, _ i: Int? = nil, _ m: StoryMove = .rise) {
            ops.append(StoryOp(kind: .circle(x: x, y: y, r: r), color: color, alpha: a, i: i, move: m))
        }
        mutating func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ color: String, _ a: Double, _ i: Int?, _ m: StoryMove = .rise) {
            ops.append(StoryOp(kind: .rect(x: r1(x), y: r1(y), w: r1(w), h: r1(h), r: r), color: color, alpha: a, i: i, move: m))
        }
        mutating func fill(_ d: String, _ color: String, _ a: Double, _ i: Int? = nil, _ m: StoryMove = .rise) {
            ops.append(StoryOp(kind: .shape(d: d, stroke: false, width: 0), color: color, alpha: a, i: i, move: m))
        }
        mutating func line(_ d: String, _ color: String, _ w: Double, _ a: Double, _ i: Int?, _ m: StoryMove = .rise) {
            ops.append(StoryOp(kind: .shape(d: d, stroke: true, width: w), color: color, alpha: a, i: i, move: m))
        }
        mutating func text(_ t: String, _ x: Double, _ y: Double, _ w: Double, _ size: Double, _ weight: Int, _ i: Int?, color: String? = nil, a: Double = 1, align: Character = "l", lines: Int = 1, value: Double? = nil, digits: Int = 0) {
            ops.append(StoryOp(kind: .words(text: t, x: x, y: y, w: w, size: size, weight: weight, align: align, lines: lines, value: value, digits: digits), color: color ?? ink, alpha: a, i: i))
        }
        mutating func fluselo(_ pose: String, _ x: Double, _ y: Double, _ h: Double, _ i: Int) {
            ops.append(StoryOp(kind: .figure(pose: pose, x: r1(x), y: r1(y), h: h), i: i, move: .pop))
        }
        mutating func head() {
            text(c.top, 90, 196, 900, 48, 700, 0, a: 0.88)
            text(c.big, 90, 268, 900, 220, 800, 1, value: c.value, digits: c.digits)
            if let u = c.unit { text(u, 90, 528, 900, 72, 700, 2) }
            if let t = c.text { text(t, 90, c.unit == nil ? 528 : 634, 900, 48, 500, 3, a: 0.92, lines: 3) }
        }
        mutating func bars(_ top: Double, _ y: Double, _ h: Double, _ color: String, _ best: String) {
            let hi = c.bars.firstIndex(of: c.bars.max()!)
            for (i, v) in c.bars.enumerated() {
                let x = 96 + Double(i) * 132, b = v > 0 ? max(24, h * v / top) : 12
                rect(x, y - b, 96, b, 28, i == hi ? best : color, i == hi ? 1 : color == white ? 0.5 : 0.22, 4 + i, .grow)
                text(short[i], x, y + 24, 96, 40, 700, 4, a: 0.85, align: "c")
            }
        }
    }

    /// Zeichenschritte für ein Bild der Woche ab `monday`
    static func scene(_ c: StoryCard, _ monday: String) -> [StoryOp] {
        let l = look[c.id]!, rows = c.rows
        var p = Pen(c: c, ink: l.ink, pop: l.pop, ops: [StoryOp(kind: .back(from: l.from, to: l.to))])
        // Zwei große Flächen, damit der Verlauf nicht leer wirkt
        if c.id != "tag" && c.id != "typ" { p.circle(1010, 210, 380, white, 0.09); p.circle(20, 1560, 460, white, 0.08) }
        switch c.id {
        case "start": start(&p)
        case "schritte":
            p.head()
            let top = c.bars.max()!, y = 1690.0, h = 500.0
            p.bars(top, y, h, l.ink, l.pop)
            if c.goal > 0 && c.goal < top {
                let g = r1(y - h * c.goal / top)
                p.line(stride(from: 90, to: 990, by: 36).map { "M\($0) \(n(g))L\($0 + 18) \(n(g))" }.joined(), l.ink, 5, 0.55, 11)
                p.text("Ziel", 90, g - 52, 200, 34, 700, 11, a: 0.75)
            }
            p.fluselo("training", 144 + Double(c.bars.firstIndex(of: top)!) * 132, y - h + 8, 300, 12)
        case "tag":
            p.fill(rays(540, 1300, 1500, 14), white, 0.09); p.circle(540, 1300, 400, white, 0.16, 3, .pop)
            p.text(c.top, 90, 196, 900, 48, 700, 0, a: 0.92); p.text(c.big, 90, 268, 900, 200, 800, 1, color: l.pop)
            for (i, r) in rows.enumerated() {
                let w = 900 / Double(rows.count), x = 90 + Double(i) * w
                p.text(r.value, x, 528, w - 24, 64, 800, 3 + i); p.text(r.name, x, 612, w - 24, 38, 600, 3 + i, a: 0.92)
            }
            p.fluselo("stolz", 540, 1700, 860, 5)
        case "training":
            p.head()
            let top = rows.map(\.share).max()!
            for (i, r) in rows.enumerated() {
                let y = 840 + Double(i) * 176
                p.text(r.name, 90, y, 620, 48, 700, 4 + i); p.text(r.value, 690, y, 300, 48, 800, 4 + i, align: "r")
                p.rect(90, y + 72, 900, 44, 22, l.ink, 0.14, 4 + i); p.rect(90, y + 72, max(44, 900 * r.share / top), 44, 22, l.ink, 1, 5 + i, .wide)
            }
            p.fluselo("training", 760, 1760, 400, 8)
        case "strecke":
            p.head()
            let r = routePoints(c.route, 150, 850, 780, 560), d = r.enumerated().map { "\($0.offset > 0 ? "L" : "M")\(n($0.element.x)) \(n($0.element.y))" }.joined()
            for (w, a) in [(34.0, 0.12), (22, 0.22), (11, 1)] { p.line(d, l.pop, w, a, 4, .draw) }
            p.circle(r.first!.x, r.first!.y, 24, white, 1, 4, .pop); p.circle(r.last!.x, r.last!.y, 24, "#FF5A4D", 1, 12, .pop)
            p.fluselo("fit", 830, 1780, 300, 9)
        case "kraft":
            p.head(); p.circle(540, 1380, 380, white, 0.12, 3, .pop)
            // Die Hantel balanciert er auf dem Kopf, sein Schopf steht davor
            p.rect(130, 1168, 820, 24, 12, "#E8EEF2", 1, 5, .pop); p.rect(204, 1038, 60, 284, 24, "#0E2B33", 1, 5, .pop); p.rect(138, 1088, 52, 184, 20, l.pop, 1, 5, .pop)
            p.rect(816, 1038, 60, 284, 24, "#0E2B33", 1, 5, .pop); p.rect(890, 1088, 52, 184, 20, l.pop, 1, 5, .pop)
            p.fluselo("stolz", 540, 1740, 660, 4)
        case "schlaf":
            p.fill(moon, l.pop, 1, 0, .pop)
            for (i, s) in [(640.0, 170.0, 7.0), (760, 330, 5), (1010, 560, 6), (700, 840, 6), (950, 900, 8), (110, 880, 5), (420, 930, 6)].enumerated() { p.circle(s.0, s.1, s.2, white, 0.85, i % 4, .pop) }
            p.head()
            let top = c.bars.max()!
            p.bars(top, 1690, 400, white, l.pop); p.fluselo("schlaeft", 144 + Double(c.bars.firstIndex(of: top)!) * 132, 1298, 300, 12)
        case "trinken": drink(&p)
        case "herz":
            p.head(); p.fill(heartBig, white, 0.14, 3, .pop); p.fill(heart, "#FF4D74", 1, 4, .pop); p.line(beat, white, 16, 1, 5, .draw)
        case "rekorde":
            p.head()
            for (i, r) in rows.enumerated() {
                let y = 690 + Double(i) * 148
                p.rect(90, y, 900, 124, 36, white, 0.12, 3 + i); p.text(r.name, 126, y + 38, 520, 44, 600, 3 + i); p.text(r.value, 640, y + 34, 314, 50, 800, 3 + i, color: l.pop, align: "r")
            }
            p.circle(540, 1460, 330, l.pop, 0.12, 5, .pop); p.fluselo("jubel", 540, 1790, 480, 8)
        case "vergleich":
            p.text(c.top, 90, 196, 900, 48, 700, 0, a: 0.88); p.text("Es geht\nbergauf", 90, 268, 900, 180, 800, 1, lines: 2)
            for (i, r) in rows.enumerated() {
                let y = 720 + Double(i) * 134
                p.rect(90, y, 900, 112, 34, white, 0.75, 3 + i); p.text(r.name, 126, y + 33, 500, 44, 600, 3 + i); p.text(r.value, 620, y + 28, 334, 52, 800, 3 + i, color: l.pop, align: "r")
            }
            p.fill(hill, l.pop, 0.9, 2, .grow); p.fluselo("stolz", 925, 1514, 300, 8)
        case "typ":
            p.fill(rays(540, 1300, 1500, 18), white, 0.07); p.circle(540, 1290, 440, l.pop, 1, 2, .pop); p.text(c.top, 90, 196, 900, 48, 700, 0, a: 0.95)
            p.text(c.big, 90, 268, 900, 190, 800, 1); p.text(c.text ?? "", 90, 520, 900, 52, 600, 3, lines: 2); p.fluselo("jubel", 540, 1680, 800, 4)
        default: // finale
            p.text(c.top, 90, 196, 900, 48, 700, 0, color: l.pop); p.text(c.big, 90, 262, 900, 170, 800, 1)
            for (i, r) in rows.enumerated() {
                let x = 90 + Double(i % 2) * 462, y = 512 + Double(i / 2) * 236
                p.rect(x, y, 438, 212, 44, white, 0.14, 2 + i); p.text(r.value, x + 36, y + 36, 366, 84, 800, 2 + i); p.text(r.name, x + 36, y + 136, 366, 38, 600, 2 + i, a: 0.92)
            }
            p.circle(540, 1520, 300, white, 0.12, 8, .pop); p.fluselo("fit", 540, 1780, 540, 8)
        }
        // Fußzeile: Name und Woche, damit ein geteiltes Bild für sich steht
        let under = c.id == "trinken" || c.id == "vergleich" ? white : l.ink
        p.fill(logo, under, 0.95); p.text("DigiFit", 140, 1822, 400, 40, 800, nil, color: under, a: 0.95)
        if c.id != "start" && c.id != "finale" { p.text(range(monday), 490, 1824, 500, 36, 600, nil, color: under, a: 0.85, align: "r") }
        return p.ops
    }

    private static func start(_ p: inout Pen) {
        let colors = ["#FFD23F", "#4DFFB4", "#FF7AB8", "#6FD3FF"]
        let bits: [(Double, Double, Double)] = [(130, 930, 20), (250, 1120, -30), (110, 1330, 60), (240, 1560, 15), (330, 880, 40), (540, 830, -15), (740, 890, 25), (860, 1080, -45), (970, 930, 10), (980, 1290, 35), (860, 1500, -20), (945, 1640, 50)]
        for (i, b) in bits.enumerated() {
            let a = b.2 * .pi / 180
            func q(_ u: Double, _ v: Double) -> String { "\(n(r1(b.0 + u * cos(a) - v * sin(a)))) \(n(r1(b.1 + u * sin(a) + v * cos(a))))" }
            p.fill("M\(q(-26, -11))L\(q(26, -11))L\(q(26, 11))L\(q(-26, 11))Z", colors[i % 4], 1, 4 + i % 5, .pop)
        }
        p.text(p.c.top, 90, 196, 900, 54, 700, 0, color: p.pop); p.text("Deine\nWoche", 90, 276, 900, 230, 800, 1, lines: 2)
        p.text(p.c.text ?? "", 90, 752, 900, 56, 600, 2, a: 0.92)
        p.circle(540, 1330, 400, white, 0.14, 3, .pop); p.fluselo("jubel", 540, 1700, 860, 4)
    }

    private static func drink(_ p: inout Pen) {
        p.head()
        let y = r1(1560 - 480 * p.c.level)
        p.fill(wave(y - 26, 30, 540, 120), p.pop, 0.35, 4, .grow); p.fluselo("fit", 540, y + 222, 640, 5); p.fill(wave(y, 34, 620, 0), p.pop, 0.86, 4, .grow)
        // Schwimmring
        p.line("M318 \(n(r1(y - 34)))C330 \(n(r1(y + 92))) 750 \(n(r1(y + 92))) 762 \(n(r1(y - 34)))", "#FFD23F", 74, 1, 5, .pop)
        for (x1, d1, x2, d2) in [(352, 28.0, 392, 46.0), (516, 60, 564, 60), (688, 46, 728, 28)] { p.line("M\(x1) \(n(r1(y + d1 - 18)))L\(x2) \(n(r1(y + d2 - 18)))", white, 70, 1, 5, .pop) }
        for (i, b) in [(200.0, 180.0, 18.0), (860, 250, 26), (310, 360, 12), (760, 410, 16)].enumerated() where y + b.1 < 1790 { p.circle(b.0, r1(y + b.1), b.2, white, 0.35, 6 + i, .pop) }
    }
}

// MARK: - Pfade

/// Zerlegt einen Pfad in SVG-Schreibweise in einfache Schritte. Kann M, L, C, Q, A und Z mit festen Koordinaten, mehr brauchen die Bilder nicht.
enum StoryPath {
    typealias Point = (x: Double, y: Double)
    enum Step { case move(Point), line(Point), curve(Point, Point, Point), close }

    static func steps(_ d: String) -> [Step] {
        var out: [Step] = [], at: Point = (0, 0), op: Character = "M", v: [Double] = [], number = ""
        func push() { if let x = Double(number) { v.append(x) }; number = "" }
        func flush() {
            push()
            switch op {
            case "M", "L":
                for i in stride(from: 0, to: v.count - 1, by: 2) { at = (v[i], v[i + 1]); out.append(op == "M" && i == 0 ? .move(at) : .line(at)) }
            case "C":
                for i in stride(from: 0, to: v.count - 5, by: 6) { at = (v[i + 4], v[i + 5]); out.append(.curve((v[i], v[i + 1]), (v[i + 2], v[i + 3]), at)) }
            case "Q":
                for i in stride(from: 0, to: v.count - 3, by: 4) {
                    let c: Point = (v[i], v[i + 1]), to: Point = (v[i + 2], v[i + 3])
                    out.append(.curve((at.x + (c.x - at.x) * 2 / 3, at.y + (c.y - at.y) * 2 / 3), (to.x + (c.x - to.x) * 2 / 3, to.y + (c.y - to.y) * 2 / 3), to)); at = to
                }
            case "A":
                for i in stride(from: 0, to: v.count - 6, by: 7) { let to: Point = (v[i + 5], v[i + 6]); out += arc(at, to, v[i], large: v[i + 3] != 0, sweep: v[i + 4] != 0); at = to }
            case "Z": out.append(.close)
            default: break
            }
            v = []
        }
        for c in d.dropFirst() {
            if c.isLetter { flush(); op = c } else if c == " " || c == "," { push() } else { if c == "-" { push() }; number.append(c) }
        }
        flush()
        return out
    }

    /// Kreisbogen aus höchstens 90 Grad langen Kurven (SVG-Anhang F.6.5, nur Kreise)
    private static func arc(_ a: Point, _ b: Point, _ radius: Double, large: Bool, sweep: Bool) -> [Step] {
        let dx = (a.x - b.x) / 2, dy = (a.y - b.y) / 2, half = dx * dx + dy * dy
        guard half > 0 else { return [] }
        let r = max(radius, half.squareRoot()), f = (max(0, r * r - half) / half).squareRoot() * (large == sweep ? -1 : 1)
        let cx = f * dy + (a.x + b.x) / 2, cy = -f * dx + (a.y + b.y) / 2
        let from = atan2(a.y - cy, a.x - cx)
        var turn = atan2(b.y - cy, b.x - cx) - from
        if sweep && turn < 0 { turn += 2 * .pi } else if !sweep && turn > 0 { turn -= 2 * .pi }
        let n = Int((abs(turn) / (.pi / 2)).rounded(.up)), s = turn / Double(n), k = 4 / 3 * tan(s / 4)
        return (0..<n).map { i in
            let p = from + Double(i) * s, q = p + s
            return .curve((cx + r * (cos(p) - k * sin(p)), cy + r * (sin(p) + k * cos(p))), (cx + r * (cos(q) + k * sin(q)), cy + r * (sin(q) - k * cos(q))), (cx + r * cos(q), cy + r * sin(q)))
        }
    }
}
