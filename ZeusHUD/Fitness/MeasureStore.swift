import SwiftUI
import ImageIO

/// Körpermaße (measures.json). Bleiben wie die Stimmung nur auf dem iPhone: nie hochgeladen, nicht in der Sicherungsliste, nicht an die KI. Der Umzug nimmt sie mit.
@MainActor
final class MeasureStore: ObservableObject {
    static let shared = MeasureStore()
    @Published private(set) var log: [Measures.Entry] = Storage.load("measures.json", as: [Measures.Entry].self) ?? []
    func set(_ l: [Measures.Entry]) { log = l; Storage.save(l, "measures.json") }

    init() {
        #if targetEnvironment(simulator)
        // Für Bilder (Startwert -neues.demo YES), wird nicht gespeichert
        if GoodStore.demo {
            let t = GoodStore.number(Date())
            for (i, x) in [70, 56, 42, 28, 14, 7].enumerated() { log = Measures.put(log, t - x, ["waist": 90 - Double(i) * 0.8, "hip": 104 - Double(i) * 0.4]) }
            log = Measures.put(log, t, ["waist": 84.5, "arm": 32])
        }
        #endif
    }
}

/// Fortschrittsfotos als JPEG im Ordner „koerperfotos“ der App. Der Name sagt alles: Tagesnummer, Strich, Zeitpunkt des Speicherns.
/// Sie gehen nie auf den Server und nie an die KI, sind von der iCloud-Sicherung ausgenommen und nicht in der Umzugsdatei. Bei gesperrtem iPhone sind sie verschlüsselt.
@MainActor
final class ProgressPhotos: ObservableObject {
    struct Photo: Identifiable, Equatable, Sendable {
        let d: Int, t: Int
        var id: Int { t }
        var name: String { "\(d)-\(t).jpg" }
        init(d: Int, t: Int) { self.d = d; self.t = t }
        init?(name: String) {
            let p = name.hasSuffix(".jpg") ? name.dropLast(4).split(separator: "-").compactMap { Int($0) } : []
            guard p.count == 2 else { return nil }
            d = p[0]; t = p[1]
        }
    }

    static let shared = ProgressPhotos()
    nonisolated static let folder = "koerperfotos"
    nonisolated static var dir: URL { Storage.url(folder) }
    /// Ältestes Foto zuerst
    @Published private(set) var list: [Photo] = []

    init() {
        load()
        #if targetEnvironment(simulator)
        if GoodStore.demo, list.isEmpty { Task { await demo() } }
        #endif
    }

    func load() {
        list = ((try? FileManager.default.contentsOfDirectory(atPath: Self.dir.path)) ?? []).compactMap(Photo.init(name:)).sorted { ($0.d, $0.t) < ($1.d, $1.t) }
    }

    /// Verkleinert und ohne Metadaten wie den Aufnahmeort. nil, wenn der Platz nicht reicht
    func add(_ image: UIImage, _ d: Int) async -> Photo? {
        let p = Photo(d: d, t: Int(Date().timeIntervalSince1970 * 1000))
        let ok = await Task.detached(priority: .userInitiated) { () -> Bool in
            var dir = Self.dir
            guard let data = LabPhoto.upright(image, 1400)?.jpegData(compressionQuality: 0.85),
                  (try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)) != nil else { return false }
            var v = URLResourceValues(); v.isExcludedFromBackup = true
            // Lässt sich der Ordner nicht aus der Sicherung nehmen, wird auch kein Foto gespeichert
            guard (try? dir.setResourceValues(v)) != nil else { return false }
            return (try? data.write(to: dir.appendingPathComponent(p.name), options: [.atomic, .completeFileProtection])) != nil
        }.value
        guard ok else { return nil }
        load()
        return p
    }

    /// Anderes Datum, liefert das Foto unter seinem neuen Namen
    func move(_ p: Photo, _ d: Int) -> Photo {
        let n = Photo(d: d, t: p.t)
        guard n != p, (try? FileManager.default.moveItem(at: Self.url(p), to: Self.url(n))) != nil else { return p }
        load()
        return n
    }
    func remove(_ p: Photo) { try? FileManager.default.removeItem(at: Self.url(p)); load() }

    nonisolated static func url(_ p: Photo) -> URL { dir.appendingPathComponent(p.name) }

    /// Verkleinert geladen, längste Seite höchstens `side` Pixel
    nonisolated static func image(_ p: Photo, _ side: Int) async -> UIImage? {
        let url = url(p)
        return await Task.detached(priority: .userInitiated) { () -> UIImage? in
            let o = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: side] as [CFString: Any]
            guard let s = CGImageSourceCreateWithURL(url as CFURL, nil), let cg = CGImageSourceCreateThumbnailAtIndex(s, 0, o as CFDictionary) else { return nil }
            return UIImage(cgImage: cg)
        }.value
    }

    #if targetEnvironment(simulator)
    /// Gezeichnete Figuren für Bilder
    private func demo() async {
        let t = GoodStore.number(Date())
        for (d, c) in [(t - 70, UIColor.systemBlue), (t - 30, .systemGreen), (t, .systemPurple)] {
            let i = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 400)).image { x in
                c.setFill(); x.fill(CGRect(x: 0, y: 0, width: 300, height: 400)); UIColor.white.setFill()
                x.cgContext.fillEllipse(in: CGRect(x: 110, y: 60, width: 80, height: 80)); x.fill(CGRect(x: 100, y: 150, width: 100, height: 180))
            }
            _ = await add(i, d)
        }
    }
    #endif
}
