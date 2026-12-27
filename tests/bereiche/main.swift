import Foundation

// „Meine Bereiche“ gegen testfaelle.json prüfen (dieselben Fälle wie auf Android und im Web). Dort heißen Seiten wie ESSEN_SPRACHE, hier wie essenSprache.

func here(_ s: String) -> String {
    let p = s.split(separator: "_").map { $0.lowercased() }
    return p[0] + p.dropFirst().map(\.capitalized).joined()
}

struct Tile: Codable, Equatable, AreaTile {
    var kind: String, dest: String?, apps: [String]?
    var page: String? { kind == "coach" ? "coach" : dest.map(here) }
    var isPage: Bool { kind == "app" }
    var inner: [String]? { get { apps?.map(here) } set { apps = newValue } }
    /// Mit den Namen von hier, zum Vergleichen
    var plain: Tile { Tile(kind: kind, dest: dest.map(here), apps: inner) }
}
struct Cases: Codable {
    struct Area: Codable { let k, name, was: String, seiten: [String] }
    struct Tab: Codable { let d, name: String }
    struct Menu: Codable { let aus, zeigt: [String] }
    struct Home: Codable { let aus: [String], zeigt: [[Tile]] }
    let bereiche: [Area], reiter: [[Tab]], haupt: [String: String], menue: [Menu], alle: [String], start: [[Tile]], seiten: [Home], alt, neu: [[Tile]]
}

var checks = 0, wrong = 0
func same<T: Equatable>(_ what: String, _ is: T, _ want: T) {
    checks += 1
    if `is` != want { wrong += 1; print("FALSCH \(what)\n  ist  \(`is`)\n  soll \(want)") }
}
func plain(_ l: [[Tile]]) -> [[Tile]] { l.map { $0.map(\.plain) } }

let c = try JSONDecoder().decode(Cases.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
same("Bereiche", AreaRules.list.map { [$0.key, $0.name, $0.what] + $0.pages }, c.bereiche.map { [$0.k, $0.name, $0.was] + $0.seiten.map(here) })
same("Reiter", AreaRules.groups.map { $0.map { [$0.page, $0.name] } }, c.reiter.map { $0.map { [here($0.d), $0.name] } })
for (d, m) in c.haupt { same("Hauptseite von \(d)", AreaRules.main(here(d)), here(m)) }
for m in c.menue { same("Menü ohne \(m.aus)", AreaRules.menu(c.alle.map(here), Set(m.aus)), m.zeigt.map(here)) }
for h in c.seiten { same("Startseite ohne \(h.aus)", plain(AreaRules.home(c.start, Set(h.aus))), plain(h.zeigt)) }
same("Aufräumen", plain(AreaRules.tidy(c.alt)), plain(c.neu))
print(wrong == 0 ? "Alle \(checks) Fälle für „Meine Bereiche“ stimmen" : "\(wrong) von \(checks) falsch")
exit(wrong == 0 ? 0 : 1)
