import Foundation

/// Routen aussuchen, Regeln ohne Oberfläche. Vorlage: Web js/ui-routen.js, Android fitness/RouteFind.kt. Prüfung: tests/routen
enum RouteFind {
    struct Kind: Identifiable { let id: String?; let name: String }
    struct Length: Equatable { let km: ClosedRange<Double>; let name: String }

    static let kinds = [Kind(id: nil, name: "Alle"), Kind(id: "run", name: "Laufen"), Kind(id: "cycle", name: "Rad"), Kind(id: "hike", name: "Wandern"), Kind(id: "kayak", name: "Paddeln")]
    private static let any = 100_000.0

    /// Längen in km. Mit dem Rad ist man weiter unterwegs.
    static func lengths(_ kind: String?) -> [Length] {
        kind == "cycle"
            ? [Length(km: 0...20, name: "bis 20 km"), Length(km: 20...40, name: "20–40 km"), Length(km: 40...80, name: "40–80 km"), Length(km: 80...any, name: "über 80 km")]
            : [Length(km: 0...5, name: "bis 5 km"), Length(km: 5...10, name: "5–10 km"), Length(km: 10...20, name: "10–20 km"), Length(km: 20...any, name: "über 20 km")]
    }

    private static let foot: Set<String> = ["run", "walk", "hike", "trail"], bike: Set<String> = ["cycle", "mtb"]
    static func onFoot(_ kind: String) -> Bool { foot.contains(kind) }
    static func byBike(_ kind: String) -> Bool { bike.contains(kind) }

    /// Zählt die Zeit mit dieser Sportart? Zu Fuß gegen zu Fuß, Rad gegen Rad, E-Bike nicht gegen Rad.
    static func fair(_ kind: String, _ sport: String) -> Bool {
        foot.contains(kind) ? foot.contains(sport) : bike.contains(kind) ? bike.contains(sport) : true
    }

    static func text(id: String, title: String, meters: Double, kind: String, place: String?, site: String) -> String {
        let km = String(format: "%.1f", locale: Locale(identifier: "de_DE"), (meters / 100).rounded() / 10)
        let go = kind == "cycle" ? "Fährst" : kind == "run" ? "Läufst" : "Kommst"
        return "\(title), \(km) km\(place.map { " bei \($0)" } ?? ""). \(go) du mit?\n\(site)/app/#route=\(id)"
    }
}
