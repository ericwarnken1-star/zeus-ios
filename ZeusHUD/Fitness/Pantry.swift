import SwiftUI
#if canImport(UserNotifications)
import UserNotifications
#endif

// Vorrat mit Mindesthaltbarkeit (Android: fitness/Pantry.kt). Tabelle, Datumsregeln und Texte müssen auf beiden gleich bleiben.
// Alles liegt nur auf dem iPhone.

/// Etwas im Vorrat. `until` ist der letzte gute Tag als JJJJ-MM-TT.
struct PantryItem: Codable, Hashable, Identifiable {
    var name: String
    var amount = ""
    var cat = "sonst"
    /// kuehl, vorrat oder tk
    var place = "vorrat"
    var until: String
    /// Verbrauchsdatum statt MHD (Hackfleisch, Geflügel, frischer Fisch), danach nicht mehr essen
    var useBy = false
    /// Das Datum ist nur geschätzt, auf der Packung steht das richtige
    var guessed = true
    var bought = ""
    var id = UUID()
}

struct PantryState: Codable, Equatable {
    var items: [PantryItem] = []
    /// Abgehakte Zeilen der Einkaufsliste, die schon übernommen oder abgelehnt sind
    var stocked: Set<String> = []
}

@MainActor
final class Pantry: ObservableObject {
    static let shared = Pantry()
    nonisolated static let prefix = "zeus.pantry."
    static let places = [("kuehl", "Kühlschrank"), ("vorrat", "Vorratsschrank"), ("tk", "Tiefkühler")]

    @Published private(set) var state: PantryState = Storage.load("pantry.json", as: PantryState.self) ?? PantryState() {
        didSet { Storage.save(state, "pantry.json"); if state.items != oldValue.items { reschedule() } }
    }
    @Published private(set) var remindOn = UserDefaults.standard.object(forKey: "pantry.remind.on") as? Bool ?? true
    /// Minuten seit Mitternacht
    @Published private(set) var remindMinute = min(1439, max(0, UserDefaults.standard.object(forKey: "pantry.remind.minute") as? Int ?? 17 * 60))
    @Published private(set) var denied = false
    /// Eingekauftes kommt von selbst in den Vorrat
    @Published private(set) var auto = UserDefaults.standard.object(forKey: "pantry.auto") as? Bool ?? true
    nonisolated static let autoTitle = "Eingekauftes kommt von selbst in den Vorrat"
    nonisolated static let autoHint = "Sobald du es auf der Einkaufsliste abhakst. Gewürze und Haushaltssachen bleiben draußen."

    func put(_ i: PantryItem) { if let n = state.items.firstIndex(where: { $0.id == i.id }) { state.items[n] = i } else { state.items.append(i) } }
    func remove(_ i: PantryItem) { state.items.removeAll { $0.id == i.id } }
    func restore(_ s: PantryState) { state = s }
    /// Einfrieren geht nur, solange es noch gut ist. Danach etwa drei Monate.
    func freeze(_ i: PantryItem, _ today: String = IsoDay.today) {
        var f = i
        f.place = "tk"; f.until = IsoDay.add(today, 90); f.useBy = false; f.guessed = true
        put(f)
    }

    // MARK: Vom Einkaufszettel

    struct Bought: Identifiable, Equatable { let id: String; let item: PantryItem }

    /// Abgehakt, aber noch nicht im Vorrat. Klopapier und Spülmittel gehören nicht dorthin.
    static func fresh(_ items: [ShopItem], _ shop: ShoppingState, _ s: PantryState, _ today: String = IsoDay.today) -> [Bought] {
        let list = items.filter { shop.checked.contains($0.id) }.map { Bought(id: $0.id, item: suggest($0.name, $0.amount, $0.cat, today)) }
        let own = shop.own.filter(\.done).map { o -> Bought in
            let i = RecipeText.ingredient(o.name)
            return Bought(id: "own:\(o.id)", item: suggest(i?.name ?? o.name, i.map { MealPlans.amount($0.amount, $0.unit) } ?? "", RecipeText.shelf(o.name), today))
        }
        return (list + own).filter { !s.stocked.contains($0.id) && Everyday.aisle($0.item.name, $0.item.cat) != "haus" }
    }

    /// `take` kommt in den Vorrat, `all` wird nicht noch einmal angeboten
    func stock(_ take: [PantryItem], all: [String]) { var s = state; s.items += take; s.stocked.formUnion(all); state = s }
    /// Doch nicht: nimmt `ids` wieder heraus und bietet `keys` wieder an
    func unstock(_ ids: Set<UUID>, keys: [String]) { var s = state; s.items.removeAll { ids.contains($0.id) }; s.stocked.subtract(keys); state = s }
    func setAuto(_ on: Bool) { auto = on; UserDefaults.standard.set(on, forKey: "pantry.auto") }
    /// Wer etwas wieder von der Liste nimmt und später neu abhakt, hat es neu gekauft
    func forget(_ shop: ShoppingState) {
        let now = shop.checked.union(shop.own.filter(\.done).map { "own:\($0.id)" })
        if !state.stocked.isSubset(of: now) { state.stocked.formIntersection(now) }
    }
    /// Was davon noch da ist, auch als Hinweis auf der Einkaufsliste
    static func has(_ name: String, _ s: PantryState, _ today: String = IsoDay.today) -> PantryItem? {
        let k = FoodWords.key(name)
        return k.isEmpty ? nil : s.items.first { FoodWords.key($0.name) == k && !gone($0, today) }
    }

    // MARK: Haltbarkeit

    // Vorsichtige Richtwerte ab dem Einkauf, in Tagen. Reihenfolge zählt: „Buttermilch“ steht vor „Butter“.
    private struct Life {
        let words: [String]; let days: Int; let useBy: Bool; let place: String
        init(_ words: String, _ days: Int, _ useBy: Bool = false, place: String = "kuehl") { self.words = words.components(separatedBy: " "); self.days = days; self.useBy = useBy; self.place = place }
    }
    private static let lives = [
        Life("hackfleisch gehacktes rinderhack mett tatar", 1, true), Life("räucherlachs geräuchert", 7, true), Life("wurst würst salami schinken speck aufschnitt", 7),
        Life("lachs fisch kabeljau garnele forelle seelachs", 1, true), Life("hähnchen huhn pute geflügel", 2, true), Life("rindfleisch schweinefleisch steak schnitzel gulasch filet braten fleisch", 3, true),
        Life("h-milch haltbare", 60, place: "vorrat"), Life("kokosmilch erdnussbutter", 180, place: "vorrat"), Life("buttermilch", 10), Life("milch", 6), Life("frischkäse mozzarella ricotta", 10), Life("feta parmesan", 30),
        Life("joghurt quark skyr sahne schmand crème creme", 14), Life("käse", 14), Life("butter", 30), Life("eier", 18), Life("tofu hefe pizzateig", 14),
        Life("brötchen baguette", 1, place: "vorrat"), Life("toast", 7, place: "vorrat"), Life("wrap tortilla", 30, place: "vorrat"), Life("brot", 5, place: "vorrat"),
        Life("erdbeere himbeere heidelbeere beere", 2), Life("salat rucola spinat", 3), Life("petersilie basilikum schnittlauch koriander dill minze", 4), Life("pilz champignon", 4),
        Life("brokkoli blumenkohl spargel", 4), Life("banane avocado", 4, place: "vorrat"), Life("tomate", 6, place: "vorrat"), Life("gurke zucchini aubergine paprika lauch", 6),
        Life("zwiebel knoblauch kürbis süßkartoffel kartoffel", 21, place: "vorrat"), Life("karotte möhre sellerie kohl ingwer apfel äpfel zitrone limette orange", 14),
    ]

    /// Vorschlag nach dem Einkaufen. Steht auf der Packung ein Datum, zählt das.
    static func suggest(_ name: String, _ amount: String, _ cat: String, _ today: String = IsoDay.today) -> PantryItem {
        func item(_ days: Int, _ place: String, _ useBy: Bool = false) -> PantryItem {
            PantryItem(name: name.trimmingCharacters(in: .whitespaces), amount: amount, cat: cat, place: place, until: IsoDay.add(today, days), useBy: useBy, guessed: true, bought: today)
        }
        // Dosen, Trockenes und Gewürze halten lange, auch wenn „Tomaten“ oder „Fisch“ im Namen steht
        if cat == "tk" { return item(90, "tk") }
        if cat == "gewuerz" { return item(365, "vorrat") }
        let n = name.lowercased()
        let l = lives.first { l in l.words.contains { n.contains($0) } || (l.words.contains("eier") && FoodWords.key(name) == "ei") }
        if cat == "vorrat" { return item(l.map { $0.place == "vorrat" && $0.days > 30 ? $0.days : 180 } ?? 180, "vorrat") }
        if let l { return item(l.days, l.place, l.useBy) }
        switch cat {
        case "obst": return item(5, "kuehl")
        case "kuehl": return item(7, "kuehl")
        case "fleisch": return item(2, "kuehl", true)
        case "brot": return item(4, "vorrat")
        default: return item(90, "vorrat")
        }
    }

    static func left(_ i: PantryItem, _ today: String = IsoDay.today) -> Int { IsoDay.between(today, i.until) ?? 0 }
    /// Verbrauchsdatum vorbei: nicht mehr essen
    static func gone(_ i: PantryItem, _ today: String = IsoDay.today) -> Bool { i.useBy && left(i, today) < 0 }
    /// Läuft in den nächsten 3 Tagen ab oder ist darüber
    static func soon(_ l: [PantryItem], _ today: String = IsoDay.today) -> [PantryItem] {
        l.enumerated().filter { left($0.element, today) <= 3 }
            .sorted { ($0.element.until, $0.element.useBy ? 0 : 1, $0.offset) < ($1.element.until, $1.element.useBy ? 0 : 1, $1.offset) }.map(\.element)
    }
    /// Was davon noch in den Topf darf
    static func useUp(_ l: [PantryItem], _ today: String = IsoDay.today) -> [PantryItem] { soon(l, today).filter { !gone($0, today) && left($0, today) >= -7 } }

    static func dueText(_ i: PantryItem, _ today: String = IsoDay.today) -> String {
        let n = left(i, today), day = Offers.day(i.until, today)
        if n >= 0 { return "\(i.useBy ? "Verbrauchen" : "Haltbar") bis \(day)" + (i.guessed ? " (geschätzt)" : "") }
        if i.guessed { return "Könnte abgelaufen sein. Schau bitte auf der Packung nach" }
        if i.useBy { return "Verbrauchsdatum war \(n == -1 ? "gestern" : day), nicht mehr essen" }
        return "MHD war \(n == -1 ? "gestern" : "am " + (day.hasSuffix(".") ? String(day.dropLast()) : day)). Oft noch gut: ansehen, riechen, probieren"
    }

    // MARK: Erinnerung

    struct Reminder: Equatable { let day: String; let title: String; let text: String }

    /// Überschrift und Text für einen Tag, oder nil, wenn an ihm und am nächsten nichts fällig ist
    static func message(_ l: [PantryItem], _ today: String = IsoDay.today) -> Reminder? {
        let due = l.filter { (0...1).contains(left($0, today)) }
        if due.isEmpty { return nil }
        func names(_ x: [PantryItem]) -> String { x.prefix(4).map(\.name).joined(separator: ", ") + (x.count > 4 ? " und \(x.count - 4) mehr" : "") }
        let now = due.filter { left($0, today) == 0 }, next = due.filter { left($0, today) == 1 }
        let text = [now.isEmpty ? nil : "Heute: \(names(now))", next.isEmpty ? nil : "Morgen: \(names(next))"].compactMap { $0 }.joined(separator: ". ") + "."
        return Reminder(day: today, title: "Bald aufbrauchen", text: text)
    }
    /// iOS lässt die App zur Uhrzeit nicht nachsehen. Deshalb werden die nächsten Tage, an denen etwas weg muss, schon jetzt mit fertigem Text geplant.
    static let ahead = 14
    static func reminders(_ l: [PantryItem], _ today: String = IsoDay.today) -> [Reminder] {
        Set(l.flatMap { [IsoDay.add($0.until, -1), $0.until] }).filter { $0 >= today }.sorted().prefix(ahead).compactMap { message(l, $0) }
    }

    func setRemind(_ on: Bool, minute: Int? = nil) {
        remindOn = on
        if let minute { remindMinute = min(1439, max(0, minute)) }
        UserDefaults.standard.set(remindOn, forKey: "pantry.remind.on")
        UserDefaults.standard.set(remindMinute, forKey: "pantry.remind.minute")
        reschedule()
    }

    #if canImport(UserNotifications)
    private var job: Task<Void, Never>?
    private func reschedule() { job?.cancel(); job = Task { await plan(ask: true) } }
    /// Beim Zurückkehren in die App: iOS verwirft Erinnerungen, die vor der Erlaubnis geplant werden
    func check() async { await plan(ask: false) }

    private func plan(ask: Bool) async {
        let c = UNUserNotificationCenter.current()
        let list = remindOn ? Self.reminders(state.items) : []
        // Erst um Erlaubnis bitten, wenn wirklich etwas zu erinnern ist
        if ask, !list.isEmpty, !Screenshots.active, await c.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await c.requestAuthorization(options: [.alert, .sound, .badge])
        }
        denied = await c.notificationSettings().authorizationStatus == .denied
        if Task.isCancelled { return }
        c.removePendingNotificationRequests(withIdentifiers: (0..<Self.ahead).map { "\(Self.prefix)\($0)" })
        for (i, r) in list.enumerated() {
            // Hat sich der Vorrat inzwischen geändert, plant schon der nächste Durchlauf mit dem neuen Stand
            if Task.isCancelled { return }
            guard let p = IsoDay.parts(r.day) else { continue }
            let when = DateComponents(year: p.y, month: p.m, day: p.d, hour: remindMinute / 60, minute: remindMinute % 60)
            guard let at = Calendar(identifier: .gregorian).date(from: when), at > Date() else { continue }
            let n = UNMutableNotificationContent()
            n.title = r.title; n.body = r.text; n.sound = .default
            try? await c.add(UNNotificationRequest(identifier: "\(Self.prefix)\(i)", content: n, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
    #else
    private func reschedule() {}
    #endif

    #if targetEnvironment(simulator)
    /// Beispiele für die Bildschirmfotos
    func demo() {
        let t = IsoDay.today
        func p(_ n: String, _ a: String, _ c: String, _ place: String, _ days: Int, _ useBy: Bool = false, _ guessed: Bool = false) -> PantryItem {
            PantryItem(name: n, amount: a, cat: c, place: place, until: IsoDay.add(t, days), useBy: useBy, guessed: guessed, bought: t)
        }
        state = PantryState(items: [
            p("Hähnchenbrust", "400 g", "fleisch", "kuehl", 1, true, true), p("Joghurt", "500 g", "kuehl", "kuehl", -3), p("Rinderhack", "400 g", "fleisch", "kuehl", -1, true),
            p("Milch", "2 l", "kuehl", "kuehl", 6, false, true), p("Zwiebeln", "3 Stück", "obst", "vorrat", 20, false, true), p("Nudeln", "500 g", "vorrat", "vorrat", 180), p("Pizza", "2 Stück", "tk", "tk", 70),
        ])
    }
    #endif
}

/// Findet das Haltbarkeitsdatum im Text auf der Packung: „12.01.27“, „12 01 2027“, „01/2027“, „12 JAN 2027“
enum BestBefore {
    private static let months = ["jan": 1, "feb": 2, "mar": 3, "apr": 4, "mai": 5, "jun": 6, "jul": 7, "aug": 8, "sep": 9, "okt": 10, "nov": 11, "dez": 12,
                                 "mär": 3, "mrz": 3, "may": 5, "oct": 10, "dec": 12]
    private static func rx(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p) }
    private static let full = rx(#"(?<!\d)(\d{1,2})\s*[./\-, ]\s*(\d{1,2})\s*[./\-, ]\s*(\d{4}|\d{2})(?!\d)"#)
    private static let iso = rx(#"(?<!\d)(20\d{2})[./-](\d{1,2})[./-](\d{1,2})(?!\d)"#)
    private static let named = rx(#"(?<!\d)(?:(\d{1,2})\s*[./\- ]?\s*)?([a-zä]{3})[a-zä]*\s*[./\- ]?\s*(\d{4}|\d{2})(?!\d)"#)
    private static let month = rx(#"(?<![\d./-])(\d{1,2})\s*[./-]\s*(20\d{2})(?!\d)"#)

    private static func all(_ r: NSRegularExpression, _ s: String) -> [[String]] {
        r.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { m in (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" } }
    }

    /// Stehen mehrere Daten da, zählt das späteste: Das andere ist meist der Tag der Herstellung.
    static func find(_ text: String, _ today: String = IsoDay.today) -> String? {
        // Der Nadeldruck macht aus Nullen gern ein O
        let t = text.precomposedStringWithCanonicalMapping.lowercased().replacingOccurrences(of: #"(?<=[\d./ -])o(?=[\d./ -])"#, with: "0", options: .regularExpression)
        func year(_ s: String) -> Int { let y = Int(s) ?? 0; return y < 100 ? 2000 + y : y }
        func end(_ y: Int, _ m: Int) -> String? { [31, 30, 29, 28].lazy.compactMap { IsoDay.make(y, m, $0) }.first }
        var out: [String?] = []
        for l in t.components(separatedBy: .newlines) {
            for m in all(iso, l) { out.append(IsoDay.make(year(m[1]), Int(m[2]) ?? 0, Int(m[3]) ?? 0)) }
            let days = all(full, l)
            for m in days { out.append(IsoDay.make(year(m[3]), Int(m[2]) ?? 0, Int(m[1]) ?? 0)) }
            for m in all(named, l) {
                guard let i = months[m[2]] else { continue }
                out.append(Int(m[1]).flatMap { IsoDay.make(year(m[3]), i, $0) } ?? end(year(m[3]), i))
            }
            if days.isEmpty { for m in all(month, l) { out.append(end(year(m[2]), Int(m[1]) ?? 0)) } }
        }
        let last = IsoDay.parts(today).map { String(format: "%04d-%02d-%02d", $0.y + 6, $0.m, $0.d) } ?? today, first = IsoDay.add(today, -60)
        return out.compactMap { $0 }.filter { $0 >= first && $0 <= last }.max()
    }
}
