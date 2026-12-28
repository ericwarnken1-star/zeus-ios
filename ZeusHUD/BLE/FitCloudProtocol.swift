import Foundation
import CoreBluetooth

/// FitCloudPro-Protokoll der Zeus 2.0.
/// Rahmen und Befehle stammen aus dem quelloffenen FitCloud-Treiber von Gadgetbridge (AK102)
/// und sind identisch mit der Web-App-Vorlage (zeus-app/source.html).
///
/// Rahmen:  [0xAB][flags][len16][crc16/ARC über Nutzdaten][seq16] + Nutzdaten
/// Nutzdaten: [cmd][ver][key][len16][daten] (mehrere key-Blöcke möglich)
enum FC {
    static let service = CBUUID(string: "000001FF-3C17-D293-8E48-14FE2E4DA212")
    static let write = CBUUID(string: "FF02")
    static let notify = CBUUID(string: "FF03")

    /// WeChat-Schrittdienst, funktioniert ohne Anmeldung (Fallback).
    static let wechatService = CBUUID(string: "FEE7")
    static let wechatSteps = CBUUID(string: "FEA1")

    enum Cmd: UInt8 { case settings = 2, auth = 3, sync = 5 }

    enum Key {
        // AUTH
        static let bind: UInt8 = 17, bindR: UInt8 = 18, login: UInt8 = 19, loginR: UInt8 = 20
        // SETTINGS
        static let time: UInt8 = 1, alarmsW: UInt8 = 2, alarms: UInt8 = 3, alarmsR: UInt8 = 4
        static let batt: UInt8 = 27, battR: UInt8 = 28, config: UInt8 = 32, configR: UInt8 = 33
        static let hrMonW: UInt8 = 34, sedentaryW: UInt8 = 37, drinkW: UInt8 = 40
        static let wristW: UInt8 = 43, findWatch: UInt8 = 59, findPhone: UInt8 = 60
        static let dndW: UInt8 = 76, sdk: UInt8 = 80, cfgPush: UInt8 = 81, alarmPush: UInt8 = 109
        static let findPhoneStop: UInt8 = 124, battPush: UInt8 = 172, findWatchStop: UInt8 = 224
        static let rhr: UInt8 = 225, rhrR: UInt8 = 226
        // Zifferblätter: abfragen, Antwort, umschalten. event: auf der Uhr wurde etwas geändert
        static let faces: UInt8 = 82, facesR: UInt8 = 83, faceSet: UInt8 = 112, event: UInt8 = 202
        // SYNC
        static let syncReq: UInt8 = 1, syncStart: UInt8 = 7, syncFin: UInt8 = 8, syncAck: UInt8 = 32
        static let today: UInt8 = 33, todayR: UInt8 = 34, realtime: UInt8 = 35, realtimeR: UInt8 = 36
        static let syncChunk: UInt8 = 48
    }

    // MARK: CRC-16/ARC
    static func crc16(_ bytes: [UInt8]) -> UInt16 {
        var c: UInt16 = 0
        for b in bytes {
            c ^= UInt16(b)
            for _ in 0..<8 { c = (c & 1) != 0 ? (c >> 1) ^ 0xA001 : c >> 1 }
        }
        return c
    }

    static func encode(cmd: Cmd, key: UInt8, data: [UInt8] = [], seq: UInt16) -> [UInt8] {
        var p: [UInt8] = [cmd.rawValue, 0, key, UInt8(data.count >> 8), UInt8(data.count & 0xFF)]
        p += data
        let c = crc16(p)
        return [0xAB, 0, UInt8(p.count >> 8), UInt8(p.count & 0xFF),
                UInt8(c >> 8), UInt8(c & 0xFF), UInt8(seq >> 8), UInt8(seq & 0xFF)] + p
    }

    static func ack(seq: UInt16, error: Bool) -> [UInt8] {
        [0xAB, 0x10 | (error ? 0x20 : 0), 0, 0, 0, 0, UInt8(seq >> 8), UInt8(seq & 0xFF)]
    }

    // MARK: Zahlen und Zeit
    static func u32(_ d: [UInt8], _ i: Int) -> UInt32 {
        guard i + 3 < d.count else { return 0 }
        return UInt32(d[i]) << 24 | UInt32(d[i + 1]) << 16 | UInt32(d[i + 2]) << 8 | UInt32(d[i + 3])
    }
    static func be16(_ v: Int) -> [UInt8] { [UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)] }

    static func packTime(_ date: Date) -> [UInt8] {
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let y = (c.year ?? 2000) - 2000, mo = c.month ?? 1, d = c.day ?? 1
        let h = c.hour ?? 0, mi = c.minute ?? 0, s = c.second ?? 0
        return [UInt8(((y << 2) | (mo >> 2)) & 0xFF), UInt8(((mo << 6) | (d << 1) | (h >> 4)) & 0xFF),
                UInt8(((h << 4) | (mi >> 2)) & 0xFF), UInt8(((mi << 6) | s) & 0xFF)]
    }

    private static func makeDate(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int, _ s: Int) -> Date {
        var c = DateComponents()
        c.year = y; c.month = max(1, mo); c.day = max(1, d); c.hour = h; c.minute = mi; c.second = s
        return Calendar.current.date(from: c) ?? Date(timeIntervalSince1970: 0)
    }

    static func minuteTs(_ b: [UInt8], _ o: Int) -> Date {
        let y = 2000 + Int((b[o] & 0x7E) >> 1)
        let mo = Int(b[o] & 1) << 3 | Int((b[o + 1] >> 5) & 7)
        let d = Int(b[o + 1] & 0x1F)
        let mod = Int(b[o + 2]) << 8 | Int(b[o + 3])
        return makeDate(y, mo, d, mod / 60, mod % 60, 0)
    }

    static func secondTs(_ b: [UInt8], _ o: Int) -> Date {
        let y = 2000 + Int((b[o] & 0xFC) >> 2)
        let mo = Int(b[o] & 3) << 2 | Int((b[o + 1] & 0xC0) >> 6)
        let d = Int((b[o + 1] & 0x3E) >> 1)
        let h = Int(b[o + 1] & 1) << 4 | Int((b[o + 2] & 0xF0) >> 4)
        let mi = Int(b[o + 2] & 0xF) << 2 | Int((b[o + 3] & 0xC0) >> 6)
        let s = Int(b[o + 3] & 0x3F)
        return makeDate(y, mo, d, h, mi, s)
    }

    // MARK: Wecker
    static func decodeAlarms(_ d: [UInt8], now: Date = Date()) -> [WatchAlarm] {
        var out: [WatchAlarm] = []
        var o = 0
        while o < d.count {
            let len = Int(d[o])
            if len < 5 || o + 1 + len > d.count { break }
            let h = Int(d[o + 2] & 1) << 4 | Int((d[o + 3] & 0xF0) >> 4)
            let m = Int(d[o + 3] & 0x0F) << 2 | Int((d[o + 4] & 0xC0) >> 6)
            let mask = d[o + 5] & 0x7F
            // Einmaliger Wecker mit vergangenem Datum hat schon geklingelt. Als „aus“ zeigen, sonst schaltet ihn das nächste Übertragen wieder ein.
            let mo = Int(d[o + 1] & 3) << 2 | Int(d[o + 2] >> 6), day = Int(d[o + 2] >> 1 & 31)
            let over = mask == 0 && (1...12).contains(mo) && day > 0 &&
                (Calendar.current.date(from: DateComponents(year: 2000 + Int(d[o + 1] >> 2), month: mo, day: day, hour: h, minute: m)) ?? .distantFuture) <= now
            out.append(WatchAlarm(hour: h, minute: m, enabled: d[o + 5] & 0x80 != 0 && !over, repeatMask: mask))
            o += 1 + len
        }
        return out
    }

    static func encodeAlarms(_ alarms: [WatchAlarm]) -> [UInt8] {
        var bytes: [UInt8] = []
        for (pos, a) in alarms.prefix(8).enumerated() {
            var y = 0, mo = 0, dd = 0
            if a.repeatMask == 0 {
                var w = Calendar.current.date(bySettingHour: a.hour, minute: a.minute, second: 0, of: Date()) ?? Date()
                if w <= Date() { w = Calendar.current.date(byAdding: .day, value: 1, to: w) ?? w }
                let c = Calendar.current.dateComponents([.year, .month, .day], from: w)
                y = (c.year ?? 2000) - 2000; mo = c.month ?? 1; dd = c.day ?? 1
            }
            bytes += [5,
                      UInt8(((y << 2) | (mo >> 2)) & 0xFF),
                      UInt8(((mo << 6) | (dd << 1) | (a.hour >> 4)) & 0xFF),
                      UInt8(((a.hour << 4) | (a.minute >> 2)) & 0xFF),
                      UInt8(((a.minute << 6) | (pos << 3)) & 0xFF),
                      (a.enabled ? 0x80 : 0) | a.repeatMask]
        }
        return bytes
    }

    // MARK: Feature-Bits aus Geräte-Info (Config-Item 17)
    private static let negated: Set<Int> = [18, 23, 256, 294, 582, 592, 593, 597, 602, 604]
    static func feature(_ f: Int, info: [UInt8]?) -> Bool {
        var bit = false
        if let info {
            func fd(_ off: Int, _ idx: Int) -> Bool {
                let bi = off - idx / 8
                return bi >= 0 && bi < info.count && (info[bi] & (1 << (idx % 8))) != 0
            }
            if f < 256 { bit = f <= 31 && fd(9, f) }
            else if f < 512 { bit = (f - 256) <= 47 && fd(37, f - 256) }
            else if info.count >= 40 {
                let i = f - 512, bi = i / 8
                if bi < Int(info[38]) && 39 + bi < info.count { bit = (info[39 + bi] & (1 << (i % 8))) != 0 }
            }
        }
        return negated.contains(f) ? !bit : bit
    }

    // MARK: Verlauf
    /// Läuft über die Blöcke eines Verlaufs-Typs: [count16][minuteTs(4)][interval16] + count × size Bytes.
    static func iterate(_ b: [UInt8], type: UInt8, size: Int, _ fn: (Date, Int, TimeInterval) -> Void) {
        var off = 0
        while off + 8 <= b.count {
            let count = Int(b[off]) << 8 | Int(b[off + 1])
            let base = minuteTs(b, off + 2)
            let iv = Int(b[off + 6]) << 8 | Int(b[off + 7])
            let step: TimeInterval = (type == 16 || type == 7) ? Double(iv) / 1000 : Double(iv) * 60
            off += 8
            for i in 0..<count {
                if off + size > b.count { return }
                fn(base.addingTimeInterval(Double(i) * step), off, step)
                off += size
            }
        }
    }

    static func decodeHistory(type: UInt8, bytes b: [UInt8], info: [UInt8]?, into h: inout HistoryData) -> Int {
        var n = 0
        func point(_ t: Date, _ v: Int) -> Sample { n += 1; return Sample(t: t, v: Double(v)) }
        switch type {
        case 1: // Schritte
            let ext = feature(259, info: info), dur = feature(539, info: info)
            let size = ext ? (dur ? 8 : 6) : 2
            var pts: [StepBlock] = []
            iterate(b, type: 1, size: size) { t, o, step in
                let st = Int(b[o]) << 8 | Int(b[o + 1])
                guard st > 0 else { return }
                // Annahme wie in der Web-App: Strecke in 1/100 km, Kalorien in cal. Mit der Uhranzeige gegenprüfen.
                let dist = ext ? Double(Int(b[o + 2]) << 8 | Int(b[o + 3])) * 10 : 0
                let kcal = ext ? Double(Int(b[o + 4]) << 8 | Int(b[o + 5])) / 1000 : 0
                pts.append(StepBlock(t: t, seconds: max(60, step), steps: st, meters: dist, kcal: kcal)); n += 1
            }
            h.steps.merge(pts, limit: HistoryLimit.steps)
        case 2: // Schlaf
            let neu = feature(268, info: info), rem = feature(523, info: info)
            func stage(_ raw: UInt8) -> SleepStage? {
                var s = raw
                if neu && s == 0 { s = 3 }
                switch s { case 1: return .deep; case 2: return .light; case 3: return .awake; case 4: return rem ? .rem : nil; default: return nil }
            }
            var segs: [SleepSegment] = []
            if !neu {
                iterate(b, type: 2, size: 1) { t, o, _ in
                    if let k = stage(b[o]) { segs.append(SleepSegment(start: t, end: t.addingTimeInterval(60), stage: k)) }
                }
            } else {
                var marks: [(Date, UInt8)] = []
                iterate(b, type: 2, size: 5) { _, o, _ in marks.append((minuteTs(b, o), b[o + 4])) }
                marks.sort { $0.0 < $1.0 }
                for i in marks.indices.dropFirst() {
                    guard let k = stage(marks[i].1) else { continue }
                    let s0 = marks[i - 1].0, e = marks[i].0, len = e.timeIntervalSince(s0)
                    if len <= 0 || len > 8 * 3600 || (k == .awake && len > 3600) { continue }
                    segs.append(SleepSegment(start: s0, end: e, stage: k))
                }
            }
            n = segs.count
            h.sleep.merge(mergeAdjacent(segs), limit: HistoryLimit.sleep)
        case 3:   var p: [Sample] = []; iterate(b, type: 3, size: 1) { t, o, _ in if b[o] > 0 { p.append(point(t, Int(b[o]))) } }; h.hr.merge(p, limit: HistoryLimit.hr)
        case 131: var p: [Sample] = []; iterate(b, type: 131, size: 5) { _, o, _ in if b[o + 4] > 0 { p.append(point(secondTs(b, o), Int(b[o + 4]))) } }; h.hr.merge(p, limit: HistoryLimit.hr)
        case 4:   var p: [Sample] = []; iterate(b, type: 4, size: 1) { t, o, _ in if b[o] > 0 { p.append(point(t, Int(b[o]))) } }; h.spo2.merge(p, limit: HistoryLimit.spo2)
        case 132: var p: [Sample] = []; iterate(b, type: 132, size: 5) { _, o, _ in if b[o + 4] > 0 { p.append(point(secondTs(b, o), Int(b[o + 4]))) } }; h.spo2.merge(p, limit: HistoryLimit.spo2)
        case 18:  var p: [Sample] = []; iterate(b, type: 18, size: 1) { t, o, _ in if b[o] > 0 { p.append(point(t, Int(b[o]))) } }; h.stress.merge(p, limit: HistoryLimit.stress)
        case 146: var p: [Sample] = []; iterate(b, type: 146, size: 5) { _, o, _ in if b[o + 4] > 0 { p.append(point(secondTs(b, o), Int(b[o + 4]))) } }; h.stress.merge(p, limit: HistoryLimit.stress)
        default: break
        }
        return n
    }

    /// Fasst aufeinanderfolgende Minuten gleicher Phase zu einem Abschnitt zusammen (sauberer für Apple Health).
    static func mergeAdjacent(_ segs: [SleepSegment]) -> [SleepSegment] {
        var out: [SleepSegment] = []
        for s in segs.sorted(by: { $0.start < $1.start }) {
            if var last = out.last, last.stage == s.stage, abs(s.start.timeIntervalSince(last.end)) < 1 {
                last.end = s.end; out[out.count - 1] = last
            } else { out.append(s) }
        }
        return out
    }
}
