import Foundation

// Strava: dieselben Testfälle wie auf Android (StravaTest.kt) und im Web (js/strava.js)
struct Answer: Decodable { let state: String; var activity: Int64?; var error: String? }
struct Case: Decodable {
    var stand: StravaState?, neu: StravaState?, start: Int64?, antwort: Answer?, hand: Bool?, sek: Double?, ok: Bool?, text: String?, id: Int64?, link: String?
}
struct Cases: Decodable { let jetzt: Int64, nimmt, dazu, antwort, vergessen, aufraeumen, selbst, text, zeile, link: [Case] }

var bad = 0, count = 0
func same<T: Equatable>(_ want: T, _ got: T, _ what: String) { count += 1; if want != got { bad += 1; print("FEHLER \(what): \(want) erwartet, \(got) bekommen") } }
let c = try! JSONDecoder().decode(Cases.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))

for x in c.nimmt { same(x.ok!, StravaRules.takes(manual: x.hand!, secs: x.sek!), "nimmt") }
for x in c.dazu { same(x.neu!, StravaRules.add(x.stand!, x.start!), "dazu") }
for x in c.antwort {
    let a = x.antwort!
    same(x.neu!, a.state == "bad" ? StravaRules.rejected(x.stand!, x.start!, a.error!) : StravaRules.arrived(x.stand!, x.start!, a.activity), "antwort")
}
for x in c.vergessen { same(x.neu!, StravaRules.forget(x.stand!, x.start!), "vergessen") }
for x in c.aufraeumen { same(x.neu!, StravaRules.tidy(x.stand!, now: c.jetzt), "aufraeumen") }
for x in c.selbst { same(x.ok!, StravaRules.canSend(x.stand!, x.start!, manual: x.hand!, secs: x.sek!, now: c.jetzt), "selbst") }
for x in c.text { same(x.text!, StravaRules.label(x.stand!), "text") }
for x in c.zeile { same(x.text, StravaRules.line(x.stand!, x.start!), "zeile") }
for x in c.link { same(x.link, StravaRules.link(x.id), "link") }
print(bad == 0 ? "Strava: \(count) Prüfungen in Ordnung" : "Strava: \(bad) von \(count) Prüfungen falsch")
exit(bad == 0 ? 0 : 1)
