import SwiftUI
import CoreLocation
import MapKit

/// Geteilte Route aus dem Verzeichnis
struct SharedRoute: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var description: String?
    var kind: String
    var visibility: String
    var distance_m: Double
    var start_lat: Double
    var start_lon: Double
    var creator: String
    var creator_name: String?
    var away_km: Double?
    var rating: Double?
    var ratings: Int?
    var attempts: Int?
    var best_s: Int?

    var kindLabel: String { Sports.by(kind).name }
    var icon: String { Sports.by(kind).icon }
}

struct RouteRank: Codable, Identifiable, Hashable {
    var user_id: String; var name: String; var best_s: Int; var attempts: Int; var rank: Int
    var id: String { user_id }
}

func durationText(_ s: Int) -> String {
    s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

enum RouteMath {
    /// Punkte ausdünnen (mind. 15 m Abstand, höchstens 1000 Punkte)
    static func simplify(_ locs: [CLLocation]) -> [CLLocation] {
        var out: [CLLocation] = []
        for l in locs { if let last = out.last, l.distance(from: last) < 15 { continue }; out.append(l) }
        if let last = locs.last, out.last != last { out.append(last) }
        if out.count > 1000 { let step = Double(out.count) / 1000; out = (0..<1000).map { out[Int(Double($0) * step)] } }
        return out
    }

    /// Start und Ende um `meters` kürzen, damit die Wohnadresse nicht sichtbar wird
    static func trim(_ locs: [CLLocation], meters: Double) -> [CLLocation] {
        guard meters > 0, locs.count > 4 else { return locs }
        var a = 0, d = 0.0
        while a < locs.count - 2 && d < meters { d += locs[a].distance(from: locs[a + 1]); a += 1 }
        var b = locs.count - 1; d = 0
        while b > a + 1 && d < meters { d += locs[b].distance(from: locs[b - 1]); b -= 1 }
        return Array(locs[a...b])
    }

    static func length(_ locs: [CLLocation]) -> Double {
        zip(locs, locs.dropFirst()).reduce(0) { $0 + $1.0.distance(from: $1.1) }
    }

    /// Zeit für eine nachgelaufene Route: vom Start bis zum Ziel, wenn mind. 80 % der Strecke abgedeckt sind
    static func attempt(route: [CLLocation], path: [CLLocation]) -> (start: Date, seconds: Int)? {
        guard let rs = route.first, let re = route.last, path.count > 5 else { return nil }
        guard let si = path.firstIndex(where: { $0.distance(from: rs) < 40 }) else { return nil }
        guard let ei = path[si...].dropFirst(5).firstIndex(where: { $0.distance(from: re) < 40 }) else { return nil }
        let seg = Array(path[si...ei])
        let checks = stride(from: 0, to: route.count, by: max(1, route.count / 40)).map { route[$0] }
        let covered = checks.filter { c in seg.contains { $0.distance(from: c) < 60 } }.count
        guard Double(covered) / Double(checks.count) >= 0.8 else { return nil }
        let secs = Int(path[ei].timestamp.timeIntervalSince(path[si].timestamp))
        return secs > 0 ? (path[si].timestamp, secs) : nil
    }
}

extension Cloud {
    func shareRoute(title: String, description: String, kind: String, friendsOnly: Bool, path: [CLLocation], hideEnds: Bool) async -> Bool {
        guard Pro.shared.isPro else { status = "Routen teilen gehört zu DigiFit Pro."; return false }
        guard Consent.shared.allowsUpload() else { status = "Ohne deine Einwilligung wird nichts hochgeladen (Mehr › Datenschutz)."; return false }
        let pts = RouteMath.trim(RouteMath.simplify(path), meters: hideEnds ? 200 : 0)
        guard pts.count > 2, let first = pts.first else { status = "Strecke zu kurz zum Teilen."; return false }
        let body: [String: Any] = [
            "title": String(title.prefix(60)), "description": String(description.prefix(300)), "kind": kind,
            "visibility": friendsOnly ? "friends" : "public", "distance_m": RouteMath.length(pts),
            "points": pts.map { [($0.coordinate.latitude * 1e5).rounded() / 1e5, ($0.coordinate.longitude * 1e5).rounded() / 1e5] },
            "start_lat": first.coordinate.latitude, "start_lon": first.coordinate.longitude,
        ]
        do {
            _ = try await raw("/rest/v1/routes", method: "POST", body: body, prefer: "return=minimal")
            status = "Route geteilt. Andere können sie jetzt im Routen-Verzeichnis finden."
            return true
        } catch { status = error.localizedDescription; return false }
    }

    /// nil, wenn der Server nicht geantwortet hat
    func routesNear(_ c: CLLocationCoordinate2D, kind: String?) async -> [SharedRoute]? {
        var body: [String: Any] = ["lat": c.latitude, "lon": c.longitude, "radius_km": 100]
        if let kind { body["k"] = kind }
        guard let d = try? await raw("/rest/v1/rpc/routes_near", method: "POST", body: body) else { return nil }
        return (try? JSONDecoder().decode([SharedRoute].self, from: d)) ?? []
    }

    func routePoints(_ id: String) async -> [CLLocation] {
        guard let d = try? await raw("/rest/v1/routes?id=eq.\(id)&select=points"),
              let rows = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]],
              let pts = rows.first?["points"] as? [[Double]] else { return [] }
        return pts.compactMap { $0.count == 2 ? CLLocation(latitude: $0[0], longitude: $0[1]) : nil }
    }

    func routeLeaderboard(_ id: String) async -> [RouteRank] {
        guard let d = try? await raw("/rest/v1/rpc/route_leaderboard", method: "POST", body: ["r": id]) else { return [] }
        return (try? JSONDecoder().decode([RouteRank].self, from: d)) ?? []
    }

    func myRating(_ id: String) async -> Int? {
        guard let me = session?.userID,
              let d = try? await raw("/rest/v1/route_ratings?route_id=eq.\(id)&user_id=eq.\(me)&select=stars"),
              let rows = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] else { return nil }
        return rows.first?["stars"] as? Int
    }

    func rate(_ id: String, stars: Int) async {
        _ = try? await raw("/rest/v1/route_ratings?on_conflict=route_id,user_id", method: "POST",
                           body: ["route_id": id, "user_id": session?.userID ?? "", "stars": stars], prefer: "resolution=merge-duplicates,return=minimal")
    }

    /// Wahr, wenn die Route wirklich weg ist
    func deleteRoute(_ id: String) async -> Bool {
        do { _ = try await raw("/rest/v1/routes?id=eq.\(id)", method: "DELETE"); return true } catch {
            Router.shared.flash("Löschen ging nicht: \(error.localizedDescription)"); return false
        }
    }

    /// Versuch speichern; gibt (Platz, neuer persönlicher Rekord, Streckenrekord) zurück
    func addAttempt(route: SharedRoute, start: Date, seconds: Int, avgHR: Double?) async -> String? {
        guard Pro.shared.isPro, Consent.shared.allowsUpload() else { return nil }
        let before = await routeLeaderboard(route.id)
        let myBest = before.first { $0.user_id == session?.userID }?.best_s
        var body: [String: Any] = ["route_id": route.id, "duration_s": seconds, "started_at": ISO8601DateFormatter().string(from: start)]
        if let avgHR { body["avg_hr"] = avgHR }
        guard (try? await raw("/rest/v1/route_attempts", method: "POST", body: body, prefer: "return=minimal")) != nil else { return nil }
        let after = await routeLeaderboard(route.id)
        let place = after.first { $0.user_id == session?.userID }?.rank
        var msg = "„\(route.title)“: \(durationText(seconds))"
        if let b = before.first?.best_s, seconds < b {
            msg = "🏆 Neuer Streckenrekord auf „\(route.title)“: \(durationText(seconds))!"
            Notifier.shared.post("🏆 Streckenrekord!", msg, id: "route.kom")
        } else if before.first == nil {
            msg += " – erste Zeit auf dieser Route, Rekord gehört dir!"
        } else if let m = myBest, seconds < m {
            msg += " – neue persönliche Bestzeit (vorher \(durationText(m)))"
        }
        if let place { msg += " · Platz \(place)" }
        return msg
    }
}

// MARK: - Ansichten

final class OneShotLocation: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var coord: CLLocationCoordinate2D?
    @Published var denied = false
    @Published var failed = false
    private let lm = CLLocationManager()
    /// Erst nach `request`. iOS meldet die Erlaubnis schon beim Öffnen der Seite, dann soll noch niemand geortet werden.
    private var wanted = false
    override init() { super.init(); lm.delegate = self; lm.desiredAccuracy = kCLLocationAccuracyHundredMeters }
    func request() {
        failed = false; wanted = true
        if lm.authorizationStatus == .notDetermined { lm.requestWhenInUseAuthorization() }
        lm.requestLocation()
    }
    /// Wie `request`, aber ohne den alten Standort noch einmal zu melden
    func fresh() { coord = nil; request() }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) { coord = l.last?.coordinate }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { if m.authorizationStatus != .notDetermined { failed = true } }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        denied = m.authorizationStatus == .denied || m.authorizationStatus == .restricted
        if denied { failed = true }
        if wanted, m.authorizationStatus == .authorizedWhenInUse || m.authorizationStatus == .authorizedAlways { m.requestLocation() }
    }
}

struct RoutesView: View {
    @EnvironmentObject var w: WatchManager
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mod = Moderation.shared
    @StateObject private var loc = OneShotLocation()
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var kind: String? = nil
    @State private var routes: [SharedRoute] = []
    @State private var loading = false
    @State private var failed = false
    @State private var selected: SharedRoute?
    @State private var showAccount = false

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Routen").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    if !cloud.loggedIn {
                        Text("Melde dich an, um Routen zu sehen, zu teilen und Rekorde aufzustellen.").font(HUDFont.body(15))
                        Button("Anmelden") { showAccount = true }.buttonStyle(HUDButtonStyle(filled: true))
                    } else {
                        // Fünf Knöpfe nebeneinander sind zu eng für „Wandern“, deshalb lässt sich die Reihe schieben
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach([(nil, "Alle"), ("run", "Laufen"), ("cycle", "Rad"), ("hike", "Wandern"), ("kayak", "Paddeln")] as [(String?, String)], id: \.1) { k in
                                    Button(k.1) { kind = k.0; Task { await load() } }.buttonStyle(HUDButtonStyle(active: kind == k.0)).frame(minWidth: 68)
                                        .accessibilityAddTraits(kind == k.0 ? .isSelected : [])
                                }
                            }.padding(.horizontal, 16)
                        }
                        .padding(.horizontal, -16)
                        if loading { ProgressView().tint(pal.accent) }
                        if loc.denied { Text("Standort ist aus. Bitte in den Einstellungen erlauben, um Routen in der Nähe zu sehen.").font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                        if failed { Text("Die Routen ließen sich nicht laden. Prüf deine Internetverbindung und zieh die Seite nach unten.").font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                        if loc.coord == nil && !loc.denied {
                            Text(loc.failed ? "Dein Standort ließ sich nicht bestimmen. Zieh die Seite nach unten, um es noch einmal zu versuchen." : "Dein Standort wird gesucht …")
                                .font(HUDFont.body(14)).foregroundColor(loc.failed ? Palette.amber : Palette.dim)
                        } else if routes.isEmpty && !loading && !failed && !loc.denied {
                            Text("Noch keine Routen in deiner Nähe. Lauf oder fahr eine Strecke mit GPS und teile sie danach, dann bist du der Erste!")
                                .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                        }
                        ForEach(routes.filter { !Moderation.shared.isBlocked($0.creator) }) { r in row(r) }
                    }
                    Text("Geteilte Routen sehen alle mit DigiFit-Konto (oder nur Freunde, wenn du das wählst). Start und Ziel werden beim Teilen standardmäßig um 200 m gekürzt, damit deine Adresse geschützt bleibt.")
                        .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                }
                .padding(16)
            }
            .refreshable { if loc.coord == nil, cloud.loggedIn { loc.request() } else { await load() } }
        }
        .onAppear { if cloud.loggedIn { loc.request() } }   // ohne Konto gibt es hier keine Routen, also auch keine Frage nach dem Standort
        .onChange(of: cloud.loggedIn) { on in if on { loc.request() } }
        .onChange(of: loc.coord?.latitude) { _ in Task { await load() } }
        .sheet(item: $selected, onDismiss: { Task { await load() } }) { RouteDetail(route: $0).environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $showAccount) { AccountView().environmentObject(w).environment(\.palette, pal) }
    }

    private func load() async {
        guard let c = loc.coord, cloud.loggedIn else { return }
        loading = true
        let k = kind, found = await cloud.routesNear(c, kind: k)
        guard k == kind else { return }   // inzwischen eine andere Sportart gewählt
        failed = found == nil
        if let found { routes = found }
        loading = false
    }

    private func mark(_ symbol: String, _ text: String, _ spoken: String) -> some View {
        HStack(spacing: 3) { Image(systemName: symbol); Text(text) }
            .accessibilityElement(children: .ignore).accessibilityLabel(spoken + " " + text)
    }

    private func row(_ r: SharedRoute) -> some View {
        Button { selected = r } label: {
            Panel {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("\(r.icon) \(r.title)").font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text).lineLimit(1)
                        Spacer()
                        Text(String(format: "%.1f km", locale: german, r.distance_m / 1000)).font(HUDFont.mono(12)).foregroundColor(pal.accent)
                    }
                    HStack(spacing: 10) {
                        if let a = r.away_km { Text(String(format: "%.1f km entfernt", locale: german, a)) }
                        if let rt = r.rating { mark("star.fill", String(format: "%.1f (%d)", locale: german, rt, r.ratings ?? 0), "Bewertung") }
                        if let b = r.best_s { mark("trophy.fill", durationText(b), "Bestzeit") }
                        if r.visibility == "friends" { Image(systemName: "person.2.fill").accessibilityLabel("Nur für Freunde") }
                    }
                    .font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct RouteDetail: View {
    let route: SharedRoute
    @EnvironmentObject var w: WatchManager
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mod = Moderation.shared
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var points: [CLLocation] = []
    @State private var ranks: [RouteRank] = []
    @State private var stars: Int?
    @State private var go = false

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(route.title).font(HUDFont.display(16, black: true)).foregroundColor(Palette.text).lineLimit(2)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    RouteMap(route: [], color: UIColor(pal.accent), guide: points, follow: false)
                        .frame(height: 240).clipShape(ChamferShape())
                    HStack(spacing: 14) {
                        Text("\(route.icon) \(route.kindLabel)")
                        Text(String(format: "%.2f km", locale: german, route.distance_m / 1000))
                        if let n = route.creator_name { Text("von \(n)") }
                        Spacer()
                        ReportMenu(kind: "route", targetID: route.id, user: route.creator)
                    }
                    .font(HUDFont.mono(11)).foregroundColor(Palette.dim)
                    if let d = route.description, !d.isEmpty { Text(d).font(HUDFont.body(15)) }
                    Button("Diese Route starten") { go = true }
                        .buttonStyle(HUDButtonStyle(filled: true)).disabled(points.count < 2)
                    SectionTitle(text: "Bewerten")
                    HStack(spacing: 6) {
                        ForEach(1...5, id: \.self) { s in
                            Button { Haptic.tap(); stars = s; Task { await cloud.rate(route.id, stars: s) } } label: {
                                Image(systemName: s <= (stars ?? 0) ? "star.fill" : "star").font(.system(size: TextScale.f * 24)).foregroundColor(Palette.amber).frame(minWidth: 40, minHeight: 44).accessibilityLabel("\(s) von 5 Sternen")
                            }
                        }
                        Spacer()
                        if let r = route.rating { Text(String(format: "Ø %.1f", locale: german, r)).font(HUDFont.mono(12)).foregroundColor(Palette.dim) }
                    }
                    SectionTitle(text: "Bestenliste")
                    if ranks.isEmpty { EmptyNote("Noch keine Zeiten. Hol dir den Rekord!") }
                    ForEach(ranks.filter { !Moderation.shared.isBlocked($0.user_id) }) { r in
                        HStack {
                            Text(r.rank == 1 ? "👑" : "\(r.rank).").frame(width: 30, alignment: .leading)
                            Text(r.name).font(HUDFont.body(16, bold: r.user_id == cloud.session?.userID))
                                .foregroundColor(r.user_id == cloud.session?.userID ? pal.accent : Palette.text)
                            Spacer()
                            Text(durationText(r.best_s)).font(HUDFont.mono(13))
                            Text("\(r.attempts)×").font(HUDFont.mono(9)).foregroundColor(Palette.dim)
                            ReportMenu(kind: "user", targetID: r.user_id, user: r.user_id)
                        }
                    }
                    if route.creator == cloud.session?.userID {
                        AskButton(title: "Route löschen?", text: "„\(route.title)“ verschwindet aus dem Verzeichnis, mit Bewertungen und Bestenliste.", yes: "Löschen") {
                            Task { if await cloud.deleteRoute(route.id) { dismiss() } }
                        } label: { Text("Meine Route löschen") }.buttonStyle(HUDButtonStyle())
                    }
                }
                .padding(16)
            }
        }
        .task {
            points = await cloud.routePoints(route.id)
            ranks = await cloud.routeLeaderboard(route.id)
            stars = await cloud.myRating(route.id)
        }
        .fullScreenCover(isPresented: $go, onDismiss: { Task { ranks = await cloud.routeLeaderboard(route.id) } }) {
            RunView(follow: route, followPoints: points).clockVeil().environmentObject(w).environment(\.palette, pal)
        }
    }
}

/// Nach dem Training: Strecke ins Verzeichnis teilen
struct ShareRouteView: View {
    let path: [CLLocation]
    let kind: String
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mod = Moderation.shared
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var title = ""
    @State private var desc = ""
    @State private var friendsOnly = true
    @State private var hideEnds = true

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Route teilen").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Abbrechen") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 120)
                    }
                    RouteMap(route: [], color: UIColor(pal.accent), guide: RouteMath.trim(path, meters: hideEnds ? 200 : 0), follow: false)
                        .frame(height: 220).clipShape(ChamferShape())
                    TextField("Name der Route, z. B. Seerunde", text: $title).textFieldStyle(HUDFieldStyle())
                    TextField("Beschreibung (optional)", text: $desc, axis: .vertical).lineLimit(2...4).textFieldStyle(HUDFieldStyle())
                    Toggle(isOn: $hideEnds) { Text("Start und Ziel 200 m kürzen (schützt deine Adresse)").font(HUDFont.body(15)) }.tint(pal.accent)
                    Toggle(isOn: $friendsOnly) { Text("Nur für Freunde sichtbar").font(HUDFont.body(15)) }.tint(pal.accent)
                    if !cloud.loggedIn {
                        Text("Zum Teilen bitte unter Mehr › Konto anmelden.").font(HUDFont.body(14)).foregroundColor(Palette.amber)
                    }
                    Button("Teilen") {
                        Task {
                            if await cloud.shareRoute(title: title, description: desc, kind: kind, friendsOnly: friendsOnly, path: path, hideEnds: hideEnds) { dismiss() }
                        }
                    }
                    .buttonStyle(HUDButtonStyle(filled: true))
                    .disabled(title.trimmingCharacters(in: .whitespaces).count < 2 || !cloud.loggedIn || cloud.busy)
                    if !cloud.status.isEmpty { Text(cloud.status).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                }
                .padding(16)
            }
        }
    }
}
