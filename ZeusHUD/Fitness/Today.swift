import Foundation

/// „Heute steht an“ auf „Mein Tag“ (Android: fitness/Today.kt, Web: js/today.js). Alle drei bestehen dieselben Fälle aus tests/heute/faelle.json.
enum Today {
    enum Kind: String, Codable { case med = "MED", bp = "BP", train = "TRAIN", meal = "MEAL", pantry = "PANTRY" }
    /// Eine geplante Einnahme, `minute` seit Mitternacht
    struct Dose: Codable { var name: String, dose = "", minute: Int, taken: Bool }
    /// Uhrzeiten der Erinnerung und der heutigen Messungen
    struct Pressure: Codable { var minutes: [Int], done: [Int] }
    /// Nächste Einheit im Plan, `late` Tage Verspätung
    struct Unit: Codable { var title: String, late: Int }
    struct Dish: Codable { var meal: String, title: String, eaten: Bool }
    /// `left` Tage, die es noch hält
    struct Stock: Codable { var name: String, left: Int }
    /// `due`: jetzt fällig
    struct Item: Codable, Hashable { var kind: Kind, title: String, sub: String, due = false, minute = -1 }

    /// Wie viele Minuten vorher etwas schon dasteht
    private static let early = 60
    /// So viele Tage steht eine verpasste Einheit noch da. Danach ist der Plan wohl zu Ende.
    private static let overdue = 7
    /// Bis wann eine geplante Mahlzeit noch vorgeschlagen wird, in der Reihenfolge des Tages
    private static let until = [("breakfast", "Frühstück", 660), ("lunch", "Mittagessen", 900), ("snack", "Snack", 1080), ("dinner", "Abendessen", 1440)]

    /// Zu welcher Mahlzeit eine Zeile gehört
    static func meal(_ i: Item) -> String? { until.first { i.sub.hasPrefix($0.1) }?.0 }

    static func clock(_ m: Int) -> String { String(format: "%02d:%02d", m / 60, m % 60) }
    private static func when(_ t: Int, _ now: Int) -> String { t <= now ? "Seit \(clock(t)) Uhr offen" : "Um \(clock(t)) Uhr" }
    /// „A, B und C“, ab vier Namen „A, B und 2 weitere“
    static func names(_ l: [String]) -> String {
        if l.count > 3 { return "\(l[0]), \(l[1]) und \(l.count - 2) weitere" }
        return l.count > 1 ? l.dropLast().joined(separator: ", ") + " und " + l[l.count - 1] : l.first ?? ""
    }

    /// Was heute noch offen ist, das Dringende zuerst. `now`: Minuten seit Mitternacht
    static func items(now: Int, meds: [Dose] = [], bp: Pressure? = nil, train: Unit? = nil, meals: [Dish] = [], pantry: [Stock] = []) -> [Item] {
        var out: [Item] = []
        let open = meds.filter { !$0.taken && $0.minute <= now + early }
        for t in Set(open.map(\.minute)).sorted() {
            let l = open.filter { $0.minute == t }, one = l.count == 1 ? l[0].dose : ""
            out.append(Item(kind: .med, title: names(l.map(\.name)) + (one.isEmpty ? "" : ", \(one)"), sub: when(t, now), due: t <= now, minute: t))
        }
        // Eine Messung bis zwei Stunden vorher zählt schon. Von mehreren verpassten Zeiten steht nur die letzte da.
        if let bp, let b = bp.minutes.filter({ $0 <= now + early }).max(), !bp.done.contains(where: { $0 >= b - 120 }) {
            out.append(Item(kind: .bp, title: "Blutdruck messen", sub: when(b, now), due: b <= now, minute: b))
        }
        if let u = train, u.late <= overdue {
            out.append(Item(kind: .train, title: u.title, sub: u.late <= 0 ? "Heute im Trainingsplan" : u.late == 1 ? "Seit gestern offen" : "Seit \(u.late) Tagen offen"))
        }
        for (k, label, end) in until where now < end {
            if let m = meals.first(where: { $0.meal == k && !$0.eaten }) { out.append(Item(kind: .meal, title: m.title, sub: "\(label) aus dem Essensplan")); break }
        }
        let p = pantry.enumerated().filter { (0...1).contains($0.element.left) }.sorted { ($0.element.left, $0.offset) < ($1.element.left, $1.offset) }.map(\.element)
        if let first = p.first, let last = p.last {
            out.append(Item(kind: .pantry, title: names(p.map(\.name)) + " aufbrauchen", sub: "Haltbar bis " + (first.left == 1 ? "morgen" : last.left == 1 ? "heute und morgen" : "heute")))
        }
        return out
    }
}
