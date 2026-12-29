import Foundation

let dir = CommandLine.arguments[1]
func load(_ n: String) -> Any { try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "\(dir)/\(n)"))) }
var bad = 0, all = 0
func eq<T: Equatable>(_ a: T, _ b: T, _ n: String, line: Int = #line) { all += 1; if a != b { bad += 1; print("Zeile \(line) \(n): \(a) statt \(b)") } }
extension Dictionary where Key == String, Value == Any {
    func i(_ k: String) -> Int { (self[k] as? NSNumber)?.intValue ?? 0 }
    func b(_ k: String) -> Bool { (self[k] as? NSNumber)?.boolValue ?? false }
    func s(_ k: String) -> String { self[k] as? String ?? "" }
    func rows(_ k: String) -> [[Any]] { self[k] as? [[Any]] ?? [] }
}
func num(_ x: Any) -> Double { (x as! NSNumber).doubleValue }

// Zifferblätter
for c in load("faces.json") as! [[String: Any]] {
    let h = Array(c.s("hex")), d = stride(from: 0, to: h.count, by: 2).map { UInt8(String(h[$0...$0 + 1]), radix: 16)! }
    let r = WatchFaces.parse(d, multi: c.b("multi"), canSwitch: c.b("switch"), newUi: c.b("newUi"), longNo: c.b("longNo"))
    let want = c.b("none") ? nil : FaceInfo(current: c.i("current"), currentNo: c.i("currentNo"), faces: c.rows("faces").map { WatchFace(slot: Int(num($0[0])), no: Int(num($0[1])), version: Int(num($0[2])), type: Int(num($0[3]))) },
                                            canSwitch: c.b("canSwitch"), room: FaceRoom(lcd: c.i("lcd"), tool: c.s("tool"), kb: c.i("kb")))
    eq(r, want, c.s("name"))
}

// Weckregeln
let j = load("smartwake.json") as! [String: Any], t0 = 1_800_000_000.0
func t(_ m: Double) -> Date { Date(timeIntervalSince1970: t0 + m * 60) }
func points(_ l: [[Any]]) -> [SmartWake.Point] { l.map { .init(t: t(num($0[0])), v: num($0[1])) } }
for c in j["decide"] as! [[String: Any]] {
    let r = SmartWake.decide(now: t(num(c["now"]!)), start: t(num(c["start"]!)), end: t(num(c["end"]!)), pulse: points(c.rows("pulse")), steps: points(c.rows("steps")),
                             sleep: c.rows("sleep").map { SleepSegment(start: t(num($0[0])), end: t(num($0[1])), stage: SleepStage(rawValue: ($0[2] as! String).lowercased())!) })
    eq(r?.rawValue, c["want"] as? String, c.s("name"))
}
var berlin = Calendar(identifier: .gregorian); berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = berlin.timeZone; f.dateFormat = "yyyy-MM-dd'T'HH:mm"
func day(_ s: String) -> Date { s.isEmpty ? Date(timeIntervalSince1970: 0) : f.date(from: s)! }
for c in j["end"] as! [[String: Any]] {
    let p = c["plan"] as! [String: Any]
    let plan = WakePlan(on: p.b("on"), minute: p.i("minute"), days: p.i("days"), window: p.i("window"), once: day(p.s("once")), done: day(p.s("done")))
    eq(SmartWake.end(plan, now: day(c.s("now")), cal: berlin), (c["end"] as? String).map(day), c.s("name"))
}
for c in j["backup"] as! [[String: Any]] {
    func l(_ k: String) -> [WatchAlarm] { c.rows(k).map { WatchAlarm(hour: Int(num($0[0])) / 60, minute: Int(num($0[0])) % 60, enabled: ($0[1] as! NSNumber).boolValue, repeatMask: UInt8(num($0[2]))) } }
    func s(_ l: [WatchAlarm]) -> [String] { l.map { "\($0.timeText) \($0.enabled) \($0.repeatMask)" } }
    let r = SmartWake.backup(l("list"), own: c.i("own"), want: c.i("want"))
    eq(s(r.alarms), s(l("result")), c.s("name")); eq(r.own, c.i("ownAfter"), c.s("name")); eq(r.full, c.b("full"), c.s("name"))
}

// Ablauf einer Nacht
final class Night {
    let c = WakeCore(); var out: [String] = [], sleep: [SleepSegment] = [], want = -9, buzz = 0
    init(_ days: Int) {
        c.cal = { berlin }; c.sleep = { [unowned self] in self.sleep }
        c.ring = { [unowned self] in self.out.append($0?.rawValue ?? "still") }; c.buzz = { [unowned self] in if $0 { self.buzz += 1 } }
        c.observe = { [unowned self] in self.out.append($0 ? "messen" : "ruhe") }; c.fetchSleep = { [unowned self] in self.out.append("schlaf") }; c.backup = { [unowned self] in self.want = $0 }
        c.edit(WakePlan(on: true, days: days), now: day("2026-12-28T22:00"))
    }
    func run(_ a: String, _ b: String) { var x = day(a); while x <= day(b) { c.tick(x); x += 20 } }
}
func light(_ a: String, _ b: String) -> [SleepSegment] { [SleepSegment(start: day(a), end: day(b), stage: .light)] }
do {
    let n = Night(127); eq(n.want, 420, "Sicherung")
    n.run("2026-12-28T22:00", "2026-12-29T06:29"); eq(n.out, ["messen"], "vorher")
    n.run("2026-12-29T06:30", "2026-12-29T06:39"); eq(n.out, ["messen", "schlaf", "schlaf"], "Zeitraum")
    n.sleep = light("2026-12-29T06:20", "2026-12-29T06:38"); n.c.tick(day("2026-12-29T06:41")); eq(n.c.ringing, .stage, "früh"); n.c.tick(day("2026-12-29T06:42")); eq(n.buzz, 2, "vibriert weiter")
    n.c.awake(day("2026-12-29T06:42")); eq(n.c.ringing, nil, "wach"); eq(n.want, -1, "Sicherung weg")
    let k = n.out.count; n.run("2026-12-29T06:42", "2026-12-29T07:25"); eq(n.out.count, k, "Ruhe danach"); n.c.tick(day("2026-12-29T07:31")); eq(n.want, 420, "nächster Tag")
    n.run("2026-12-29T07:31", "2026-12-30T07:00"); eq(n.c.ringing, .end, "klingelt am nächsten Tag")
}
do {
    let n = Night(0); n.sleep = light("2026-12-29T06:00", "2026-12-29T06:29")
    n.run("2026-12-29T05:00", "2026-12-29T06:31"); eq(n.c.ringing, .stage, "früh")
    n.run("2026-12-29T06:31", "2026-12-29T06:59"); eq(n.c.ringing, nil, "hört auf"); eq(n.out.filter { $0 == "STAGE" }.count, 1, "nur einmal früh"); eq(n.want, 420, "Sicherung bleibt")
    n.run("2026-12-29T07:00", "2026-12-29T07:04"); eq(n.c.ringing, .end, "zur Weckzeit")
    n.run("2026-12-29T07:04", "2026-12-29T07:06"); eq(n.c.ringing, nil, "fertig"); eq(n.c.plan.on, false, "einmalig aus"); eq(n.want, -1, "Sicherung weg"); eq(n.out.last, "ruhe", "misst nicht weiter")
    let m = Night(127); m.c.edit(WakePlan(on: true, days: 127), now: day("2026-12-29T07:05")); eq(m.c.ringing, nil, "frisch gestellt")
    var off = m.c.plan; off.on = false; m.c.edit(off, now: day("2026-12-29T07:06")); eq(m.want, -1, "aus")
}

// Umschalten
do {
    var plan: [(Double, () -> Void)] = [], sent: [String] = [], s = FaceState(), on = true
    func go(_ t: Double) { let l = plan; plan = []; for (x, f) in l { if x <= t { f() } else { plan.append((x, f)) } } }
    let c = FaceControl(); c.later = { plan.append(($0, $1)) }; c.online = { on }; c.read = { sent.append("lesen") }; c.change = { sent.append("platz \($0)") }; c.show = { s = $0 }
    func info(_ cur: Int, _ can: Bool = true) -> FaceInfo { FaceInfo(current: cur, currentNo: 100 + cur, faces: (0..<3).map { WatchFace(slot: $0, no: 100 + $0, version: 1, type: 0) }, canSwitch: can) }
    c.changed(); c.changed(); go(1.5); eq(sent, ["lesen"], "eine Frage"); eq(s.note, .asking, "fragt")
    c.fromWatch(info(0)); eq(s.note, .none, "gelesen"); c.tap(0); eq(sent.count, 1, "ist schon an")
    c.tap(2); eq(s.note, .switching, "schaltet"); c.tap(1); eq(sent.last, "platz 2", "eins nach dem anderen")
    go(0.7); c.fromWatch(info(0)); go(0.7); c.fromWatch(info(2)); eq(s.note, .done, "fertig")
    c.tap(1); for _ in 0..<3 { go(0.7); c.fromWatch(info(2)) }; eq(s.note, .failed, "nicht gewechselt")
    c.tap(1); go(0.7); go(8); eq(s.note, .failed, "keine Antwort")
    c.fromWatch(info(1, false)); let k = sent.count; c.tap(0); eq(sent.count, k, "nicht erlaubt")
    c.offline(); eq(s, FaceState(), "getrennt"); c.ask(); go(8); eq(s.note, .noAnswer, "antwortet nicht"); on = false; c.ask(); eq(sent.count, k + 1, "offline fragt nicht")
}
// Nachtschutz
for c in load("nachtschutz.json") as! [[String: Any]] {
    var at = Date(), out: [String] = [], saved = NightState()
    let l = NightLock(), hex: ([UInt8]) -> String = { $0.map { String(format: "%02x", $0) }.joined() }
    func bytes(_ s: String) -> [UInt8] { let h = Array(s); return stride(from: 0, to: h.count, by: 2).map { UInt8(String(h[$0...$0 + 1]), radix: 16)! } }
    l.now = { at }; l.calendar = { berlin }; l.write = { out.append("\($0):\(hex($1))") }; l.switchFace = { out.append("face:\($0)") }; l.save = { saved = $0 }
    for (i, s) in (c["steps"] as! [[String: Any]]).enumerated() {
        at = day(s.s("t")); out = []
        switch s.s("do") {
        case "connected": l.connected()
        case "on": l.turn(true)
        case "off": l.turn(false)
        case "times": l.times(s.i("from"), s.i("to"))
        case "sent": l.sent(s.i("type"), bytes(s.s("data")))
        case "face": l.faces(s.i("slot"), canSwitch: s["no"] == nil)
        case "chosen": l.faceChosen(s.i("slot"))
        case "config": l.config(Dictionary(uniqueKeysWithValues: (s["config"] as! [String: String]).map { (Int($0)!, bytes($1)) }))
        case "look": break
        default: eq(s.s("do"), "", "unbekannt")
        }
        eq(out, s["want"] as! [String], "\(c.s("name")), Schritt \(i)")
        if let f = s["fixes"] as? [String] { eq(l.recent(), f, "\(c.s("name")), Schritt \(i), Anzeige") }
        if let v = s["cover"] as? [String] { eq(l.state.cover(canSwitch: s["switch"] as? Bool), v, "\(c.s("name")), Schritt \(i), Umfang") }
        eq(try! JSONDecoder().decode(NightState.self, from: JSONEncoder().encode(l.state)), l.state, "speichern")
        if !l.state.base.isEmpty { eq(saved, l.state, "gesichert") }
    }
}
eq(NightLock.labels.keys.map(NightLock.key).sorted(), [24, 34, 37, 40, 43, 76, 123], "Schlüssel"); eq(NightLock.type(123), 122, "Schlüssel"); eq(NightLock.type(1), nil, "Schlüssel")
eq(NightLock.clean(36, [1, 2, 3, 4, 5, 6, 7], { _ in false })?.count, 5, "kurz"); eq(NightLock.clean(78, [0, 0, 0, 0, 0, 0], { _ in false }), nil, "kann die Uhr nicht"); eq(NightLock.clean(26, [9, 1], { _ in false }), [0, 1], "Format")

print(bad == 0 ? "Zifferblätter, Smart-Wecker und Nachtschutz: \(all) Prüfungen in Ordnung" : "\(bad) von \(all) falsch"); exit(bad == 0 ? 0 : 1)
