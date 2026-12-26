import Foundation

// Prüft die Wecker-Regeln (ohne Mac): nachgebaute Uhr mit Uhrzeit, die der Test vorstellt. Gleiche Fälle wie Android und Web.
final class Sim {
    var t = Date(timeIntervalSince1970: 1_800_000_000), on = false, answers = true, accepts = true
    var watch: [WatchAlarm] = [], sent = 0, saved = AlarmStore(), shown: [WatchAlarm] = [], note = AlarmNote.none
    private var q: [(Date, () -> Void)] = []
    let s = AlarmSync()
    init() {
        s.now = { self.t }
        s.later = { sec, f in self.q.append((self.t.addingTimeInterval(sec), f)) }
        s.online = { self.on }
        s.send = { self.sent += 1; if self.accepts { self.watch = $0 } }
        s.read = { if self.answers { self.q.append((self.t.addingTimeInterval(0.1), { if self.on { self.s.fromWatch(self.watch) } })) } }
        s.save = { self.saved = $0 }
        s.show = { self.shown = $0; self.note = $1 }
    }
    func run(_ sec: Double) {
        let end = t.addingTimeInterval(sec)
        while let i = q.indices.filter({ q[$0].0 <= end }).min(by: { q[$0].0 < q[$1].0 }) { let n = q.remove(at: i); t = max(t, n.0); n.1() }
        t = end
    }
    func connect() { on = true; s.connected() }
    func drop() { on = false; s.offline() }
}
func a(_ h: Int, _ m: Int = 0, on: Bool = true, mask: UInt8 = 31) -> WatchAlarm { WatchAlarm(hour: h, minute: m, enabled: on, repeatMask: mask) }
func txt(_ l: [WatchAlarm]) -> String { l.map { "\($0.hour):\($0.minute)\($0.enabled ? "" : "-")" }.joined(separator: " ") }
var bad = 0
func eq<T: Equatable>(_ x: T, _ y: T, line: Int = #line) { if x != y { bad += 1; print("Zeile \(line): \(x) statt \(y)") } }
func fall(_ name: String, _ f: (Sim) -> Void) { let w = Sim(); let b = bad; f(w); print(b == bad ? "ok     " : "FEHLER ", name) }

fall("geht von selbst an die Uhr") { w in
    w.watch = [a(6)]; w.connect(); w.run(1); eq(txt(w.shown), "6:0")
    w.s.edit(w.shown + [a(7)]); eq(w.note, .sending); w.run(0.3); w.s.edit(w.shown + [a(8)]); w.run(5)
    eq(w.sent, 1); eq(txt(w.watch), "6:0 7:0 8:0"); eq(w.note, .saved); eq(w.saved.dirty, false)
    w.s.edit([]); w.run(5); eq(txt(w.watch), ""); w.drop(); eq(w.note, AlarmNote.none)
}
fall("wartet ohne Verbindung, Änderungen der Uhr bleiben") { w in
    w.watch = [a(6), a(9)]; w.connect(); w.run(1); w.drop()
    w.s.edit(w.shown.filter { $0.hour != 9 } + [a(7)]); eq(w.note, .waiting); w.run(60); eq(w.sent, 0)
    let disk = try! JSONEncoder().encode(w.saved); w.s.load(try! JSONDecoder().decode(AlarmStore.self, from: disk))
    w.watch = [a(6, on: false), a(9), a(10)]; w.connect(); w.run(10)
    eq(txt(w.watch), "6:0- 10:0 7:0"); eq(txt(w.shown), txt(w.watch)); eq(w.note, .saved)
}
fall("erster Wecker vor dem ersten Verbinden") { w in w.s.edit([a(7)]); w.watch = [a(6)]; w.connect(); w.run(5); eq(txt(w.watch), "6:0 7:0") }
fall("ändern, bevor die Uhr gelesen ist") { w in
    w.answers = false; w.watch = [a(6)]; w.connect(); w.s.edit([a(7)]); w.run(3); eq(w.sent, 0)
    w.answers = true; w.run(20); eq(txt(w.watch), "6:0 7:0"); eq(w.note, .saved)
}
fall("Uhr lehnt ab oder schweigt") { w in
    w.watch = [a(6)]; w.connect(); w.run(1); w.accepts = false; w.s.edit(w.shown + [a(7)]); w.run(20)
    eq(w.sent, 3); eq(txt(w.shown), "6:0"); eq(w.note, .different)
    w.accepts = true; w.answers = false; w.s.edit(w.shown + [a(8)]); w.run(40); eq(w.sent, 6); eq(w.note, .unconfirmed)
    w.drop(); w.answers = true; w.connect(); w.run(5); eq(txt(w.shown), "6:0 8:0"); eq(w.note, .saved)
}
fall("während des Sendens geändert") { w in
    w.connect(); w.run(1); w.s.edit([a(7)]); w.run(1); eq(w.sent, 1); w.s.edit([a(7), a(8)]); w.run(5); eq(txt(w.watch), "7:0 8:0"); eq(w.sent, 2); eq(w.note, .saved)
}
fall("verstrichener Wecker klingelt nicht morgen") { w in
    let c = Calendar.current.dateComponents([.hour, .minute], from: w.t.addingTimeInterval(3600))
    w.s.edit([a(c.hour!, c.minute!, mask: 0)]); w.run(7200); w.connect(); w.run(5); eq(w.watch.map(\.enabled), [false])
}
fall("Datum der Uhr") { _ in
    let d = FC.encodeAlarms([a(13, 5, mask: 0), a(7, mask: 3)])
    eq(txt(FC.decodeAlarms(d)), "13:5 7:0"); eq(txt(FC.decodeAlarms(d, now: Date().addingTimeInterval(86_500))), "13:5- 7:0")
}
exit(bad == 0 ? 0 : 1)
