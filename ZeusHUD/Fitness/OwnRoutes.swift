import SwiftUI
import MapKit
import CoreLocation

// Eigene Routen auf der Karte zeichnen, speichern und nachlaufen. Regeln: RouteDraw.swift. Gegenstücke: Android ui/OwnRouteScreens.kt, Web js/ui-routenbau.js

/// Bleibt nur auf dem iPhone, bis man eine Route selbst teilt
struct OwnRoute: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var kind: String
    var created: Int64
    var pts: [[Double]]

    var line: [RoutePoint] { pts.compactMap { $0.count == 2 ? RoutePoint(lat: $0[0], lon: $0[1]) : nil } }
    /// Beim Nachlaufen und Teilen mit Zwischenpunkten
    var dense: [CLLocation] { RouteDraw.dense(line).map(\.location) }
    var shared: SharedRoute {
        let l = line
        return SharedRoute(id: id, title: name, kind: kind, visibility: "own", distance_m: RouteDraw.length(l), start_lat: l.first?.lat ?? 0, start_lon: l.first?.lon ?? 0, creator: "", own: true)
    }
}

extension RoutePoint {
    init(_ l: CLLocation) { self.init(lat: l.coordinate.latitude, lon: l.coordinate.longitude, t: Int64((l.timestamp.timeIntervalSince1970 * 1000).rounded())) }
    init(_ c: CLLocationCoordinate2D) { self.init(lat: c.latitude, lon: c.longitude) }
    var coord: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
    var location: CLLocation { CLLocation(latitude: lat, longitude: lon) }
}

struct RouteDraft: Equatable {
    /// Route, die gerade geändert wird, sonst nil
    var id: String?
    var name = ""
    var kind = "run"
    var steps: RouteDraw.Steps = []
}

final class OwnRoutes: ObservableObject {
    static let shared = OwnRoutes()
    static let kinds = [("run", "Laufen"), ("cycle", "Rad"), ("hike", "Wandern"), ("kayak", "Paddeln")]
    static func label(_ k: String) -> String { kinds.first { $0.0 == k }?.1 ?? Sports.by(k).name }

    @Published private(set) var list = Storage.load("own-routes.json", as: [OwnRoute].self) ?? []
    /// Was gerade gezeichnet wird. Bleibt liegen, wenn man die Seite kurz verlässt.
    @Published var draft = RouteDraft()

    func set(_ l: [OwnRoute]) { list = l; Storage.save(l, "own-routes.json") }
    func put(_ r: OwnRoute) {
        var l = list
        if let i = l.firstIndex(where: { $0.id == r.id }) { l[i] = r } else { l.insert(r, at: 0) }
        set(l)
    }
    func drop(_ id: String) { set(list.filter { $0.id != id }) }
    func edit(_ r: OwnRoute?) { draft = r.map { RouteDraft(id: $0.id, name: $0.name, kind: $0.kind, steps: RouteDraw.split($0.line)) } ?? RouteDraft() }
    /// Speichert die Zeichnung und liefert die Kennung der Route
    func save() -> String {
        let old = list.first { $0.id == draft.id }, name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let r = OwnRoute(id: old?.id ?? UUID().uuidString.lowercased(), name: name.isEmpty ? "Meine Route" : String(name.prefix(60)), kind: draft.kind,
                         created: old?.created ?? Int64(Date().timeIntervalSince1970 * 1000), pts: RouteDraw.line(draft.steps).map { [$0.lat, $0.lon] })
        put(r); draft = RouteDraft()
        return r.id
    }

    #if targetEnvironment(simulator)
    /// Beispiele für die Bildschirmfotos
    func demo(drawing: Bool = false) {
        let l = [(52.5145, 13.3501), (52.5146, 13.3570), (52.5128, 13.3633), (52.5102, 13.3640), (52.5089, 13.3561), (52.5110, 13.3498)].map { RoutePoint(lat: $0.0, lon: $0.1) }
        list = [OwnRoute(id: "demo-a", name: "Runde durch den Tiergarten", kind: "run", created: 1, pts: (l + l.prefix(1)).map { [$0.lat, $0.lon] }),
                OwnRoute(id: "demo-b", name: "Radtour zur Havel", kind: "cycle", created: 0, pts: [[52.5145, 13.3501], [52.5096, 13.2600], [52.5031, 13.2010]])]
        draft = drawing ? RouteDraft(steps: RouteDraw.split(l)) : RouteDraft()
    }
    #endif
}

private func km(_ l: [RoutePoint], _ digits: Int = 1) -> String { String(format: "%.\(digits)f km", locale: german, RouteDraw.length(l) / 1000) }
private let routeSymbol = "point.topleft.down.curvedto.point.bottomright.up"

/// Einstieg beim GPS-Training und im Routen-Verzeichnis. Das Fenster dazu öffnet `ownRoutes` an der Seite selbst.
struct OwnRoutesCard: View {
    @Binding var open: Bool
    @ObservedObject private var own = OwnRoutes.shared
    var body: some View {
        AskCard(symbol: routeSymbol, color: Hue.distance, text: own.list.isEmpty ? "Eigene Route auf der Karte zeichnen" : "Eigene Routen (\(own.list.count))") { open = true }
    }
}

private struct OwnRoutesCover: ViewModifier {
    @Binding var open: Bool
    let closed: () -> Void
    @EnvironmentObject private var w: WatchManager
    @Environment(\.palette) private var pal
    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: $open, onDismiss: closed) {
            OwnRoutesView(page: OwnRoutes.shared.list.isEmpty && OwnRoutes.shared.draft.steps.isEmpty ? .draw : .list).environmentObject(w).environment(\.palette, pal)
        }
    }
}
extension View {
    /// Nicht an die Karte hängen: Die verschwindet beim Start des Trainings und nähme das offene Fenster mit
    func ownRoutes(_ open: Binding<Bool>, closed: @escaping () -> Void = {}) -> some View { modifier(OwnRoutesCover(open: open, closed: closed)) }
}

/// Liste, einzelne Route und Zeichnen auf einer Seite, damit sich keine Fenster stapeln
struct OwnRoutesView: View {
    enum Page: Equatable { case list, route(String), draw }
    @State var page: Page
    @ObservedObject private var own = OwnRoutes.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            switch page {
            case .list: OwnRouteList(page: $page) { dismiss() }
            case .route(let id):
                if let r = own.list.first(where: { $0.id == id }) { OwnRoutePage(r: r, page: $page).id(id) } else { OwnRouteList(page: $page) { dismiss() } }
            case .draw:
                // Zurück geht es dorthin, wo man herkam: zur Route, zur Liste oder ganz hinaus
                RouteDrawView(page: $page) {
                    if let id = own.draft.id, own.list.contains(where: { $0.id == id }) { page = .route(id) } else if own.list.isEmpty && own.draft.steps.isEmpty { dismiss() } else { page = .list }
                }
            }
        }
        .flashBar()
    }
}

private struct Head: View {
    let title: String
    let button: String
    let close: () -> Void
    var body: some View {
        HStack {
            Text(title).font(HUDFont.title).foregroundColor(Palette.text).lineLimit(2).minimumScaleFactor(0.7)
            Spacer()
            Button(button, action: close).buttonStyle(HUDButtonStyle()).frame(width: 100)
        }
    }
}

private func hint(_ t: String) -> some View { Text(t).font(HUDFont.body(14)).foregroundColor(Palette.dim).fixedSize(horizontal: false, vertical: true) }

/// Zeichnen beginnen. Eine angefangene Zeichnung geht nur nach Rückfrage verloren.
private struct DrawButton: View {
    let route: OwnRoute?
    var filled = false
    let go: () -> Void
    @ObservedObject private var own = OwnRoutes.shared
    private var label: some View { Label(route == nil ? "Route zeichnen" : "Bearbeiten", systemImage: "pencil") }
    var body: some View {
        Group {
            if own.draft.steps.isEmpty {
                Button { start() } label: { label }
            } else {
                AskButton(title: route == nil ? "Neue Route zeichnen?" : "Diese Route bearbeiten?", text: "Deine angefangene Route geht dabei verloren.",
                          yes: route == nil ? "Neu zeichnen" : "Bearbeiten", action: start) { label }
            }
        }
        .buttonStyle(HUDButtonStyle(filled: filled))
    }
    private func start() { own.edit(route); go() }
}

private struct OwnRouteList: View {
    @Binding var page: OwnRoutesView.Page
    let close: () -> Void
    @ObservedObject private var own = OwnRoutes.shared
    @Environment(\.palette) private var pal

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Head(title: "Eigene Routen", button: "Fertig", close: close)
                    if !own.draft.steps.isEmpty { AskCard(symbol: "pencil", color: Palette.amber, text: "Angefangene Route weiterzeichnen") { page = .draw } }
                    DrawButton(route: nil, filled: true) { page = .draw }
                    if own.list.isEmpty { hint("Noch keine eigenen Routen. Zeichne deine Runde auf der Karte, dann weißt du vorher, wie lang sie ist.") }
                    ForEach(own.list) { row($0) }
                    hint("Deine Routen bleiben auf diesem iPhone, bis du eine davon teilst.")
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
    }

    private func row(_ r: OwnRoute) -> some View {
        Button { page = .route(r.id) } label: {
            HStack(spacing: 12) {
                IconChip(symbol: routeSymbol, color: Hue.of(Hue.distance, pal), size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.name).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text).multilineTextAlignment(.leading)
                    Text(OwnRoutes.label(r.kind)).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(km(r.line)).font(HUDFont.display(16)).foregroundColor(Palette.text).lineLimit(1).fixedSize()
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim)
            }
            .padding(14).modifier(TileSurface())
        }
        .buttonStyle(SoftPress()).accessibilityElement(children: .combine)
    }
}

private struct OwnRoutePage: View {
    let r: OwnRoute
    @Binding var page: OwnRoutesView.Page
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var own = OwnRoutes.shared
    @ObservedObject private var pro = Pro.shared
    @Environment(\.palette) private var pal
    @State private var run = false
    @State private var locked = false
    @State private var sharing = false
    @State private var taken = false

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Head(title: r.name, button: "Zurück") { page = .list }
                    // Neue Karte nach dem Umdrehen oder Ändern, sonst bliebe der alte Ausschnitt stehen
                    RouteMap(route: [], color: UIColor(pal.accent), guide: r.line.map(\.location), follow: false).id(r.pts)
                        .frame(height: 280).clipShape(ChamferShape())
                    HStack {
                        Text(km(r.line)).font(HUDFont.display(20)).foregroundColor(Palette.text)
                        Spacer()
                        Text(OwnRoutes.label(r.kind)).font(HUDFont.body(15)).foregroundColor(Palette.dim)
                    }
                    Button { if !pro.isPro { locked = true } else if RunSession.shared.running { taken = true } else { run = true } } label: {
                        Label("Diese Route starten", systemImage: pro.isPro ? "play.fill" : "lock.fill")
                    }
                    .buttonStyle(HUDButtonStyle(filled: true))
                    HStack(spacing: 8) {
                        DrawButton(route: r) { page = .draw }
                        Button { sharing = true } label: { Label("Teilen", systemImage: pro.isPro ? "square.and.arrow.up" : "lock.fill") }.buttonStyle(HUDButtonStyle())
                    }
                    Button("Richtung umdrehen") {
                        var x = r
                        x.pts.reverse(); own.put(x)
                        Router.shared.flash("Start und Ziel sind getauscht.")
                    }
                    .buttonStyle(HUDButtonStyle())
                    Button { remove() } label: { Label("Route löschen", systemImage: "trash") }.buttonStyle(HUDButtonStyle())
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .alert("Es läuft schon ein Training", isPresented: $taken) { Button("OK", role: .cancel) {} } message: { Text("Beende es zuerst, dann kannst du diese Route starten.") }
        .sheet(isPresented: $locked) { ProView(feature: "Routen nachlaufen").environment(\.palette, pal) }
        .sheet(isPresented: $sharing) { ProGate("Routen teilen") { ShareRouteView(path: r.dense, kind: r.kind, name: r.name) }.environment(\.palette, pal) }
        .fullScreenCover(isPresented: $run) { RunView(follow: r.shared, followPoints: r.dense).clockVeil().environmentObject(w).environment(\.palette, pal) }
    }

    private func remove() {
        let all = own.list
        page = .list
        own.drop(r.id)
        Router.shared.flash("\(r.name) gelöscht") { OwnRoutes.shared.set(all) }
    }
}

private struct RouteDrawView: View {
    @Binding var page: OwnRoutesView.Page
    let close: () -> Void
    @ObservedObject private var own = OwnRoutes.shared
    @StateObject private var loc = OneShotLocation()
    @StateObject private var map = DrawMapHandle()
    @Environment(\.palette) private var pal
    @State private var paint = false
    @State private var full = false
    @State private var last: CLLocationCoordinate2D?

    private var line: [RoutePoint] { RouteDraw.line(own.draft.steps) }

    var body: some View {
        let line = self.line, can = RouteDraw.open(own.draft.steps)
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Head(title: "Route zeichnen", button: "Zurück", close: close)
                    Segmented(options: [(false, "Punkte tippen"), (true, "Weg malen")], selection: $paint)
                    hint(paint ? "Fahr mit dem Finger den Weg entlang, auch in mehreren Stücken. Zum Verschieben der Karte wechsle zu „Punkte tippen“."
                         : "Tippe auf den Start und dann auf jede Abzweigung und Kurve. Dazwischen geht die Linie geradeaus.")
                    DrawMap(line: line, color: UIColor(pal.accent), paint: paint, center: loc.coord ?? last, handle: map,
                            tap: { p in change(grow: true) { RouteDraw.tap($0, p) } }, stroke: { l, tol in change(grow: true) { RouteDraw.stroke($0, l, tol) } })
                        .frame(height: 400).clipShape(ChamferShape())
                        .overlay(ChamferShape().stroke(pal.accent.opacity(0.4), lineWidth: 1))
                        .overlay(alignment: .topTrailing) { knobs }
                    if loc.coord == nil && line.isEmpty && !loc.failed { Button { loc.request() } label: { Label("Zu meinem Standort", systemImage: "location.fill") }.buttonStyle(HUDButtonStyle()) }
                    if loc.failed { note("Dein Standort ist gerade nicht verfügbar. Du kannst die Karte auch selbst dorthin schieben.") }
                    if full { note("Mehr Punkte passen nicht in eine Route.") }
                    HStack {
                        Text(km(line, 2)).font(HUDFont.display(28)).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.6)
                        Spacer()
                        Button("Rückgängig") { change { RouteDraw.undo($0) } }.buttonStyle(HUDButtonStyle()).fixedSize().disabled(own.draft.steps.isEmpty)
                    }
                    HStack(spacing: 8) {
                        Button("Zurück zum Start") { change(grow: true) { RouteDraw.close($0) } }.buttonStyle(HUDButtonStyle())
                        Button("Gleicher Weg zurück") { change(grow: true) { RouteDraw.back($0) } }.buttonStyle(HUDButtonStyle())
                    }
                    .disabled(!can)
                    TextField("Name, z. B. Seerunde", text: $own.draft.name).textFieldStyle(HUDFieldStyle()).submitLabel(.done)
                    // Wie im Verzeichnis: Die Reihe lässt sich schieben, sonst wird „Wandern“ zu eng
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(OwnRoutes.kinds, id: \.0) { k in
                                Button(k.1) { own.draft.kind = k.0 }.buttonStyle(HUDButtonStyle(active: own.draft.kind == k.0)).frame(minWidth: 68)
                                    .accessibilityAddTraits(own.draft.kind == k.0 ? .isSelected : [])
                            }
                        }.padding(.horizontal, 16)
                    }
                    .padding(.horizontal, -16)
                    Button("Speichern") { page = .route(own.save()); Router.shared.flash("Route gespeichert") }.buttonStyle(HUDButtonStyle(filled: true)).disabled(line.count < 2)
                    if !own.draft.steps.isEmpty {
                        Button("Alles löschen und neu anfangen") {
                            let old = own.draft.steps
                            change { _ in [] }
                            Router.shared.flash("Zeichnung gelöscht") { OwnRoutes.shared.draft.steps = old }
                        }
                        .font(HUDFont.body(15, bold: true)).foregroundColor(pal.accent).frame(minHeight: 44)
                    }
                    hint("DigiFit prüft nicht, ob ein Weg erlaubt oder begehbar ist. Schau unterwegs auf Schilder und den Verkehr.")
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .task {
            // Ohne Nachfrage nur, wenn der Standort schon erlaubt ist. Sonst beginnt die Karte dort, wo das letzte Training losging.
            let ok = CLLocationManager().authorizationStatus
            if !Screenshots.active, ok == .authorizedWhenInUse || ok == .authorizedAlways { loc.request() }
            if let x = WorkoutLog.all().last(where: { ($0.meters ?? 0) > 0 && Sports.by($0.kind).gps }) { last = await WorkoutTraces.load(x, watch: []).route.first?.location.coordinate }
        }
    }

    /// grow: Es sollte etwas dazukommen. Bleibt alles gleich, obwohl die Route fast voll ist, sagt die Seite warum.
    private func change(grow: Bool = false, _ f: (RouteDraw.Steps) -> RouteDraw.Steps) {
        let old = own.draft.steps, new = f(old)
        full = grow && new.count == old.count && line.count > RouteDraw.most - 300
        own.draft.steps = new
    }
    private func note(_ t: String) -> some View { Text(t).font(HUDFont.body(14)).foregroundColor(Palette.amber).fixedSize(horizontal: false, vertical: true) }

    private var knobs: some View {
        VStack(spacing: 6) {
            knob("plus", "Näher") { map.zoom(0.5) }
            knob("minus", "Weiter weg") { map.zoom(2) }
            knob("viewfinder", "Ganze Strecke zeigen") { map.fit() }
        }
        .padding(8)
    }
    private func knob(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundColor(.white).frame(width: 44, height: 44).background(Circle().fill(Color.black.opacity(0.7)))
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }
}

// MARK: - Karte zum Zeichnen

/// Knöpfe neben der Karte
@MainActor final class DrawMapHandle: ObservableObject {
    fileprivate weak var coord: DrawMap.Coord?
    func zoom(_ f: Double) { coord?.zoom(f) }
    func fit() { coord?.fit(animated: true) }
}

/// Nimmt Tipps und gemalte Linien an und zeigt die Route
struct DrawMap: UIViewRepresentable {
    let line: [RoutePoint]
    let color: UIColor
    let paint: Bool
    let center: CLLocationCoordinate2D?
    let handle: DrawMapHandle
    let tap: (RoutePoint) -> Void
    let stroke: ([RoutePoint], Double) -> Void

    func makeCoordinator() -> Coord { Coord() }
    func makeUIView(context: Context) -> MKMapView {
        let m = MKMapView(), c = context.coordinator
        m.delegate = c
        m.overrideUserInterfaceStyle = .dark
        // Eine schräge oder gedrehte Karte hilft beim Zeichnen nicht und verdreht nur die Knöpfe
        m.isRotateEnabled = false; m.isPitchEnabled = false
        m.accessibilityLabel = "Karte zum Zeichnen"
        c.map = m; handle.coord = c
        let t = UITapGestureRecognizer(target: c, action: #selector(Coord.tapped(_:)))
        let p = UIPanGestureRecognizer(target: c, action: #selector(Coord.painted(_:)))
        p.maximumNumberOfTouches = 1
        t.delegate = c; p.delegate = c
        m.addGestureRecognizer(t); m.addGestureRecognizer(p)
        c.pan = p
        c.ink.fillColor = nil; c.ink.lineWidth = 5; c.ink.lineCap = .round; c.ink.lineJoin = .round
        c.ink.strokeColor = UIColor(red: 1, green: 0.70, blue: 0.24, alpha: 1).cgColor
        m.layer.addSublayer(c.ink)
        return m
    }
    func updateUIView(_ m: MKMapView, context: Context) {
        let c = context.coordinator
        c.tap = tap; c.stroke = stroke; c.color = color
        c.pan?.isEnabled = paint
        m.isScrollEnabled = !paint
        c.show(line)
        c.move(to: center)
    }

    final class Dot: MKPointAnnotation { var tint = UIColor.white; var size: CGFloat = 8 }

    final class Coord: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        weak var map: MKMapView?
        weak var pan: UIPanGestureRecognizer?
        let ink = CAShapeLayer()
        var color = UIColor.systemBlue
        var tap: (RoutePoint) -> Void = { _ in }
        var stroke: ([RoutePoint], Double) -> Void = { _, _ in }
        private var line: [RoutePoint] = [], drawn = false
        private var center: CLLocationCoordinate2D?, placed = false
        private var pts: [CGPoint] = []

        func show(_ l: [RoutePoint]) {
            guard let m = map, !drawn || l != line else { return }
            line = l; drawn = true
            m.removeOverlays(m.overlays); m.removeAnnotations(m.annotations)
            let c = l.map(\.coord)
            if c.count > 1 { m.addOverlay(MKPolyline(coordinates: c, count: c.count)) }
            func dot(_ at: CLLocationCoordinate2D, _ tint: UIColor, _ size: CGFloat) -> Dot { let d = Dot(); d.coordinate = at; d.tint = tint; d.size = size; return d }
            var dots = c.count > 2 && c.count < 150 ? c[1..<(c.count - 1)].map { dot($0, .white, 8) } : []
            if c.count > 1, let z = c.last { dots.append(dot(z, .systemRed, 18)) }
            if let a = c.first { dots.append(dot(a, .systemGreen, 18)) }
            m.addAnnotations(dots)
        }
        /// Der Standort kommt oft erst nach der Karte. Hat man schon gezeichnet, bleibt der Ausschnitt.
        func move(to c: CLLocationCoordinate2D?) {
            guard !placed || (line.isEmpty && (c?.latitude != center?.latitude || c?.longitude != center?.longitude)) else { return }
            placed = true; center = c
            fit(animated: false)
        }
        func fit(animated: Bool) {
            guard let m = map else { return }
            if line.count > 1 {
                let c = line.map(\.coord)
                m.setVisibleMapRect(MKPolyline(coordinates: c, count: c.count).boundingMapRect, edgePadding: UIEdgeInsets(top: 40, left: 40, bottom: 40, right: 60), animated: animated)
            } else if let c = line.first?.coord ?? center {
                m.setRegion(MKCoordinateRegion(center: c, latitudinalMeters: 1200, longitudinalMeters: 1200), animated: animated)
            } else {
                m.setRegion(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 51.2, longitude: 10.4), span: MKCoordinateSpan(latitudeDelta: 9, longitudeDelta: 9)), animated: animated)
            }
        }
        func zoom(_ f: Double) {
            guard let m = map else { return }
            var r = m.region
            r.span = MKCoordinateSpan(latitudeDelta: min(90, max(0.0005, r.span.latitudeDelta * f)), longitudeDelta: min(90, max(0.0005, r.span.longitudeDelta * f)))
            m.setRegion(r, animated: true)
        }

        private func point(_ p: CGPoint, _ m: MKMapView) -> RoutePoint { RoutePoint(m.convert(p, toCoordinateFrom: m)) }

        @objc func tapped(_ g: UITapGestureRecognizer) {
            guard let m = map, g.state == .ended else { return }
            Haptic.tap()
            tap(point(g.location(in: m), m))
        }
        @objc func painted(_ g: UIPanGestureRecognizer) {
            guard let m = map else { return }
            let at = g.location(in: m)
            switch g.state {
            case .began:
                // Die Geste beginnt erst nach ein paar Millimetern, die Linie soll aber am ersten Berührungspunkt anfangen
                let t = g.translation(in: m)
                pts = [CGPoint(x: at.x - t.x, y: at.y - t.y), at]
            case .changed: pts.append(at)
            case .ended:
                let y = m.bounds.midY, meters = RouteDraw.dist(point(CGPoint(x: 0, y: y), m), point(CGPoint(x: 100, y: y), m)) / 100
                let l = pts.map { point($0, m) }
                pts = []
                stroke(l, meters * 2)
            default: pts = []
            }
            let path = CGMutablePath()
            if pts.count > 1 { path.addLines(between: pts) }
            CATransaction.begin(); CATransaction.setDisableActions(true)
            ink.path = path
            CATransaction.commit()
        }

        /// Der Tipp stört die Gesten der Karte nicht
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { g is UITapGestureRecognizer }
        /// Zwei schnelle Tipps sind zwei Punkte, kein Zoom. Beim Malen rollt die Seite nicht mit.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            guard let m = map else { return false }
            if g is UITapGestureRecognizer { return (other as? UITapGestureRecognizer).map { $0.numberOfTapsRequired > 1 && $0.numberOfTouchesRequired == 1 } ?? false }
            return other is UIPanGestureRecognizer && !(other.view?.isDescendant(of: m) ?? true)
        }

        func mapView(_ m: MKMapView, rendererFor o: MKOverlay) -> MKOverlayRenderer {
            let r = MKPolylineRenderer(overlay: o)
            r.strokeColor = color; r.lineWidth = 5; r.lineCap = .round; r.lineJoin = .round
            return r
        }
        func mapView(_ m: MKMapView, viewFor a: MKAnnotation) -> MKAnnotationView? {
            guard let d = a as? Dot else { return nil }
            let v = m.dequeueReusableAnnotationView(withIdentifier: "punkt") ?? MKAnnotationView(annotation: a, reuseIdentifier: "punkt")
            v.annotation = a
            v.frame = CGRect(x: 0, y: 0, width: d.size, height: d.size)
            v.backgroundColor = d.tint
            v.layer.cornerRadius = d.size / 2; v.layer.borderWidth = d.size > 10 ? 2.5 : 0
            v.layer.borderColor = UIColor.white.cgColor
            // Tipps auf einen Punkt gehen an die Karte
            v.isEnabled = false; v.isUserInteractionEnabled = false
            v.zPriority = d.size > 10 ? .max : .defaultUnselected
            return v
        }
    }
}
