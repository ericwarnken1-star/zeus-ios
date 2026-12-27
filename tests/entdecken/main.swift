// Prüft Discover.swift ohne iPhone: tests/entdecken/pruefen.sh
import Foundation

var fehler = 0
func check(_ ok: Bool, _ what: String) { if ok { print("ok    \(what)") } else { print("FEHLT \(what)"); fehler += 1 } }
func same<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, a == b ? what : "\(what): \(a) statt \(b)") }

let root = URL(fileURLWithPath: CommandLine.arguments[1])
Discover.file = { try? Data(contentsOf: root.appendingPathComponent($0)) }
let c = Discover.catalogue
func nr(_ t: String) -> Int { c.arten.firstIndex { $0.titel == t }! }

@MainActor func katalog() {
    check(c.gruppen.count == 6 && c.arten.allSatisfy { a in c.gruppen.contains { $0.id == a.gruppe } }, "Rubriken")
    let one = c.arten.indices.map { i in Spot(place: Place(name: "", kind: c.arten[i].titel, lat: 0, lon: 0), kinds: [i], km: 0, key: "") }
    let leer = c.ideen.filter { !$0.suche.isEmpty && Discover.find(one, $0.suche).isEmpty }.map(\.titel)
    same(leer, [], "jede Idee findet eine Art")
    check(c.ideen.allSatisfy { i in !i.tags.isEmpty && i.tags.allSatisfy { t in c.stimmung.contains { $0.id == t } } }, "Stimmungen")
}

@MainActor func kacheln() {
    // Alle Orte einzeln lesen und mit der Suche über die Grenzen der Kacheln vergleichen
    var all: [(Double, Double)] = []
    for f in try! FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("orte").path) where f.hasSuffix(".txt") {
        let ab = f.dropLast(4).split(separator: "_").map { Double($0)! }
        for l in String(decoding: Discover.file("orte/" + f)!, as: UTF8.self).components(separatedBy: "\n") where !l.isEmpty {
            let p = l.components(separatedBy: "\t")
            all.append((ab[0] / 2 + Double(p[4])! / 1e4, ab[1] / 2 + Double(p[5])! / 1e4))
        }
    }
    for (la, lo) in [(48.137, 11.575), (48.499, 11.499)] {
        for km in [2.0, 25] {
            let f = cos(la * .pi / 180), want = all.filter { hypot($0.0 - la, ($0.1 - lo) * f) * 111.2 <= km }.count
            let t = Date(), got = Discover.near(la, lo, km)
            same(got.count, want, "\(km) km um \(la): \(got.count) Orte in \(Int(Date().timeIntervalSince(t) * 1000)) ms")
            check(!got.isEmpty && zip(got, got.dropFirst()).allSatisfy { $0.km <= $1.km }, "der nächste zuerst")
        }
    }
}

@MainActor func suchen() {
    let l = Discover.near(48.137, 11.575, 10)
    func n(_ q: String) -> Int { Discover.find(l, q).count }
    let t = Date(), z = n("Zahnarzt")
    check(z > 50, "\(z) Zahnärzte in \(Int(Date().timeIntervalSince(t) * 1000)) ms")
    for q in ["zahnärztin", "Zahnärzte", "ZAHNARZT ", "einen Zahnarzt in der", "Zahna\u{308}rzte"] { same(n(q), z, q) }
    same(n("Kardiologin"), n("Kardiologe"), "Kardiologin")
    check(n("arzt") > z && n("Quatschwort") == 0 && n("  ") == l.count, "Arzt, Unsinn und leer")
    let g = Discover.find(l, "", group: "arzt"), k = nr("Augenarzt"), a = Discover.find(l, "", group: "arzt", kind: k)
    check(!g.isEmpty && g.allSatisfy { s in s.kinds.contains { c.arten[$0].gruppe == "arzt" } }, "nur Ärzte")
    check(!a.isEmpty && a.allSatisfy { $0.kinds.contains(k) }, "nur Augenärzte")
    same(Discover.fold(" Yoga-Studio! "), "yoga studio", "Schreibweise"); same(Discover.fold("Große Bäder & Café"), "grosse bader cafe", "Umlaute")
    same([0.34, 0.01, 2.31].map(Discover.kmText), ["300 m", "50 m", "2,3 km"], "Entfernung")
}

@MainActor func merkliste() async throws {
    let p = Discover.near(48.137, 11.575, 5)[0].place, w = Wishes.shared
    w.add(Wish(title: p.title, text: p.kind, place: p)); w.add(Wish(title: "Töpferkurs", search: "Töpfern")); w.add(Wish(title: "  "))
    same(w.list.map(\.title), ["Töpferkurs", p.title], "das Neueste zuerst")
    var moved = p; moved.lat += 0.01
    check(w.of(p) != nil && w.of(moved) == nil, "gemerkt")
    let before = w.list
    var d = w.of(p)!; d.done = true; d.note = "Samstag"; w.put(d); check(w.of(p)?.note == "Samstag" && w.of(p)?.done == true, "Notiz und Haken")
    let back = try JSONDecoder().decode([Wish].self, from: JSONEncoder().encode(w.list)); check(back == w.list, "speichern und laden")
    w.remove(d); check(w.of(p) == nil, "entfernt"); w.set(before); check(w.of(p) != nil, "rückgängig")
    var web = p; web.web = "a.de"; same(web.url, "https://a.de", "Webseite"); web.web = "http://a.de"; same(web.url, "http://a.de", "alte Webseite")
}

@MainActor func umgebung() async {
    let n = Nearby.shared
    n.place = .init(plz: "80331", km: 5); await n.look(); await n.load()
    check(n.center != nil && !n.busy && !n.spots.isEmpty, "PLZ 80331")
    n.typed("803"); await n.look(); await n.load(); check(n.center == nil && n.spots.isEmpty && n.note.isEmpty, "halbe PLZ")
    n.typed("00000"); await n.look(); check(n.center == nil && !n.note.isEmpty, "falsche PLZ")
    n.located(.init(lat: 48.137, lon: 11.575)); await n.look(); await n.load(); check(n.gps && n.note.isEmpty && !n.spots.isEmpty, "Standort")
}

katalog(); kacheln(); suchen(); try await merkliste(); await umgebung()
print(fehler == 0 ? "Alles in Ordnung" : "\(fehler) Fehler")
exit(fehler == 0 ? 0 : 1)
