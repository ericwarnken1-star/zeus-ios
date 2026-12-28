import Foundation
// Die Stress-Kachel erscheint nur, wenn es Stresswerte gibt. Kennungen wie im SDK des Herstellers: Stress 13, HRV 594.
let now = Date(timeIntervalSince1970: 1_800_000_000)
func h(_ days: Double) -> HistoryData { var x = HistoryData(); x.stress = [Sample(t: now.addingTimeInterval(-days * 86400), v: 30)]; return x }
func check(_ ok: Bool, _ what: String) { if !ok { print("FEHLER: \(what)"); exit(1) } }
check(!HistoryData().hasStress(live: nil, now: now), "leer")
check(HistoryData().hasStress(live: 31, now: now), "live")
check(h(6).hasStress(live: nil, now: now), "6 Tage alt")
check(!h(8).hasStress(live: nil, now: now), "8 Tage alt")
var i = [UInt8](repeating: 0, count: 60); i[38] = 20
check(!FC.feature(13, info: i) && !FC.feature(594, info: i), "ohne Kennung")
i[8] = 0x20; i[49] = 4
check(FC.feature(13, info: i) && FC.feature(594, info: i), "mit Kennung")
let on = WatchFeatures.read(i), l = WatchFeatures.log(on)
check(on.contains(13) && on.contains(594) && !on.contains(11), "Kennungen lesen")
check(l[0].hasPrefix("Die Uhr meldet: Stress ja, HRV (Herzfrequenz-Schwankung) ja, Puls nein") && l[0].hasSuffix("Schrittziel unbekannt"), "Log")
print("Stress: alles in Ordnung")
