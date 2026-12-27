import Foundation

/// Allergie-Warnung beim Scannen: vergleicht die Allergene aus Open Food Facts mit „Vertrage ich nicht“ aus den Essens-Vorlieben.
/// Reine Regeln, Vorlage ist allergie.js, gemeinsame Testfälle in tests/neues/testfaelle.json.
/// DigiFit sagt nie „sicher“: Die Angaben stammen von Freiwilligen, im Zweifel zählt die Packung.
enum Allergy {
    /// Felder, die bei Open Food Facts zusätzlich abgefragt werden. Für alle gleich, die eigenen Unverträglichkeiten gehen nie hinaus.
    static let fields = "allergens_tags,traces_tags,states_tags,labels_tags"

    /// `name` nach „Enthält“, `of` nach „Spuren von“
    private struct Kind { let key: String, tags: [String], name: String, of: String
        init(_ key: String, _ tags: [String], _ name: String, _ of: String? = nil) { self.key = key; self.tags = tags; self.name = name; self.of = of ?? name }
    }
    private static let kinds = [
        Kind("gluten", ["en:gluten"], "Gluten"), Kind("lactose", ["en:milk"], "Milch"), Kind("nuts", ["en:nuts"], "Nüsse", "Nüssen"),
        Kind("peanuts", ["en:peanuts"], "Erdnüsse", "Erdnüssen"), Kind("egg", ["en:eggs"], "Ei"), Kind("fish", ["en:fish", "en:red-caviar"], "Fisch"),
        Kind("shellfish", ["en:crustaceans", "en:molluscs"], "Krebs- oder Weichtiere", "Krebs- oder Weichtieren"), Kind("soy", ["en:soybeans"], "Soja"),
        Kind("celery", ["en:celery"], "Sellerie"), Kind("mustard", ["en:mustard"], "Senf"), Kind("sesame", ["en:sesame-seeds"], "Sesam"),
    ]
    /// Bekannte Marken ohne eigenen Schlüssel. Alles andere (z. B. „de:nussmischung“) hat Open Food Facts nicht erkannt.
    private static let known = Set(kinds.flatMap(\.tags) + ["en:none", "en:sulphur-dioxide-and-sulphites", "en:lupin", "en:orange", "en:kiwi", "en:banana", "en:peach",
        "en:apple", "en:beef", "en:pork", "en:chicken", "en:yamaimo", "en:gelatin", "en:matsutake"])

    /// `known`: Die Zutaten sind eingetragen und alle Allergene erkannt, nur dann heißt „steht nicht da“ auch etwas.
    struct Facts: Codable, Hashable { var has: [String] = [], traces: [String] = [], known = false, lactoseFree = false }
    enum Level: String { case has, traces, unknown, none }
    struct Hint: Equatable { let level: Level, title: String, text: String }

    /// Aus dem Produkt in der Antwort von Open Food Facts
    static func facts(_ p: [String: Any]) -> Facts {
        func tags(_ k: String) -> [String] { (p[k] as? [Any])?.compactMap { $0 as? String } ?? [] }
        func own(_ l: [String]) -> [String] { kinds.filter { $0.tags.contains(where: l.contains) }.map(\.key) }
        let a = tags("allergens_tags"), t = tags("traces_tags")
        return Facts(has: own(a), traces: own(t), known: (tags("states_tags").contains("en:ingredients-completed") || a.contains("en:none")) && (a + t).allSatisfy(known.contains),
                     lactoseFree: tags("labels_tags").contains("en:no-lactose"))
    }

    /// Hinweis zum Produkt, nil ohne eigene Unverträglichkeiten. `f` nil: Produkt ohne Angaben.
    static func check(_ f: Facts?, mine: [String]) -> Hint? {
        guard kinds.contains(where: { mine.contains($0.key) }) else { return nil }
        func names(_ l: [String], _ text: KeyPath<Kind, String>) -> String {
            let n = kinds.filter { l.contains($0.key) }.map { $0[keyPath: text] }
            return n.count < 2 ? n.joined() : n.dropLast().joined(separator: ", ") + " und " + n[n.count - 1]
        }
        let has = (f?.has ?? []).filter(mine.contains), traces = (f?.traces ?? []).filter { mine.contains($0) && !has.contains($0) }
        let own = "Du hast eingetragen, dass du das nicht verträgst.", gap = f.map { !$0.known } == true ? " Die Angaben sind nicht vollständig." : ""
        if let f, !has.isEmpty {
            let more = traces.isEmpty ? "" : " Auch Spuren von \(names(traces, \.of)) sind möglich."
            let free = f.lactoseFree && has.contains("lactose") ? " Das Produkt ist als laktosefrei eingetragen, schau zur Sicherheit auf die Packung." : ""
            return Hint(level: .has, title: "Enthält \(names(has, \.name))", text: own + more + free + gap)
        }
        if !traces.isEmpty { return Hint(level: .traces, title: "Kann Spuren von \(names(traces, \.of)) enthalten", text: own + gap) }
        guard let f, f.known else { return Hint(level: .unknown, title: "Allergene unbekannt", text: "Zu diesem Produkt fehlen Angaben. Schau auf die Packung, ob etwas drin ist, das du nicht verträgst.") }
        return Hint(level: .none, title: "Nichts von deiner Liste gefunden", text: "Die Angaben stammen von Freiwilligen und können falsch sein. Im Zweifel zählt die Packung.")
    }
}
