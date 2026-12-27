import Foundation

// Regeln der gemeinsamen Einkaufsliste, auf allen drei Plattformen gleich (Android: fitness/FamilyList.kt, Web: js/familienliste.js).
// Gemeinsame Testfälle: tests/familienliste/testfaelle.json

struct FamilyItem: Codable, Equatable, Identifiable {
    var id: String; var name: String; var amount = ""; var cat = "sonst"; var done = false; var by: String?; var done_by: String?
}
/// Änderung, die noch zum Server muss. `k`: Kennung, um Gesendetes wiederzufinden
struct FamilyOp: Codable, Equatable { var op: String; var id: String; var name: String?; var amount: String?; var cat: String?; var done: Bool?; var k: String? }
/// Der Eintrag auf der gemeinsamen Liste und der Haken beim letzten Abgleich. `id` leer: dort gelöscht, nicht noch einmal eintragen.
struct FamilyLink: Codable, Equatable { var id: String; var done = false }
struct FamilyMember: Codable, Equatable, Identifiable { var id: String; var name: String; var owner: Bool }
/// Zeile der eigenen Einkaufsliste. Schlüssel „e:…“ sind selbst eingetragen, alles andere kommt aus Plan und Rezepten.
struct LocalItem: Codable { var key: String; var name: String; var amount: String; var cat: String; var done: Bool }

enum FamilyRules {
    static let maxOps = 200

    /// Neue Verbindungen, Änderungen für den Server, hier zu setzende Haken und hier zu löschende eigene Einträge
    struct Merged: Codable, Equatable { var links: [String: FamilyLink] = [:]; var ops: [FamilyOp] = []; var done: [String: Bool] = [:]; var drop: [String] = [] }

    /// Stand vom Server mit den Änderungen, die noch nicht dort sind
    static func apply(_ items: [FamilyItem], _ ops: [FamilyOp], me: String) -> [FamilyItem] {
        var l = items
        for o in ops {
            let i = l.firstIndex { $0.id == o.id }
            switch o.op {
            case "add": if i == nil { l.append(FamilyItem(id: o.id, name: o.name ?? "", amount: o.amount ?? "", cat: o.cat ?? "sonst", by: me)) }
            case "done": if let i, l[i].done != (o.done == true) { l[i].done = o.done == true; l[i].done_by = o.done == true ? me : nil }
            case "del": if let i { l.remove(at: i) }
            default: break
            }
        }
        return l
    }

    /// Gleicht die eigene Einkaufsliste mit der gemeinsamen ab. `mine`: ob die eigene Liste dazugelegt wird.
    static func merge(local: [LocalItem], links: [String: FamilyLink], view: [FamilyItem], me: String, mine: Bool, newId: () -> String) -> Merged {
        var out = Merged()
        let at = Dictionary(view.map { ($0.id, $0) }) { a, _ in a }, linked = links.keys.sorted()
        func del(_ id: String) { if at[id]?.done == false { out.ops.append(FamilyOp(op: "del", id: id)) } }
        if !mine { linked.forEach { del(links[$0]!.id) }; return out }
        let keys = Set(local.map(\.key))
        var taken = Set(linked.filter { keys.contains($0) }.map { links[$0]!.id })
        for x in local {
            guard let l = links[x.key] else {
                if x.done { continue }
                // Steht es von mir schon da, zum Beispiel vom anderen Gerät oder aus dem alten Plan, gilt diese Zeile weiter
                let twin = view.first { $0.by == me && !$0.done && !taken.contains($0.id) && $0.name.lowercased() == x.name.lowercased() && $0.amount == x.amount }
                let id = twin?.id ?? newId()
                taken.insert(id); out.links[x.key] = FamilyLink(id: id)
                if twin == nil { out.ops.append(FamilyOp(op: "add", id: id, name: x.name, amount: x.amount, cat: x.cat)) }
                continue
            }
            if l.id.isEmpty { out.links[x.key] = l; continue }
            guard let it = at[l.id] else {
                if x.done { continue }
                if x.key.hasPrefix("e:") { out.drop.append(x.key) } else { out.links[x.key] = FamilyLink(id: "") }
                continue
            }
            if x.done != l.done {
                if it.done != x.done { out.ops.append(FamilyOp(op: "done", id: l.id, done: x.done)) }
                out.links[x.key] = FamilyLink(id: l.id, done: x.done)
            } else {
                if it.done != l.done { out.done[x.key] = it.done }
                out.links[x.key] = FamilyLink(id: l.id, done: it.done)
            }
        }
        for k in linked where !keys.contains(k) && !taken.contains(links[k]!.id) { del(links[k]!.id) }
        return out
    }

    /// „Anna, Ben und Carla“
    static func names(_ l: [String]) -> String { l.count < 2 ? l.joined() : l.dropLast().joined(separator: ", ") + " und " + l.last! }

    /// Code aus dem, was jemand einfügt: der Code allein, die ganze Nachricht oder der Link. Leer, wenn keiner drin ist.
    static func code(_ text: String) -> String {
        var s = text
        if let r = text.range(of: "liste=[a-z0-9]{8}\\b", options: [.regularExpression, .caseInsensitive]) { s = String(text[r].suffix(8)) }
        else if let r = text.range(of: "\\b[a-z0-9]{4}-[a-z0-9]{4}\\b", options: [.regularExpression, .caseInsensitive]) { s = String(text[r]) }
        let c = s.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.uppercased()
        return c.count == 8 ? c : ""
    }
    static func show(_ code: String) -> String { code.prefix(4) + "-" + code.dropFirst(4) }
}
