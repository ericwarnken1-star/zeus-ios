// Prüft die Umzugsdatei auf einem Mac: swiftc ZeusHUD/Cloud/TransferFile.swift tests/umzug/main.swift -o umzug && ./umzug tests/umzug
// Die Beispieldateien hat tests/umzug/beispiele.py mit einer anderen Verschlüsselungs-Bibliothek gebaut, so fällt jede Abweichung vom Aufbau auf.
import Foundation

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
var bad = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok    " : "FALSCH", name); if !ok { bad += 1 } }
func file(_ n: String) -> Data { try! Data(contentsOf: dir.appendingPathComponent(n)) }
func read(_ d: Data, _ pw: String) throws -> TransferFile.Content { try TransferFile.unpack(TransferFile.unseal(d, password: pw)) }
func problem(_ d: Data, _ pw: String) -> String { do { _ = try read(d, pw); return "ging auf" } catch { return error.localizedDescription } }

let pw = "Grüße vom Handy 7", ios = file("iphone.digifit")
do {
    let c = try read(ios, pw)
    check("Datei aus Python: Texte", c.files["mood.json"] == "[\"Übung\"]" && c.files["meds.json"] == "[1,2]")
    check("Datei aus Python: böse Namen fallen weg", c.files.count == 2)
    check("Datei aus Python: Einstellungen mit Datum", c.prefs["zeus.age"] as? Int == 60 && (c.prefs["xp.tag"] as? Date)?.timeIntervalSince1970 == 1_790_000_000)
    check("Datei aus Python: Zeitpunkt", c.created.timeIntervalSince1970 == 1_798_329_600)
    check("Zusammenfassung", c.summary == ["2 Medikamente", "1 Stimmungs-Eintrag"])
    check("Umlaute zerlegt und Leerzeichen am Rand", (try? read(ios, "  " + pw.decomposedStringWithCanonicalMapping + "\n")) != nil)

    let own = try TransferFile.seal(TransferFile.pack(c, app: "1.0"), password: pw), back = try read(own, pw)
    check("Hin und zurück", back.files == c.files && NSDictionary(dictionary: back.prefs).isEqual(to: c.prefs) && back.created == c.created)
    check("Jede Datei hat ein neues Salz", try TransferFile.seal(Data("x".utf8), password: pw).subdata(in: 12..<40) != own.subdata(in: 12..<40))
} catch { check("Lesen: \(error.localizedDescription)", false) }
let wrong = "Das Passwort stimmt nicht, oder die Datei ist beschädigt."
check("Falsches Passwort", problem(ios, "Grüße vom Handy 8") == wrong)
var d = ios; d[d.count - 30] ^= 1; check("Inhalt verändert", problem(d, pw) == wrong)
d = ios; d[20] ^= 1; check("Kopf verändert", problem(d, pw) == wrong)
d = ios; d[8] = 0xff; check("Unsinnige Rundenzahl", problem(d, pw) == "Die Datei ist beschädigt.")
d = ios; d[7] = 2; check("Neuere Fassung", problem(d, pw).contains("neueren DigiFit-Version"))
check("Abgeschnitten", problem(ios.prefix(ios.count / 2), pw) == wrong && problem(ios.prefix(30), pw).contains("keine Umzugsdatei"))
check("Andere Datei", !TransferFile.looksRight(Data("%PDF-1.7 und noch viel mehr Text, damit die Länge reicht, wirklich viel mehr".utf8)))
check("Datei vom Android-Handy", problem(file("android.digifit"), pw).contains("Android-Handy"))
check("Namen", TransferFile.validName("bp-diary.json") && !TransferFile.validName("../a.json") && !TransferFile.validName("a.json\n") && !TransferFile.validName("a.txt"))
print(bad == 0 ? "Umzugsdatei: alles richtig" : "\(bad) Fehler")
exit(bad == 0 ? 0 : 1)
