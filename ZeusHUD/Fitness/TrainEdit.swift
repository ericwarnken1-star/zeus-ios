import Foundation

/// Eigene Änderungen an einer Einheit des Trainingsplans. Jede Funktion liefert eine neue Einheit und lässt die alte, wie sie ist.
/// Gleiche Regeln wie Android (fitness/TrainEdit.kt) und Web (js/uebungen.js), gemeinsame Fälle in tests/uebungen/testfaelle.json.
enum TrainEdit {
    private static let weight: Set<String> = ["sets", "heavy", "pyramid", "superset", "dropset", "slow"]
    static let most = 12

    /// Name, kleinster und größter Wert
    struct Limits { let name: String; let min: Int; let max: Int }
    enum Amount { case reps, secs, fixed }

    private static func main(_ b: TrainBlock) -> Bool { b.phase == "main" }
    private static func within(_ v: Int, _ lo: Int, _ hi: Int) -> Int { Swift.min(hi, Swift.max(lo, v)) }

    /// Wird nach Wiederholungen gezählt (sonst nach Sekunden)
    static func counts(_ b: TrainBlock) -> Bool { main(b) && (weight.contains(b.method) || b.method == "emom" || b.method == "amrap") }
    /// Darf die Übung in diesen Block? Gehaltene Übungen passen bei Wiederholungen nur in normale Sätze.
    static func fits(_ b: TrainBlock, _ id: String) -> Bool {
        let k = ExInfo.kind(id)
        return id != "rest" && k != .cardio && !(k == .time && counts(b) && b.method != "sets")
    }
    /// Sätze, Runden oder Minuten; nil = fest
    static func rounds(_ b: TrainBlock) -> Limits? {
        guard main(b) else { return nil }
        switch b.method {
        case "emom", "amrap": return Limits(name: "Minuten", min: 4, max: 30)
        case "tabata": return Limits(name: "Runden", min: 4, max: 24)
        case "pyramid": return Limits(name: "Sätze", min: 1, max: 4)
        default: return Limits(name: b.method == "iso" || weight.contains(b.method) ? "Sätze" : "Runden", min: 1, max: 8)
        }
    }
    static func hasRest(_ b: TrainBlock) -> Bool { main(b) && (weight.contains(b.method) || ["iso", "circuit", "hiit"].contains(b.method)) }
    /// Was sich an der Übung einstellen lässt; Pyramide und Tabata geben die Zahlen vor
    static func amount(_ b: TrainBlock, _ i: TrainItem) -> Amount {
        if main(b) && (b.method == "pyramid" || b.method == "tabata") { return .fixed }
        return i.reps > 0 || (i.secs <= 0 && counts(b)) ? .reps : .secs
    }

    private static func item(_ b: TrainBlock, _ id: String, old: TrainItem? = nil) -> TrainItem {
        let kind = ExInfo.kind(id), reps = counts(b) && kind != .time
        func set(_ v: Int?) -> Int? { v.flatMap { $0 > 0 ? $0 : nil } }
        return TrainItem(ex: id, reps: reps ? set(old?.reps) ?? (b.method == "heavy" ? 5 : 10) : 0,
                         secs: reps ? 0 : set(old?.secs) ?? b.items.first { $0.secs > 0 }?.secs ?? 30,
                         side: ExInfo.side(id), kg: reps && kind == .kg && weight.contains(b.method))
    }

    private static func block(_ s: TrainSession, _ bi: Int, _ f: (inout TrainBlock) -> Void) -> TrainSession {
        guard s.blocks.indices.contains(bi) else { return s }
        var n = s; f(&n.blocks[bi]); return n
    }
    private static func change(_ s: TrainSession, _ bi: Int, _ ii: Int, _ f: (TrainBlock, inout TrainItem) -> Void) -> TrainSession {
        block(s, bi) { b in if b.items.indices.contains(ii) { let was = b; f(was, &b.items[ii]) } }
    }

    static func setRounds(_ s: TrainSession, _ bi: Int, _ v: Int) -> TrainSession { block(s, bi) { b in if let r = rounds(b) { b.rounds = within(v, r.min, r.max) } } }
    static func setRest(_ s: TrainSession, _ bi: Int, _ v: Int) -> TrainSession { block(s, bi) { b in if hasRest(b) { b.rest = within(v, 0, 300) } } }
    static func setAmount(_ s: TrainSession, _ bi: Int, _ ii: Int, _ v: Int) -> TrainSession {
        change(s, bi, ii) { b, i in
            switch amount(b, i) {
            case .reps: i.reps = within(v, 1, 50)
            case .secs: i.secs = within(v, 5, 600)
            case .fixed: break
            }
        }
    }
    static func replace(_ s: TrainSession, _ bi: Int, _ ii: Int, _ id: String) -> TrainSession { change(s, bi, ii) { b, i in if fits(b, id) { i = item(b, id, old: i) } } }
    static func add(_ s: TrainSession, _ bi: Int, _ id: String) -> TrainSession { block(s, bi) { b in if b.items.count < most && fits(b, id) { b.items.append(item(b, id)) } } }
    /// Eine Einheit braucht mindestens eine Übung oder einen Ausdauerteil
    static func canRemove(_ s: TrainSession) -> Bool { !s.iv.isEmpty || s.blocks.reduce(0) { $0 + $1.items.count } > 1 }
    /// Ein leerer Block verschwindet
    static func remove(_ s: TrainSession, _ bi: Int, _ ii: Int) -> TrainSession {
        guard canRemove(s) else { return s }
        var n = block(s, bi) { b in if b.items.indices.contains(ii) { b.items.remove(at: ii) } }
        n.blocks.removeAll { $0.items.isEmpty }
        return n
    }
    static func up(_ s: TrainSession, _ bi: Int, _ ii: Int) -> TrainSession { block(s, bi) { b in if ii > 0 && b.items.indices.contains(ii) { b.items.swapAt(ii, ii - 1) } } }
}
