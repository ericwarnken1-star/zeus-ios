import Foundation

// Fluselos Anstupser: dieselben Testfälle wie auf Android und im Web, dazu das Vormerken, das es nur auf dem iPhone gibt
struct Fall: Decodable {
    struct Ein: Decodable { let minute: Int, steps: Int?, age: Int?, goal: Int, train: Int, streak: Int, water: Double, waterGoal: Double, sleep: Double?, week: [Double]?, training: Bool, bedtime: Bool, day: Int, ago: [String: Int] }
    struct Aus: Decodable { let kind: String, title: String, body: String }
    let name: String, `in`: Ein, out: Aus?
}
var fehler = 0
func same<T: Equatable>(_ a: T, _ b: T, _ what: String) { if a != b { print("FEHLT \(what): \(a) statt \(b)"); fehler += 1 } }

let list = try JSONDecoder().decode([Fall].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
for f in list {
    let i = f.in
    let r = Nudge.pick(NudgeDay(minute: i.minute, steps: i.steps, age: i.age, goal: i.goal, train: i.train, streak: i.streak, water: i.water, waterGoal: i.waterGoal, sleep: i.sleep, week: i.week,
                                training: i.training, bedtime: i.bedtime, day: i.day, ago: Dictionary(uniqueKeysWithValues: i.ago.map { (NudgeKind(rawValue: $0.key)!, $0.value) })))
    same(r.map { [$0.kind.rawValue, $0.title, $0.body] }, f.out.map { [$0.kind, $0.title, $0.body] }, f.name)
}

var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
func t(_ day: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))! }
func wissen(_ steps: Int?, _ water: Double = 0, sleep: Double? = nil, stand: Date) -> (Date) -> NudgeDay {
    { at in NudgeDay(minute: 0, steps: steps, age: Int(at.timeIntervalSince(stand) / 60), goal: 10_000, train: 0, streak: 0, water: water, waterGoal: 2500, sleep: sleep, week: nil, day: 361) }
}
var p = NudgePlan()
p.update(now: t(27, 9), minute: 1110, cal: cal, day: wissen(9000, stand: t(27, 9)))
same(p.next, nil, "ein Stand vom Morgen sagt nichts über den Abend")
p.update(now: t(27, 17), minute: 1110, cal: cal, day: wissen(9000, stand: t(27, 17)))
same(p.next?.at, t(27, 18, 30), "für 18:30 Uhr vorgemerkt"); same(p.next?.text.title, "Fluselo: Fast am Ziel", "keine genaue Zahl, wenn der Stand älter ist")
p.update(now: t(27, 18, 25), minute: 1110, cal: cal, day: wissen(9120, stand: t(27, 18, 25)))
same(p.next?.text.title, "Fluselo: Noch 900 Schritte", "frischer Stand: mit Zahl")
var q = p
q.update(now: t(27, 18, 28), minute: 1110, cal: cal, day: wissen(10_050, stand: t(27, 18, 28)))
same(q.next, nil, "Ziel geschafft: gestrichen"); same(q.sent.isEmpty, true, "gestrichen zählt nicht als gezeigt")
q.update(now: t(27, 18, 28), minute: 1110, cal: cal, day: wissen(10_050, sleep: 5, stand: t(27, 18, 28)))
same(q.next?.at, t(27, 21), "dann passt der Hinweis zum Schlaf um 21 Uhr")
p.update(now: t(27, 18, 31), minute: 1110, cal: cal, day: wissen(9200, 2250, sleep: 5, stand: t(27, 18, 31)))
same(p.sent, ["SCHRITTE": t(27, 18, 30)], "gilt als gezeigt"); same(p.next, nil, "nur einmal am Tag")
p.update(now: t(28, 16), minute: 1110, cal: cal, day: wissen(nil, 2250, stand: t(28, 16)))
same(p.next?.text.kind, .wasser, "am nächsten Tag wieder")
p.update(now: t(28, 16), minute: 5, cal: cal, day: wissen(nil, 2250, stand: t(28, 16)))
same(p.next, nil, "Uhrzeit nie vor 15 Uhr")
p.update(now: t(28, 12), minute: 1400, cal: cal, day: wissen(nil, 2250, stand: t(28, 12)))
same(p.next?.at, t(28, 20, 30), "Uhrzeit nie nach 20:30 Uhr")
same(try JSONDecoder().decode(NudgePlan.self, from: JSONEncoder().encode(p)), p, "lässt sich speichern")
print(fehler == 0 ? "\(list.count) Fälle und das Vormerken in Ordnung" : "\(fehler) Fehler"); exit(fehler == 0 ? 0 : 1)
