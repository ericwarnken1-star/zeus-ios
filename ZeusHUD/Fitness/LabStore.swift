import PDFKit
import UIKit

// Laborbefunde: Foto oder PDF → Kontrolle → Verlauf. DigiFit lädt sie nie hoch (nicht in Sync, Sicherung oder Coach).
// Gegenstück auf Android: fitness/LabStore.kt

struct LabReport: Codable, Identifiable, Hashable {
    var id = UUID()
    /// Tag der Blutabnahme, 0 Uhr
    var date: Date
    var title = ""
    var values: [LabValue]
}

@MainActor
final class LabStore: ObservableObject {
    static let shared = LabStore()
    static let file = "labs.json"
    @Published private(set) var reports: [LabReport] = Screenshots.active ? LabStore.demo : Storage.load(LabStore.file, as: [LabReport].self) ?? []

    /// Beispielwerte nur für Bildschirmfotos im Simulator
    private static var demo: [LabReport] {
        let rows = ["Glukose 112 mg/dl 70 - 99", "HbA1c 6,1 % 4,0 - 5,6", "Leukozyten 5,8 /nl 3,9 - 10,2", "Erythrozyten 4,31 /pl 4,40 - 5,90", "Hämoglobin 14,2 g/dl 13,5 - 17,2",
                    "Hämatokrit 42,1 % 39,5 - 50,5", "Thrombozyten 256 /nl 150 - 370", "Cholesterin gesamt 231 mg/dl < 200", "HDL-Cholesterin 48 mg/dl > 40", "LDL-Cholesterin 152 mg/dl < 116",
                    "Triglyzeride 145 mg/dl < 150", "Kreatinin 0,94 mg/dl 0,70 - 1,20", "eGFR > 90 ml/min > 60", "TSH 2,14 mU/l 0,27 - 4,20", "Ferritin 38 µg/l 30 - 400", "Vitamin D 17,4 ng/ml 30 - 100"]
            .compactMap { LabParser.row($0)?.value }
        let today = Calendar.current.startOfDay(for: Date())
        return [(400, 1.09), (225, 1.04), (12, 1.0)].map { days, f in
            LabReport(date: Calendar.current.date(byAdding: .day, value: -days, to: today)!, title: "Hausarzt",
                      values: rows.map { v in var x = v; x.value = (v.value * f * 100).rounded() / 100; return x })
        }
    }

    private func set(_ l: [LabReport]) { reports = l.sorted { $0.date < $1.date }; Storage.save(reports, Self.file) }
    func save(_ r: LabReport) { set(reports.filter { $0.id != r.id } + [r]) }
    func delete(_ r: LabReport) { set(reports.filter { $0.id != r.id }) }

    struct Point: Identifiable { let date: Date, v: LabValue, id: Int }
    struct Series: Identifiable {
        let points: [Point]
        var last: Point { points[points.count - 1] }
        var id: String { last.v.series }
    }
    /// Alle Verläufe: je Wert und Einheit eine Reihe, in der Reihenfolge des Verzeichnisses
    var series: [Series] {
        var m: [String: [Point]] = [:], n = 0
        for r in reports { for v in r.values { m[v.series, default: []].append(Point(date: r.date, v: v, id: n)); n += 1 } }
        func key(_ s: Series) -> (Int, Int, String, String) {
            (LabCatalog.groups.firstIndex(of: LabCatalog.group(s.last.v.id)) ?? 99, LabCatalog.order(s.last.v.id), s.last.v.name, s.last.v.unit)
        }
        return m.values.map { Series(points: $0) }.sorted { key($0) < key($1) }
    }

    /// So viele Nachkommastellen wie nötig, deutsch
    nonisolated static func num(_ d: Double, grouping: Bool = true) -> String {
        let f = NumberFormatter()
        f.locale = german; f.numberStyle = .decimal; f.usesGroupingSeparator = grouping; f.maximumFractionDigits = 3
        return f.string(from: NSNumber(value: d)) ?? "\(d)"
    }
    nonisolated static func text(_ v: LabValue, grouping: Bool = true) -> String { (v.sign.isEmpty ? "" : v.sign + " ") + num(v.value, grouping: grouping) }
    nonisolated static func rangeText(_ v: LabValue) -> String {
        switch (v.lo, v.hi) {
        case let (lo?, hi?): return "\(num(lo))–\(num(hi))"
        case let (nil, hi?): return "bis \(num(hi))"
        case let (lo?, nil): return "ab \(num(lo))"
        default: return ""
        }
    }
    nonisolated static func placeText(_ v: LabValue) -> String {
        switch v.place {
        case .low: return "unter dem Bereich"
        case .high: return "über dem Bereich"
        case .marked: return "auf dem Befund markiert"
        case .inside: return "im Bereich"
        case .unknown: return ""
        }
    }

    /// Tabelle zum Weitergeben, z. B. für die Arztpraxis
    func csv() -> URL? {
        let f = DateFormatter()
        f.locale = german; f.dateFormat = "dd.MM.yyyy"
        // Beginnt ein Text mit einem Formelzeichen, würde eine Tabellen-App ihn ausführen
        func q(_ s: String) -> String {
            "\"" + (s.first.map { "=+-@".contains($0) } == true ? "'" : "") + s.replacingOccurrences(of: "\"", with: "\"\"").replacingOccurrences(of: "\n", with: " ") + "\""
        }
        var rows = ["Datum;Wert;Ergebnis;Einheit;Bereich laut Befund;Lage"]
        for r in reports { for v in r.values {
            rows.append([f.string(from: r.date), q(v.name), Self.text(v, grouping: false), q(v.unit), q(Self.rangeText(v)), Self.placeText(v)].joined(separator: ";"))
        } }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("DigiFit-Laborwerte.csv")
        guard let d = ("\u{FEFF}" + rows.joined(separator: "\r\n")).data(using: .utf8),
              (try? d.write(to: url, options: [.atomic, .completeFileProtection])) != nil else { return nil }
        return url
    }
}

/// Foto oder PDF → Text, ganz auf dem iPhone (Vision)
enum LabPhoto {
    static let maxPages = 10

    /// nil = die Texterkennung hat nicht geklappt
    static func read(_ image: UIImage) async -> LabPage? {
        await Task.detached(priority: .userInitiated) {
            guard let cg = upright(image, 3200)?.cgImage, let w = LabVision.words(cg) else { return nil }
            return LabParser.parse(w)
        }.value
    }

    /// Aufrecht gedreht, längste Seite höchstens `side` Pixel
    static func upright(_ image: UIImage, _ side: CGFloat) -> UIImage? {
        let w = image.size.width * image.scale, h = image.size.height * image.scale
        guard w >= 1, h >= 1 else { return nil }
        let f = min(1, side / max(w, h)), size = CGSize(width: max(1, (w * f).rounded(.down)), height: max(1, (h * f).rounded(.down)))
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1; fmt.opaque = true
        return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// Eine PDF-Seite als Bild. Die Seiten kommen einzeln, nie alle zugleich in den Speicher.
    static func page(_ doc: PDFDocument, _ i: Int) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let p = doc.page(at: i) else { return nil }
            let b = p.bounds(for: .mediaBox), turned = p.rotation % 180 != 0
            let s = turned ? CGSize(width: b.height, height: b.width) : b.size
            guard s.width > 0, s.height > 0 else { return nil }
            let f = 2400 / max(s.width, s.height)
            let t = p.thumbnail(of: CGSize(width: s.width * f, height: s.height * f), for: .mediaBox)
            return upright(t, 2400)
        }.value
    }
}
