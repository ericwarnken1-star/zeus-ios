import Foundation
import Vision
import UIKit

/// Erkennt Fitnessgeräte auf Fotos.
/// Mit Konto und KI-Einwilligung über den DigiFit-Coach, sonst kostenlos auf dem iPhone (Apple Vision).
enum GymVision {
    struct Match: Identifiable { let equipment: Equipment; let score: Double; var id: String { equipment.id } }

    /// Früher konnte ein eigener Claude-Schlüssel eingetragen werden. Der wird jetzt entfernt.
    static func removeOldKey() { UserDefaults.standard.removeObject(forKey: "zeus.claudeKey") }

    /// Liefert die wahrscheinlichsten Geräte aus dem Katalog.
    static func identify(_ image: UIImage) async -> (matches: [Match], source: String) {
        let r = await identifyWithTip(image)
        return (r.matches, r.source)
    }

    /// Mit Konto: Erkennung über den DigiFit-Coach (Server, kein eigener Schlüssel nötig), inkl. kurzer Erklärung
    static func identifyWithTip(_ image: UIImage) async -> (matches: [Match], source: String, tip: String) {
        if await Cloud.shared.loggedIn, await Consent.shared.ai, let jpeg = image.resized(maxSide: 1024).jpegData(compressionQuality: 0.7),
           let r = try? await Cloud.shared.identifyEquipment(jpeg: jpeg),
           let e = Catalog.equipment.first(where: { $0.id == r.id }) {
            return ([Match(equipment: e, score: 1)], "Coach-Erkennung" + (r.name.isEmpty ? "" : ": \(r.name)"), r.tip)
        }
        let m = await identifyLocal(image)
        return (m.matches, m.source, "")
    }

    private static func identifyLocal(_ image: UIImage) async -> (matches: [Match], source: String) {
        return (onDevice(image.upright(maxSide: 1024)), "iPhone-Erkennung")
    }

    // MARK: Apple Vision (auf dem Gerät)
    static func onDevice(_ image: UIImage) -> [Match] {
        guard let cg = image.cgImage else { return [] }
        let req = VNClassifyImageRequest()
        try? VNImageRequestHandler(cgImage: cg, orientation: .up).perform([req])
        let labels = (req.results ?? []).filter { $0.confidence > 0.01 }.map { ($0.identifier.replacingOccurrences(of: "_", with: " ").lowercased(), Double($0.confidence)) }
        var scores: [String: Double] = [:]
        for (label, conf) in labels {
            for e in Catalog.equipment where e.keywords.contains(where: { label.contains($0) || $0.contains(label) }) {
                scores[e.id, default: 0] += conf
            }
        }
        return scores.sorted { $0.value > $1.value }.prefix(5).compactMap { k, v in
            Catalog.equipment.first { $0.id == k }.map { Match(equipment: $0, score: v) }
        }
    }

}

extension UIImage {
    func resized(maxSide: CGFloat) -> UIImage {
        let s = max(size.width, size.height)
        guard s > maxSide else { return self }
        let f = maxSide / s, ns = CGSize(width: size.width * f, height: size.height * f)
        // Ohne festen Maßstab zeichnet iOS in Bildschirm-Auflösung (3-fach), dann ist das Foto dem Server oft zu groß
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        return UIGraphicsImageRenderer(size: ns, format: fmt).image { _ in draw(in: CGRect(origin: .zero, size: ns)) }
    }
    /// Hochkant-Fotos liegen im Speicher quer. Für die Erkennung wirklich aufrecht drehen.
    func upright(maxSide: CGFloat) -> UIImage {
        let f = min(1, maxSide / max(size.width, size.height)), ns = CGSize(width: size.width * f, height: size.height * f)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        return UIGraphicsImageRenderer(size: ns, format: fmt).image { _ in draw(in: CGRect(origin: .zero, size: ns)) }
    }
}
