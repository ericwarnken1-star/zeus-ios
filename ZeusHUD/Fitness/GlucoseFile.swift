import Foundation

// Blutzucker aus Sensor-Dateien. Reines Foundation, damit es sich auch ohne iPhone prüfen lässt (tests/laborwerte).

/// Gespeichert wird immer mg/dl
struct Glucose: Codable, Hashable {
    enum Source: Int, Codable { case hand, file, health }
    /// 1 mmol/l in mg/dl
    static let mmolFactor = 18.0156
    var t: Date
    var mg: Double
    var src = Source.hand
    var minute: Int { Int((t.timeIntervalSince1970 / 60).rounded(.down)) }
}

/// Sensor-Dateien
enum GlucoseFile {
    struct Result { let values: [Glucose], skipped: Int }

    private static let timeCol = Rx("zeitstempel|timestamp|datum|^date|zeit|^time"), noTime = Rx("dauer|duration")
    private static let valueCol = Rx("glu[ck]ose|blutzucker|^bz"), noValue = Rx("rate|änderung|change|ketone")
    private static let short = Rx(#"^(\d{1,2})[-./](\d{1,2})[-./](\d{4}|\d{2})[ T,]+(\d{1,2}):(\d{2})(?::\d{2})?\s*([AaPp][Mm])?"#)
    private static let iso = Rx(#"^(\d{4})[-./](\d{1,2})[-./](\d{1,2})[ T,]+(\d{1,2}):(\d{2})"#)

    static func text(_ d: Data) -> String? {
        if d.starts(with: [0xFF, 0xFE]) { return String(data: d, encoding: .utf16) }
        return String(data: d, encoding: .utf8) ?? String(data: d, encoding: .windowsCP1252)
    }

    /// nil = keine Tabelle mit Zeit und Glukose gefunden
    static func parse(_ text: String, zone: TimeZone = .current) -> Result? {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let lines = text.replacingOccurrences(of: "\u{FEFF}", with: "").components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        // Die Spaltennamen stehen in den ersten Zeilen (LibreView: zweite Zeile)
        for h in 0..<min(12, lines.count) { for sep in [",", ";", "\t"] as [Character] {
            let head = split(lines[h], sep).map { $0.lowercased().trimmingCharacters(in: .whitespaces) }
            guard let time = head.firstIndex(where: { timeCol.has($0) && !noTime.has($0) }) else { continue }
            let cols = head.indices.filter { $0 != time && valueCol.has(head[$0]) && !noValue.has(head[$0]) }
            if cols.isEmpty { continue }
            let clock = head.firstIndex { ["uhrzeit", "time", "zeit"].contains($0) }.flatMap { $0 > time ? $0 : nil }
            let event = head.firstIndex { $0.hasPrefix("ereignistyp") || $0.hasPrefix("event type") }
            let unitCol = head.firstIndex { $0 == "einheit" || $0 == "unit" }
            let body = lines[(h + 1)...].map { split($0, sep) }
            func cell(_ r: [String], _ i: Int?) -> String { i.flatMap { $0 < r.count ? r[$0].trimmingCharacters(in: .whitespaces) : nil } ?? "" }
            func stamp(_ r: [String]) -> String { cell(r, time) + (clock == nil ? "" : " " + cell(r, clock)) }
            var monthFirst = false
            for r in body {
                guard let m = short.first(stamp(r)), let a = Int(m.text[1]), let b = Int(m.text[2]) else { continue }
                if a > 12 { break }
                if b > 12 { monthFirst = true; break }
            }
            var out: [Glucose] = [], skipped = 0
            for r in body {
                // Dexcom schreibt auch Alarm-Einstellungen in dieselbe Spalte
                if event != nil, cell(r, event).uppercased() != "EGV" { continue }
                guard let i = cols.first(where: { !cell(r, $0).isEmpty }) else { continue }
                let v = Double(cell(r, i).replacingOccurrences(of: ",", with: "."))
                let isMmol = head[i].contains("mmol") || cell(r, unitCol).lowercased().contains("mmol") || ((v ?? 99) < 25 && !head[i].contains("mg"))
                guard let v, let t = date(stamp(r), monthFirst, cal) else { skipped += 1; continue }
                let mg = isMmol ? v * Glucose.mmolFactor : v
                guard (10...1000).contains(mg) else { skipped += 1; continue }
                out.append(Glucose(t: t, mg: mg, src: .file))
            }
            if !out.isEmpty { return Result(values: out.sorted { $0.t < $1.t }, skipped: skipped) }
        } }
        return nil
    }

    private static func date(_ s: String, _ monthFirst: Bool, _ cal: Calendar) -> Date? {
        let y: Int, mo: Int, d: Int, h: Int, mi: Int
        if let m = iso.first(s) {
            let n = m.text.dropFirst().compactMap { Int($0) }
            guard n.count == 5 else { return nil }
            (y, mo, d, h, mi) = (n[0], n[1], n[2], n[3], n[4])
        } else if let m = short.first(s) {
            let n = m.text[1...5].compactMap { Int($0) }
            guard n.count == 5 else { return nil }
            let half = m.text[6].lowercased()
            y = n[2] < 100 ? 2000 + n[2] : n[2]; mo = monthFirst ? n[0] : n[1]; d = monthFirst ? n[1] : n[0]
            h = half == "pm" ? n[3] % 12 + 12 : half == "am" ? n[3] % 12 : n[3]; mi = n[4]
        } else { return nil }
        guard (1...12).contains(mo), (1...31).contains(d), (0...23).contains(h), (0...59).contains(mi) else { return nil }
        guard let r = cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi)), cal.component(.day, from: r) == d else { return nil }
        return r
    }

    /// Eine CSV-Zeile mit Anführungszeichen
    private static func split(_ l: String, _ sep: Character) -> [String] {
        var out: [String] = [], b = "", quoted = false
        let c = Array(l)
        var i = 0
        while i < c.count {
            if c[i] == "\"", quoted, i + 1 < c.count, c[i + 1] == "\"" { b.append("\""); i += 1 }
            else if c[i] == "\"" { quoted.toggle() }
            else if c[i] == sep, !quoted { out.append(b); b = "" }
            else { b.append(c[i]) }
            i += 1
        }
        return out + [b]
    }
}
