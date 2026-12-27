import SwiftUI
import MapKit

/// Live-Regenradar auf der Trainingskarte (Deutscher Wetterdienst, CC BY 4.0).
/// Kacheln kommen über die DigiFit-Funktion "radar": die App schickt nur die Kachelnummer (z, x, y) per POST,
/// ohne Anmelde-Token. Der DWD sieht nur unseren Server, nicht dein Gerät.
@MainActor
final class RadarStatus: ObservableObject {
    static let shared = RadarStatus()
    static let key = "run.radar"
    @Published var loadedAt: Date?
    @Published var failed = false
}

final class RadarOverlay: MKTileOverlay {
    /// Das Radar hat etwa 1 km Auflösung; genauer als Zoom 10 holen wir nicht, darüber wird vergrößert.
    static let maxServerZ = 10

    init() {
        super.init(urlTemplate: nil)
        canReplaceMapContent = false
        minimumZ = 4
        maximumZ = 20
        tileSize = CGSize(width: 256, height: 256)
    }

    override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, Error?) -> Void) {
        let shift = max(0, path.z - Self.maxServerZ)
        let z = path.z - shift, x = path.x >> shift, y = path.y >> shift
        Task {
            do {
                let cloud = await Cloud.shared
                let d = try await cloud.anon("/functions/v1/radar", body: ["z": z, "x": x, "y": y])
                await MainActor.run { RadarStatus.shared.loadedAt = Date(); RadarStatus.shared.failed = false }
                guard !d.isEmpty else { result(nil, nil); return }   // keine Radardaten an dieser Stelle
                if shift == 0 { result(d, nil); return }
                result(Self.crop(d, shift: shift, x: path.x, y: path.y), nil)
            } catch {
                await MainActor.run { RadarStatus.shared.failed = true }
                result(nil, nil)
            }
        }
    }

    /// Ausschnitt der gröberen Kachel auf 256 × 256 vergrößern
    private static func crop(_ data: Data, shift: Int, x: Int, y: Int) -> Data? {
        guard let img = UIImage(data: data)?.cgImage else { return nil }
        let n = 1 << shift
        let part = CGFloat(img.width) / CGFloat(n)
        let rect = CGRect(x: CGFloat(x % n) * part, y: CGFloat(y % n) * part, width: part, height: part)
        guard let sub = img.cropping(to: rect.integral) else { return nil }
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256), format: f).pngData { ctx in
            ctx.cgContext.interpolationQuality = .none
            UIImage(cgImage: sub).draw(in: CGRect(x: 0, y: 0, width: 256, height: 256))
        }
    }
}

/// Schalter und Quellenangabe unter der Karte
struct RadarBar: View {
    /// Beim Laufen nur Quelle und Stand, die ganze Erklärung steht vor dem Start
    var short = false
    @AppStorage(RadarStatus.key) private var radar = true
    @ObservedObject private var st = RadarStatus.shared
    @Environment(\.palette) var pal

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: $radar) {
                Label("Regenradar", systemImage: "cloud.rain").font(HUDFont.body(14)).foregroundColor(Palette.text)
            }
            .tint(pal.accent)
            if radar {
                Text(caption).font(HUDFont.body(10)).foregroundColor(Palette.dim)
            }
        }
    }

    private var caption: String {
        var s = "Radar: Deutscher Wetterdienst (CC BY 4.0)" + (short ? "" : ", nur Deutschland und Grenzgebiete")
        if st.failed { s += ". Gerade nicht erreichbar" }
        else if let t = st.loadedAt { s += ". Stand \(t.formatted(date: .omitted, time: .shortened))" }
        return short ? s : s + ". Es geht nur der Kartenausschnitt, nicht dein Standort, ohne Konto-Bezug über den DigiFit-Server."
    }
}
