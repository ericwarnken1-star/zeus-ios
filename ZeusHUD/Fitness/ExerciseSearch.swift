import Foundation

/// Alle Übungen zum Suchen und Filtern (Android: ExLib in fitness/ExerciseLibrary.kt, Web: ExLib in js/uebungen.js)
enum ExLib {
    /// Eine Übung und wo sie hingehört: „body“ (ohne Geräte), „mob“ (Beweglichkeit) oder ein Gerät
    struct Entry: Identifiable {
        let place: String
        let exercise: Exercise
        let name: String
        let text: String
        var id: String { exercise.id }
        init(_ place: String, _ e: Exercise) {
            self.place = place; exercise = e; name = ExLib.fold(e.name)
            let groups = ExInfo.groups(e.id).compactMap { g in ExerciseData.groups.first { $0.id == g }?.name }
            text = ExLib.fold(([e.name, e.muscles, ExLib.place(place)] + groups).joined(separator: " "))
        }
    }

    static let places: [(id: String, name: String)] = [("body", "Ohne Geräte"), ("mob", "Beweglichkeit")] + Catalog.equipment.map { ($0.id, $0.name) }
    static func place(_ id: String) -> String { places.first { $0.id == id }?.name ?? "" }
    static let all: [Entry] = Catalog.bodyweight.filter { $0.id != "rest" }.map { Entry("body", $0) }
        + Catalog.equipment.flatMap { q in q.exercises.map { Entry(q.id, $0) } } + Catalog.mobility.map { Entry("mob", $0) }

    /// Umlaute zählen gleich, egal ob „Rücken“, „Ruecken“ oder „rucken“ getippt wird
    static func fold(_ s: String) -> String {
        [("ä", "a"), ("ae", "a"), ("ö", "o"), ("oe", "o"), ("ü", "u"), ("ue", "u"), ("ß", "ss")]
            .reduce(s.lowercased().precomposedStringWithCanonicalMapping) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    /// Alle Wörter müssen in Name, Muskeln, Gerät oder Muskelgruppe vorkommen. Treffer im Namen stehen vorn.
    static func find(_ q: String = "", group: String = "", place: String = "", fits: (String, String) -> Bool = { _, _ in true }) -> [Entry] {
        let words = fold(q).split(whereSeparator: \.isWhitespace).map(String.init)
        let hit = all.filter { x in
            (group.isEmpty || ExInfo.groups(x.id).contains(group)) && (place.isEmpty || x.place == place) && fits(x.id, x.place) && words.allSatisfy { x.text.contains($0) }
        }
        func first(_ x: Entry) -> Bool { words.allSatisfy { x.name.contains($0) } }
        return hit.filter(first) + hit.filter { !first($0) }
    }
}
