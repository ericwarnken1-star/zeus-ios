import Foundation

// Prüft „Jetzt geöffnet“ und den Vorrat der Medikamente ohne iPhone, mit denselben Fällen wie auf Android (GesundheitTest) und im Web: tests/gesundheit/pruefen.sh
struct Zeit: Decodable { let text: String, jetzt: String, offen: Bool?, anzeige: String? }
struct Vorrat: Decodable { let stueck: Double, je: Double, amTag: Int, heuteOffen: Int, heute: String, tage: Int, anzeige: String, knapp: Bool }
struct Faelle: Decodable { let zeiten: [Zeit], vorrat: [Vorrat] }
let f = try JSONDecoder().decode(Faelle.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
let day = DateFormatter()
day.locale = Locale(identifier: "en_US_POSIX")
func date(_ s: String, _ format: String) -> Date { day.dateFormat = format; return day.date(from: s)! }
var bad = 0
func check(_ name: String, _ got: String, _ want: String) { if got != want { bad += 1; print("FALSCH \(name): \(got), erwartet \(want)") } }
for z in f.zeiten {
    let s = OpenHours.status(z.text, now: date(z.jetzt, "yyyy-MM-dd'T'HH:mm"))
    check("„\(z.text)“ am \(z.jetzt)", s?.text ?? "ohne", z.anzeige ?? "ohne")
    if let s { check("„\(z.text)“ am \(z.jetzt) offen", "\(s.open)", "\(z.offen ?? false)") }
}
for v in f.vorrat {
    let s = MedStock.info(stock: v.stueck, per: v.je, times: v.amTag, open: v.heuteOffen, today: date(v.heute, "yyyy-MM-dd"))
    check("\(v.stueck) Stück am \(v.heute)", "\(s.days) \(s.text) \(s.low)", "\(v.tage) \(v.anzeige) \(v.knapp)")
}
// Antwort des Coachs, gleiche Zeilen wie in GesundheitTest.coachZeilen auf Android
let coach = "## Dein **Schlaf**\n\nDu hast **7 h** geschlafen, gut.\n- Früher ins **Bett**\n  - ohne Handy\n1. Trinken\n---\n2) *Ruhe* und 3 * 4 = 12\n-5 Grad"
let want = ["true||0|Dein Schlaf", "false||0|Du hast **7 h** geschlafen, gut.", "false|•|0|Früher ins **Bett**", "false|•|1|ohne Handy", "false|1.|0|Trinken", "false|2.|0|*Ruhe* und 3 * 4 = 12", "false||0|-5 Grad"]
check("Coach", CoachLine.read(coach).map { "\($0.head)|\($0.mark)|\($0.level)|\($0.text)" }.joined(separator: "\n"), want.joined(separator: "\n"))
print(bad == 0 ? "Alle \(f.zeiten.count + f.vorrat.count) Fälle zu Öffnungszeiten und Vorrat stimmen, der Coach auch" : "\(bad) Fälle falsch")
exit(bad == 0 ? 0 : 1)
