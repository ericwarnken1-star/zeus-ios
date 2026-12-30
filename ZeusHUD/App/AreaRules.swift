import Foundation

/// Ein Eintrag der Startseite, so wie ihn die Regeln brauchen
protocol AreaTile {
    /// Seite, die Symbol, Widget oder Coach-Leiste öffnet. nil heißt: bleibt immer stehen (das Herz).
    var page: String? { get }
    /// Symbol einer Seite, kein Widget
    var isPage: Bool { get }
    /// Seiten in einem Ordner, sonst nil
    var inner: [String]? { get set }
}

/// „Meine Bereiche“ und zusammengelegte Seiten: Was steht im Menü, was liegt als Reiter auf einer anderen Seite, was ist ausgeblendet?
/// Reine Regeln, auf Android (ui/Areas.kt), im Web (js/bereiche.js) und hier gleich, gemeinsame Fälle in tests/bereiche/testfaelle.json.
/// Seiten heißen hier wie in `Dest`. Ausgeblendet heißt nur: nicht im Menü und nicht auf der Startseite. Die Seite selbst, die Daten und die Suche bleiben.
enum AreaRules {
    struct Area { let key, name, what: String; let pages: [String] }
    struct Tab { let page, name: String }

    /// Die erste Seite gibt Symbol und Farbe
    static let list = [
        Area(key: "training", name: "Training", what: "Trainingsplan, GPS, Kraft, Rekorde, Geräte-Scan, Routen", pages: ["training", "kiplan", "plan", "gps", "nachtragen", "kraft", "rekorde", "geraete", "routen"]),
        Area(key: "food", name: "Essen und Einkaufen", what: "Ernährung, Wasser, Essensplan, Rezepte, Einkaufsliste, Vorrat",
             pages: ["ernaehrung", "essen", "essenSprache", "fotoEssen", "wasser", "ziele", "essensplan", "rezepte", "einkauf", "angebote", "vorrat"]),
        Area(key: "coach", name: "Coach", what: "Fragen an die KI", pages: ["coach"]),
        Area(key: "values", name: "Blutdruck und Werte", what: "Blutdruck, Laborwerte, Blutzucker", pages: ["werte", "blutdruck"]),
        Area(key: "mood", name: "Stimmung und Atmen", what: "Stimmung, Was tut mir gut, Atemübungen", pages: ["stimmung", "atmen"]),
        Area(key: "meds", name: "Medikamente", what: "Einnahme und Vorrat im Blick", pages: ["medis"]),
        Area(key: "cycle", name: "Zyklus", what: "Periode und Vorhersage", pages: ["zyklus"]),
        Area(key: "friends", name: "Freunde", what: "Feed, Duelle und Challenges", pages: ["freunde"]),
        Area(key: "buddy", name: "Mein Fluselo", what: "Deine Figur und ihr Kleiderschrank", pages: ["buddy"]),
    ]
    /// Zusammengelegte Seiten: Reiter von links nach rechts, der erste steht im Menü
    static let groups = [
        [Tab(page: "tagesform", name: "Heute"), Tab(page: "woche", name: "Woche"), Tab(page: "statistik", name: "Verlauf"), Tab(page: "bericht", name: "Bericht")],
        [Tab(page: "einkauf", name: "Liste"), Tab(page: "angebote", name: "Angebote"), Tab(page: "vorrat", name: "Vorrat")],
        [Tab(page: "kiplan", name: "Mein Plan"), Tab(page: "plan", name: "Fertige Pläne")],
    ]
    /// Steckt schon in einer anderen Seite, ohne Reiter
    static let inside = ["essenSprache": "essen", "fotoEssen": "essen", "wusel": "konto"]
    /// Das Konto steht immer oben auf der Startseite und hält keinen Ordner am Leben
    static let always = ["konto"]

    static func tabs(_ page: String) -> [Tab]? { groups.first { $0.contains { $0.page == page } } }
    /// Seite, unter der `page` im Menü steht
    static func main(_ page: String) -> String { inside[page] ?? tabs(page)?[0].page ?? page }
    static func hidden(_ page: String, _ off: Set<String>) -> Bool { list.contains { off.contains($0.key) && $0.pages.contains(page) } }
    /// Was von einer Liste ins Menü gehört
    static func menu(_ pages: [String], _ off: Set<String>) -> [String] { pages.filter { main($0) == $0 && !hidden($0, off) } }

    /// Startseite ohne Ausgeblendetes. Gespeichert bleibt alles, damit es beim Einblenden wieder an seinem Platz steht.
    /// Ein Ordner verschwindet mit, wenn der Rest darin auch an anderer Stelle steht.
    static func home<T: AreaTile>(_ screens: [[T]], _ off: Set<String>) -> [[T]] {
        guard !off.isEmpty else { return screens }
        let all = screens.flatMap { $0 }
        let rest = all.map { i in (i.inner ?? []).filter { !hidden($0, off) } }
        func cut(_ n: Int) -> Bool { rest[n].count < (all[n].inner ?? []).count }
        var seen = Set(always), gone = Set<Int>()
        for (n, i) in all.enumerated() { if i.isPage, let p = i.page { seen.insert(p) } else if !cut(n) { seen.formUnion(i.inner ?? []) } }
        // Der vollste Ordner zuerst, bei Gleichstand der vordere
        for n in all.indices.filter(cut).sorted(by: { (-rest[$0].count, $0) < (-rest[$1].count, $1) }) {
            if rest[n].allSatisfy(seen.contains) { gone.insert(n) } else { seen.formUnion(rest[n]) }
        }
        var n = -1
        return screens.map { screen in
            screen.compactMap { i in
                n += 1
                if i.inner == nil { return i.page.map { hidden($0, off) } == true ? nil : i }
                if gone.contains(n) { return nil }
                var i = i
                if cut(n) { i.inner = rest[n] }
                return i
            }
        }
    }

    /// Einmal nach dem Zusammenlegen: In Ordnern steht statt der Reiter nur noch ihre Seite. Eigene Symbole auf der Startseite bleiben.
    static func tidy<T: AreaTile>(_ screens: [[T]]) -> [[T]] {
        screens.map { $0.map { i in
            guard let old = i.inner else { return i }
            var new: [String] = [], i = i
            for p in old.map(main) where !new.contains(p) { new.append(p) }
            i.inner = new
            return i
        } }
    }
}
