import Foundation
import Vision
import UIKit

/// Erkennt Fitnessgeräte auf Fotos.
/// Standard: kostenlos auf dem iPhone (Apple Vision). Optional: Claude mit eigenem API-Schlüssel (genauer, ca. 1 Cent pro Foto).
enum GymVision {
    struct Match: Identifiable { let equipment: Equipment; let score: Double; var id: String { equipment.id } }

    static var apiKey: String {
        get { UserDefaults.standard.string(forKey: "zeus.claudeKey") ?? "" }
        set { UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "zeus.claudeKey") }
    }

    /// Liefert die wahrscheinlichsten Geräte aus dem Katalog.
    static func identify(_ image: UIImage) async -> (matches: [Match], source: String) {
        let r = await identifyWithTip(image)
        return (r.matches, r.source)
    }

    /// Mit Konto: Erkennung über den DigiFit-Coach (Server, kein eigener Schlüssel nötig), inkl. kurzer Erklärung
    static func identifyWithTip(_ image: UIImage) async -> (matches: [Match], source: String, tip: String) {
        if await Cloud.shared.loggedIn, let jpeg = image.resized(maxSide: 1024).jpegData(compressionQuality: 0.7),
           let r = try? await Cloud.shared.identifyEquipment(jpeg: jpeg),
           let e = Catalog.equipment.first(where: { $0.id == r.id }) {
            return ([Match(equipment: e, score: 1)], "Coach-Erkennung" + (r.name.isEmpty ? "" : ": \(r.name)"), r.tip)
        }
        let m = await identifyLocal(image)
        return (m.matches, m.source, "")
    }

    private static func identifyLocal(_ image: UIImage) async -> (matches: [Match], source: String) {
        if !apiKey.isEmpty, let id = try? await claude(image), let e = Catalog.equipment.first(where: { $0.id == id }) {
            return ([Match(equipment: e, score: 1)], "KI-Erkennung")
        }
        return (onDevice(image), "iPhone-Erkennung")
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

    // MARK: Claude (optional, eigener Schlüssel)
    private static func claude(_ image: UIImage) async throws -> String? {
        let small = image.resized(maxSide: 1024)
        guard let jpeg = small.jpegData(compressionQuality: 0.7) else { return nil }
        let ids = Catalog.equipment.map { "\($0.id) = \($0.name)" }.joined(separator: "\n")
        let body: [String: Any] = [
            "model": "claude-opus-5-5",
            "max_tokens": 2000,
            "output_config": [
                "effort": "low",
                "format": ["type": "json_schema", "schema": [
                    "type": "object", "additionalProperties": false, "required": ["id"],
                    "properties": ["id": ["type": "string", "enum": Catalog.equipment.map(\.id) + ["none"]]]
                ]]
            ],
            "fallbacks": "default",
            "messages": [["role": "user", "content": [
                ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]],
                ["type": "text", "text": "Welches Fitnessgerät ist auf dem Foto? Antworte mit der passenden id aus dieser Liste, oder none:\n\(ids)"]
            ]]]
        ]
        var r = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        r.httpMethod = "POST"
        r.timeoutInterval = 60
        r.setValue("application/json", forHTTPHeaderField: "content-type")
        r.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        r.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        r.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: r)
        guard (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              (json["stop_reason"] as? String) != "refusal",
              let content = json["content"] as? [[String: Any]],
              let text = content.first(where: { $0["type"] as? String == "text" })?["text"] as? String,
              let obj = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
              let id = obj["id"] as? String, id != "none" else { return nil }
        return id
    }
}

extension UIImage {
    func resized(maxSide: CGFloat) -> UIImage {
        let s = max(size.width, size.height)
        guard s > maxSide else { return self }
        let f = maxSide / s, ns = CGSize(width: size.width * f, height: size.height * f)
        return UIGraphicsImageRenderer(size: ns).image { _ in draw(in: CGRect(origin: .zero, size: ns)) }
    }
}
