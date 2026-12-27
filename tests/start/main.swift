import Foundation

// Prüft das Kalorienziel ohne Mac: swiftc ZeusHUD/Fitness/Body.swift tests/start/main.swift -o /tmp/start && /tmp/start
// Dieselben Beispiele wie auf Android (tests/StartTest.kt) und im Web.
var bad = 0
func check(_ name: String, _ ok: Bool) { if !ok { bad += 1; print("FALSCH: \(name)") } }
func kcal(_ age: Int, _ cm: Int, _ kg: Double, _ male: Bool?, _ act: Int, _ aim: Int) -> Int? { BodyGoal.goal(age: age, cm: cm, kg: kg, male: male, activity: act, aim: aim).kcal }

check("Frau 60 halten", kcal(60, 165, 70, false, 1, 0) == 2050)
check("Frau 60 abnehmen", kcal(60, 165, 70, false, 1, -1) == 1650)
check("Frau 60 zunehmen", kcal(60, 165, 70, false, 1, 1) == 2350)
check("Mann 35", kcal(35, 175, 75, true, 0, 0) == 2350)
check("ohne Angabe", kcal(35, 175, 75, nil, 0, 0) == 2250)
check("nie unter 1.200", kcal(80, 150, 45, false, 0, -1) == 1200)
check("unter 18 kein Vorschlag", BodyGoal.goal(age: 17, cm: 170, kg: 60, male: nil, activity: 1, aim: -1).note == .young && kcal(17, 170, 60, nil, 1, -1) == nil)
let light = BodyGoal.goal(age: 30, cm: 180, kg: 55, male: true, activity: 1, aim: -1)
check("Untergewicht ohne Abzug", light.note == .light && light.kcal == kcal(30, 180, 55, true, 1, 0))
check("nie über 4.500", kcal(20, 230, 250, true, 2, 1) == 4500)

var i = BodyInput()
check("leer ist erlaubt", i.problem == nil && i.goal == nil)
i.age = "60"; i.cm = "16"
check("Größe zu klein", i.problem?.contains("Zentimetern") == true)
i.cm = "165"; i.kg = "70,5"; i.sex = 0; i.activity = 1; i.aim = -1
check("Komma beim Gewicht", i.problem == nil && i.kgN == 70.5 && i.goal?.kcal == 1650)
i.kg = "7o"; check("Unsinn beim Gewicht", i.problem != nil)
i.kg = "70"; i.aim = 2; check("ohne Ziel kein Vorschlag", i.goal == nil)

// Puls und Kalorien im Training, wie auf Android (PulseMath)
check("Zone nach Alter", PulseMath.zone(162, age: 40) == 5 && PulseMath.zone(161, age: 40) == 4 && PulseMath.zone(90, age: 40) == 1 && PulseMath.zone(89, age: 40) == 0)
let man = PulseMath.kcalPerMin(bpm: 140, kg: 80, age: 40, male: true), woman = PulseMath.kcalPerMin(bpm: 140, kg: 80, age: 40, male: false)
check("Mann bei Puls 140", abs(man - 13.67) < 0.02)
check("Frau bei Puls 140", abs(woman - 8.38) < 0.02)
check("ohne Angabe der Mittelwert", abs(PulseMath.kcalPerMin(bpm: 140, kg: 80, age: 40, male: nil) - (man + woman) / 2) < 0.001)
check("nie unter null", PulseMath.kcalPerMin(bpm: 40, kg: 60, age: 20, male: nil) == 0)

print(bad == 0 ? "Kalorienziel: alles richtig" : "\(bad) Fehler")
exit(bad == 0 ? 0 : 1)
