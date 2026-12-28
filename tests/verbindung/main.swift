import Foundation

var bad = 0, all = 0
func check(_ ok: Bool, _ s: String) { all += 1; if !ok { bad += 1; print("FEHLER:", s) } }
let t0 = Date(timeIntervalSince1970: 1_798_000_000)
func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

// Nachrichten zusammensetzen
let long = FC.encode(cmd: .sync, key: 48, data: Array(1...40), seq: 7), short = FC.encode(cmd: .sync, key: 36, data: [0, 1], seq: 8)
let pay = { (f: [UInt8]) in Array(f[8...]) }
let parts = stride(from: 0, to: long.count, by: 20).map { Array(long[$0..<min($0 + 20, long.count)]) }
var r = FrameReader()
check(r.feed(short, at: at(0)) == [.frame(seq: 8, pay(short))], "kurze Nachricht")
check(parts.flatMap { r.feed($0, at: at(1)) } == [.frame(seq: 7, pay(long))], "lange Nachricht")
_ = r.feed(parts[0], at: at(2))
check(r.feed(FC.ack(seq: 3, error: false), at: at(2)) == [.ack], "Bestätigung mitten in einer Nachricht")
check(parts.dropFirst().flatMap { r.feed($0, at: at(2)) } == [.frame(seq: 7, pay(long))], "Nachricht danach heil")
_ = r.feed(parts[0], at: at(3))
check(r.feed(short, at: at(3.1)) == [.dropped(12), .frame(seq: 8, pay(short))], "abgerissen, neue ganze Nachricht gewinnt sofort")
_ = r.feed(parts[0], at: at(4))
check(r.feed(parts[0], at: at(8)) == [.dropped(12)], "abgerissen, neue lange Nachricht")
check(parts.dropFirst().flatMap { r.feed($0, at: at(8)) } == [.frame(seq: 7, pay(long))], "neue lange Nachricht vollständig")
_ = r.feed(parts[0], at: at(9))
check(parts.dropFirst().flatMap { r.feed($0, at: at(60)) } == [.frame(seq: 7, pay(long))], "Pause durch iOS schadet nicht")
var broken = short; broken[broken.count - 1] ^= 1
check(r.feed(broken, at: at(61)) == [.crcError(seq: 8, pay(broken))], "Prüfsumme falsch")
check(r.feed([1, 2, 3], at: at(62)) == [.junk], "Unbekanntes")

// Überwachung
func run(_ w: inout LinkWatch, _ from: Int, _ to: Int, rx: (Int) -> Bool = { _ in false }, live: (Int) -> Bool = { _ in false }, writable: Bool = true, wants: Bool = true) -> [String] {
    var out: [String] = []
    for s in stride(from: from, through: to, by: 10) {
        if rx(s) { w.received(at(Double(s))) }
        if live(s) { w.received(at(Double(s))); w.liveCame(at(Double(s))) }
        let a = w.tick(at(Double(s)), writable: writable, wantsLive: wants)
        if a != .none { out.append("\(s) \(a)") }
    }
    return out
}
var w = LinkWatch()
check(run(&w, 0, 500).isEmpty, "ohne Verbindung nichts tun")
w.begin(at(0)); check(run(&w, 10, 20) == ["20 limited"], "keine Antwort auf die Anmeldung")
w = LinkWatch(); w.begin(at(0)); check(run(&w, 10, 20, writable: false) == ["20 relink"], "Dienst nicht gefunden")
w = LinkWatch(); w.begin(at(0)); w.run(at(0))
check(run(&w, 10, 3600, live: { _ in true }).isEmpty, "alles läuft: Ruhe")
check(run(&w, 3610, 3700, wants: false) == ["3680 probe", "3690 relink"], "Uhr verstummt")
w = LinkWatch(); w.begin(at(0)); w.run(at(0))
let x = run(&w, 10, 600, rx: { $0 % 30 == 0 })
check(Array(x.prefix(3)) == ["20 restartLive(hard: false)", "80 restartLive(hard: true)", "200 restartLive(hard: true)"], "nur die Messung steht: \(x)")
check(!x.contains { $0.contains("relink") }, "dabei nicht trennen")
w = LinkWatch(); w.begin(at(0)); w.run(at(0)); _ = run(&w, 10, 60, live: { _ in true })
check(run(&w, 5000, 5010).isEmpty, "nach einer Pause der App erst neu zählen")
w = LinkWatch(); var re: [Int] = []
for s in stride(from: 0, through: 4000, by: 10) {
    if s == 0 { w.begin(at(0)); w.run(at(0)) }
    if w.tick(at(Double(s)), writable: true, wantsLive: false) == .relink { re.append(s); w.begin(at(Double(s))); w.run(at(Double(s))) }
}
check(zip(re, re.dropFirst()).map { $1 - $0 }.suffix(1).allSatisfy { $0 >= 900 } && re.count <= 7, "nicht ständig neu verbinden: \(re)")

// Protokoll
var j = LinkJournal()
j.started(at(0), active: true)
check(!j.dropped(at(1), cause: .range, active: true, battery: nil), "ohne Verbindung kein Abbruch")
j.connected(at(10), active: true, battery: 80)
check(j.dropped(at(3730), cause: DropCause.from(domain: "CBErrorDomain", code: 6), detail: "CBErrorDomain 6", active: false, battery: 78), "Abbruch")
j.connected(at(3740), active: false, battery: 78)
let back = try! JSONDecoder().decode(LinkJournal.self, from: JSONEncoder().encode(j))
check(back == j, "Speichern und Laden")
j = back; j.started(at(4000), active: false)
check(j.events.last!.text.contains("während die Uhr verbunden war") && j.since == nil, "App mittendrin beendet")
var early = back; early.connected(at(4000.2), active: false, battery: nil); early.started(at(4000.5), active: false, launch: at(4000))
check(early.since == at(4000.2) && !early.events.last!.text.contains("während"), "von iOS schon übergebene Verbindung bleibt stehen")
j.connected(at(4100), active: true, battery: nil); j.dropped(at(4200), cause: .user, active: true, battery: nil)
check(j.drops(since: at(0)).count == 1 && j.summary(at(4300)) == "1 Abbruch in den letzten 24 Stunden", "von Hand zählt nicht")
let text = j.report(at(4300), head: ["Kopf"], log: ["[1] → 2/27 ab", "[1] ← 05 00", "[1] Getrennt"], zone: TimeZone(identifier: "UTC")!)
check(text.contains("Kein Funk mehr zur Uhr · hielt 1 h 2 min · CBErrorDomain 6 · Uhr-Akku 78 % · App im Hintergrund"), text)
check(text.contains("[1] Getrennt") && !text.contains("→") && !text.contains("←"), "keine Rohdaten")
j.note(at(5000), "a", active: true); j.note(at(5001), "a", active: true); check(j.events.filter { $0.text == "a" }.count == 1, "Hinweis nur einmal")
for i in 0..<300 { j.note(at(6000 + Double(i)), "n\(i)", active: true) }
check(j.events.count == LinkJournal.max, "Länge begrenzt")
check(DropCause.from(domain: "CBErrorDomain", code: 14) == .pairing && DropCause.from(domain: "X", code: 6) == .unknown && DropCause.from(domain: nil, code: nil) == .app, "Gründe")
check(DropCause.allCases.allSatisfy { !$0.text.isEmpty }, "jeder Grund hat Text")

print("\(all - bad) von \(all) Fällen in Ordnung"); exit(bad == 0 ? 0 : 1)
