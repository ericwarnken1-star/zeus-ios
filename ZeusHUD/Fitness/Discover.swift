import SwiftUI

// Entdecken: Ärzte, Physio, Sport und Hobbys in der Nähe, dazu die Merkliste (Android: fitness/Discover.kt, Web: js/discover.js).
// Alle Orte liegen fest in der App, die Suche verlässt das iPhone nicht. Daten: OpenStreetMap (ODbL).
// Die Regeln der Suche (fold, find) müssen auf allen dreien gleich bleiben.

/// Rubriken, Arten von Orten und Ideen aus Resources/entdecken.json
struct Catalogue: Decodable, Sendable {
    struct Named: Decodable, Hashable, Sendable { let id: String; let titel: String }
    /// `worte` sind weitere Wörter, unter denen man die Art findet
    struct Kind: Decodable, Sendable { let titel: String; let gruppe: String; let worte: String }
    /// `suche` ist das Suchwort für „In der Nähe“, leer = braucht keinen Ort
    struct Idea: Decodable, Hashable, Sendable { let titel: String; let text: String; let suche: String; let tags: [String] }

    var stand = ""
    var gruppen: [Named] = []
    var arten: [Kind] = []
    var stimmung: [Named] = []
    var ideen: [Idea] = []
}

/// Ein Ort. `kind` ist die erste Art als Text, damit ein gemerkter Ort auch mit einem neuen Katalog stimmt.
struct Place: Codable, Hashable, Identifiable, Sendable {
    var name: String
    var kind: String
    var street = ""
    var city = ""
    var lat: Double
    var lon: Double
    var phone = ""
    var web = ""
    var hours = ""

    var id: String { "\(title) \(lat) \(lon)" }
    /// Tischtennisplatten und Trimm-Pfade haben oft keinen Namen
    var title: String { name.isEmpty ? kind : name }
    var address: String { [street, city].filter { !$0.isEmpty }.joined(separator: ", ") }
    var url: String { web.isEmpty ? "" : web.lowercased().hasPrefix("http://") ? web : "https://" + web }
}

/// Ein Ort in der Nähe mit allen seinen Arten (Nummern im Katalog) und der Entfernung in km. `key` ist der Text für die Suche.
struct Spot: Identifiable, Hashable, Sendable {
    let place: Place
    let kinds: [Int]
    let km: Double
    let key: String
    var id: String { place.id }
}

enum Discover {
    /// Liest eine Datei der App. Die Prüfung ohne iPhone setzt hier ihren Ordner ein.
    static var file: @Sendable (String) -> Data? = { try? Data(contentsOf: Bundle.main.bundleURL.appendingPathComponent($0)) }
    static let catalogue: Catalogue = file("entdecken.json").flatMap { try? JSONDecoder().decode(Catalogue.self, from: $0) } ?? Catalogue()

    /// Alle Orte im Umkreis, der nächste zuerst
    static func near(_ lat: Double, _ lon: Double, _ km: Double) -> [Spot] {
        let f = cos(lat * .pi / 180), da = km / 111.2, dl = da / f
        let kinds = catalogue.arten
        func cell(_ x: Double) -> Int { Int((x * 2).rounded(.down)) }
        var out: [Spot] = []
        for a in cell(lat - da)...cell(lat + da) {
            for b in cell(lon - dl)...cell(lon + dl) {
                guard let d = file("orte/\(a)_\(b).txt") else { continue }
                for l in [UInt8](d).split(separator: 10) {
                    let p = l.split(separator: 9, omittingEmptySubsequences: false)
                    func text(_ i: Int) -> String { p.count > i ? String(decoding: p[i], as: UTF8.self) : "" }
                    guard p.count > 5, let y = Double(text(4)), let x = Double(text(5)) else { continue }
                    let la = Double(a) / 2 + y / 1e4, lo = Double(b) / 2 + x / 1e4
                    let away = hypot(la - lat, (lo - lon) * f) * 111.2
                    let k = text(0).split(separator: ",").compactMap { Int($0) }.filter(kinds.indices.contains)
                    guard away <= km, let first = k.first else { continue }
                    let place = Place(name: text(1), kind: kinds[first].titel, street: text(2), city: text(3), lat: la, lon: lo, phone: text(6), web: text(7), hours: text(8))
                    out.append(Spot(place: place, kinds: k, km: away, key: fold("\(place.name) \(place.street) \(place.city)")))
                }
            }
        }
        return out.sorted { $0.km < $1.km }
    }

    /// Kleinbuchstaben ohne Umlaute, Bindestriche und Satzzeichen, damit „Yoga-Studio“ und „yoga studio“ gleich sind
    static func fold(_ s: String) -> String {
        var out: [UInt8] = [], gap = false
        func put(_ b: UInt8...) { if gap && !out.isEmpty { out.append(32) }; gap = false; out += b }
        for u in s.lowercased().unicodeScalars {
            switch u.value {
            case 97...122, 48...57: put(UInt8(u.value))
            case 0xe4: put(97)
            case 0xf6: put(111)
            case 0xfc: put(117)
            case 0xdf: put(115, 115)
            case 0xe8, 0xe9: put(101)
            default: gap = true
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// Jedes Wort der Suche muss passen: am Anfang eines Wortes der Art oder irgendwo in Name und Adresse. „&“ und Füllwörter zählen nicht.
    static func find(_ l: [Spot], _ query: String, group: String = "", kind: Int? = nil) -> [Spot] {
        let arten = catalogue.arten
        let words = fold(query.precomposedStringWithCanonicalMapping).components(separatedBy: " ").filter { !$0.isEmpty && !skip.contains($0) }.map(stem)
        let byKind = arten.map { k -> [Bool] in let t = " " + fold("\(k.titel) \(k.worte)"); return words.map { t.contains(" " + $0) } }
        return l.filter { s in
            (group.isEmpty || s.kinds.contains { arten[$0].gruppe == group }) && (kind == nil || s.kinds.contains(kind!))
                && words.indices.allSatisfy { i in s.kinds.contains { byKind[$0][i] } || s.key.contains(words[i]) }
        }
    }
    /// „Zahnärztin“, „Zahnärzte“ und „Kardiologin“ finden dasselbe wie „Zahnarzt“ und „Kardiologe“
    private static func stem(_ w: String) -> String {
        if ["arztin", "login", "peutin"].contains(where: w.hasSuffix) { return String(w.dropLast(2)) }
        return w.count > 5 && w.hasSuffix("arzte") ? String(w.dropLast()) : w
    }
    private static let skip: Set<String> = ["in", "der", "die", "das", "und", "fur", "bei", "mir", "nahe", "ein", "eine", "einen", "zum", "zur"]

    static func kmText(_ km: Double) -> String { km < 1 ? "\(max(1, Int(km * 20)) * 50) m" : String(format: "%.1f km", locale: german, km) }
}

/// Wo gesucht wird, und was es dort gibt. Bleibt stehen, solange die App läuft, damit die Liste sofort wieder da ist.
@MainActor
final class Nearby: ObservableObject {
    static let shared = Nearby()
    struct Point: Hashable { let lat: Double; let lon: Double }
    /// Zuletzt gewählter Ort und Umkreis. `plz` leer = noch nichts gewählt
    struct Where: Codable, Hashable { var plz = ""; var km = 5 }

    @Published var place: Where = Storage.load("discover.json", as: Where.self) ?? Where() {
        didSet { if place != oldValue { Storage.save(place, "discover.json") } }
    }
    /// nil = noch kein Ort gewählt
    @Published private(set) var center: Point?
    /// Ob `center` vom Standort kommt, sonst von der PLZ
    @Published private(set) var gps = false
    @Published private(set) var spots: [Spot] = []
    @Published var note = ""
    /// Wozu `spots` gehört. Ist es etwas anderes als `search`, wird noch geladen.
    @Published private(set) var loaded: Search?
    var busy: Bool { center != nil && loaded != search }
    struct Search: Hashable { let center: Point?; let km: Int }
    var search: Search { Search(center: center, km: place.km) }

    func typed(_ plz: String) { gps = false; place.plz = plz }
    func located(_ p: Point) { note = ""; gps = true; center = p }

    /// PLZ nachschlagen
    func look() async {
        guard !gps else { return }
        note = ""
        let plz = place.plz
        guard plz.count == 5 else { center = nil; return }
        let c = await Offers.shared.map().center(plz)
        guard !Task.isCancelled, !gps else { return }
        if c == nil { note = "Diese PLZ kenne ich nicht. Bitte prüfe die Zahl." }
        center = c.map { Point(lat: $0.lat, lon: $0.lon) }
    }

    func load() async {
        let want = search
        guard let c = want.center else { spots = []; loaded = nil; return }
        guard loaded != want else { return }
        let l = await Task.detached(priority: .userInitiated) { Discover.near(c.lat, c.lon, Double(want.km)) }.value
        guard want == search else { return }
        spots = l; loaded = want
    }
}

/// Etwas, das man machen möchte: ein Ort, eine Idee oder ein eigener Eintrag
struct Wish: Codable, Hashable, Identifiable {
    var title: String
    var text = ""
    var place: Place?
    var search = ""
    var note = ""
    var done = false
    var added = Date()
    var id = UUID()
}

/// Die Merkliste liegt nur auf dem iPhone und zieht beim Umzug mit.
@MainActor
final class Wishes: ObservableObject {
    static let shared = Wishes()
    /// Das Neueste zuerst
    @Published private(set) var list: [Wish] = Storage.load("wishes.json", as: [Wish].self) ?? []

    func set(_ l: [Wish]) { list = l; Storage.save(l, "wishes.json") }
    func of(_ p: Place) -> Wish? { list.first { $0.place?.id == p.id } }
    func of(_ i: Catalogue.Idea) -> Wish? { list.first { $0.place == nil && $0.title == i.titel } }

    func add(_ w: Wish) { if !w.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { set([w] + list) } }
    func put(_ w: Wish) { set(list.map { $0.id == w.id ? w : $0 }) }
    func remove(_ w: Wish) { set(list.filter { $0.id != w.id }) }

    #if targetEnvironment(simulator)
    /// Beispiele für die Bildschirmfotos
    func demo() {
        list = [
            Wish(title: "Kletterhalle Beispiel", text: "Klettern & Bouldern", place: Place(name: "Kletterhalle Beispiel", kind: "Klettern & Bouldern", street: "Beispielstraße 1", city: "Berlin", lat: 52.53, lon: 13.38), note: "Schnupperkurs am Samstag"),
            Wish(title: "Töpfern ausprobieren", text: "Eine Tasse oder Schale selbst machen.", search: "Töpfern"),
            Wish(title: "Termin beim Zahnarzt ausmachen", done: true),
        ]
    }
    #endif
}
