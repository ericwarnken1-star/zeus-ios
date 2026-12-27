import Foundation

// Fluselos Regeln ohne iPhone prüfen, dieselben Fälle wie FluseloTest.kt auf Android:
// swiftc ZeusHUD/Fitness/FluseloBuddy.swift tests/fluselo/main.swift -o /tmp/fluselo && /tmp/fluselo ZeusHUD/Resources/fluselo.json
var bad = 0
func check(_ name: String, _ ok: Bool) { if !ok { bad += 1; print("FALSCH: \(name)") } }
func d(_ minute: Int = 12 * 60, steps: Int = 0, min: Int = 0, sleep: Double? = nil, week: [Double]? = nil, tr: Bool = false) -> FluseloDay {
    FluseloDay(minute: minute, steps: steps, stepGoal: 10_000, trainMin: min, sleepHours: sleep, week: week, training: tr)
}
func seven(_ v: Double) -> [Double] { Array(repeating: v, count: 7) }

// Stimmung
check("Training", d(23 * 60, tr: true).mood == .training)
check("22:30 schläft", d(22 * 60 + 30, steps: 12_000).mood == .schlaeft)
check("5:29 schläft", d(5 * 60 + 29).mood == .schlaeft && d(5 * 60 + 30).mood != .schlaeft)
check("Ziel macht stolz", d(steps: 10_000, sleep: 4).mood == .stolz && d(min: 30).mood == .stolz)
check("kurze Nacht macht müde", d(sleep: 5.9, week: seven(1)).mood == .muede)
check("Bewegung macht munter", d(steps: 6000, sleep: 5, week: seven(0.5)).mood == .fit)
check("sechs Stunden reichen", d(sleep: 6, week: seven(0.5)).mood == .normal)
check("fit", d(week: seven(0.7)).mood == .fit)
check("gemütlich", d(week: seven(0.1)).mood == .traege && d(steps: 3000, week: seven(0.1)).mood == .normal)
check("ohne Daten kein Vorwurf", d().mood == .normal && d().form == nil && d().energy == nil)

// Kondition und Woche
check("morgens nicht schlechter", abs(d(week: seven(0.8)).form! - 0.8) < 1e-9)
check("heute hebt", abs(d(steps: 20_000, week: seven(0.5)).form! - 4.0 / 7) < 1e-9)
check("Energie", abs(d(sleep: 6).energy! - 0.75) < 1e-9 && d(sleep: 10).energy == 1)
let cal = Calendar.current, now = Date(), t = cal.startOfDay(for: now)
func noon(_ n: Int) -> Date { cal.date(byAdding: .day, value: -n, to: t)!.addingTimeInterval(12 * 3600) }
check("Woche ohne Daten", FluseloRules.week(steps: [], workouts: [], stepGoal: 10_000, now: now) { _ in false } == nil)
let steps = [(noon(1), 3000), (noon(1).addingTimeInterval(60), 2000), (noon(7), 9000), (noon(8), 9999), (t, 9999)]
let week = FluseloRules.week(steps: steps, workouts: [(noon(2), 15)], stepGoal: 10_000, now: now) { cal.isDate($0, inSameDayAs: noon(3)) }
check("Woche \(week ?? [])", week == [0.5, 0.5, 0.6, 0, 0, 0, 0.9])

// Texte
check("noch viel", FluseloRules.left(d(), 0.6) == "Noch 6.000 Schritte oder 18 Minuten Training")
check("fast da", FluseloRules.left(d(steps: 9999, min: 29), 1) == "Noch 100 Schritte oder 1 Minute Training")
for m in FluseloMood.allCases { for i in 0..<7 { check("Spruch \(m)", (1...24).contains(FluseloRules.say(m, on: noon(-i)).count)) } }

// Kleiderschrank
var s = FluseloSaved()
s.wear("kopf", "stirnband"); s.wear("kopf", "krone"); s.wear("fuesse", "turnschuhe")
check("je Platz ein Teil", s.worn == ["kopf": "krone", "fuesse": "turnschuhe"])
s.wear("kopf", "krone"); check("ausziehen", s.worn == ["fuesse": "turnschuhe"])
check("speichern", try! JSONDecoder().decode(FluseloSaved.self, from: JSONEncoder().encode(s)) == s)
check("Datei von Android", try! JSONDecoder().decode(FluseloSaved.self, from: Data(#"{"worn":{"kopf":"krone"}}"#.utf8)).home)

// Zeichnung: jede Haltung und jedes Outfit ist da, die Pfade nutzen nur M, L, C und Z
let j = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: Any]
let poses = j["posen"] as! [String: Any], items = j["outfits"] as! [[String: Any]], layers = Set(j["ebenen"] as! [String])
for m in FluseloMood.allCases.map(\.rawValue) + ["jubel"] { check("Haltung \(m)", poses[m] != nil) }
check("Outfits", Set(items.map { $0["id"] as! String + ($0["name"] as! String) }) == Set(FluseloOutfit.all.map { $0.id + $0.name }))
for p in (j["teile"] as! [[String: Any]]) + items.flatMap({ $0["teile"] as! [[String: Any]] }) {
    check("Ebene", layers.contains(p["g"] as! String))
    check("Pfad \(p["d"]!)", (p["d"] as! String).split(separator: " ").allSatisfy { Double($0) != nil || ["M", "L", "C", "Z"].contains(String($0)) })
}
print(bad == 0 ? "Fluselo: alles richtig" : "\(bad) Fehler")
exit(bad == 0 ? 0 : 1)
