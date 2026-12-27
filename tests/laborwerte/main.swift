import Foundation
#if canImport(Vision)
import AppKit
import Vision
#endif

// Prüft LabParser und GlucoseFile ohne App (Linux oder Mac). Dieselben Fälle wie auf Android (LabParserTest.kt).
// swiftc ZeusHUD/Fitness/LabParser.swift ZeusHUD/Fitness/GlucoseFile.swift tests/laborwerte/main.swift -o pruefen && ./pruefen tests/laborwerte
// Auf dem Mac liest Vision die Bilder selbst, das ist dieselbe Texterkennung wie auf dem iPhone. Die Befunde sind erfunden.

setvbuf(stdout, nil, _IONBF, 0)
var failed = 0
func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("FEHLER", what) } }

func n(_ d: Double?) -> String { d.map { $0 == $0.rounded() ? String(Int($0)) : String($0) } ?? "" }
func key(_ v: LabValue) -> String { [v.id, n(v.value), v.sign, v.unit, n(v.lo), n(v.hi)].joined(separator: "|") }
let place: [LabValue.Place: String] = [.low: "LOW", .inside: "IN", .high: "HIGH", .marked: "MARKED", .unknown: "UNKNOWN"]

let lines: [(String, String?)] = [
    ("Kalium 3,1 - 3,5-5,1 mmol/l", "k|3.1||mmol/l|3.5|5.1|-|LOW"),
    ("Kalium 3,1 - mmol/l 3,5-5,1", "k|3.1||mmol/l|3.5|5.1|-|LOW"),
    ("CRP <0,5 mg/l <5,0", "crp|0.5|<|mg/l||5||IN"),
    ("CRP 3,0 mg/l (<5)", "crp|3||mg/l||5||IN"),
    ("Thrombozyten 256.000 /µl 150.000 - 370.000", "thrombo|256000||/µl|150000|370000||IN"),
    ("Leukozyten 11.200 + /µl 3.900 - 10.200", "leuko|11200||/µl|3900|10200|+|HIGH"),
    ("Leukozyten 5.8 10^3/µl 3.9 - 10.2", "leuko|5.8||/nl|3.9|10.2||IN"),
    ("Leukozyten 5,8 G/l 3,9 - 10,2", "leuko|5.8||/nl|3.9|10.2||IN"),
    ("Albumin 45 g/l 35 - 52", "albumin|45||g/l|35|52||IN"),
    ("Kreatlnin 0,9 mg/dI bis 1,2", "krea|0.9||mg/dl||1.2||IN|?"),
    ("Hämoglobin 13,1 g/dl m: 13,5-17,5 w: 12,0-16,0", "hb|13.1||g/dl||||UNKNOWN|?"),
    ("* Glucose 112 mg/dl 70 - 99", "glukose|112||mg/dl|70|99||HIGH"),
    ("Glucose im Urin 15 mg/dl 0 - 20", "x:glucose im urin|15||mg/dl|0|20||IN|?"),
    ("LDL/HDL-Quotient 3,2 < 3,5", nil),
    ("Harnsäure H 7,9 mg/dl 3,4 - 7,0", "harnsaeure|7.9||mg/dl|3.4|7|+|HIGH"),
    ("Kupfer im Serum 98 µg/dl 70 - 140", "x:kupfer im serum|98||µg/dl|70|140||IN|?"),
    ("Kalium 43 mmol/l 3,5 - 5,1", "k|43||mmol/l|3.5|5.1||HIGH|?"),
    ("Glukose 5,4 mmol/l 3,9 - 5,5 5,9", "glukose|5.4||mmol/l|3.9|5.5||IN|?"),
    ("GFR (CKD-EPI 2009) 78 ml/min/1,73 m² > 60", "egfr|78||ml/min|60|||IN"),
    ("Tel. 0221 123456", nil),
    ("Seite 1 von 2", nil),
    ("Kaliumreiche Kost", nil),
    // So hat die Texterkennung von Apple Einheiten verlesen
    ("Glucose 5,9 + mmolll 3,9 - 5,5", "glukose|5.9||mmol/l|3.9|5.5|+|HIGH"),
    ("Lipoprotein (a) <7 nmolll <75", "lpa|7|<|nmol/l||75||IN"),
    ("Lipoprotein (a) 12 nrnoi <75", "lpa|12||||75||IN|?"),
    ("Thrombocyten 143 Tsd./pl 150 - 400", "thrombo|143||/nl|150|400||LOW"),
    ("LDH 211 UII bis 250", "ldh|211||U/l||250||IN"),
    ("Ferritin 18 Hg/l 30 - 400", "ferritin|18||µg/l|30|400||LOW"),
    ("Non-HDL-Cholesterin 163 mg/dll <130", "nonhdl|163||mg/dl||130||HIGH"),
    ("INR 1,02 0,85 - 1,15", "inr|1.02|||0.85|1.15||IN"),
    ("TSH 0,O5 mU/l 0,27 - 4,20", "tsh|0.05||mU/l|0.27|4.2||LOW"),
]
for (l, want) in lines {
    let got = LabParser.row(l).map { key($0.value) + "|\($0.value.mark)|\(place[$0.value.place]!)" + ($0.unsure ? "|?" : "") }
    check(got == want, "Zeile \(l)\n   soll \(want ?? "-")\n   ist  \(got ?? "-")")
}
print("Zeilen geprüft:", lines.count)

// Fehlt das Ergebnis und nur der Vorwert ist lesbar, darf er nicht unmarkiert als neuer Wert erscheinen
func words(_ l: [String]) -> [OcrWord] { l.enumerated().map { OcrWord(text: $1, cx: 200, cy: Double($0) * 30, w: 400, h: 12) } }
let table = ["CRP mg/l <5,0 0,6", "Kalium 4,3 mmol/l 3,5 - 5,1 4,1", "Natrium mmol/l 136 - 145 140"]
check(LabParser.parse(words(["Untersuchung Ergebnis Einheit Referenzbereich Vorwert"] + table)).values.map(\.unsure) == [true, true, true], "Vorwert-Spalte")
check(LabParser.parse(words(["Untersuchung Einheit Referenzbereich Ergebnis", table[0], table[2]])).values.map(\.unsure) == [false, false], "ohne Vorwert-Spalte")

var cal = Calendar(identifier: .gregorian)
cal.timeZone = .current
func day(_ y: Int, _ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d))! }
let today = day(2026, 12, 26)
check(LabParser.date(["geb. 01.02.1960", "Befund vom 16.12.2026", "Abnahme 14.12.26"], today: today) == day(2026, 12, 14), "Datum Abnahme")
check(LabParser.date(["Erika 01.02.1960"], today: today) == nil, "Datum Geburtstag")
check(LabParser.date(["Köln, 03.11.2026"], today: today) == day(2026, 11, 3), "Datum ohne Beschriftung")

let berlin = TimeZone(identifier: "Europe/Berlin")!
func at(_ h: Int, _ m: Int) -> Date {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = berlin
    return c.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: h, minute: m))!
}
let libre = GlucoseFile.parse("Glukose-Werte,Erstellt am,26-12-2026 10:00 UTC,Erstellt von,Erika\r\nGerät,Seriennummer,Gerätezeitstempel,Aufzeichnungstyp,Glukosewert-Verlauf mg/dL,Glukose-Scan mg/dL,Nicht numerisches schnellwirkendes Insulin\r\nFreeStyle LibreLink,abc,13-12-2026 08:15,0,104,,\r\nFreeStyle LibreLink,abc,13-12-2026 08:20,1,,111,\r\nFreeStyle LibreLink,abc,13-12-2026 08:25,6,,,\r\n", zone: berlin)
check(libre?.values.map(\.mg) == [104, 111] && libre?.values.first?.t == at(8, 15), "LibreView deutsch")
let mm = GlucoseFile.parse("x\nDevice,Serial Number,Device Timestamp,Record Type,Historic Glucose mmol/L,Scan Glucose mmol/L\nL,a,12-13-2026 08:15 PM,0,\"5,8\",\n", zone: berlin)
check(abs((mm?.values.first?.mg ?? 0) - 104.5) < 0.1 && mm?.values.first?.t == at(20, 15), "LibreView englisch")
let dex = GlucoseFile.parse("Index,Timestamp (YYYY-MM-DDThh:mm:ss),Event Type,Event Subtype,Patient Info,Device Info,Source Device ID,Glucose Value (mg/dL),Insulin Value (u),Glucose Rate of Change (mg/dL/min)\n1,,FirstName,,Erika,,,,,\n2,,Alert,High,,,G7,250,,\n3,2026-12-13T08:15:00,EGV,,,,G7,98,,\n4,2026-12-13T08:20:00,EGV,,,,G7,Low,,\n", zone: berlin)
check(dex?.values.map(\.mg) == [98] && dex?.skipped == 1, "Dexcom Clarity")
check(GlucoseFile.parse("Datum;Uhrzeit;Blutzucker (mg/dl)\n13.12.2026;08:15;101\n", zone: berlin)?.values.first == Glucose(t: at(8, 15), mg: 101, src: .file), "eigene Tabelle")
check(GlucoseFile.parse("a;b\n1;2\n") == nil, "fremde Tabelle")

/// Vergleicht die gelesenen Werte aller Befunde mit den Vorgaben
func reports(_ title: String, _ words: (String) -> [OcrWord]?) {
    var ok = 0, all = 0, silent = 0
    for f in ["1a", "1b", "1c", "1d", "1e", "1f", "2a", "2b", "2c", "2d"] {
        let base = CommandLine.arguments[1] + "/" + f
        guard let w = words(base), let j = FileManager.default.contents(atPath: base + ".json"), let want = try? JSONDecoder().decode([String].self, from: j) else { check(false, "\(title) \(f) nicht lesbar"); continue }
        let p = LabParser.parse(w, today: today), got = Set(p.values.map { key($0.value) })
        let miss = want.filter { !got.contains($0) }, extra = p.values.filter { !want.contains(key($0.value)) }
        ok += want.count - miss.count; all += want.count; silent += extra.filter { !$0.unsure }.count
        print("\(title) \(f): \(want.count - miss.count)/\(want.count), unsicher \(p.values.filter(\.unsure).count), Datum \(p.date == day(2026, 12, 14) ? "richtig" : "falsch")")
        miss.forEach { print("   fehlt", $0) }
        extra.forEach { print("   statt", key($0.value), $0.unsure ? "(markiert)" : "(NICHT MARKIERT)") }
    }
    print("\(title) GESAMT \(ok)/\(all), falsch und nicht markiert: \(silent)")
    check(silent == 0, "\(title): falsche Werte ohne Markierung")
    check(ok * 100 >= all * 80, "\(title): zu wenig richtig gelesen")
}

reports("Tesseract") { base in
    (try? String(contentsOfFile: base + ".tsv", encoding: .utf8))?.components(separatedBy: "\n").dropFirst().compactMap { l in
        let c = l.components(separatedBy: "\t")
        guard c.count == 12, c[0] == "5", !c[11].trimmingCharacters(in: .whitespaces).isEmpty, let x = Double(c[6]), let y = Double(c[7]), let w = Double(c[8]), let h = Double(c[9]) else { return nil }
        return OcrWord(text: c[11], cx: x + w / 2, cy: y + h / 2, w: w, h: h)
    }
}
#if canImport(Vision)
for tiles in [false, true] { reports(tiles ? "Vision mit Ausschnitten" : "Vision") { base in
    guard let img = NSImage(contentsOfFile: base + ".jpg"), let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    let w = LabVision.words(cg, tiles: tiles)
    if ProcessInfo.processInfo.environment["ZEILEN"] != nil, let w { LabParser.rows(w).forEach { print("      >", $0) } }
    return w
} }
#endif
print(failed == 0 ? "ALLES IN ORDNUNG" : "\(failed) FEHLER")
exit(failed == 0 ? 0 : 1)
