import CoreGraphics
import Foundation
import Vision

/// Texterkennung auf dem Gerät. Ohne UIKit, damit `tests/laborwerte` sie auch auf dem Mac prüfen kann.
enum LabVision {
    /// Erkannte Textstücke in Bildpunkten, Ursprung oben links.
    /// `tiles`: Danach werden sechs überlappende Ausschnitte noch einmal gelesen. Auf einer ganzen Seite übersieht Vision
    /// kleine, allein stehende Zahlen und Einheiten. Aus den Ausschnitten kommt nur dazu, was auf der Seite fehlt.
    static func words(_ cg: CGImage, tiles: Bool = true) -> [OcrWord]? {
        guard let page = read(cg, split: false) else { return nil }
        guard tiles else { return page }
        var all = page
        let w = Double(cg.width), h = Double(cg.height)
        for row in 0..<3 {
            for col in 0..<2 {
                let r = CGRect(x: w * 0.4 * Double(col), y: h * 0.3 * Double(row), width: w * 0.6, height: h * 0.4).integral
                guard let part = cg.cropping(to: r), let found = read(part, split: true) else { continue }
                let pw = Double(part.width), ph = Double(part.height)
                for f in found {
                    // Am Schnitt angeschnittene Wörter weglassen, außer am echten Bildrand
                    let l = f.cx - f.w / 2, t = f.cy - f.h / 2
                    if (l < 4 && col > 0) || (l + f.w > pw - 4 && col < 1) || (t < 4 && row > 0) || (t + f.h > ph - 4 && row < 2) { continue }
                    var n = f
                    n.cx += Double(r.minX)
                    n.cy += Double(r.minY)
                    if !all.contains(where: { overlap($0, n) }) { all.append(n) }
                }
            }
        }
        return all
    }

    /// Liegen zwei Textstücke aufeinander? Gerechnet entlang der Neigung des breiteren.
    private static func overlap(_ a: OcrWord, _ b: OcrWord) -> Bool {
        let wide = a.w > b.w ? a : b
        let rad = wide.angle * .pi / 180, dx = b.cx - a.cx, dy = b.cy - a.cy
        let along = abs(dx * cos(rad) + dy * sin(rad)), across = abs(dy * cos(rad) - dx * sin(rad))
        return along < (a.w + b.w) / 2 && across < (a.h + b.h) * 0.3
    }

    /// `split`: jedes Wort einzeln statt ganzer Textstücke
    private static func read(_ cg: CGImage, split: Bool) -> [OcrWord]? {
        let r = VNRecognizeTextRequest()
        r.recognitionLevel = .accurate
        r.recognitionLanguages = ["de-DE", "en-US"]
        r.usesLanguageCorrection = false   // sonst werden Kürzel und Zahlen „verbessert“
        guard (try? VNImageRequestHandler(cgImage: cg).perform([r])) != nil else { return nil }
        let w = Double(cg.width), h = Double(cg.height)
        func word(_ text: String, _ o: VNRectangleObservation) -> OcrWord {
            func pt(_ p: CGPoint) -> (x: Double, y: Double) { (Double(p.x) * w, (1 - Double(p.y)) * h) }
            let a = pt(o.topLeft), b = pt(o.topRight), c = pt(o.bottomRight), d = pt(o.bottomLeft)
            let cx: Double = (a.x + b.x + c.x + d.x) / 4, cy: Double = (a.y + b.y + c.y + d.y) / 4
            return OcrWord(text: text, cx: cx, cy: cy, w: hypot(b.x - a.x, b.y - a.y), h: hypot(d.x - a.x, d.y - a.y),
                           angle: atan2(b.y - a.y, b.x - a.x) * 180 / .pi)
        }
        var out: [OcrWord] = []
        for o in r.results ?? [] {
            guard let t = o.topCandidates(1).first else { continue }
            let parts = t.string.split(separator: " ")
            guard split, parts.count > 1 else { out.append(word(t.string, o)); continue }
            for p in parts {
                guard let box = try? t.boundingBox(for: p.startIndex..<p.endIndex) else { continue }
                out.append(word(String(p), box))
            }
        }
        return out
    }
}
