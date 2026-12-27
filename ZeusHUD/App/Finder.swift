import Foundation

/// Suche über Funktionen und Einstellungen (Android: ui/Finder.kt, Web: js/finder.js). Alle drei bestehen dieselben Fälle aus tests/suche/faelle.json.
enum Finder {
    /// Füllwörter zählen nur, wenn sonst nichts dasteht
    private static let fill = Set(("in im der die das den dem des und oder fur bei mir mich mein meine meinen meinem meiner ein eine einen einem einer "
        + "zu zum zur von vom mit auf an am wie wo was ich kann man du ist sind geht es").split(separator: " ").map(String.init))

    /// Kleinbuchstaben ohne Umlaute und Satzzeichen, damit „Blut-Druck“ und „ärzte“ auch als „blut druck“ und „arzte“ gefunden werden
    static func fold(_ s: String) -> String {
        var out = ""
        for ch in s.precomposedStringWithCanonicalMapping.lowercased().unicodeScalars {
            switch ch {
            case "ä": out += "a"
            case "ö": out += "o"
            case "ü": out += "u"
            case "é", "è": out += "e"
            case "ß": out += "ss"
            case "a"..."z", "0"..."9": out.unicodeScalars.append(ch)
            default: if !out.isEmpty, !out.hasSuffix(" ") { out += " " }
            }
        }
        return out.hasSuffix(" ") ? String(out.dropLast()) : out
    }

    private static func parts(_ s: String) -> [[UInt8]] { fold(s).split(separator: " ").map { Array($0.utf8) } }
    private static func words(_ q: String) -> [[UInt8]] {
        let l = fold(q).split(separator: " ").map(String.init), k = l.filter { !fill.contains($0) }
        return (k.isEmpty ? l : k).map { Array($0.utf8) }
    }

    private static let endings = ["en", "er", "em", "es", "n", "e", "s"].map { Array($0.utf8) }
    /// „messen“ findet „Messgerät“: Endung weg, mindestens vier Buchstaben bleiben
    private static func stem(_ w: [UInt8]) -> [UInt8] {
        guard let e = endings.first(where: { w.count - $0.count >= 4 && ends(w, $0) }) else { return w }
        return Array(w.dropLast(e.count))
    }
    private static func ends(_ a: [UInt8], _ b: [UInt8]) -> Bool { a.count >= b.count && Array(a.suffix(b.count)) == b }
    /// Steht `w` weiter hinten im Wort, zum Beispiel „plan“ in „trainingsplan“?
    private static func inside(_ t: [UInt8], _ w: [UInt8]) -> Bool {
        guard w.count > 2, t.count >= w.count + 3 else { return false }
        return (0...(t.count - w.count)).first { Array(t[$0..<($0 + w.count)]) == w }.map { $0 > 2 } ?? false
    }

    /// Tippfehler: fehlende, doppelte, falsche oder vertauschte Buchstaben
    private static func typos(_ a: [UInt8], _ b: [UInt8]) -> Int {
        if abs(a.count - b.count) > 2 || a.isEmpty { return 9 }
        var p2: [Int] = [], p = Array(0...b.count)
        for i in 1...a.count {
            var c = [Int](repeating: 0, count: b.count + 1); c[0] = i
            for j in stride(from: 1, through: b.count, by: 1) {
                c[j] = min(p[j] + 1, c[j - 1] + 1, p[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { c[j] = min(c[j], p2[j - 2] + 1) }
            }
            p2 = p; p = c
        }
        return p[b.count]
    }

    private static let none = 99
    /// Wie gut ein Wort passt: 0 = genau der Titel, größer = schlechter, 99 = gar nicht
    private static func exact(_ w: [UInt8], _ title: [[UInt8]], _ more: [[UInt8]]) -> Int {
        let s = stem(w)
        func near(_ t: [UInt8]) -> Bool { t.starts(with: s) || inside(t, w) }
        if title.contains(w) { return 0 }
        if title.contains(where: { $0.starts(with: w) }) { return 1 }
        if title.contains(where: near) { return 2 }
        if more.contains(w) { return 3 }
        if more.contains(where: { $0.starts(with: w) }) { return 4 }
        return more.contains(where: near) ? 5 : none
    }

    private static func loose(_ w: [UInt8], _ title: [[UInt8]], _ more: [[UInt8]]) -> Int {
        let e = exact(w, title, more); if e < none { return e }
        let n = w.count, most = n >= 8 ? 2 : n >= 4 ? 1 : 0
        func near(_ t: [UInt8]) -> Bool { most > 0 && t.count >= 4 && (typos(w, t) <= most || (n >= 5 && t.count > n && typos(w, Array(t.prefix(n))) <= most)) }
        func part(_ t: [UInt8]) -> Bool { t.count >= 4 && n > t.count && (w.starts(with: t) || ends(w, t)) }
        return title.contains(where: near) ? 8 : more.contains(where: near) ? 9 : title.contains(where: part) ? 10 : more.contains(where: part) ? 11 : none
    }

    private struct Hit { let i: Int, sum: Int, hits: Int }

    /// `list`: Titel und Suchwörter. Liefert die Stellen der Treffer, die besten zuerst.
    /// Erst müssen alle Wörter passen. Sonst dürfen sie Tippfehler haben, und zuletzt zählt, wo die meisten Wörter passen.
    static func find(_ q: String, in list: [(title: String, words: String)]) -> [Int] {
        let w = words(q); guard !w.isEmpty else { return [] }
        let l = list.map { (title: parts($0.title), more: parts($0.words)) }
        func rank(_ f: ([UInt8], [[UInt8]], [[UInt8]]) -> Int) -> [Hit] {
            l.indices.map { i in let s = w.map { f($0, l[i].title, l[i].more) }.filter { $0 < none }; return Hit(i: i, sum: s.reduce(0, +), hits: s.count) }
        }
        func sort(_ h: [Hit]) -> [Int] { h.sorted { ($0.sum, $0.i) < ($1.sum, $1.i) }.map(\.i) }
        // „vo2 max“ und „fitness studio“ finden auch „vo2max“ und „fitnessstudio“
        let whole = Array(fold(q).replacingOccurrences(of: " ", with: "").utf8)
        let joined: [Hit] = w.count < 2 ? [] : l.indices.compactMap { i in
            if l[i].title.contains(where: { $0.starts(with: whole) }) { return Hit(i: i, sum: 1, hits: 0) }
            return l[i].more.contains(where: { $0.starts(with: whole) }) ? Hit(i: i, sum: 4, hits: 0) : nil
        }
        // „Training“ steht vor „GPS-Training“
        let all = joined + rank(exact).filter { h in h.hits == w.count && !joined.contains { $0.i == h.i } }.map { h -> Hit in
            l[h.i].title == parts(q) ? Hit(i: h.i, sum: -2, hits: h.hits) : l[h.i].title == w ? Hit(i: h.i, sum: -1, hits: h.hits) : h
        }
        if !all.isEmpty { return sort(all) }
        let r = rank(loose), best = r.map(\.hits).max() ?? 0
        return best == 0 ? [] : sort(r.filter { $0.hits == best })
    }
}
