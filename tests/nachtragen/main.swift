import Foundation

var fehler = 0
func same<T: Equatable>(_ a: T, _ b: T, _ what: String) { if a == b { print("ok    \(what)") } else { print("FEHLT \(what): \(a) statt \(b)"); fehler += 1 } }

var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
func d(_ y: Int, _ m: Int, _ t: Int, _ h: Int = 0, _ mi: Int = 0) -> Date { cal.date(from: DateComponents(year: y, month: m, day: t, hour: h, minute: mi))! }
let now = d(2026, 12, 27, 12, 3)

same(LateWorkout.start(day: now, minutes: 45, now: now, cal), d(2026, 12, 27, 11, 15), "heute gerade fertig, auf 5 Minuten")
same(LateWorkout.start(day: d(2026, 12, 26, 9), minutes: 45, now: now, cal), d(2026, 12, 26, 18), "gestern 18 Uhr")
same(LateWorkout.start(day: now, minutes: 900, now: now, cal), d(2026, 12, 27), "nicht vor Mitternacht")
same(LateWorkout.at(d(2026, 3, 29), 18 * 60, cal), d(2026, 3, 29, 18), "18 Uhr am Tag der Zeitumstellung")
same(LateWorkout.problem(start: now.addingTimeInterval(-3600), minutes: 60, now: now), nil, "bis jetzt geht")
same(LateWorkout.problem(start: now.addingTimeInterval(-3600), minutes: 61, now: now)?.hasPrefix("Dann wäre"), true, "nicht in der Zukunft")
for m in [nil, 0, 1441] as [Int?] { same(LateWorkout.problem(start: now.addingTimeInterval(-3 * 86_400), minutes: m, now: now)?.hasPrefix("Gib eine Dauer"), true, "Dauer \(m.map(String.init) ?? "leer")") }
same([45, 90, 120, 0].map(LateWorkout.length), ["45 Min.", "1 Std. 30 Min.", "2 Std.", "0 Min."], "Dauer in Worten")
same(LateWorkout.burned(met: 9.8, minutes: 30, kg: 80, age: 40, male: true, pulse: nil), 392, "Kalorien über die Sportart")
same(LateWorkout.burned(met: 9.8, minutes: 30, kg: 80, age: 40, male: true, pulse: 140), Int((PulseMath.kcalPerMin(bpm: 140, kg: 80, age: 40, male: true) * 30).rounded()), "Kalorien über den Puls")
same(LateWorkout.burned(met: 9.8, minutes: 30, kg: 80, age: 40, male: true, pulse: 30), 392, "zu kleiner Puls rechnet über die Sportart")
let w = (start: now, end: now.addingTimeInterval(1800))
same(LateWorkout.overlap([w], now.addingTimeInterval(1700), now.addingTimeInterval(3600)), 0, "überschneidet sich")
same(LateWorkout.overlap([w], now.addingTimeInterval(1800), now.addingTimeInterval(3600)), nil, "direkt danach ist frei")
same(LateWorkout.freeStart([now, now.addingTimeInterval(1)], now), now.addingTimeInterval(2), "nie zwei in derselben Sekunde")
same([now, d(2026, 12, 26, 8), d(2026, 12, 20), d(2025, 12, 31)].map { LateWorkout.dayWords($0, now: now, cal) }, ["heute", "gestern", "Sonntag, 20. Dezember", "Mittwoch, 31. Dezember 2025"], "Tag in Worten")
print(fehler == 0 ? "Alles in Ordnung" : "\(fehler) Fehler"); exit(fehler == 0 ? 0 : 1)
