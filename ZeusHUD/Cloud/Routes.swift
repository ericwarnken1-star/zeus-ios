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
    /// Selbst gezeichnet: steht nur auf diesem iPhone, der Server kennt sie nicht
    var own: Bool?
    /// „osm“: aus dem Katalog mit Strecken von OpenStreetMap, sonst von einem Nutzer geteilt
    var source: String?
    var place: String?
    var loop: Bool?
    var my_best_s: Int?

    var osm: Bool { source == "osm" }
    var kindLabel: String { Sports.by(kind).name }
    var icon: String { Sports.by(kind).icon }
}

/// Beispiele nur für die Bildschirmfotos
extension SharedRoute {
    static let samples = [
        SharedRoute(id: "demo-1", title: "Rundweg Schlachtensee", description: "Wanderweg, Rundweg. Markierung: gelber Punkt.", kind: "hike", visibility: "public", distance_m: 5400, start_lat: 52.4400, start_lon: 13.2150, creator: "",
                    away_km: 0.8, rating: 4.6, ratings: 12, best_s: 1500, source: "osm", place: "Berlin-Nikolassee", loop: true, my_best_s: 1610),
        SharedRoute(id: "demo-2", title: "Radrunde Havelland", description: "Radroute, Runde.", kind: "cycle", visibility: "public", distance_m: 38200, start_lat: 52.4400, start_lon: 13.2150, creator: "",
                    away_km: 3.4, source: "osm", place: "Potsdam", loop: true),
    ]
    static let samplePoints: [CLLocation] = (0...40).map { i in
        let a = Double(i) * Double.pi / 20
        return CLLocation(latitude: 52.44 + 0.005 * sin(a), longitude: 13.21 + 0.012 * cos(a))
    }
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

    /// Zeit für eine nachgelaufene Route: vom Start bis zum Ziel, wenn mind. 80 % der Strecke abgedeckt sind. Regel in RouteDraw, auch für Rundwege.
    static func attempt(route: [CLLocation], path: [CLLocation]) -> (start: Date, seconds: Int)? {
        RouteDraw.attempt(route.map { RoutePoint($0) }, path.map { RoutePoint($0) }).map { (Date(timeIntervalSince1970: Double($0.start) / 1000), $0.seconds) }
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

    /// Suche nach Umkreis (50 km), Ort oder Name und Länge. nil, wenn der Server nicht geantwortet hat.
    func searchRoutes(_ at: CLLocationCoordinate2D?, kind: String?, text: String, km: ClosedRange<Double>?, loop: Bool, skip: Int) async -> [SharedRoute]? {
        if Screenshots.active { return SharedRoute.samples.filter { kind == nil || $0.kind == kind } }
        var body: [String: Any] = ["only_loop": loop, "skip": skip]
        if let at { body["lat"] = at.latitude; body["lon"] = at.longitude }
        if let kind { body["k"] = kind }
        if !text.isEmpty { body["q"] = text }
        if let km { body["min_km"] = km.lowerBound; body["max_km"] = km.upperBound }
        guard let d = try? await raw("/rest/v1/rpc/routes_search", method: "POST", body: body) else { return nil }
        return try? JSONDecoder().decode([SharedRoute].self, from: d)
    }

    func routePoints(_ id: String) async -> [CLLocation] {
        if Screenshots.active { return SharedRoute.samplePoints }
        guard let d = try? await raw("/rest/v1/routes?id=eq.\(id)&select=points"),
              let rows = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]],
              let pts = rows.first?["points"] as? [[Double]] else { return [] }
        return pts.compactMap { $0.count == 2 ? CLLocation(latitude: $0[0], longitude: $0[1]) : nil }
    }

    func routeLeaderboard(_ id: String, friends: Bool = false) async -> [RouteRank] {
        if Screenshots.active { return [RouteRank(user_id: "a", name: "Cem", best_s: 1500, attempts: 1, rank: 1), RouteRank(user_id: "b", name: "Anna", best_s: 1610, attempts: 3, rank: 2)] }
        guard let d = try? await raw(friends ? "/rest/v1/rpc/route_leaderboard_friends" : "/rest/v1/rpc/route_leaderboard", method: "POST", body: ["r": id]) else { return [] }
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

/// Einstieg auf der GPS-Seite
struct FindRoutesCard: View {
    @Binding var open: Bool
    var body: some View {
        AskCard(symbol: "map.fill", color: Hue.distance, text: "Fertige Route in der Nähe aussuchen") { open = true }
    }
}

struct RoutesView: View {
    @EnvironmentObject var w: WatchManager
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mod = Moderation.shared
    @StateObject private var loc = OneShotLocation()
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var kind: String?
    @State private var length: Int?
    @State private var loop = false
    @State private var text = ""
    /// nil, solange gesucht wird
    @State private var routes: [SharedRoute]?
    @State private var more = false
    @State private var loadingMore = false
    @State private var failed = false
    @State private var again = 0
    @State private var selected: SharedRoute?
    @State private var showAccount = false
    @State private var ownOpen = false

    /// Alles, wonach gesucht wird. Ändert sich etwas, beginnt die Suche neu.
    private struct Query: Equatable {
        var lat: Double?, lon: Double?, kind: String?, length: Int?, loop = false, text = "", again = 0, on = false
        var here: CLLocationCoordinate2D? { lat.flatMap { a in lon.map { CLLocationCoordinate2D(latitude: a, longitude: $0) } } }
        var km: ClosedRange<Double>? { length.map { RouteFind.lengths(kind)[$0].km } }
    }
    private var query: Query {
        let t = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        return Query(lat: loc.coord?.latitude, lon: loc.coord?.longitude, kind: kind, length: length, loop: loop, text: t.count >= 2 ? t : "", again: again, on: cloud.loggedIn || Screenshots.active)
    }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PhotoSpace(.freunde)
                    HStack {
                        Text("Routen").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    OwnRoutesCard(open: $ownOpen)
                    if !cloud.loggedIn && !Screenshots.active {
                        Text("Melde dich an, um Routen zu sehen, zu teilen und Rekorde aufzustellen.").font(HUDFont.body(15))
                        Button("Anmelden") { showAccount = true }.buttonStyle(HUDButtonStyle(filled: true))
                    } else {
                        TextField("Ort oder Name, z. B. Goslar", text: $text).textFieldStyle(HUDFieldStyle()).submitLabel(.search).autocorrectionDisabled()
                        kinds
                        lengths
                        list
                    }
                    Text("Die meisten Strecken kommen von [OpenStreetMap](https://www.openstreetmap.org/copyright), dazu Routen anderer DigiFit-Nutzer. Beim Teilen eigener Routen werden Start und Ziel standardmäßig um 200 m gekürzt, damit deine Adresse geschützt bleibt.")
                        .font(HUDFont.body(13)).foregroundColor(Palette.dim).tint(pal.accent)
                }
                .padding(16)
            }
            .refreshable { reload() }
        }
        .onAppear { if cloud.loggedIn && loc.coord == nil { loc.request() } }   // ohne Konto gibt es hier keine Routen, also auch keine Frage nach dem Standort
        .onChange(of: cloud.loggedIn) { on in if on { loc.request() } }
        .task(id: query) { await load(query) }
        .ownRoutes($ownOpen)
        .sheet(item: $selected, onDismiss: { Task { await load(query, quiet: true) } }) { RouteDetail(route: $0).environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $showAccount) { AccountView().environmentObject(w).environment(\.palette, pal) }
    }

    private var kinds: some View {
        // Fünf Knöpfe nebeneinander sind zu eng für „Wandern“, deshalb lässt sich die Reihe schieben
        slide {
            ForEach(RouteFind.kinds, id: \.name) { k in
                Button(k.name) { if kind != k.id { length = nil; kind = k.id } }.buttonStyle(HUDButtonStyle(active: kind == k.id)).frame(minWidth: 68)
                    .accessibilityAddTraits(kind == k.id ? .isSelected : [])
            }
        }
    }

    private var lengths: some View {
        slide {
            Button("Nur Rundwege") { loop.toggle() }.buttonStyle(HUDButtonStyle(active: loop)).fixedSize().accessibilityAddTraits(loop ? .isSelected : [])
            ForEach(Array(RouteFind.lengths(kind).enumerated()), id: \.element.name) { i, l in
                Button(l.name) { length = length == i ? nil : i }.buttonStyle(HUDButtonStyle(active: length == i)).fixedSize()
                    .accessibilityAddTraits(length == i ? .isSelected : [])
            }
        }
    }

    private func slide<C: View>(@ViewBuilder _ row: () -> C) -> some View {
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 6) { row() }.padding(.horizontal, 16) }.padding(.horizontal, -16)
    }

    @ViewBuilder private var list: some View {
        if loc.coord == nil && query.text.isEmpty && !Screenshots.active {
            if loc.denied || loc.failed {
                note(loc.denied ? "Standort ist aus. Erlaube ihn in den Einstellungen, um Routen in der Nähe zu sehen, oder such oben nach einem Ort."
                                : "Dein Standort ließ sich nicht bestimmen. Zieh die Seite nach unten, um es noch einmal zu versuchen, oder such oben nach einem Ort.", Palette.amber)
            } else { note("Dein Standort wird gesucht …", Palette.dim) }
        } else if failed {
            note("Die Routen ließen sich nicht laden. Prüf deine Internetverbindung.", Palette.amber)
            Button("Neu laden") { reload() }.buttonStyle(HUDButtonStyle())
        } else if let routes {
            let shown = routes.filter { !Moderation.shared.isBlocked($0.creator) }
            if shown.isEmpty { note("Dazu gibt es hier keine Route. Nimm eine andere Länge oder Sportart, such nach einem Ort oder zeichne deine eigene Strecke.", Palette.dim) }
            ForEach(shown) { r in row(r) }
            if more { Button(loadingMore ? "Einen Moment …" : "Mehr Routen") { next() }.buttonStyle(HUDButtonStyle()).disabled(loadingMore) }
        } else { ProgressView().tint(pal.accent).frame(maxWidth: .infinity) }
    }
    private func note(_ t: String, _ c: Color) -> some View { Text(t).font(HUDFont.body(14)).foregroundColor(c) }

    private func reload() { if loc.coord == nil { loc.request() }; again += 1 }

    /// quiet: nur auffrischen, ohne die Liste vorher zu leeren
    private func load(_ q: Query, quiet: Bool = false) async {
        guard q.on, q.here != nil || !q.text.isEmpty || Screenshots.active else { return }
        if quiet { guard let n = routes?.count, n <= 40 else { return } }   // nach „Mehr Routen“ nicht zurückspringen
        else {
            routes = nil; failed = false; more = false
            if !q.text.isEmpty {   // erst suchen, wenn man kurz nicht tippt
                try? await Task.sleep(nanoseconds: 500_000_000)
                if Task.isCancelled { return }
            }
        }
        let found = await cloud.searchRoutes(q.here, kind: q.kind, text: q.text, km: q.km, loop: q.loop, skip: 0)
        guard !Task.isCancelled, q == query else { return }   // inzwischen etwas anderes gewählt
        if quiet && found == nil { return }
        failed = found == nil; routes = found ?? []; more = (found ?? []).count >= 40
    }

    private func next() {
        let q = query, old = routes ?? []
        loadingMore = true
        Task {
            let found = await cloud.searchRoutes(q.here, kind: q.kind, text: q.text, km: q.km, loop: q.loop, skip: old.count)
            loadingMore = false
            guard q == query else { return }
            guard let found else { Router.shared.flash("Die Routen ließen sich nicht laden. Prüf deine Internetverbindung."); return }
            let known = Set(old.map(\.id))
            routes = old + found.filter { !known.contains($0.id) }; more = found.count >= 40
        }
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
                        Text("\(r.icon) \(r.title)").font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text).lineLimit(2).multilineTextAlignment(.leading)
                        Spacer()
                        Text(String(format: "%.1f km", locale: german, r.distance_m / 1000)).font(HUDFont.mono(12)).foregroundColor(pal.accent).fixedSize()
                    }
                    Text(facts(r)).font(HUDFont.mono(12)).foregroundColor(Palette.dim).multilineTextAlignment(.leading)
                    if r.rating != nil || r.best_s != nil {
                        HStack(spacing: 10) {
                            if let rt = r.rating { mark("star.fill", String(format: "%.1f (%d)", locale: german, rt, r.ratings ?? 0), "Bewertung") }
                            if let b = r.best_s { mark("trophy.fill", durationText(b), "Rekord") }
                            if let m = r.my_best_s { mark("person.fill", durationText(m), "Deine Bestzeit") }
                        }
                        .font(HUDFont.mono(12)).foregroundColor(Palette.dim)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func facts(_ r: SharedRoute) -> String {
        var l = [r.kindLabel]
        if r.loop == true { l.append("Rundweg") }
        if let p = r.place { l.append(p) }
        if let a = r.away_km { l.append(String(format: "%.1f km entfernt", locale: german, a)) }
        if r.visibility == "friends" { l.append("nur Freunde") }
        return l.joined(separator: " · ")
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
    @State private var ranks: [RouteRank]?
    @State private var friends = false
    @State private var stars: Int?
    @State private var askWay = false
    @State private var duel = false
    /// Mit dieser Sportart loslegen
    @State private var start: SharedRoute?

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(route.title).font(HUDFont.display(16, black: true)).foregroundColor(Palette.text).lineLimit(3)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    RouteMap(route: [], color: UIColor(pal.accent), guide: points, follow: false)
                        .frame(height: 240).clipShape(ChamferShape())
                    HStack(spacing: 14) {
                        Text(facts).font(HUDFont.mono(12)).foregroundColor(Palette.dim)
                        Spacer()
                        if route.osm { wayButton } else { ReportMenu(kind: "route", targetID: route.id, user: route.creator) }
                    }
                    if let d = route.description, !d.isEmpty { Text(d).font(HUDFont.body(15)) }
                    startButtons
                    ShareLink(item: RouteFind.text(id: route.id, title: route.title, meters: route.distance_m, kind: route.kind, place: route.place, site: AccountRules.site)) {
                        Label("An Freunde schicken", systemImage: "square.and.arrow.up")
                    }.buttonStyle(HUDButtonStyle())
                    // Freunde müssen die Route auch sehen können
                    if route.visibility == "public" {
                        Button { duel = true } label: { Label("Freunde herausfordern", systemImage: "person.2.fill") }.buttonStyle(HUDButtonStyle())
                    }
                    Button { openStart() } label: { Label("Weg zum Startpunkt", systemImage: "mappin.and.ellipse") }.buttonStyle(HUDButtonStyle())
                    Text("Los geht es am grünen Punkt. Gewertet wird die Zeit vom Start bis zum Ziel, wenn du mindestens 80 % der Strecke geschafft hast." + (RouteFind.byBike(route.kind) ? " E-Bike-Fahrten zählen nicht für die Bestenliste." : ""))
                        .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    SectionTitle(text: "Bestenliste")
                    HStack(spacing: 6) { tab("Alle", false); tab("Freunde", true) }
                    board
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
                    if route.osm {
                        Text("Strecke: [© OpenStreetMap-Mitwirkende](https://www.openstreetmap.org/copyright) (ODbL). Wege können gesperrt oder geändert sein. Achte auf Schilder und den Verkehr.")
                            .font(HUDFont.body(13)).foregroundColor(Palette.dim).tint(pal.accent)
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
            stars = await cloud.myRating(route.id)
        }
        .task(id: friends) { ranks = nil; await loadRanks() }
        .sheet(isPresented: $duel) {
            NavigationStack {
                NewDuelView(key: "route:\(route.id)", title: route.title, unit: "time")
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { duel = false } } }
            }.environmentObject(w).environment(\.palette, pal)
        }
        .fullScreenCover(item: $start, onDismiss: { Task { await loadRanks() } }) { r in
            RunView(follow: r, followPoints: RouteDraw.dense(points.map { RoutePoint($0) }).map(\.location)).clockVeil().environmentObject(w).environment(\.palette, pal)
        }
    }

    private var facts: String {
        var l = [route.kindLabel, String(format: "%.2f km", locale: german, route.distance_m / 1000)]
        if let p = route.place { l.append(p) }
        if !route.osm, let n = route.creator_name { l.append("von \(n)") }
        return l.joined(separator: " · ")
    }

    @ViewBuilder private var startButtons: some View {
        if route.osm && RouteFind.onFoot(route.kind) {
            HStack(spacing: 8) {
                Button("Laufen") { go("run") }.buttonStyle(HUDButtonStyle(filled: true))
                Button("Wandern") { go("hike") }.buttonStyle(HUDButtonStyle(filled: route.kind == "hike"))
            }.disabled(points.count < 2)
        } else {
            Button("Diese Route starten") { go(route.kind) }.buttonStyle(HUDButtonStyle(filled: true)).disabled(points.count < 2)
        }
    }
    private func go(_ kind: String) {
        if RunSession.shared.running { Router.shared.flash("Es läuft schon ein Training. Beende es zuerst."); return }
        var r = route; r.kind = kind; start = r
    }

    private func openStart() {
        let m = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: route.start_lat, longitude: route.start_lon)))
        m.name = "Start: \(route.title)"
        m.openInMaps()
    }

    private func tab(_ name: String, _ on: Bool) -> some View {
        Button(name) { friends = on }.buttonStyle(HUDButtonStyle(active: friends == on)).accessibilityAddTraits(friends == on ? .isSelected : [])
    }

    private func loadRanks() async {
        let f = friends, l = await cloud.routeLeaderboard(route.id, friends: f)
        if f == friends && !Task.isCancelled { ranks = l }
    }

    @ViewBuilder private var board: some View {
        if let ranks {
            let shown = ranks.filter { !Moderation.shared.isBlocked($0.user_id) }
            if shown.isEmpty { EmptyNote(friends ? "Von dir und deinen Freunden gibt es hier noch keine Zeit." : "Noch keine Zeiten. Hol dir den Rekord!") }
            ForEach(shown) { r in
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
        } else { ProgressView().tint(pal.accent).frame(maxWidth: .infinity) }
    }

    /// Katalog-Route melden: hier geht es um den Weg, nicht um eine Person
    private var wayButton: some View {
        Button { askWay = true } label: { Image(systemName: "flag").font(.system(size: 18)).foregroundColor(Palette.dim).frame(minWidth: 44, minHeight: 44).accessibilityLabel("Route melden") }
            .confirmationDialog("Stimmt etwas nicht?", isPresented: $askWay, titleVisibility: .visible) {
                ForEach(["Weg gesperrt", "Strecke falsch eingezeichnet", "Zu gefährlich", "Falsche Angaben"], id: \.self) { r in
                    Button(r) { Task { await Moderation.shared.report(kind: "route", targetID: route.id, reason: r) } }
                }
                Button("Abbrechen", role: .cancel) {}
            }
    }
}

/// Nach dem Training: Strecke ins Verzeichnis teilen
struct ShareRouteView: View {
    let path: [CLLocation]
    let kind: String
    /// Vorschlag für den Namen, lässt sich ändern
    var name = ""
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
                    TextField("Name der Route, z. B. Seerunde", text: $title).textFieldStyle(HUDFieldStyle()).onAppear { if title.isEmpty { title = name } }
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
