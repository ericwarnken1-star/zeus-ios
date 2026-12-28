import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Rezept aus einer Internetseite übernehmen. Viele Rezeptseiten legen Name, Zutaten und Schritte für Suchmaschinen
// maschinenlesbar ab (schema.org „Recipe“ als JSON-LD), nur das wird gelesen. Das iPhone ruft die Seite selbst auf, ohne DigiFit-Server.
// Die Regeln müssen auf Android (fitness/RecipeLink.kt), im Web (js/rezeptlink.js) und hier gleich bleiben, Testfälle: tests/rezeptlink/testfaelle.json

/// Ein gelesenes Rezept. people 0 = steht nicht da, Nährwerte je Portion, nil = steht nicht da
struct LinkedRecipe: Equatable {
    var title = ""
    var people = 0
    var minutes = 0
    var ingredients: [String] = []
    var steps = ""
    var kcal = 0.0
    var protein: Double?, carbs: Double?, fat: Double?
    var more = Nutrients()
}

enum RecipeLink {
    struct Problem: Error { let text: String }

    // MARK: Adresse

    /// Erste Adresse im Text, auch aus „Schau mal: https://…“. Immer https, leer = keine
    static func url(_ text: String) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var u = first(#"https?://[^\s<>"“”]+"#, t) ?? ""
        if u.isEmpty, first(#"^(?:[a-z0-9äöüß-]+\.)+[a-z]{2,}(?:/\S*)?$"#, t) != nil { u = "https://" + t }
        u = replace(#"^https?:"#, u, "https:")
        u = replace(#"[.,;:!?)\]]+$"#, u, "")
        let ok = u.utf16.count <= 2000 && first(#"^https://(?:[a-z0-9äöüß-]+\.)+[a-z]{2,}(?:[/?#]|$)"#, u) != nil
        return ok ? u : ""
    }

    /// „chefkoch.de“
    static func site(_ url: String) -> String { (groups(#"^https?://(?:www\.)?([^/?#:]+)"#, url)?[1] ?? "").lowercased() }

    // MARK: Text

    private static let entities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "auml": "ä", "ouml": "ö", "uuml": "ü", "Auml": "Ä", "Ouml": "Ö", "Uuml": "Ü",
        "szlig": "ß", "eacute": "é", "egrave": "è", "frac12": "½", "frac14": "¼", "frac34": "¾", "deg": "°", "ndash": "–", "mdash": "–", "bull": "•",
        "hellip": "…", "rsquo": "’", "lsquo": "‘", "bdquo": "„", "ldquo": "“", "rdquo": "”",
    ]

    private static func decode(_ s: String) -> String {
        guard s.contains("&") else { return s }
        let text = s as NSString
        var out = "", at = 0
        for m in regex(#"&(?:#x([0-9a-f]{1,6})|#(\d{1,7})|([a-z0-9]+));"#).matches(in: s, range: NSRange(location: 0, length: text.length)) {
            out += text.substring(with: NSRange(location: at, length: m.range.location - at))
            at = m.range.location + m.range.length
            if m.range(at: 3).location != NSNotFound {
                out += entities[text.substring(with: m.range(at: 3))] ?? text.substring(with: m.range)
            } else {
                let hex = m.range(at: 1).location != NSNotFound
                let code = UInt32(text.substring(with: m.range(at: hex ? 1 : 2)), radix: hex ? 16 : 10) ?? 32
                if code >= 32, code != 160, let c = Unicode.Scalar(code) { out.unicodeScalars.append(c) } else { out += " " }
            }
        }
        return out + text.substring(from: at)
    }

    /// Text ohne HTML; manche Seiten verschlüsseln Zeichen doppelt
    static func plain(_ v: Any?) -> String {
        var s = decode(string(v))
        s = replace(#"<(?:br|/p|/li|/div)\b[^>]*>"#, s, "\n")
        s = decode(replace(#"</?[a-z][^>]*>"#, s, ""))
        s = replace("[ \\t\\u00a0\\r]+", s, " ")
        s = replace(#" ?\n ?"#, s, "\n")
        s = replace(#"\n{3,}"#, s, "\n\n")
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private static func line(_ v: Any?) -> String { replace(#"\s+"#, plain(v), " ").trimmingCharacters(in: .whitespaces) }

    private static func string(_ v: Any?) -> String {
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return ""
    }
    /// JSON null wie „nicht da“
    private static func some(_ v: Any?) -> Any? { v is NSNull ? nil : v }
    private static func list(_ v: Any?) -> [Any] { (v as? [Any]) ?? some(v).map { [$0] } ?? [] }

    // MARK: Zahlen

    /// „PT1H30M“ → 90
    static func minutes(_ v: Any?) -> Int {
        let t = string(v).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let g = groups(#"^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:[\d.]+S)?)?$"#, t) else { return 0 }
        func n(_ i: Int) -> Double { Double(g[i]) ?? 0 }
        return Int(min(6000, n(1) * 1440 + n(2) * 60 + n(3)))
    }

    /// Erste Zahl: „ca. 1.250 kcal“ → 1250, „12,5 g“ → 12.5
    static func number(_ v: Any?) -> Double? {
        guard let m = first(#"[0-9]+(?:[.,][0-9]+)*"#, string(v)) else { return nil }
        if !m.hasPrefix("0"), first(#"^[0-9]{1,3}(?:[.,][0-9]{3})+$"#, m) != nil { return Double(replace("[.,]", m, "")) }
        // Nur bis zum zweiten Trennzeichen lesen: „1.5.2“ → 1.5
        return Double(first(#"^[0-9]+(?:\.[0-9]+)?"#, m.replacingOccurrences(of: ",", with: ".")) ?? "")
    }

    /// Personen oder Stücke, 0 = steht nicht da
    static func people(_ v: Any?) -> Int {
        for x in list(v) { if let n = number(x)?.rounded(), n >= 1, n <= 50 { return Int(n) } }
        return 0
    }

    /// Gramm aus „12 g“, „300 mg“ oder 12
    static func grams(_ v: Any?) -> Double? {
        guard let n = number(v), n <= 1_000_000 else { return nil }
        return first(#"\d\s*mg\b"#, string(v)) != nil ? n / 1000 : n
    }

    /// Nährwerte je Portion. Gelten sie für 100 g, passen sie nicht und bleiben weg.
    private static func addNutrition(_ v: Any?, to r: inout LinkedRecipe) {
        guard let n = v as? [String: Any], first(#"^\s*(?:pro\s*)?100\s*(?:g|ml|gramm)\b"#, string(n["servingSize"])) == nil else { return }
        let c = string(n["calories"]), joule = first("kj", c) != nil && first("kcal", c) == nil
        guard let raw = number(c) else { return }
        let kcal = (joule ? raw / 4.184 : raw).rounded()
        guard kcal >= 10, kcal <= 5000 else { return }
        func g(_ k: String) -> Double? { grams(n[k]).flatMap { $0 <= 500 ? $0 : nil } }
        r.kcal = kcal
        r.protein = g("proteinContent"); r.carbs = g("carbohydrateContent"); r.fat = g("fatContent")
        r.more = Nutrients(fiber: g("fiberContent"), sugar: g("sugarContent"), salt: g("sodiumContent").map { $0 * 2.5 })
    }

    // MARK: Rezept

    /// Zutat so, wie die App sie liest: „2 Zwiebel(n)“ → „2 Zwiebel“. Überschriften wie „Für den Teig:“ fallen weg.
    static func ingredient(_ v: Any?) -> String {
        var t = replace(#"\((?:n|en|e|er|r|s)\)|/(?:n|en|e|er)(?=\s|$)"#, line(v), "", ignoreCase: false)
        t = replace(#"^[-•*–\s]+"#, t, "").trimmingCharacters(in: .whitespaces)
        return t.hasSuffix(":") || !t.contains(where: \.isLetter) ? "" : String(t.prefix(200))
    }

    private static func lines(_ x: [String: Any]) -> [String] {
        let l = some(x["recipeIngredient"]) ?? some(x["ingredients"])
        let raw: [String] = (l as? String).map { plain($0).components(separatedBy: "\n") } ?? (l as? [Any] ?? []).compactMap { $0 as? String }
        return Array(raw.map { ingredient($0) }.filter { !$0.isEmpty }.prefix(40))
    }

    /// Schritte, auch aus Abschnitten
    private static func steps(_ v: Any?, _ depth: Int = 0) -> [String] {
        guard depth <= 4, let v = some(v) else { return [] }
        if let s = v as? String { return plain(s).components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
        if let l = v as? [Any] { return l.flatMap { steps($0, depth + 1) } }
        guard let o = v as? [String: Any] else { return [] }
        if let l = some(o["itemListElement"]) {
            let head = line(o["name"])
            return (head.isEmpty ? [] : [head]) + steps(l, depth + 1)
        }
        if let t = o["text"] as? String, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return steps(t, depth + 1) }
        return steps(o["name"] as? String, depth + 1)
    }

    /// Sucht das Rezept, auch in @graph und verschachtelt
    private static func find(_ x: Any?, _ depth: Int = 0) -> [String: Any]? {
        guard depth <= 6 else { return nil }
        if let l = x as? [Any] {
            for y in l { if let r = find(y, depth + 1) { return r } }
            return nil
        }
        guard let o = x as? [String: Any] else { return nil }
        let types = list(o["@type"]).compactMap { $0 as? String }
        if types.contains(where: { $0 == "Recipe" || $0.hasSuffix("/Recipe") || $0.hasSuffix(":Recipe") }), !lines(o).isEmpty { return o }
        for k in ["@graph", "mainEntity", "mainEntityOfPage", "itemListElement", "item", "hasPart"] { if let r = find(o[k], depth + 1) { return r } }
        return nil
    }

    /// Die Blöcke mit Daten für Suchmaschinen
    private static func blocks(_ html: String) -> [String] {
        let text = html as NSString
        return regex(#"<script\b[^>]*application/ld\+json[^>]*>([\s\S]*?)</script\s*>"#).matches(in: html, range: NSRange(location: 0, length: text.length)).prefix(30).map { text.substring(with: $0.range(at: 1)) }
    }

    /// Manche Seiten schreiben Zeilenumbrüche roh in den Text; das ist kein gültiges JSON
    private static func json(_ s: String) -> Any? {
        var t = replace(#"^\s*(?:<!--|/\*\s*<!\[CDATA\[\s*\*/|//\s*<!\[CDATA\[|<!\[CDATA\[)"#, s, "")
        t = replace(#"(?:-->|/\*\s*\]\]>\s*\*/|//\s*\]\]>|\]\]>)\s*;?\s*$"#, t, "")
        t = replace("[\\u0000-\\u001f]+", t, " ").trimmingCharacters(in: .whitespaces)
        if t.hasSuffix(";") { t.removeLast() }
        return try? JSONSerialization.jsonObject(with: Data(t.utf8))
    }

    /// Rezept aus dem Quelltext einer Seite oder nil
    static func read(_ html: String) -> LinkedRecipe? {
        for b in blocks(html) {
            guard let x = find(json(b)) else { continue }
            var r = LinkedRecipe()
            r.title = String(line(x["name"]).prefix(80)).trimmingCharacters(in: .whitespaces)
            if r.title.isEmpty { r.title = "Rezept" }
            r.people = people(x["recipeYield"])
            r.minutes = minutes(x["totalTime"])
            if r.minutes == 0 { r.minutes = minutes(x["prepTime"]) + minutes(x["cookTime"]) }
            r.ingredients = lines(x)
            r.steps = String(steps(x["recipeInstructions"]).joined(separator: "\n").prefix(6000))
            addNutrition(x["nutrition"], to: &r)
            return r
        }
        return nil
    }

    // MARK: Laden

    static func load(_ link: String) async throws -> LinkedRecipe? {
        guard let u = URL(string: link) else { throw Problem(text: "Das ist kein gültiger Link.") }
        var q = URLRequest(url: u, timeoutInterval: 15)
        q.setValue("DigiFit/1.0", forHTTPHeaderField: "User-Agent")
        q.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        // Ohne Cookies und ohne Zwischenspeicher
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, res) = try? await session.data(for: q) else { throw Problem(text: "Die Seite ist gerade nicht erreichbar. Ist Internet an?") }
        let code = (res as? HTTPURLResponse)?.statusCode ?? 0
        if code == 404 { throw Problem(text: "Diese Seite gibt es nicht.") }
        guard (200..<300).contains(code), data.count <= 8_000_000 else { throw Problem(text: "Die Seite lässt sich nicht automatisch lesen. Kopiere die Zutaten und füge sie unten ein.") }
        let latin = ["iso-8859-1", "latin1", "windows-1252"].contains((res.textEncodingName ?? "").lowercased())
        let html = String(data: data, encoding: latin ? .windowsCP1252 : .utf8) ?? String(decoding: data, as: UTF8.self)
        return await Task.detached { read(html) }.value
    }

    // MARK: Muster

    private static func regex(_ p: String, ignoreCase: Bool = true) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: ignoreCase ? .caseInsensitive : []) }
    private static func replace(_ p: String, _ s: String, _ with: String, ignoreCase: Bool = true) -> String {
        regex(p, ignoreCase: ignoreCase).stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: with)
    }
    private static func first(_ p: String, _ s: String) -> String? { groups(p, s)?[0] }
    private static func groups(_ p: String, _ s: String) -> [String]? {
        guard let m = regex(p).firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
    }
}
