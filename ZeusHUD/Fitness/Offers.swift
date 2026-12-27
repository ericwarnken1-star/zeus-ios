import SwiftUI

// Supermärkte in der Nähe und ihre Angebote (Android: fitness/Offers.kt).
// Die Regeln zum Zuordnen (FoodWords, Offers.best) müssen auf beiden gleich bleiben.

/// Kalendertage als Text JJJJ-MM-TT. So lassen sie sich direkt vergleichen, und die Zeitumstellung spielt keine Rolle.
enum IsoDay {
    private static let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    private static var local: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = .current; return c }

    static var today: String { of(Date()) }
    static func of(_ d: Date) -> String { text(local.dateComponents([.year, .month, .day], from: d)) }
    private static func text(_ c: DateComponents) -> String { String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0) }

    /// nil, wenn es den Tag nicht gibt
    static func make(_ y: Int, _ m: Int, _ d: Int) -> String? {
        let c = DateComponents(year: y, month: m, day: d)
        guard (1...12).contains(m), (1...31).contains(d), let t = utc.date(from: c) else { return nil }
        let s = text(utc.dateComponents([.year, .month, .day], from: t))
        return s == text(c) ? s : nil
    }
    static func parts(_ iso: String) -> (y: Int, m: Int, d: Int)? {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 && make(p[0], p[1], p[2]) != nil ? (p[0], p[1], p[2]) : nil
    }
    private static func date(_ iso: String) -> Date? { parts(iso).flatMap { utc.date(from: DateComponents(year: $0.y, month: $0.m, day: $0.d)) } }
    /// Mittags an diesem Tag, für Kalender-Auswahl und Mitteilungen
    static func noon(_ iso: String) -> Date { parts(iso).flatMap { local.date(from: DateComponents(year: $0.y, month: $0.m, day: $0.d, hour: 12)) } ?? Date() }

    static func add(_ iso: String, _ days: Int) -> String {
        guard let d = date(iso), let n = utc.date(byAdding: .day, value: days, to: d) else { return iso }
        return text(utc.dateComponents([.year, .month, .day], from: n))
    }
    static func between(_ a: String, _ b: String) -> Int? {
        guard let x = date(a), let y = date(b) else { return nil }
        return utc.dateComponents([.day], from: x, to: y).day
    }
    /// 1 = Montag, 7 = Sonntag
    static func weekday(_ iso: String) -> Int { date(iso).map { (utc.component(.weekday, from: $0) + 5) % 7 + 1 } ?? 1 }
}

/// Ein Supermarkt. `chain` ist die Kette wie im Prospekt, `name` steht nur da, wenn der Markt anders heißt.
struct Market: Codable, Hashable {
    var chain: String; var name: String; var street: String; var city: String; var lat: Double; var lon: Double
    /// Gehört der Markt zu keiner Kette, steht sein eigener Name für den Prospekt
    var brand: String { chain.isEmpty ? name : chain }
    var title: String { name.isEmpty ? chain : name }
    var address: String { [street, city].filter { !$0.isEmpty }.joined(separator: ", ") }
}

/// Alle Märkte und PLZ in Deutschland, fest in der App. Die PLZ verlässt das iPhone nicht. Daten: OpenStreetMap (ODbL).
final class MarketMap: Sendable {
    struct Near: Hashable { let market: Market; let km: Double }
    private struct Row { let lat: Double; let lon: Double; let line: Substring }
    struct Point { let lat: Double; let lon: Double }

    let date: String
    private let chains: [String]
    private let centers: [String: Point]
    private let rows: [Row]

    init(_ text: String) {
        let l = text.split(separator: "\n", omittingEmptySubsequences: false)
        date = l.count > 0 ? String(l[0]) : ""
        chains = l.count > 1 ? l[1].split(separator: "\t", omittingEmptySubsequences: false).map(String.init) : []
        var c: [String: Point] = [:]
        for p in l.count > 2 ? l[2].split(separator: "\t") : [] {
            let x = p.split(separator: " ")
            if x.count == 3, let la = Double(x[1]), let lo = Double(x[2]) { c[String(x[0])] = Point(lat: la, lon: lo) }
        }
        centers = c
        let tab = UInt8(ascii: "\t")
        rows = l.dropFirst(3).compactMap { r in
            guard let b = r.utf8.lastIndex(of: tab), let a = r[..<b].utf8.lastIndex(of: tab),
                  let la = Double(r[r.index(after: a)..<b]), let lo = Double(r[r.index(after: b)...]) else { return nil }
            return Row(lat: la, lon: lo, line: r[..<a])
        }
    }

    /// Postfächer und einzelne neue PLZ fehlen in der Karte. Dann zählt die nächste Nummer mit denselben ersten drei Ziffern, die liegt gleich daneben.
    func center(_ plz: String) -> Point? {
        if let c = centers[plz] { return c }
        guard plz.count == 5, let n = Int(plz) else { return nil }
        let start = plz.prefix(3)
        return centers.keys.filter { $0.hasPrefix(start) }.min { (abs(Int($0)! - n), $0) < (abs(Int($1)! - n), $1) }.flatMap { centers[$0] }
    }
    func knows(_ plz: String) -> Bool { center(plz) != nil }

    /// Märkte nach Entfernung in km von der Mitte des PLZ-Gebiets. Auf dem Land wird weiter gesucht.
    func near(_ plz: String) -> [Near] {
        guard let c = center(plz) else { return [] }
        let f = cos(c.lat * .pi / 180)
        let all = rows.map { (row: $0, km: hypot($0.lat - c.lat, ($0.lon - c.lon) * f) * 111.2) }.filter { $0.km <= 25 }.sorted { $0.km < $1.km }
        return all.enumerated().filter { $0.offset < 15 || $0.element.km <= 8 }.prefix(200).compactMap { _, r in
            let p = r.row.line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard p.count > 3 else { return nil }
            let chain = Int(p[0]).flatMap { chains.indices.contains($0) ? chains[$0] : nil } ?? ""
            return Near(market: Market(chain: chain, name: p[1], street: p[2], city: p[3], lat: r.row.lat, lon: r.row.lon), km: r.km)
        }
    }
}

/// Ein Angebot. `market` ist die Kette, Tage stehen als JJJJ-MM-TT.
/// `source` sagt, woher es kommt: „foto“ vom Prospekt-Foto. Ein Anbieter mit Angeboten je PLZ bekommt später seinen eigenen Namen
/// und ruft ebenfalls nur `Offers.add` auf, Anzeige und Zuordnung bleiben gleich.
struct Offer: Codable, Hashable, Identifiable {
    var name: String
    var keys: [String] = []
    var price: Double
    var old = 0.0
    var amount = 0.0
    var unit = ""
    var app = false
    var market = ""
    var from = ""
    var until = ""
    var source = "foto"
    var id = UUID()

    /// Preis je kg, Liter oder Stück, nil ohne Mengenangabe
    var per: Double? { amount <= 0 || unit.isEmpty ? nil : unit == "Stück" ? price / amount : price / amount * 1000 }
    func running(_ day: String) -> Bool { from <= day && day <= until }
}

/// Gelesener Prospekt vor dem Übernehmen
struct FlyerDraft: Equatable {
    var market: String; var from: String; var until: String; var guessed: Bool; var offers: [Offer]; var off: Set<UUID> = []
}

struct MarketPrefs: Codable, Equatable { var plz = ""; var markets: [Market] = [] }

extension Sequence where Element: Hashable {
    /// Jedes Element einmal, Reihenfolge bleibt
    func once() -> [Element] { var seen = Set<Element>(); return filter { seen.insert($0).inserted } }
}

/// Vergleicht Lebensmittel auf dem Einkaufszettel mit Angeboten und Vorrat
@MainActor
enum FoodWords {
    /// Wörter ohne ä, ö, ü und ß, die nichts daran ändern, was man kauft
    private static let skip = Set(("bio frisch frische frischer frisches rot rote roter grun grune gruner gelb gelbe weiss weisse gross grosse klein kleine reif reife mager magerer fettarm fettarme natur "
        + "deutsche deutscher junge junger junges griechischer und oder mit ohne der die das vom von g ml kg l fett tk").components(separatedBy: " "))
    /// Davor gesetzt ändern sie es auch nicht: Magerquark ist Quark, Basmatireis ist Reis
    private static let before = ["mager", "natur", "vollkorn", "basmati", "jasmin", "langkorn", "speise", "bio", "weizen"]
    private static let same = [
        "mohr": "karott", "pasta": "nudel", "hack": "hackfleisch", "rinderhack": "rinderhackfleisch", "jogurt": "joghurt", "huhnch": "hahnch", "schlagsahn": "sahn", "semmel": "brotch",
        "hahnchenbrustfilet": "hahnchenbrust", "hmilch": "milch", "vollmilch": "milch", "frischmilch": "milch", "salatgurk": "gurk", "babyspinat": "spinat", "blattspinat": "spinat",
        "cherrytomat": "tomat", "kirschtomat": "tomat", "rispentomat": "tomat", "strauchtomat": "tomat", "cocktailtomat": "tomat",
    ]
    private static let letters = ["ä": "a", "ö": "o", "ü": "u", "ß": "ss", "é": "e", "è": "e", "-": ""]
    /// Beim Zeichnen der Einkaufsliste wird jedes Wort oft gebraucht
    private static var known: [String: String] = [:]

    /// Grundform eines Wortes: „Tomaten“ und „Tomate“, „Äpfel“ und „Apfel“ werden gleich
    private static func word(_ w: String) -> String {
        let b = before.first { w.hasPrefix($0) && w.count > $0.count + 3 }.map { String(w.dropFirst($0.count)) } ?? w
        if b == "eier" { return "ei" }
        let s = b.count <= 4 ? b : b.hasSuffix("en") ? String(b.dropLast(2)) : "nes".contains(b.last!) ? String(b.dropLast()) : b
        return same[s] ?? s
    }

    /// Schlüssel zum Vergleichen, "" = nichts Brauchbares
    static func key(_ name: String) -> String {
        if let k = known[name] { return k }
        var t = name.precomposedStringWithCanonicalMapping.lowercased().replacingOccurrences(of: #"\(.*?\)"#, with: " ", options: .regularExpression)
        t = t.components(separatedBy: ",")[0]
        t = t.map { letters[String($0)] ?? String($0) }.joined()
        let raw = t.split { !("a"..."z").contains($0) || !$0.isASCII }.map(String.init)
        let kept = raw.filter { !skip.contains($0) }
        let k = (kept.isEmpty ? raw : kept).map(word).filter { $0.count > 1 }.once().sorted().joined(separator: " ")
        if known.count > 4000 { known = [:] }
        known[name] = k
        return k
    }
}

@MainActor
final class Offers: ObservableObject {
    static let shared = Offers()

    /// Offizielle Seiten der Märkte mit ihrem Prospekt
    static let pages = [
        "Aldi Nord": "https://www.aldi-nord.de/angebote.html", "Aldi Süd": "https://www.aldi-sued.de/angebote", "Edeka": "https://www.edeka.de/",
        "Kaufland": "https://filiale.kaufland.de/prospekte.html", "Lidl": "https://www.lidl.de/c/online-prospekte/s10005610",
        "Netto Marken-Discount": "https://www.netto-online.de/ueber-netto/Online-Prospekte.chtm", "Norma": "https://www.norma-online.de/de/angebote/onlineprospekt/",
        "Penny": "https://www.penny.de/angebote", "Rewe": "https://www.rewe.de/angebote/nationale-angebote/",
    ]

    @Published var prefs: MarketPrefs = Storage.load("markets.json", as: MarketPrefs.self) ?? MarketPrefs() { didSet { Storage.save(prefs, "markets.json") } }
    /// Gültige und kommende Angebote
    @Published private(set) var list: [Offer] = Storage.load("offers.json", as: [Offer].self) ?? [] { didSet { Storage.save(list, "offers.json") } }
    @Published var draft: FlyerDraft?
    @Published private(set) var busy = false
    @Published private(set) var error = ""
    private var loaded: MarketMap?

    init() { prune() }

    func map() async -> MarketMap {
        if let loaded { return loaded }
        let m = await Task.detached(priority: .userInitiated) {
            MarketMap(Bundle.main.url(forResource: "maerkte", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")
        }.value
        loaded = m
        return m
    }

    func toggle(_ m: Market) { if let i = prefs.markets.firstIndex(of: m) { prefs.markets.remove(at: i) } else { prefs.markets.append(m) } }
    var brands: [String] { prefs.markets.map(\.brand).once() }

    /// Abgelaufene Angebote verschwinden von selbst
    func prune(_ today: String = IsoDay.today) { let l = list.filter { $0.until >= today }; if l.count != list.count { list = l } }
    /// Dasselbe Angebot noch einmal ersetzt das alte, z. B. wenn eine Seite zweimal fotografiert wurde
    func add(_ l: [Offer]) {
        func same(_ o: Offer) -> [String] { [o.market, o.name.lowercased(), o.from] }
        let new = Set(l.map(same))
        list = list.filter { !new.contains(same($0)) } + l
    }
    func remove(market: String) { list.removeAll { $0.market == market } }
    func putBack(_ l: [Offer]) { list = l }

    // MARK: Prospekt lesen

    private struct Flyer: Decodable {
        struct Item: Decodable { var name: String; var keys: [String]?; var price: Double; var old: Double?; var amount: Double?; var unit: String?; var app: Bool? }
        var chain: String?; var from: String?; var until: String?; var offers: [Item]
    }

    /// Fragt den Server nach einem Foto (JPEG) und legt das Ergebnis zum Prüfen in `draft`
    func read(jpeg: @escaping @Sendable () async -> Data?) {
        guard !busy else { return }
        busy = true; error = ""
        Task {
            do {
                guard Cloud.shared.loggedIn else { throw Cloud.CloudError(message: "Zum Lesen von Prospekten bitte zuerst anmelden.") }
                let names = brands
                guard let d = await jpeg() else { throw Cloud.CloudError(message: "Das Foto konnte nicht geladen werden.") }
                let r = try JSONDecoder().decode(Flyer.self, from: try await Cloud.shared.raw("/functions/v1/angebote", method: "POST", body: ["image": d.base64EncodedString(), "chains": names] as [String: Any]))
                let l = r.offers.map { Offer(name: $0.name, keys: $0.keys ?? [], price: $0.price, old: $0.old ?? 0, amount: $0.amount ?? 0, unit: $0.unit ?? "", app: $0.app ?? false) }
                if l.isEmpty { error = "Auf dem Foto waren keine Angebote zu erkennen. Geh näher ran oder nimm nur eine halbe Seite." }
                else { draft = Self.draftOf(r.chain ?? "", r.from ?? "", r.until ?? "", l, mine: names, today: IsoDay.today) }
            }
            catch let e as Cloud.CloudError { error = e.message }
            catch { self.error = "Der Prospekt ließ sich nicht lesen. Bitte noch einmal versuchen." }
            busy = false
        }
    }

    /// Fehlt das Datum im Bild, gilt der Prospekt bis Samstag. Das sagt die App dazu.
    static func draftOf(_ chain: String, _ from: String, _ until: String, _ l: [Offer], mine: [String], today: String) -> FlyerDraft {
        var start = from.isEmpty ? today : from
        if !until.isEmpty && start > until { start = until }
        let late = max(start, today), end = until.isEmpty ? IsoDay.add(late, (6 - IsoDay.weekday(late) + 7) % 7) : until
        return FlyerDraft(market: !chain.isEmpty ? chain : mine.count == 1 ? mine[0] : "", from: start, until: end, guessed: until.isEmpty, offers: l)
    }

    func take(_ d: FlyerDraft) {
        add(d.offers.filter { !d.off.contains($0.id) }.map { var o = $0; o.market = d.market; o.from = d.from; o.until = d.until; return o })
        draft = nil
        prune()
    }

    // MARK: Zuordnen

    /// Alle Angebote zu einem Lebensmittel, die jetzt oder in den nächsten 7 Tagen gelten
    static func forItem(_ name: String, _ l: [Offer], _ today: String = IsoDay.today) -> [Offer] {
        let k = FoodWords.key(name)
        if k.isEmpty { return [] }
        let last = IsoDay.add(today, 7)
        return l.filter { o in o.until >= today && o.from <= last && (o.keys.contains { FoodWords.key($0) == k } || FoodWords.key(o.name) == k) }
    }

    /// Das beste davon: was schon gilt vor dem, was noch kommt, dann der kleinste Grundpreis, ohne vergleichbare Mengen der kleinste Preis
    static func best(_ name: String, _ l: [Offer], _ today: String = IsoDay.today) -> Offer? {
        let all = forItem(name, l, today), now = all.filter { $0.running(today) }, c = now.isEmpty ? all : now
        let comparable = Set(c.map(\.unit)).count == 1 && c.allSatisfy { $0.per != nil }
        func rank(_ o: Offer) -> (Double, Int) { (comparable ? o.per! : o.price, o.app ? 1 : 0) }
        return c.min { rank($0) < rank($1) }
    }

    /// Einkauf nach Märkten: wo am meisten von der Liste im Angebot ist, steht oben
    struct Stop: Identifiable {
        struct Item: Identifiable { let name: String; let offer: Offer; var id: String { name } }
        let market: String
        var items: [Item]
        var id: String { market }
    }
    static func plan(_ names: [String], _ l: [Offer], _ today: String = IsoDay.today) -> [Stop] {
        var out: [Stop] = []
        for n in names.once() {
            guard let o = best(n, l, today) else { continue }
            let i = Stop.Item(name: n, offer: o)
            if let s = out.firstIndex(where: { $0.market == o.market }) { out[s].items.append(i) } else { out.append(Stop(market: o.market, items: [i])) }
        }
        return out.sorted { (-$0.items.count, $0.market) < (-$1.items.count, $1.market) }
    }

    // MARK: Texte

    static func euro(_ v: Double) -> String { String(format: "%.2f €", locale: german, v) }
    private static let days = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]
    /// „heute“, „morgen“, „Donnerstag“ oder „12.1.“
    static func day(_ iso: String, _ today: String = IsoDay.today) -> String {
        guard let n = IsoDay.between(today, iso), let p = IsoDay.parts(iso) else { return iso }
        switch n {
        case 0: return "heute"
        case 1: return "morgen"
        case 2...6: return days[IsoDay.weekday(iso) - 1]
        default: return "\(p.d).\(p.m)." + (abs(n) > 300 ? "\(p.y)" : "")
        }
    }
    static func price(_ o: Offer) -> String { euro(o.price) + (o.old > 0 ? " statt \(euro(o.old))" : "") }
    static func size(_ o: Offer) -> String { o.amount <= 0 ? "" : MealPlans.amount(o.amount, o.unit) }
    static func perText(_ o: Offer) -> String {
        guard let p = o.per, !(o.amount == 1000 && o.unit != "Stück"), !(o.amount == 1 && o.unit == "Stück") else { return "" }
        return euro(p) + (o.unit == "g" ? " je kg" : o.unit == "ml" ? " je Liter" : " je Stück")
    }
    static func time(_ o: Offer, _ today: String = IsoDay.today) -> String { o.from > today ? "ab \(day(o.from, today))" : "bis \(day(o.until, today))" }
    static let appOnly = "nur mit App oder Karte"
    /// Kurze Zeile für den Einkaufszettel
    static func line(_ o: Offer, _ today: String = IsoDay.today) -> String {
        let s = size(o)
        return [o.market, price(o) + (s.isEmpty ? "" : " für \(s)"), time(o, today), o.app ? appOnly : ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    #if targetEnvironment(simulator)
    /// Beispiele für die Bildschirmfotos
    func demo(draft withDraft: Bool = false) {
        let t = IsoDay.today, end = IsoDay.add(t, 4)
        func m(_ c: String, _ s: String) -> Market { Market(chain: c, name: "", street: s, city: "Weimar", lat: 50.98, lon: 11.33) }
        prefs = MarketPrefs(plz: "99423", markets: [m("Rewe", "Beispielstraße 1"), m("Lidl", "Beispielstraße 20"), m("Aldi Nord", "Musterweg 5")])
        let l = [
            Offer(name: "Hähnchenbrustfilet", keys: ["Hähnchenbrustfilet", "Hähnchenbrust"], price: 6.99, old: 8.99, amount: 1000, unit: "g"),
            Offer(name: "Rispentomaten", keys: ["Rispentomaten", "Tomaten"], price: 1.79, amount: 1000, unit: "g"),
            Offer(name: "Brokkoli", keys: ["Brokkoli"], price: 0.99, old: 1.69, amount: 500, unit: "g"),
            Offer(name: "Haferflocken zart", keys: ["Haferflocken"], price: 0.69, amount: 500, unit: "g", app: true),
        ]
        if withDraft { draft = FlyerDraft(market: "Rewe", from: t, until: end, guessed: false, offers: l); return }
        list = l.map { var o = $0; o.market = "Rewe"; o.from = t; o.until = end; return o } + [
            Offer(name: "Bananen", keys: ["Bananen"], price: 0.99, old: 1.29, amount: 1000, unit: "g", market: "Lidl", from: t, until: end),
            Offer(name: "Freilandeier", keys: ["Eier"], price: 1.99, amount: 10, unit: "Stück", market: "Lidl", from: IsoDay.add(t, 2), until: IsoDay.add(t, 7)),
        ]
    }
    #endif
}
