import CoreGraphics
import Foundation
import Vision

/// Texterkennung auf dem Gerät. Ohne UIKit, damit `tests/laborwerte` sie auch auf dem Mac prüfen kann.
enum LabVision {
    /// Erkannte Textstücke in Bildpunkten, Ursprung oben links
    static func words(_ cg: CGImage) -> [OcrWord]? {
        let r = VNRecognizeTextRequest()
        r.recognitionLevel = .accurate
        r.recognitionLanguages = ["de-DE", "en-US"]
        r.usesLanguageCorrection = false   // sonst werden Kürzel und Zahlen „verbessert“
        guard (try? VNImageRequestHandler(cgImage: cg).perform([r])) != nil else { return nil }
        let w = Double(cg.width), h = Double(cg.height)
        return (r.results ?? []).compactMap { o in
            guard let t = o.topCandidates(1).first?.string else { return nil }
            func pt(_ p: CGPoint) -> (x: Double, y: Double) { (Double(p.x) * w, (1 - Double(p.y)) * h) }
            let a = pt(o.topLeft), b = pt(o.topRight), c = pt(o.bottomRight), d = pt(o.bottomLeft)
            return OcrWord(text: t, cx: (a.x + b.x + c.x + d.x) / 4, cy: (a.y + b.y + c.y + d.y) / 4,
                           w: hypot(b.x - a.x, b.y - a.y), h: hypot(d.x - a.x, d.y - a.y), angle: atan2(b.y - a.y, b.x - a.x) * 180 / .pi)
        }
    }
}
