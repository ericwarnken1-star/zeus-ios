import Foundation

// Training als Datei (GPX oder TCX), Kilometer je Schuhpaar und Zeitprognose für Läufe.
// Müssen auf iPhone, Android (fitness/RunRules.kt) und Web (js/lauf.js) gleich bleiben, Testfälle: tests/lauf/testfaelle.json.

/// Runden wie im Web: die Hälfte immer nach oben
private func whole(_ v: Double) -> Int { Int((v + 0.5).rounded(.down)) }
private func clock(_ s: Int) -> String { "\(s / 60):" + String(format: "%02d", s % 60) }

enum RunFile {
    /// Pulswert, `t` ist die Uhrzeit in ms
    struct Beat { let t: Int64; let v: Double }

    /// Mit Strecke wird es GPX, ohne Strecke, aber mit Puls TCX. Sonst gibt es nichts zu teilen.
    static func kind(points: Int, beats: Int) -> String? { points > 10 ? "gpx" : beats > 5 ? "tcx" : nil }

    private static let types = ["run": "running", "trail": "running", "track": "running", "cycle": "cycling", "mtb": "cycling", "ebike": "cycling", "handcycle": "cycling",
                                "indoorcycle": "cycling", "walk": "walking", "hike": "hiking", "swimopen": "swimming", "swimpool": "swimming"]
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f
    }()
    /// Millisekunden getrennt, damit beim Umrechnen in Kommazahlen keine verloren geht
    private static func iso(_ t: Int64) -> String {
        stamp.string(from: Date(timeIntervalSince1970: Double(t / 1000))) + String(format: ".%03dZ", Int(t % 1000))
    }
    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// Nach einer Pause beginnt ein neuer Abschnitt: Es ist mehr Uhrzeit vergangen als Zeit in Bewegung
    private static func segments(_ route: [TrackPoint]) -> [[TrackPoint]] {
        var out: [[TrackPoint]] = []
        for (i, p) in route.enumerated() {
            var cut = i == 0
            if i > 0, let a = route[i - 1].s, let b = p.s { cut = Double(p.t - route[i - 1].t) / 1000 - (b - a) > 5 }
            if cut { out.append([]) }
            out[out.count - 1].append(p)
        }
        return out
    }

    static func gpx(name: String, sport: String, route: [TrackPoint], hr: [Beat]) -> String {
        guard let first = route.first else { return "" }
        let l = hr.sorted { $0.t < $1.t }
        var from = 0
        // Puls zum Streckenpunkt: der zeitlich nächste Wert, höchstens 15 Sekunden entfernt
        func beat(_ t: Int64) -> Int? {
            while from < l.count && l[from].t < t - 15_000 { from += 1 }
            var best: Int?, d: Int64 = 15_001, i = from
            while i < l.count && l[i].t <= t + 15_000 {
                let e = abs(l[i].t - t)
                if l[i].v > 0 && e < d { best = whole(l[i].v); d = e }
                i += 1
            }
            return best
        }
        func point(_ p: TrackPoint) -> String {
            var s = String(format: "<trkpt lat=\"%.6f\" lon=\"%.6f\">", p.lat, p.lon)
            if let a = p.alt { s += String(format: "<ele>%.1f</ele>", a) }
            s += "<time>\(iso(p.t))</time>"
            if let b = beat(p.t) { s += "<extensions><gpxtpx:TrackPointExtension><gpxtpx:hr>\(b)</gpxtpx:hr></gpxtpx:TrackPointExtension></extensions>" }
            return s + "</trkpt>"
        }
        var out = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<gpx version=\"1.1\" creator=\"DigiFit\" xmlns=\"http://www.topografix.com/GPX/1/1\" xmlns:gpxtpx=\"http://www.garmin.com/xmlschemas/TrackPointExtension/v1\">\n"
        out += "<metadata><time>\(iso(first.t))</time></metadata>\n<trk><name>\(esc(name))</name>"
        if let t = types[sport] { out += "<type>\(t)</type>" }
        out += "\n"
        for s in segments(route) { out += "<trkseg>\n" + s.map(point).joined(separator: "\n") + "\n</trkseg>\n" }
        return out + "</trk>\n</gpx>\n"
    }

    static func tcx(sport: String, start: Int64, secs: Double, meters: Double, kcal: Double, hr: [Beat]) -> String {
        let l = hr.filter { $0.v > 0 }.sorted { $0.t < $1.t }, v = l.map { whole($0.v) }
        guard let top = v.max() else { return "" }
        let kind = types[sport], type = kind == "running" ? "Running" : kind == "cycling" ? "Biking" : "Other"
        func beats(_ tag: String, _ n: Int) -> String { "<\(tag)><Value>\(n)</Value></\(tag)>" }
        var out = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<TrainingCenterDatabase xmlns=\"http://www.garmin.com/xmlschemas/TrainingCenterDatabase/v2\">\n"
        out += "<Activities><Activity Sport=\"\(type)\"><Id>\(iso(start))</Id>\n<Lap StartTime=\"\(iso(start))\"><TotalTimeSeconds>\(whole(secs))</TotalTimeSeconds>"
        out += "<DistanceMeters>\(whole(meters))</DistanceMeters><Calories>\(whole(kcal))</Calories>"
        out += beats("AverageHeartRateBpm", whole(Double(v.reduce(0, +)) / Double(v.count))) + beats("MaximumHeartRateBpm", top)
        out += "<Intensity>Active</Intensity><TriggerMethod>Manual</TriggerMethod>\n<Track>\n"
        out += l.indices.map { "<Trackpoint><Time>\(iso(l[$0].t))</Time>\(beats("HeartRateBpm", v[$0]))</Trackpoint>" }.joined(separator: "\n")
        return out + "\n</Track></Lap>\n</Activity></Activities>\n</TrainingCenterDatabase>\n"
    }
}

/// Ein Paar Schuhe. `kind`: run, walk oder all. `start`: km beim Eintragen, `limit`: Grenze in km, `uses`: ab wann es getragen wird (ms), `gone`: weggelegt am (ms)
struct Shoe: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var kind: String
    var start: Double
    var limit: Double
    var uses: [Int64]
    var gone: Int64?
}

/// `worn`: Startsekunde des Trainings zu Kennung des Paars, leer = keines, wenn jemand bei einem Training etwas anderes ausgewählt hat
struct ShoeState: Codable, Equatable {
    var shoes: [Shoe] = []
    var worn: [String: String] = [:]
}

enum Shoes {
    static let limit = 700.0, limits = 300.0...1500.0
    static let kinds = [("run", "Laufen"), ("walk", "Gehen"), ("all", "Beides")]
    private static let feet = ["run": "run", "trail": "run", "track": "run", "walk": "walk", "hike": "walk", "snowshoe": "walk"]

    /// Ein Training, so weit es für die Schuhe zählt. `start` in ms
    struct Walk { let sport: String; let start: Int64; let meters: Double }

    /// „run“ oder „walk“, nil für alles, was nicht zu Fuß ist
    static func kind(_ sport: String) -> String? { feet[sport] }
    static func key(_ start: Int64) -> String { String(Int64((Double(start) / 1000).rounded(.down))) }

    /// Das Paar, das zu dieser Zeit dran war: das zuletzt ausgewählte, das passt und noch nicht weggelegt war
    static func at(_ shoes: [Shoe], _ kind: String, _ t: Int64) -> Shoe? {
        var best: Shoe?, at = Int64.min
        for x in shoes where x.kind == "all" || x.kind == kind {
            if let g = x.gone, g <= t { continue }
            for u in x.uses where u <= t && u > at { best = x; at = u }
        }
        return best
    }

    static func of(_ state: ShoeState, _ sport: String, _ start: Int64) -> Shoe? {
        guard let kind = kind(sport) else { return nil }
        if let id = state.worn[key(start)] { return state.shoes.first { $0.id == id } }
        return at(state.shoes, kind, start)
    }

    /// Kilometer je Paar
    static func km(_ state: ShoeState, _ walks: [Walk]) -> [String: Double] {
        var m: [String: Double] = [:]
        for x in state.shoes { m[x.id] = x.start }
        for w in walks where w.meters > 0 { if let x = of(state, w.sport, w.start) { m[x.id, default: 0] += w.meters / 1000 } }
        return m
    }

    /// 0 = gut, 1 = bald durch (ab 80 %), 2 = Zeit für neue
    static func level(_ km: Double, _ limit: Double) -> Int { km >= limit ? 2 : km >= limit * 0.8 ? 1 : 0 }
    static func note(_ km: Double, _ limit: Double) -> String {
        let l = level(km, limit)
        if l == 2 { return "Zeit für neue Schuhe" }
        let n = max(10, whole((limit - km) / 10) * 10).formatted(.number.locale(Locale(identifier: "de_DE")))
        return l == 1 ? "Bald durch, noch etwa \(n) km" : "Noch etwa \(n) km"
    }
}

enum RunForecast {
    static let days = 90
    private static let exponent = 1.06
    private static let goals: [(Double, String)] = [(5000, "5 km"), (10_000, "10 km"), (21_097.5, "Halbmarathon"), (42_195, "Marathon")]
    /// Die Stelle des Marathons in der Liste, für ihn gibt es einen eigenen Hinweis
    static let marathon = 3

    /// `start` in ms
    struct Effort { let start: Int64; let secs, meters: Double }
    /// `pace`: Sekunden pro Kilometer, `run`: der Lauf, aus dem gerechnet wurde
    struct Goal: Identifiable { let goal: Int; let label: String; let secs, pace: Double; let run: Effort; var id: Int { goal } }

    /// Welche Läufe zählen: ab 3 km, Tempo zwischen 2:30 und 12:00 min pro km
    private static func counts(_ r: Effort) -> Bool {
        guard r.meters >= 3000 else { return false }
        return (150.0...720.0).contains(r.secs / (r.meters / 1000))
    }

    /// Formel von Riegel, je Strecke der beste Lauf. Ein Lauf darf höchstens auf das Fünffache hochgerechnet werden.
    static func of(_ runs: [Effort], from: Int64, to: Int64) -> [Goal] {
        let l = runs.filter { $0.start >= from && $0.start < to && counts($0) }
        var out: [Goal] = []
        for (i, g) in goals.enumerated() {
            var best: Goal?
            for r in l where r.meters * 5 >= g.0 {
                let s = r.secs * pow(g.0 / r.meters, exponent)
                if best == nil || s < best!.secs { best = Goal(goal: i, label: g.1, secs: s, pace: s / (g.0 / 1000), run: r) }
            }
            if let best { out.append(best) }
        }
        return out
    }

    /// Unter einer Stunde auf 10 Sekunden, darüber auf Minuten gerundet: genauer ist eine Prognose nicht
    static func text(_ secs: Double) -> String {
        let s = whole(secs / 10) * 10
        if s < 3600 { return clock(s) + " min" }
        let m = whole(secs / 60)
        return "\(m / 60) h " + String(format: "%02d min", m % 60)
    }
    static func pace(_ s: Double) -> String { clock(whole(s)) }

    /// Vergleich mit den drei Monaten davor auf der kürzesten gemeinsamen Strecke, ab 1 % Unterschied
    static func trend(_ now: [Goal], _ before: [Goal]) -> String? {
        for n in now {
            guard let b = before.first(where: { $0.goal == n.goal }) else { continue }
            let d = b.secs - n.secs
            if abs(d) < b.secs * 0.01 { return "Auf \(n.label) bist du so schnell wie in den drei Monaten davor." }
            let s = max(10, whole(abs(d) / 10) * 10), t = s < 60 ? "\(s) Sekunden" : clock(s) + " min"
            return "Auf \(n.label) bist du etwa \(t) \(d > 0 ? "schneller" : "langsamer") als in den drei Monaten davor."
        }
        return nil
    }
}
