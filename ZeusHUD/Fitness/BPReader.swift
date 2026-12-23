import Foundation

/// Liest Blutdruckwerte aus einem Foto des Messgeräts. Läuft ganz auf dem Gerät, ohne Server und ohne fremde Bibliothek.
///
/// Zwei kleine neuronale Netze (Gewichte in `bp-reader.bin`):
/// 1. Der Finder sucht die drei Zeilen SYS, DIA und PULS im Bild (auch gedreht).
/// 2. Der Leser entziffert die Siebensegment-Ziffern jeder Zeile.
/// Der gleiche Ablauf steckt in der Android-App (fitness/BpReader.kt). Änderungen immer in beiden machen.
/// Die Datei braucht nur Foundation, damit sie sich auch ohne iPhone testen lässt.
struct BPReading: Equatable {
    struct Field: Equatable {
        var value: Int?
        /// 0…1. Unter `BPReader.sure` bittet die App ausdrücklich um Kontrolle.
        var confidence: Double
        var isSure: Bool { value != nil && confidence >= BPReader.sure }
    }
    var sys: Field
    var dia: Field
    var pulse: Field
    var isEmpty: Bool { sys.value == nil && dia.value == nil }
}

/// Graubild, Zeile für Zeile, 0…255
struct GrayImage {
    let w: Int, h: Int
    var px: [Float]

    /// Halbe Größe (Mittel aus 2 × 2 Pixeln)
    func half() -> GrayImage {
        let nw = max(1, w / 2), nh = max(1, h / 2)
        var o = [Float](repeating: 0, count: nw * nh)
        for y in 0..<nh {
            let y0 = min(h - 1, y * 2) * w, y1 = min(h - 1, y * 2 + 1) * w
            for x in 0..<nw {
                let x0 = min(w - 1, x * 2), x1 = min(w - 1, x * 2 + 1)
                o[y * nw + x] = (px[y0 + x0] + px[y0 + x1] + px[y1 + x0] + px[y1 + x1]) * 0.25
            }
        }
        return GrayImage(w: nw, h: nh, px: o)
    }
}

struct BPPoint: Equatable {
    var x: Double, y: Double
    static func + (a: BPPoint, b: BPPoint) -> BPPoint { BPPoint(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: BPPoint, b: BPPoint) -> BPPoint { BPPoint(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: BPPoint, f: Double) -> BPPoint { BPPoint(x: a.x * f, y: a.y * f) }
    var len: Double { (x * x + y * y).squareRoot() }
}

final class BPReader {
    static let sure = 0.65
    static let detSize = 256, stride = 8
    static let rowW = 96, rowH = 48

    /// Zeile im Bild: Mitte, halbe Breite (Richtung rechts), halbe Höhe (Richtung unten)
    struct Row { var kind: Int; var score: Double; var c: BPPoint; var u: BPPoint; var v: BPPoint }

    private let weights: [Float]
    init?(data: Data) {
        guard data.count == BPReader.weightCount * 2 else { return nil }
        var w = [Float](repeating: 0, count: BPReader.weightCount)
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            for i in 0..<w.count { w[i] = BPReader.half(UInt16(raw[i * 2]) | (UInt16(raw[i * 2 + 1]) << 8)) }
        }
        weights = w
    }

    /// 16-Bit-Gleitkomma nach Float
    static func half(_ b: UInt16) -> Float {
        let sign: Float = b & 0x8000 != 0 ? -1 : 1
        let e = Int(b >> 10) & 0x1F, m = Float(b & 0x3FF)
        if e == 0 { return sign * m * Float(sign: .plus, exponent: -24, significand: 1) }
        return sign * (1 + m / 1024) * Float(sign: .plus, exponent: e - 15, significand: 1)
    }

    // MARK: Netze

    struct Tensor { var c: Int, h: Int, w: Int; var d: [Float] }
    private struct Layer { let i: Int, o: Int, kh: Int, kw: Int, sh: Int, sw: Int, ph: Int, pw: Int
        var count: Int { i * o * kh * kw + o } }
    private static func l(_ i: Int, _ o: Int, _ k: Int = 3, _ s: Int = 1) -> Layer {
        Layer(i: i, o: o, kh: k, kw: k, sh: s, sw: s, ph: k / 2, pw: k / 2)
    }
    /// Reihenfolge wie in der Gewichtsdatei
    private static let det: [Layer] = [l(1, 16, 3, 2), l(16, 24, 3, 2), l(24, 24), l(24, 48, 3, 2), l(48, 48),
                                       l(48, 80, 3, 2), l(80, 80), l(80, 112, 3, 2), l(112, 112), l(112, 112),
                                       l(112, 48, 1), l(80, 48, 1), l(48, 48), l(48, 48, 1), l(48, 64), l(64, 9, 1)]
    private static let rec: [Layer] = [l(1, 16, 3, 2), l(16, 24), l(24, 32, 3, 2), l(32, 48),
                                       Layer(i: 48, o: 64, kh: 3, kw: 3, sh: 2, sw: 1, ph: 1, pw: 1), l(64, 64),
                                       Layer(i: 64, o: 64, kh: 3, kw: 3, sh: 2, sw: 1, ph: 1, pw: 1),
                                       Layer(i: 64, o: 96, kh: 3, kw: 1, sh: 1, sw: 1, ph: 0, pw: 0), l(96, 11, 1)]
    static let weightCount = (det + rec).reduce(0) { $0 + $1.count }

    private func conv(_ x: Tensor, _ l: Layer, _ off: inout Int, relu: Bool = true) -> Tensor {
        let oh = (x.h + 2 * l.ph - l.kh) / l.sh + 1, ow = (x.w + 2 * l.pw - l.kw) / l.sw + 1
        var out = [Float](repeating: 0, count: l.o * oh * ow)
        let start = off
        off += l.count
        x.d.withUnsafeBufferPointer { src in
            weights.withUnsafeBufferPointer { wt in
                out.withUnsafeMutableBufferPointer { dst in
                    let bias = start + l.o * l.i * l.kh * l.kw
                    for o in 0..<l.o {
                        let ob = o * oh * ow
                        let b = wt[bias + o]
                        for k in 0..<(oh * ow) { dst[ob + k] = b }
                        for i in 0..<l.i {
                            let ib = i * x.h * x.w
                            let wb = start + (o * l.i + i) * l.kh * l.kw
                            for ky in 0..<l.kh {
                                for kx in 0..<l.kw {
                                    let f = wt[wb + ky * l.kw + kx]
                                    // gültiger Bereich der Ausgabespalten: 0 ≤ ox·sw + kx − pw < w
                                    let lo = max(0, (l.pw - kx + l.sw - 1) / l.sw)
                                    let hi = min(ow - 1, (x.w - 1 + l.pw - kx) / l.sw)
                                    if hi < lo { continue }
                                    for oy in 0..<oh {
                                        let sy = oy * l.sh + ky - l.ph
                                        if sy < 0 || sy >= x.h { continue }
                                        let s = src.baseAddress! + ib + sy * x.w + kx - l.pw
                                        let d = dst.baseAddress! + ob + oy * ow
                                        if l.sw == 1 { for ox in lo...hi { d[ox] += f * s[ox] } }
                                        else { for ox in lo...hi { d[ox] += f * s[ox * l.sw] } }
                                    }
                                }
                            }
                        }
                        if relu { for k in 0..<(oh * ow) where dst[ob + k] < 0 { dst[ob + k] = 0 } }
                    }
                }
            }
        }
        return Tensor(c: l.o, h: oh, w: ow, d: out)
    }

    /// Verdoppelt `a` (nächster Nachbar) und addiert `b`
    private func upAdd(_ a: Tensor, _ b: Tensor) -> Tensor {
        var r = b
        for c in 0..<b.c { for y in 0..<b.h { for x in 0..<b.w {
            r.d[(c * b.h + y) * b.w + x] += a.d[(c * a.h + y / 2) * a.w + x / 2]
        } } }
        return r
    }

    func detect(_ input: [Float]) -> Tensor {
        var off = 0
        let L = BPReader.det
        var x = Tensor(c: 1, h: BPReader.detSize, w: BPReader.detSize, d: input)
        for k in 0..<5 { x = conv(x, L[k], &off) }
        let a = x
        for k in 5..<7 { x = conv(x, L[k], &off) }
        let b = x
        for k in 7..<10 { x = conv(x, L[k], &off) }
        let l5 = conv(x, L[10], &off), l4 = conv(b, L[11], &off)
        let m4 = conv(upAdd(l5, l4), L[12], &off)
        let l3 = conv(a, L[13], &off)
        let m3 = conv(upAdd(m4, l3), L[14], &off)
        return conv(m3, L[15], &off, relu: false)
    }

    func recognize(_ input: [Float]) -> Tensor {
        var off = BPReader.det.reduce(0) { $0 + $1.count }
        var x = Tensor(c: 1, h: BPReader.rowH, w: BPReader.rowW, d: input)
        for (k, l) in BPReader.rec.enumerated() { x = conv(x, l, &off, relu: k < BPReader.rec.count - 1) }
        return x
    }

    // MARK: Bildausschnitte

    static func pyramid(_ g: GrayImage) -> [GrayImage] {
        var p = [g]
        while min(p.last!.w, p.last!.h) > 32 && p.count < 7 { p.append(p.last!.half()) }
        return p
    }

    /// Ausschnitt mit Mitte c und Halbachsen u (rechts), v (unten), auf w × h gebracht und normiert
    static func sample(_ pyr: [GrayImage], c: BPPoint, u: BPPoint, v: BPPoint, w: Int, h: Int) -> [Float] {
        let step = max(u.len * 2 / Double(w), v.len * 2 / Double(h))
        var level = 0
        while level + 1 < pyr.count && step / Double(1 << (level + 1)) >= 0.75 { level += 1 }
        let g = pyr[level], f = 1 / Double(1 << level)
        var o = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            let b = (Double(y) + 0.5) / Double(h) * 2 - 1
            for x in 0..<w {
                let a = (Double(x) + 0.5) / Double(w) * 2 - 1
                let sx = min(Double(g.w - 1), max(0, (c.x + u.x * a + v.x * b) * f - 0.5))
                let sy = min(Double(g.h - 1), max(0, (c.y + u.y * a + v.y * b) * f - 0.5))
                let x0 = Int(sx), y0 = Int(sy), x1 = min(g.w - 1, x0 + 1), y1 = min(g.h - 1, y0 + 1)
                let tx = Float(sx - Double(x0)), ty = Float(sy - Double(y0))
                let top = g.px[y0 * g.w + x0] * (1 - tx) + g.px[y0 * g.w + x1] * tx
                let bot = g.px[y1 * g.w + x0] * (1 - tx) + g.px[y1 * g.w + x1] * tx
                o[y * w + x] = top * (1 - ty) + bot * ty
            }
        }
        var mean: Float = 0
        for p in o { mean += p }
        mean /= Float(o.count)
        var va: Float = 0
        for p in o { va += (p - mean) * (p - mean) }
        let sd = (va / Float(o.count)).squareRoot() + 8
        for i in o.indices { o[i] = (o[i] - mean) / sd }
        return o
    }

    // MARK: Zeilen finden

    /// Beste Zeilen im Ausschnitt (quadratisch, Mitte c, Halbachse u nach rechts), zurückgerechnet ins Foto
    func rows(_ pyr: [GrayImage], c: BPPoint, u: BPPoint) -> [Row] {
        let v = BPPoint(x: -u.y, y: u.x), S = BPReader.detSize
        let t = detect(BPReader.sample(pyr, c: c, u: u, v: v, w: S, h: S))
        let n = t.w, half = Double(S) / 2
        func at(_ ch: Int, _ y: Int, _ x: Int) -> Float { t.d[(ch * n + y) * n + x] }
        var found: [Row] = []
        for k in 0..<3 { for y in 0..<n { for x in 0..<n {
            let s = at(k, y, x)
            if s < -1.4 { continue }
            var peak = true
            for dy in -1...1 { for dx in -1...1 where peak && (dy != 0 || dx != 0) {
                let yy = y + dy, xx = x + dx
                if yy >= 0, xx >= 0, yy < n, xx < n, at(k, yy, xx) > s { peak = false }
            } }
            if !peak { continue }
            let px = (Double(x) + 0.5 + Double(at(3, y, x))) * Double(BPReader.stride) / half - 1
            let py = (Double(y) + 0.5 + Double(at(4, y, x))) * Double(BPReader.stride) / half - 1
            func vec(_ a: Int) -> BPPoint {
                let q = Double(BPReader.stride) / half
                return u * (Double(at(a, y, x)) * q) + v * (Double(at(a + 1, y, x)) * q)
            }
            found.append(Row(kind: k, score: 1 / (1 + exp(-Double(s))), c: c + u * px + v * py, u: vec(5), v: vec(7)))
        } } }
        return found
    }

    /// Wählt SYS, DIA und PULS, die zusammengehören (manche Geräte zeigen zwei Messungen nebeneinander)
    static func pick(_ all: [Row]) -> (rows: [Row], score: Double) {
        func top(_ k: Int) -> [Row] { Array(all.filter { $0.kind == k }.sorted { $0.score > $1.score }.prefix(3)) }
        var best: (rows: [Row], score: Double) = ([], 0)
        for s in top(0).map(Optional.some) + [nil] { for d in top(1).map(Optional.some) + [nil] { for p in top(2).map(Optional.some) + [nil] {
            let r = [s, d, p].compactMap { $0 }
            if r.isEmpty { continue }
            var sc = r.reduce(0) { $0 + $1.score }
            let size = r.map(\.v.len).max()! * 2
            for i in 0..<r.count { for j in (i + 1)..<max(i + 1, r.count) {
                let dist = (r[i].c - r[j].c).len / max(size, 1e-6)
                if dist < 0.45 { sc -= 1 }              // zwei Namen für dieselbe Zeile
                sc -= max(0, dist - 1.2) * 0.12         // weit auseinander
            } }
            if let s, let d { sc -= abs(log(max(s.v.len, 1e-6) / max(d.v.len, 1e-6))) * 0.5 }
            if sc > best.score { best = (r, sc) }
        } } }
        return best
    }

    // MARK: Ziffern lesen

    /// Text und Wahrscheinlichkeit einer Zeile (CTC: Klasse 0 = leer)
    func text(_ pyr: [GrayImage], _ r: Row, mx: Double, my: Double) -> (String, Double) {
        let t = recognize(BPReader.sample(pyr, c: r.c, u: r.u * (1 + 2 * mx), v: r.v * (1 + 2 * my), w: BPReader.rowW, h: BPReader.rowH))
        var s = "", last = 0, p = 1.0
        for x in 0..<t.w {
            var bi = 0, m = -Float.infinity
            for c in 0..<t.c where t.d[c * t.w + x] > m { m = t.d[c * t.w + x]; bi = c }
            var sum = 0.0
            for c in 0..<t.c { sum += exp(Double(t.d[c * t.w + x] - m)) }
            p = min(p, 1 / sum)
            if bi != 0 && bi != last { s += String(bi - 1) }
            last = bi
        }
        return (s, p)
    }

    /// Erlaubte Bereiche. Alles andere ist sicher falsch gelesen.
    static let ranges: [ClosedRange<Int>] = [50...280, 25...180, 25...240]

    func field(_ pyr: [GrayImage], _ row: Row?, kind: Int) -> BPReading.Field {
        guard let row else { return .init(value: nil, confidence: 0) }
        // Drei leicht verschiedene Ausschnitte: nur wenn sie übereinstimmen, gilt der Wert als sicher
        var votes: [Int: Double] = [:]
        for (mx, my) in [(0.10, 0.12), (0.05, 0.05), (0.15, 0.20)] {
            let (s, p) = text(pyr, row, mx: mx, my: my)
            if let v = Int(s), s.count <= 3, !s.hasPrefix("0"), BPReader.ranges[kind].contains(v) { votes[v, default: 0] += p / 3 }
        }
        guard let b = votes.max(by: { ($0.value, -$0.key) < ($1.value, -$1.key) }) else { return .init(value: nil, confidence: 0) }
        return .init(value: b.key, confidence: min(b.value, row.score * 1.6))
    }

    // MARK: Ablauf

    func read(_ g: GrayImage) -> BPReading {
        let pyr = BPReader.pyramid(g)
        let mid = BPPoint(x: Double(g.w) / 2, y: Double(g.h) / 2), r = Double(max(g.w, g.h)) / 2
        // 1. ganzes Bild in vier Lagen (Fotos von oben haben oft eine falsche Drehung)
        var best: (rows: [Row], score: Double) = ([], 0)
        for u in [BPPoint(x: r, y: 0), BPPoint(x: 0, y: r), BPPoint(x: -r, y: 0), BPPoint(x: 0, y: -r)] {
            let p = BPReader.pick(rows(pyr, c: mid, u: u))
            if p.score > best.score { best = p }
        }
        // 2. näher heran und gerade gerückt, zweimal
        for _ in 0..<2 {
            guard !best.rows.isEmpty else { break }
            var dir = BPPoint(x: 0, y: 0)
            for q in best.rows { dir = dir + q.u * (1 / max(q.u.len, 1e-6)) }
            guard dir.len > 0.1 else { break }
            let e = dir * (1 / dir.len), f = BPPoint(x: -e.y, y: e.x)
            var lo = BPPoint(x: .infinity, y: .infinity), hi = BPPoint(x: -.infinity, y: -.infinity)
            for q in best.rows { for (a, b) in [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)] {
                let k = q.c + q.u * a + q.v * b, x = k.x * e.x + k.y * e.y, y = k.x * f.x + k.y * f.y
                lo = BPPoint(x: min(lo.x, x), y: min(lo.y, y)); hi = BPPoint(x: max(hi.x, x), y: max(hi.y, y))
            } }
            let m = (lo + hi) * 0.5
            // Fehlt eine Zeile, bleibt mehr Platz, damit sie noch ins Bild passt
            let ext = max(hi.x - lo.x, hi.y - lo.y) / 2 / (best.rows.count == 3 ? 0.68 : 0.42)
            let p = BPReader.pick(rows(pyr, c: e * m.x + f * m.y, u: e * ext))
            if p.rows.count >= best.rows.count { best = p } else { break }
        }
        func row(_ k: Int) -> Row? { best.rows.first { $0.kind == k } }
        var s = field(pyr, row(0), kind: 0), d = field(pyr, row(1), kind: 1)
        var p = field(pyr, row(2), kind: 2)
        if let a = s.value, let b = d.value, a <= b { s.confidence = min(s.confidence, 0.2); d.confidence = min(d.confidence, 0.2) }
        // Fehlt SYS oder DIA, können die übrigen Zeilen vertauscht sein: nie als sicher ausgeben
        if s.value == nil || d.value == nil {
            s.confidence = min(s.confidence, 0.5); d.confidence = min(d.confidence, 0.5); p.confidence = min(p.confidence, 0.5)
        }
        return BPReading(sys: s, dia: d, pulse: p)
    }
}
