import Foundation

/// Punkt einer gezeichneten oder gelaufenen Route, t in Millisekunden
struct RoutePoint: Equatable {
    var lat, lon: Double
    var t: Int64 = 0
}

/// Eigene Routen zeichnen: Punkte tippen oder mit dem Finger malen. Reine Regeln ohne Karte, Speicher und Netz.
/// Vorlage: js/routenbau.js im Web, dieselben Testfälle unter tests/routen.
/// Gezeichnet wird in Schritten, damit „Rückgängig“ immer das Letzte zurücknimmt.
enum RouteDraw {
    typealias Steps = [[RoutePoint]]
    static let most = 3000
    private static let earth = 6371008.8, rad = Double.pi / 180

    private static func r6(_ v: Double) -> Double { (v * 1e6 + 0.5).rounded(.down) / 1e6 }
    private static func cut(_ p: RoutePoint) -> RoutePoint { RoutePoint(lat: r6(p.lat), lon: r6(p.lon)) }

    /// Entfernung in Metern
    static func dist(_ a: RoutePoint, _ b: RoutePoint) -> Double {
        let x = sin((b.lat - a.lat) * rad / 2), y = sin((b.lon - a.lon) * rad / 2)
        return 2 * earth * asin(min(1, (x * x + cos(a.lat * rad) * cos(b.lat * rad) * y * y).squareRoot()))
    }
    static func length(_ l: [RoutePoint]) -> Double { zip(l, l.dropFirst()).reduce(0) { $0 + dist($1.0, $1.1) } }
    static func line(_ steps: Steps) -> [RoutePoint] { steps.flatMap { $0 } }

    /// Neuer Schritt, solange die Route nicht zu viele Punkte hat
    private static func add(_ steps: Steps, _ pts: [RoutePoint]) -> Steps {
        pts.isEmpty || steps.reduce(0, { $0 + $1.count }) + pts.count > most ? steps : steps + [pts]
    }
    /// Ein Tipp auf die Karte. Zweimal fast dieselbe Stelle zählt einmal.
    static func tap(_ steps: Steps, _ p: RoutePoint) -> Steps {
        if let last = line(steps).last, dist(last, p) < 2 { return steps }
        return add(steps, [cut(p)])
    }
    /// Abstand von p zur Strecke a-b in Metern, auf kurzen Wegen genau genug
    private static func off(_ p: RoutePoint, _ a: RoutePoint, _ b: RoutePoint) -> Double {
        let k = rad * earth, c = cos(a.lat * rad)
        let bx = (b.lon - a.lon) * k * c, by = (b.lat - a.lat) * k, px = (p.lon - a.lon) * k * c, py = (p.lat - a.lat) * k
        let q = bx * bx + by * by, t = q > 0 ? min(1, max(0, (px * bx + py * by) / q)) : 0
        return hypot(px - t * bx, py - t * by)
    }
    /// Gemalte Linie ausdünnen: Punkte weglassen, die weniger als tol Meter neben der Linie liegen (Douglas-Peucker)
    static func thin(_ l: [RoutePoint], _ tol: Double) -> [RoutePoint] {
        guard l.count > 2 else { return l }
        var keep: Set<Int> = [0, l.count - 1], todo = [(0, l.count - 1)]
        while let (a, b) = todo.popLast() {
            var at = -1, far = tol
            for i in stride(from: a + 1, to: b, by: 1) { let d = off(l[i], l[a], l[b]); if d > far { far = d; at = i } }
            if at > 0 { keep.insert(at); todo += [(a, at), (at, b)] }
        }
        return keep.sorted().map { l[$0] }
    }
    /// Mit dem Finger gemalt. tol: wie viele Meter ein Finger ungenau ist, je nach Kartenausschnitt
    static func stroke(_ steps: Steps, _ pts: [RoutePoint], _ tol: Double) -> Steps {
        guard pts.count > 1, length(pts) >= 10 else { return steps }
        return add(steps, thin(pts, min(25, max(3, tol))).map(cut))
    }
    static func undo(_ steps: Steps) -> Steps { Array(steps.dropLast()) }
    /// Geht es noch „Zurück zum Start“ oder „Gleicher Weg zurück“?
    static func open(_ steps: Steps) -> Bool {
        let l = line(steps)
        guard l.count > 1, let a = l.first, let b = l.last else { return false }
        return dist(a, b) >= 20
    }
    static func close(_ steps: Steps) -> Steps { open(steps) ? add(steps, Array(line(steps).prefix(1))) : steps }
    static func back(_ steps: Steps) -> Steps { open(steps) ? add(steps, line(steps).dropLast().reversed()) : steps }
    /// Gespeicherte Route weiter bearbeiten: „Rückgängig“ nimmt Punkt für Punkt weg
    static func split(_ l: [RoutePoint]) -> Steps { l.map { [$0] } }

    /// Zwischenpunkte einfügen, höchstens 25 m auseinander. Ohne sie ließe sich eine getippte Route weder werten noch am Anfang und Ende kürzen.
    static func dense(_ l: [RoutePoint]) -> [RoutePoint] {
        let step = max(25, length(l) / 900)
        var out: [RoutePoint] = []
        for (i, p) in l.enumerated() {
            if i > 0 {
                let a = l[i - 1], n = Int((dist(a, p) / step).rounded(.up))
                for k in stride(from: 1, to: n, by: 1) {
                    let f = Double(k) / Double(n)
                    out.append(RoutePoint(lat: a.lat + (p.lat - a.lat) * f, lon: a.lon + (p.lon - a.lon) * f))
                }
            }
            out.append(p)
        }
        return out
    }

    /// Zeit auf einer Route: vom Start bis zum Ziel, wenn mindestens 80 % abgedeckt sind. Liefert Beginn (ms) und Sekunden.
    /// Bei Rundwegen liegt das Ziel am Start, deshalb zählt das Ziel erst, wenn genug abgelaufen ist.
    static func attempt(_ route: [RoutePoint], _ path: [RoutePoint]) -> (start: Int64, seconds: Int)? {
        guard let first = route.first, let end = route.last, path.count > 5, let si = path.firstIndex(where: { dist($0, first) < 40 }) else { return nil }
        let checks = stride(from: 0, to: route.count, by: max(1, route.count / 40)).map { route[$0] }, half = length(route) / 2
        var left = checks, way = 0.0
        for i in si..<path.count {
            let p = path[i]
            if i > si { way += dist(path[i - 1], p) }
            left.removeAll { dist($0, p) < 60 }
            if i >= si + 6, way >= half, Double(left.count) <= Double(checks.count) * 0.2 + 1e-9, dist(p, end) < 40 {
                let s = Int((p.t - path[si].t) / 1000)
                return s > 0 ? (path[si].t, s) : nil
            }
        }
        return nil
    }
}
