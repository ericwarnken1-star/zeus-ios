import SwiftUI
import CoreLocation

/// Wetter für Outdoor-Sport. Quelle: MET Norway über den eigenen DigiFit-Server (Funktion „weather“).
/// Die Hinweise je Sportart rechnet der Server, damit iOS und Android dasselbe zeigen.
struct WeatherReport: Codable {
    struct Hint: Codable, Hashable { let level: String; let text: String }
    struct Hour: Codable, Identifiable, Hashable {
        let t: String
        let temp: Double
        let feels: Double
        let wind: Double
        let gust: Double?
        let dir: Double?
        let rh: Double?
        let precip: Double
        let prob: Double?
        let symbol: String
        let uv: Double?
        var id: String { t }
        var date: Date? { ISO8601DateFormatter().date(from: t) }
    }
    let attribution: String
    let updated: String?
    let profile: String
    let verdict: String
    let hints: [Hint]
    let best_hour: String?
    let hours: [Hour]
}

enum WeatherProfile {
    /// laufen | rad | paddeln | wind | winter
    static func of(_ s: Sport) -> String {
        if ["sail", "surf", "kite"].contains(s.id) { return "wind" }
        switch s.group {
        case "Rad": return "rad"
        case "Wasser": return "paddeln"
        case "Winter": return "winter"
        default: return "laufen"
        }
    }

    static func symbol(_ code: String) -> String {
        let c = code.lowercased()
        if c.contains("thunder") { return "cloud.bolt.rain.fill" }
        if c.contains("sleet") { return "cloud.sleet.fill" }
        if c.contains("snow") { return "cloud.snow.fill" }
        if c.contains("heavyrain") { return "cloud.heavyrain.fill" }
        if c.contains("showers") { return "cloud.sun.rain.fill" }
        if c.contains("rain") { return "cloud.rain.fill" }
        if c.contains("fog") { return "cloud.fog.fill" }
        if c.hasPrefix("cloudy") { return "cloud.fill" }
        if c.hasPrefix("partlycloudy") || c.hasPrefix("fair") { return c.hasSuffix("night") ? "cloud.moon.fill" : "cloud.sun.fill" }
        if c.hasPrefix("clearsky") { return c.hasSuffix("night") ? "moon.stars.fill" : "sun.max.fill" }
        return "cloud.fill"
    }
}

@MainActor
final class WeatherStore: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = WeatherStore()
    @Published private(set) var report: WeatherReport?
    @Published private(set) var loading = false
    @Published private(set) var error = ""
    @Published private(set) var denied = false

    private let lm = CLLocationManager()
    private var coord: CLLocationCoordinate2D?
    private var coordAt = Date.distantPast
    private var fetchedAt: Date?
    private var profile = "laufen"

    override init() {
        super.init()
        lm.delegate = self
        lm.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// Lädt neu, wenn älter als 15 Minuten oder eine andere Sportart gewählt ist
    func load(profile p: String, force: Bool = false) {
        if !force, p == profile, let f = fetchedAt, Date().timeIntervalSince(f) < 15 * 60, report != nil { return }
        profile = p
        switch lm.authorizationStatus {
        case .notDetermined: lm.requestWhenInUseAuthorization()
        case .denied, .restricted: denied = true; return
        default: break
        }
        denied = false
        // Wer unterwegs ist, bekommt das Wetter von hier und nicht das vom Morgen
        if let c = coord, Date().timeIntervalSince(coordAt) < 15 * 60 { fetch(c) }
        else if let l = lm.location, Date().timeIntervalSince(l.timestamp) < 15 * 60 { fetch(l.coordinate) }
        else { loading = true; lm.requestLocation() }
    }

    private func fetch(_ c: CLLocationCoordinate2D) {
        // Auf 2 Nachkommastellen runden (etwa 1 km): genauer braucht das Wetter nicht
        let lat = (c.latitude * 100).rounded() / 100, lon = (c.longitude * 100).rounded() / 100
        let p = profile
        loading = true; error = ""
        Task {
            // Inzwischen eine andere Sportart gewählt: Dann zählt nur noch deren Antwort
            defer { if p == profile { loading = false } }
            do {
                let d = try await Cloud.shared.anon("/functions/v1/weather", body: ["lat": lat, "lon": lon, "profile": p])
                let r = try JSONDecoder().decode(WeatherReport.self, from: d)
                guard p == profile else { return }
                report = r
                fetchedAt = Date()
            } catch {
                guard p == profile else { return }
                self.error = "Wetter gerade nicht erreichbar."
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        guard let c = locs.last?.coordinate else { return }
        Task { @MainActor in coord = c; coordAt = Date(); fetch(c) }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in loading = false; self.error = "Standort für das Wetter nicht gefunden." }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        Task { @MainActor in
            if s == .authorizedWhenInUse || s == .authorizedAlways { denied = false; load(profile: profile, force: true) }
            else if s == .denied || s == .restricted { denied = true; loading = false }
        }
    }
}

/// Wetterkarte vor dem Start eines Outdoor-Trainings
struct WeatherCard: View {
    let sport: Sport
    @ObservedObject private var store = WeatherStore.shared
    @Environment(\.palette) var pal
    @State private var showInfo = false

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label2(text: "Wetter für \(sport.name)")
                    Spacer()
                    if store.loading { ProgressView().tint(pal.accent).scaleEffect(0.8) }
                    Button { store.load(profile: WeatherProfile.of(sport), force: true) } label: { Image(systemName: "arrow.clockwise") }
                        .foregroundColor(Palette.dim).accessibilityLabel("Wetter neu laden")
                }
                if store.denied {
                    Text("Für das Wetter braucht DigiFit deinen ungefähren Standort (Einstellungen › DigiFit › Standort).")
                        .font(HUDFont.body(13)).foregroundColor(Palette.amber)
                } else if let r = store.report, r.profile == WeatherProfile.of(sport), let now = r.hours.first {
                    content(r, now)
                } else if !store.error.isEmpty {
                    Text(store.error).font(HUDFont.body(13)).foregroundColor(Palette.amber)
                }
            }
        }
        .onAppear { store.load(profile: WeatherProfile.of(sport)) }
        .onChange(of: sport.id) { _ in store.load(profile: WeatherProfile.of(sport)) }
    }

    @ViewBuilder private func content(_ r: WeatherReport, _ now: WeatherReport.Hour) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: WeatherProfile.symbol(now.symbol)).symbolRenderingMode(.multicolor)
                .font(.system(size: TextScale.f * 34))
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Int(now.temp.rounded())) °C").font(HUDFont.display(22, black: true)).foregroundColor(Palette.text)
                Text("gefühlt \(Int(now.feels.rounded())) °C").font(HUDFont.body(13)).foregroundColor(Palette.dim)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 4) {
                    if let d = now.dir {
                        // Pfeil zeigt, wohin der Wind weht
                        Image(systemName: "location.north.fill").rotationEffect(.degrees(d + 180)).font(.system(size: 11))
                    }
                    Text("\(Int(now.wind)) km/h" + (now.gust.map { " · Böen \(Int($0))" } ?? ""))
                }
                .font(HUDFont.body(13)).foregroundColor(Palette.text)
                Text([now.prob.map { "\(Int($0)) %" }, now.precip > 0 ? String(format: "%.1f mm", locale: german, now.precip) : "kein Regen"].compactMap { $0 }.joined(separator: " · ")).font(HUDFont.body(12)).foregroundColor(Palette.dim)
                if let uv = now.uv, uv >= 3 { Text("UV \(Int(uv.rounded()))").font(HUDFont.body(12)).foregroundColor(Palette.dim) }
            }
        }
        HStack(spacing: 6) {
            Circle().fill(color(r.verdict)).frame(width: 10, height: 10)
            Text(r.verdict == "gut" ? "Gutes Wetter dafür" : r.verdict == "geht" ? "Geht, mit Hinweisen" : "Lieber nicht oder sehr vorsichtig")
                .font(HUDFont.body(15, bold: true)).foregroundColor(Palette.text)
        }
        ForEach(r.hints, id: \.self) { h in
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: h.level == "warnung" ? "exclamationmark.triangle.fill" : "info.circle.fill")
                    .foregroundColor(h.level == "warnung" ? Palette.red : Palette.amber).font(.system(size: 13))
                Text(h.text).font(HUDFont.body(13)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
            }
        }
        if let b = r.best_hour, let d = ISO8601DateFormatter().date(from: b), d > Date().addingTimeInterval(-1800) {
            Text("Besser um \(d.formatted(date: .omitted, time: .shortened)) Uhr").font(HUDFont.body(13, bold: true)).foregroundColor(pal.accent)
        }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(r.hours.prefix(12)) { h in
                    VStack(spacing: 3) {
                        Text(h.date.map { $0.formatted(.dateTime.hour()) } ?? "").font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                        Image(systemName: WeatherProfile.symbol(h.symbol)).symbolRenderingMode(.multicolor).font(.system(size: 16))
                        Text("\(Int(h.temp.rounded()))°").font(HUDFont.body(13, bold: true)).foregroundColor(Palette.text)
                        Text("\(Int(h.wind))").font(HUDFont.mono(9)).foregroundColor(Palette.dim)
                    }
                    .padding(.horizontal, 2)
                    .background(r.best_hour == h.t ? pal.accent.opacity(0.18) : .clear)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
        }
        if !store.error.isEmpty { Text(store.error).font(HUDFont.body(13)).foregroundColor(Palette.amber) }
        Text("\(r.attribution). Dein Standort geht auf etwa 1 km gerundet und ohne Konto-Bezug über den DigiFit-Server an MET Norway. DigiFit speichert ihn nicht, der Server-Anbieter protokolliert Anfragen kurzzeitig. Hinweise ohne Gewähr.")
            .font(HUDFont.body(10)).foregroundColor(Palette.dim)
    }

    private func color(_ v: String) -> Color { v == "gut" ? Palette.green : v == "geht" ? Palette.amber : Palette.red }
}
