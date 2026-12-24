import SwiftUI
import UniformTypeIdentifiers

// MARK: - Modell: Startseite wie beim iPhone (Seiten mit Symbolen, Ordnern und Widgets)

enum WidgetSize: Int, Codable, CaseIterable {
    case small = 1, medium = 2, large = 3
    var label: String { [.small: "Klein", .medium: "Mittel", .large: "Groß"][self]! }
}

struct HomeItem: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case app, folder, widget, heart, coach }
    var id = UUID()
    var kind: Kind
    var dest: Dest? = nil
    var widget: WidgetKind? = nil
    var size: WidgetSize = .small
    var name: String = ""
    var apps: [Dest] = []

    static func app(_ d: Dest) -> HomeItem { HomeItem(kind: .app, dest: d) }
    static func folder(_ n: String, _ a: [Dest]) -> HomeItem { HomeItem(kind: .folder, name: n, apps: a) }
    static func w(_ k: WidgetKind, _ s: WidgetSize) -> HomeItem { HomeItem(kind: .widget, widget: k, size: s) }

    /// Breite und Höhe in Rasterfeldern (4 Spalten)
    var span: (w: Int, h: Int) {
        switch kind {
        case .app, .folder: return (1, 1)
        case .coach: return (4, 1)
        case .heart: return size == .large ? (4, 3) : (4, 2)
        case .widget: return size == .small ? (2, 2) : size == .medium ? (4, 2) : (4, 4)
        }
    }
    var isIcon: Bool { kind == .app || kind == .folder }
}

final class HomeStore: ObservableObject {
    static let shared = HomeStore()
    @Published var pages: [[HomeItem]] { didSet { Storage.save(pages, "home.json") } }

    init() {
        pages = Storage.load("home.json", as: [[HomeItem]].self) ?? HomeStore.defaults
        if pages.isEmpty { pages = HomeStore.defaults }
        addBloodPressureOnce()
    }

    /// Wer schon eine eigene Startseite hat, bekommt „Blutdruck“ einmalig in den Ordner mit den Medikamenten
    private func addBloodPressureOnce() {
        guard !UserDefaults.standard.bool(forKey: "home.bp") else { return }
        UserDefaults.standard.set(true, forKey: "home.bp")
        guard !pages.joined().contains(where: { $0.dest == .blutdruck || $0.apps.contains(.blutdruck) }) else { return }
        for p in pages.indices { for i in pages[p].indices where pages[p][i].kind == .folder && pages[p][i].apps.contains(.medis) {
            pages[p][i].apps.insert(.blutdruck, at: 0)
            return
        } }
    }

    static var defaults: [[HomeItem]] {
        [
            [HomeItem(kind: .coach), HomeItem(kind: .heart, size: .large),
             .app(.tagesform), .app(.gps), .app(.training), .app(.essen),
             .app(.wasser), .app(.coach), .folder("Auswertung", Dest.fAuswertung.children), .folder("Fitness", Dest.fTraining.children),
             .folder("Wohlbefinden", Dest.fWohl.children), .folder("Freunde", Dest.fFreunde.children), .app(.uhr), .app(.alle)],
            [.w(.schritte, .small), .w(.schlaf, .small), .w(.gegessen, .medium), .w(.tagesform, .small), .w(.wasser, .small),
             .w(.abenteuer, .medium), .app(.level), .app(.stimmung), .app(.routen), .app(.freunde)],
        ]
    }

    func remove(_ id: UUID) {
        for p in pages.indices { pages[p].removeAll { $0.id == id } }
        cleanup()
    }

    func move(_ id: UUID, before target: UUID, after: Bool) {
        guard id != target, let s = locate(id) else { return }
        let item = pages[s.0].remove(at: s.1)
        guard let t = locate(target) else { pages[s.0].insert(item, at: s.1); return }
        pages[t.0].insert(item, at: min(pages[t.0].count, after ? t.1 + 1 : t.1))
    }

    func moveToEnd(_ id: UUID, page: Int) {
        guard let s = locate(id), page < pages.count else { return }
        let item = pages[s.0].remove(at: s.1)
        pages[page].append(item)
        cleanup()
    }

    /// Symbol auf Symbol: Ordner bilden oder in Ordner legen
    func merge(_ id: UUID, into target: UUID) {
        guard id != target, let s = locate(id), let t = locate(target) else { return }
        let (sp, si) = s, (tp, ti) = t
        let src = pages[sp][si], dst = pages[tp][ti]
        guard src.kind == .app, let sd = src.dest else { return }
        if dst.kind == .folder {
            if !dst.apps.contains(sd) { pages[tp][ti].apps.append(sd) }
        } else if dst.kind == .app, let dd = dst.dest {
            pages[tp][ti] = HomeItem(id: dst.id, kind: .folder, name: "Ordner", apps: [dd, sd])
        } else { return }
        pages[sp].removeAll { $0.id == id }
        cleanup()
    }

    func add(_ item: HomeItem, page: Int) {
        if page < pages.count { pages[page].append(item) } else { pages.append([item]) }
    }

    /// Während des Bearbeitens bleiben leere Seiten stehen (für „Neue Seite“)
    var editing = false

    func resetToDefault() { pages = HomeStore.defaults }

    func cleanup() {
        for p in pages.indices {
            for i in pages[p].indices where pages[p][i].kind == .folder && pages[p][i].apps.count == 1 {
                pages[p][i] = .app(pages[p][i].apps[0])
            }
            pages[p].removeAll { $0.kind == .folder && $0.apps.isEmpty }
        }
        if pages.count > 1 && !editing { pages.removeAll { $0.isEmpty } }
        if pages.isEmpty { pages = [[]] }
    }

    func locate(_ id: UUID) -> (Int, Int)? {
        for p in pages.indices { if let i = pages[p].firstIndex(where: { $0.id == id }) { return (p, i) } }
        return nil
    }

    /// Einfaches Raster wie beim iPhone: von links oben nach rechts unten auffüllen
    static func layout(_ items: [HomeItem]) -> [(HomeItem, Int, Int)] {
        var used = Set<Int>()   // row * 4 + col
        var out: [(HomeItem, Int, Int)] = []
        for it in items {
            let (w, h) = it.span
            var row = 0, placed = false
            while !placed {
                for col in 0...(4 - w) {
                    let cells = (0..<h).flatMap { r in (0..<w).map { c in (row + r) * 4 + col + c } }
                    if cells.allSatisfy({ !used.contains($0) }) {
                        cells.forEach { used.insert($0) }
                        out.append((it, col, row)); placed = true; break
                    }
                }
                row += 1
            }
        }
        return out
    }
}

// MARK: - Startseite

struct HomeTab: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Binding var style: HeartStyle
    @ObservedObject private var router = Router.shared
    @ObservedObject private var store = HomeStore.shared
    @State private var scores = DayScores()
    @State private var page = UserDefaults.standard.bool(forKey: "screenshots") ? UserDefaults.standard.integer(forKey: "home.page") : 0
    @State private var editing = UserDefaults.standard.bool(forKey: "screenshots") && UserDefaults.standard.bool(forKey: "home.edit")
    @State private var dragging: UUID?
    @State private var openFolder: UUID?
    @State private var adding = false
    @State private var search = false
    /// Untere Kante der Seite, siehe `AboveBar`
    @State private var bottom: CGFloat = 0

    init(style: Binding<HeartStyle>) { _style = style }

    /// Was unten von der schwebenden Leiste verdeckt ist
    private var covered: CGFloat { max(0, bottom - router.barTop) }

    var body: some View {
        NavigationStack(path: $router.homePath) {
            ZStack {
                HUDBackground(wallpaper: true)
                VStack(spacing: 0) {
                    topBar.padding(.horizontal, 16)
                    GeometryReader { area in
                        // Leiste und Seitenpunkte liegen über der Seite
                        let reserve = covered / 2 + 27
                        TabView(selection: $page) {
                            ForEach(Array(store.pages.indices), id: \.self) { p in
                                ScrollView(showsIndicators: false) {
                                    PageGrid(items: store.pages[p], room: area.size.height - 8 - reserve, page: p, scores: scores, style: style,
                                             editing: $editing, dragging: $dragging, openFolder: $openFolder)
                                        .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, reserve)
                                }
                                .tag(p)
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: .never))
                    }
                    // Lange Seiten enden hinter der Mitte der Leiste. Bis zum Bildschirmrand geht nicht:
                    // Seiten im TabView verrutschen, sobald er den sicheren Bereich verlässt.
                    .padding(.bottom, covered / 2)
                }
                .overlay(alignment: .bottom) { dots.padding(.bottom, covered) }
                if let f = openFolder, let loc = store.locate(f) {
                    FolderOverlay(item: $store.pages[loc.0][loc.1], editing: editing) { withAnimation(.spring(response: 0.35)) { openFolder = nil } }
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { bottom = $0 }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Dest.self) { DestView(dest: $0, style: $style).modifier(AboveBar()).environmentObject(w).environment(\.palette, pal) }
        }
        .onChange(of: editing) { on in
            store.editing = on
            if !on { dragging = nil; store.cleanup(); page = min(page, store.pages.count - 1) }
        }
        .onChange(of: dragging) { d in
            // Abgebrochenes Ziehen: Symbol nicht blass stehen lassen
            guard let d else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { if dragging == d { dragging = nil } }
        }
        .onChange(of: router.closeFolder) { _ in withAnimation { openFolder = nil; editing = false; page = 0 } }
        .onAppear {
            scores = Recovery.compute(history: w.history, live: w.live, liveHR: w.liveHR, age: w.workout.age, hrv: (today: nil, base: nil), healthResting: [:])
        }
        .sheet(isPresented: $adding) { AddToHomeView(page: page).environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $search) { SearchView().environment(\.palette, pal) }
    }

    private var connected: Bool { w.status == .connected || w.demo || w.bpm != nil }

    @ViewBuilder private var topBar: some View {
        if editing {
            HStack {
                Button { adding = true } label: {
                    Image(systemName: "plus").font(.system(size: TextScale.f * 17, weight: .bold)).frame(width: 44, height: 44)
                        .background(GlassBackground(shape: Circle()))
                }
                Spacer()
                Menu {
                    Button("Standard wiederherstellen", role: .destructive) { withAnimation { store.resetToDefault(); page = 0 } }
                } label: {
                    Image(systemName: "arrow.counterclockwise").font(.system(size: TextScale.f * 15, weight: .bold)).frame(width: 44, height: 44)
                        .background(GlassBackground(shape: Circle()))
                }.accessibilityLabel("Startseite zurücksetzen")
                Button("Neue Seite") { store.pages.append([]); withAnimation { page = store.pages.count - 1 } }
                    .font(.system(size: TextScale.f * 15, weight: .semibold)).padding(.horizontal, 14).frame(height: 44)
                    .background(GlassBackground(shape: Capsule()))
                Button("Fertig") { withAnimation { editing = false } }
                    .font(.system(size: TextScale.f * 15, weight: .bold)).padding(.horizontal, 16).frame(height: 44)
                    .background(Capsule().fill(pal.accent)).foregroundColor(pal.onAccent)
            }
            .foregroundColor(Palette.text)
            .padding(.vertical, 6)
        } else {
            HStack(spacing: 16) {
                Button { router.open(.uhr) } label: {
                    HStack(spacing: 6) {
                        Circle().fill(connected ? Palette.green : Palette.amber).frame(width: 8, height: 8)
                        Text(connected ? "Uhr" + (w.battery.map { " · \($0) %" } ?? "") : "Uhr getrennt").font(.system(size: TextScale.f * 15, weight: .semibold))
                    }
                    .padding(.horizontal, 16).frame(height: 44).background(GlassBackground(shape: Capsule()))
                }.buttonStyle(.plain)
                Spacer()
                // Zwei Knöpfe in einer Glas-Kapsel, wie in iOS-Werkzeugleisten
                HStack(spacing: 0) {
                    Button { search = true } label: { Image(systemName: "magnifyingglass").frame(width: 44, height: 44) }.accessibilityLabel("Suche")
                    Button { router.open(.konto) } label: { Image(systemName: "person.crop.circle").frame(width: 44, height: 44) }.accessibilityLabel("Konto")
                }
                .padding(.horizontal, 4).background(GlassBackground(shape: Capsule()))
            }
            .font(.system(size: TextScale.f * 19, weight: .semibold))
            .foregroundColor(Palette.text)
            .padding(.vertical, 6)
        }
    }

    private var dots: some View {
        HStack(spacing: 8) {
            ForEach(Array(store.pages.indices), id: \.self) { p in
                Circle().fill(Palette.text.opacity(p == page ? 0.95 : 0.35)).frame(width: 7, height: 7)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(store.pages.count > 1 ? AnyView(GlassBackground(shape: Capsule())) : AnyView(EmptyView()))
        .padding(.bottom, 4)
        .opacity(store.pages.count > 1 ? 1 : 0)
    }
}

/// Eine Seite im Raster
struct PageGrid: View {
    let items: [HomeItem]
    /// Platz für eine Seite, ohne zu scrollen
    let room: CGFloat
    let page: Int
    var scores: DayScores
    let style: HeartStyle
    @Binding var editing: Bool
    @Binding var dragging: UUID?
    @Binding var openFolder: UUID?
    @ObservedObject private var store = HomeStore.shared

    init(items: [HomeItem], room: CGFloat, page: Int, scores: DayScores, style: HeartStyle, editing: Binding<Bool>, dragging: Binding<UUID?>, openFolder: Binding<UUID?>) {
        self.items = items; self.room = room; self.page = page; self.scores = scores; self.style = style
        _editing = editing; _dragging = dragging; _openFolder = openFolder
    }

    var body: some View {
        let heights = rowHeights
        GeometryReader { g in
            let cw = g.size.width / 4
            let placed = HomeStore.layout(items)
            ZStack(alignment: .topLeading) {
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { if editing { withAnimation { editing = false } } }
                    .onDrop(of: [.text], delegate: PageDrop(page: page, dragging: $dragging))
                ForEach(placed, id: \.0.id) { it, col, row in
                    let (sw, sh) = it.span
                    let w = CGFloat(sw) * cw, h = heights[row..<(row + sh)].reduce(0, +)
                    HomeCell(item: it, page: page, size: CGSize(width: w, height: h), scores: scores, style: style,
                             editing: $editing, dragging: $dragging, openFolder: $openFolder)
                        .frame(width: w, height: h)
                        .offset(x: CGFloat(col) * cw, y: heights[..<row].reduce(0, +))
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: items)
        }
        .frame(height: heights.reduce(0, +))
    }

    /// Höhe jeder Reihe. Die Coach-Leiste ist flach und braucht keine ganze Symbolreihe.
    /// Passt die Seite dann fast, rücken die übrigen Reihen etwas zusammen, damit sie ganz über der Leiste steht. Sonst wird gescrollt.
    private var rowHeights: [CGFloat] {
        let placed = HomeStore.layout(items)
        let full = (UIScreen.main.bounds.width - 28) / 4 * 1.12
        let flat = Set(placed.filter { $0.0.kind == .coach }.map { $0.2 })
        let rows = max(placed.map { $0.2 + $0.0.span.h }.max() ?? 1, 5)
        let fixed = CGFloat(flat.count) * min(full, 68)
        // Symbol (60), Beschriftung und Ränder müssen in die Reihe passen
        let least = max(full * 0.82, 69 + 15 * TextScale.f)
        let fitting = (room - fixed) / CGFloat(max(1, rows - flat.count))
        let row = fitting < full && fitting >= least ? fitting : full
        return (0..<rows).map { flat.contains($0) ? min(full, 68) : row }
    }
}

struct PageDrop: DropDelegate {
    let page: Int
    @Binding var dragging: UUID?
    func performDrop(info: DropInfo) -> Bool {
        if let d = dragging { withAnimation { HomeStore.shared.moveToEnd(d, page: page) } }
        dragging = nil
        return true
    }
}

struct CellDrop: DropDelegate {
    let target: HomeItem
    let size: CGSize
    @Binding var dragging: UUID?
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool {
        guard let d = dragging, d != target.id else { dragging = nil; return false }
        let store = HomeStore.shared
        let p = info.location
        let center = abs(p.x - size.width / 2) < size.width * 0.28 && abs(p.y - size.height / 2) < size.height * 0.3
        let src = store.locate(d).map { store.pages[$0.0][$0.1] }
        withAnimation(.spring(response: 0.4)) {
            if center, target.isIcon, src?.kind == .app { store.merge(d, into: target.id) }
            else { store.move(d, before: target.id, after: p.x > size.width / 2) }
        }
        dragging = nil
        return true
    }
}

/// Ein Eintrag mit Wackeln, Minus-Knopf und Ziehen im Bearbeiten-Modus
struct HomeCell: View {
    let item: HomeItem
    let page: Int
    let size: CGSize
    var scores: DayScores
    let style: HeartStyle
    @Binding var editing: Bool
    @Binding var dragging: UUID?
    @Binding var openFolder: UUID?
    @State private var wiggle = false
    @ObservedObject private var store = HomeStore.shared

    init(item: HomeItem, page: Int, size: CGSize, scores: DayScores, style: HeartStyle, editing: Binding<Bool>, dragging: Binding<UUID?>, openFolder: Binding<UUID?>) {
        self.item = item; self.page = page; self.size = size; self.scores = scores; self.style = style
        _editing = editing; _dragging = dragging; _openFolder = openFolder
    }

    var body: some View {
        content
            .padding(item.isIcon ? 2 : 6)
            .overlay(alignment: .topLeading) {
                if editing {
                    Button { withAnimation { store.remove(item.id) } } label: {
                        Image(systemName: "minus").font(.system(size: TextScale.f * 12, weight: .heavy)).foregroundColor(.black)
                            .frame(width: 24, height: 24).background(Circle().fill(Color(white: 0.88)))
                            .shadow(radius: 2)
                    }
                    .offset(x: item.isIcon ? 6 : 0, y: -4)
                    .transition(.scale)
                }
            }
            .rotationEffect(.degrees(editing ? (wiggle ? 1.6 : -1.6) * (item.isIcon ? 1 : 0.35) : 0))
            .animation(editing ? .easeInOut(duration: 0.13).repeatForever(autoreverses: true).delay(Double(abs(item.id.hashValue % 7)) * 0.02) : .default, value: wiggle)
            .onChange(of: editing) { e in wiggle = e }
            .onAppear { if editing { wiggle = true } }
            .opacity(dragging == item.id ? 0.35 : 1)
            .onDrop(of: [.text], delegate: CellDrop(target: item, size: size, dragging: $dragging))
            .modifier(EditGestures(item: item, page: page, editing: $editing, dragging: $dragging))
    }

    @ViewBuilder private var content: some View {
        switch item.kind {
        case .app:
            if let d = item.dest { AppIcon(dest: d) { if !editing { Router.shared.open(d) } } }
        case .folder:
            FolderIcon(item: item) { withAnimation(.spring(response: 0.35)) { openFolder = item.id } }
        case .widget:
            if let k = item.widget { WidgetTile(kind: k, scores: scores, size: item.size).allowsHitTesting(!editing) }
        case .heart:
            HeartWidget(scores: scores, style: style, large: item.size == .large).allowsHitTesting(!editing)
        case .coach:
            CoachBar().allowsHitTesting(!editing)
        }
    }
}

struct EditGestures: ViewModifier {
    let item: HomeItem
    let page: Int
    @Binding var editing: Bool
    @Binding var dragging: UUID?
    @ObservedObject private var store = HomeStore.shared

    func body(content: Content) -> some View {
        if editing {
            content
                .onDrag {
                    dragging = item.id
                    return NSItemProvider(object: item.id.uuidString as NSString)
                }
                .contextMenu { editMenu }
        } else {
            content
                .contextMenu {
                    Button { withAnimation { editing = true } } label: { Label("Home-Bildschirm bearbeiten", systemImage: "apps.iphone") }
                    if item.kind == .widget || item.kind == .heart { sizeButtons }
                    Button(role: .destructive) { withAnimation { store.remove(item.id) } } label: { Label("Entfernen", systemImage: "minus.circle") }
                }
        }
    }

    @ViewBuilder private var editMenu: some View {
        if item.kind == .widget || item.kind == .heart { sizeButtons }
        if store.pages.count > 1 {
            ForEach(Array(store.pages.indices), id: \.self) { p in
                if p != page { Button("Auf Seite \(p + 1) verschieben") { withAnimation { store.moveToEnd(item.id, page: p) } } }
            }
        }
        Button("Auf neue Seite") { store.pages.append([]); store.moveToEnd(item.id, page: store.pages.count - 1) }
    }

    @ViewBuilder private var sizeButtons: some View {
        ForEach(item.kind == .heart ? [WidgetSize.medium, .large] : WidgetSize.allCases, id: \.self) { s in
            Button {
                if let loc = store.locate(item.id) { withAnimation(.spring()) { store.pages[loc.0][loc.1].size = s } }
            } label: { Label(s.label + (item.size == s ? " ✓" : ""), systemImage: s == .small ? "square" : s == .medium ? "rectangle" : "square.grid.2x2") }
        }
    }
}

// MARK: - Symbole und Ordner

/// App-Symbol: auf dem iPhone-Look abgerundetes Quadrat, sonst rund
struct AppIcon: View {
    let dest: Dest
    var size: CGFloat = 60
    var showLabel = true
    var action: () -> Void
    init(dest: Dest, size: CGFloat = 60, showLabel: Bool = true, action: @escaping () -> Void) {
        self.dest = dest; self.size = size; self.showLabel = showLabel; self.action = action
    }
    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                IconShape(size: size) {
                    ZStack {
                        IconFill(color: dest.color)
                        Image(systemName: dest.symbol).font(.system(size: TextScale.f * size * 0.42, weight: .semibold)).foregroundColor(.white)
                    }
                }
                .shadow(color: .black.opacity(0.25), radius: 5, y: 3)
                .overlay(alignment: .topTrailing) { ProLockBadge(dest: dest, size: size) }
                if showLabel {
                    Text(dest.title).font(.system(size: TextScale.f * 12, weight: .medium)).foregroundColor(Palette.text)
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .shadow(color: AppDesign.current.light ? .clear : .black.opacity(0.6), radius: 2, y: 1)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PressScale())
    }
}

struct IconShape<C: View>: View {
    let size: CGFloat
    @ViewBuilder var content: C
    var body: some View {
        content
            .frame(width: size, height: size)
            .clipShape(IconOutline(size: size))
            .overlay(IconOutline(size: size).stroke(IconFill.edge, lineWidth: 1))
    }
}

/// Umriss eines Symbols: rund bei Warm und Cyber, sonst das weiche iOS-Quadrat
struct IconOutline: Shape {
    let size: CGFloat
    func path(in r: CGRect) -> Path {
        AppDesign.current == .warm || AppDesign.current == .cyber ? Circle().path(in: r)
            : RoundedRectangle(cornerRadius: size * 0.27, style: .continuous).path(in: r)
    }
}

/// Farbfläche eines Symbols: oben etwas heller, unten etwas dunkler
struct IconFill: View {
    let color: Color
    /// Lichtkante oben links und unten rechts, wie bei Liquid-Glass-Symbolen
    static let edge = LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.05), .white.opacity(0.32)], startPoint: .topLeading, endPoint: .bottomTrailing)
    var body: some View {
        color.overlay(LinearGradient(colors: [.white.opacity(0.18), .clear, .black.opacity(0.10)], startPoint: .top, endPoint: .bottom))
    }
}

struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.92 : 1).animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct FolderIcon: View {
    let item: HomeItem
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                IconShape(size: 60) {
                    ZStack {
                        GlassBackground(shape: Rectangle())
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(13), spacing: 4), count: 3), spacing: 4) {
                            ForEach(item.apps.prefix(9), id: \.self) { d in
                                RoundedRectangle(cornerRadius: 3.5, style: .continuous).fill(d.color).frame(width: 13, height: 13)
                                    .overlay(Image(systemName: d.symbol).font(.system(size: TextScale.f * 6.5, weight: .bold)).foregroundColor(.white))
                            }
                        }
                    }
                }
                .shadow(color: .black.opacity(0.2), radius: 5, y: 3)
                Text(item.name).font(.system(size: TextScale.f * 12, weight: .medium)).foregroundColor(Palette.text).lineLimit(1)
                    .shadow(color: AppDesign.current.light ? .clear : .black.opacity(0.6), radius: 2, y: 1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PressScale())
    }
}

/// Geöffneter Ordner: groß in der Mitte, Hintergrund verschwommen
struct FolderOverlay: View {
    @Binding var item: HomeItem
    let editing: Bool
    var close: () -> Void
    @ObservedObject private var store = HomeStore.shared

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).ignoresSafeArea().onTapGesture(perform: close)
            VStack(spacing: 18) {
                if editing {
                    TextField("Ordnername", text: $item.name).multilineTextAlignment(.center)
                        .font(.system(size: TextScale.f * 28, weight: .bold)).foregroundColor(Palette.text)
                } else {
                    Text(item.name).font(.system(size: TextScale.f * 28, weight: .bold)).foregroundColor(Palette.text)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 18) {
                    ForEach(item.apps, id: \.self) { d in
                        AppIcon(dest: d) { close(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { Router.shared.open(d) } }
                            .overlay(alignment: .topLeading) {
                                if editing {
                                    Button {
                                        // aus dem Ordner auf die Seite legen
                                        item.apps.removeAll { $0 == d }
                                        if let loc = store.locate(item.id) { store.pages[loc.0].append(.app(d)) }
                                        store.cleanup()
                                    } label: {
                                        Image(systemName: "minus").font(.system(size: TextScale.f * 11, weight: .heavy)).foregroundColor(.black)
                                            .frame(width: 22, height: 22).background(Circle().fill(Color(white: 0.88)))
                                    }.offset(x: 8, y: -4)
                                }
                            }
                    }
                }
                .padding(22)
                .background(GlassBackground(shape: RoundedRectangle(cornerRadius: 34, style: .continuous)))
            }
            .padding(.horizontal, 34)
        }
    }
}

// MARK: - Widgets

/// Herz-Widget, beim GPS-Training mit Karte
struct HeartWidget: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    var scores: DayScores
    let style: HeartStyle
    var large: Bool
    @ObservedObject private var run = RunSession.shared

    var body: some View {
        if run.running { runCard } else if w.workout.running { workoutCard } else { heart }
    }

    private var heart: some View {
        Button { Router.shared.open(.uhr) } label: {
            VStack(spacing: 2) {
                HeartView(style: style, bpm: w.bpm).frame(maxHeight: .infinity)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(w.bpm.map(String.init) ?? "--")
                        .font(AppDesign.current.techy ? HUDFont.display(large ? 44 : 32, black: true) : .system(size: TextScale.f * (large ? 54 : 38), weight: .bold))
                        .foregroundColor(Palette.text).shadow(color: AppDesign.current.techy ? pal.accent.opacity(0.6) : .clear, radius: 10)
                    Text("BPM").font(.system(size: TextScale.f * 14, weight: .bold)).foregroundColor(Palette.glassAccent(pal.accent))
                }
                if large {
                    HStack(spacing: 18) {
                        mini("sun.max.fill", Pro.shared.isPro ? (scores.readiness.map { "\($0)" } ?? "--") : "🔒", "Tagesform")
                        mini("figure.walk", (w.steps ?? 0).formatted(), "Schritte")
                        mini("bed.double.fill", scores.sleepHours.map { String(format: "%.1f h", $0) } ?? "--", "Schlaf")
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.plain)
    }

    private func mini(_ sym: String, _ v: String, _ l: String) -> some View {
        VStack(spacing: 1) {
            Label(v, systemImage: sym).font(.system(size: TextScale.f * 14, weight: .bold)).foregroundColor(Palette.text)
            Text(l).font(.system(size: TextScale.f * 10)).foregroundColor(Palette.onGlass)
        }
    }

    @AppStorage(RadarStatus.key) private var radarOn = true

    private var runCard: some View {
        Button { Router.shared.open(.gps) } label: {
            VStack(spacing: 8) {
                RouteMap(route: run.route, color: UIColor(pal.accent), guide: run.followPoints, radar: radarOn)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.white.opacity(0.35), lineWidth: 1))
                    .shadow(color: .black.opacity(0.3), radius: 14, y: 6)
                    .allowsHitTesting(false)
                HStack(spacing: 18) {
                    mini("map", String(format: "%.2f km", run.meters / 1000), run.sport.name)
                    mini("timer", String(format: "%d:%02d", Int(run.elapsed) / 60, Int(run.elapsed) % 60), "Zeit")
                    mini("heart.fill", w.bpm.map(String.init) ?? "--", "Puls")
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var workoutCard: some View {
        Button { Router.shared.open(.training) } label: {
            VStack(spacing: 6) {
                HeartView(style: style, bpm: w.bpm).frame(maxHeight: .infinity)
                HStack(spacing: 18) {
                    mini("heart.fill", w.bpm.map(String.init) ?? "--", "Puls")
                    mini("timer", String(format: "%d:%02d", Int(w.workout.elapsed) / 60, Int(w.workout.elapsed) % 60), w.workout.sport.name)
                    mini("flame.fill", "\(Int(w.workout.kcal))", "kcal")
                }
                Text("Training läuft · tippen zum Öffnen").font(.system(size: TextScale.f * 12, weight: .medium)).foregroundColor(Palette.green)
            }
        }
        .buttonStyle(.plain)
    }
}

/// „Frag den Coach …“ als Leiste
struct CoachBar: View {
    @Environment(\.palette) var pal
    @AppStorage("coach.draft") private var draft = ""
    @AppStorage("coach.autosend") private var autosend = false
    @State private var ask = ""
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").foregroundColor(pal.accent)
            TextField("Frag den Coach …", text: $ask).foregroundColor(Palette.text).submitLabel(.send).onSubmit(send)
            Button(action: send) {
                Image(systemName: "arrow.up").font(.system(size: TextScale.f * 15, weight: .bold)).foregroundColor(pal.onAccent)
                    .frame(width: 38, height: 38).background(Circle().fill(pal.accent))
            }
        }
        .padding(.leading, 14).padding(.trailing, 6).frame(height: 50)
        .background(GlassBackground(shape: Capsule()))
        .frame(maxHeight: .infinity)
    }
    private func send() {
        let t = ask.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty { draft = t; autosend = true; ask = "" }
        Router.shared.open(.coach)
    }
}

enum WidgetKind: String, CaseIterable, Codable, Identifiable {
    case puls, schritte, tagesform, schlaf, gegessen, wasser, level, abenteuer, plan, gewicht
    var id: String { rawValue }
    var title: String {
        [.puls: "Puls", .schritte: "Schritte", .tagesform: "Tagesform", .schlaf: "Schlaf", .gegessen: "Gegessen", .wasser: "Wasser",
         .level: "Level", .abenteuer: "Virtuelle Strecke", .plan: "Trainingsplan", .gewicht: "Gewicht"][self]!
    }
    var symbol: String {
        [.puls: "heart.fill", .schritte: "figure.walk", .tagesform: "sun.max.fill", .schlaf: "bed.double.fill", .gegessen: "fork.knife",
         .wasser: "drop.fill", .level: "star.fill", .abenteuer: "mountain.2.fill", .plan: "calendar", .gewicht: "scalemass.fill"][self]!
    }
    var dest: Dest {
        [.puls: .uhr, .schritte: .statistik, .tagesform: .tagesform, .schlaf: .tagesform, .gegessen: .ernaehrung, .wasser: .ernaehrung,
         .level: .level, .abenteuer: .level, .plan: .plan, .gewicht: .ernaehrung][self]!
    }
}

/// Widget in drei Größen
struct WidgetTile: View {
    let kind: WidgetKind
    var scores: DayScores
    var size: WidgetSize
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @ObservedObject private var n = NutritionStore.shared
    @ObservedObject private var xp = XP.shared
    @ObservedObject private var adv = Adventures.shared

    init(kind: WidgetKind, scores: DayScores, size: WidgetSize = .small) { self.kind = kind; self.scores = scores; self.size = size }

    var body: some View {
        Button { Router.shared.open(kind.dest) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Label(kind.title, systemImage: kind.symbol).font(.system(size: TextScale.f * 13, weight: .semibold)).foregroundColor(Palette.glassAccent(pal.accent))
                Spacer(minLength: 0)
                content
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(GlassBackground(shape: RoundedRectangle(cornerRadius: 28, style: .continuous)))
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .shadow(color: .black.opacity(AppDesign.current.light ? 0.08 : 0.25), radius: 10, y: 4)
        }
        .buttonStyle(PressScale())
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .puls:
            big(w.bpm.map(String.init) ?? "--", "bpm")
            if size != .small { HRChart(values: w.liveHR.suffix(60).map(\.v)).frame(maxHeight: size == .large ? 200 : 60) }
        case .schritte:
            big((w.steps ?? 0).formatted(), size == .small ? "" : "von \(StepGoal.value.formatted())")
            bar(Double(w.steps ?? 0) / Double(StepGoal.value))
            if size == .large { weekBars { d in Double(w.history.steps.filter { Calendar.current.isDate($0.t, inSameDayAs: d) }.reduce(0) { $0 + $1.steps }) } }
        case .tagesform:
            big(Pro.shared.isPro ? (scores.readiness.map(String.init) ?? "--") : "🔒", Pro.shared.isPro ? "/ 100" : "Pro")
            if size != .small && Pro.shared.isPro { Text(scores.readinessText).font(.system(size: TextScale.f * 13)).foregroundColor(Palette.onGlass).lineLimit(size == .large ? 6 : 2) }
        case .schlaf:
            big(scores.sleepHours.map { String(format: "%.1f", $0) } ?? "--", "Std.")
            Text(Pro.shared.isPro ? (scores.sleepScore.map { "Score \($0)" } ?? "") : "").font(.system(size: TextScale.f * 12)).foregroundColor(Palette.onGlass)
            if size == .large, let last = lastNight { Hypnogram(segments: last) }
        case .gegessen:
            big("\(Int(n.totals(on: Date()).kcal))", "/ \(Int(n.goals.kcal)) kcal")
            bar(n.totals(on: Date()).kcal / max(1, n.goals.kcal))
            if size != .small {
                let t = n.totals(on: Date())
                Text(String(format: "Eiweiß %.0f g · KH %.0f g · Fett %.0f g", t.protein, t.carbs, t.fat)).font(.system(size: TextScale.f * 12)).foregroundColor(Palette.onGlass)
            }
        case .wasser:
            big("\(Int(n.waterMl(on: Date())))", "ml")
            bar(n.waterMl(on: Date()) / max(1, n.goals.waterMl))
        case .level:
            big("Level \(xp.level)", size == .small ? "" : xp.title)
            bar(xp.progress)
        case .abenteuer:
            if let a = adv.active {
                Text("\(a.icon) \(a.name)").font(.system(size: TextScale.f * 15, weight: .semibold)).foregroundColor(Palette.text).lineLimit(1)
                bar(adv.km / a.km)
                Text(String(format: "%.1f von %.0f km", adv.km, a.km)).font(.system(size: TextScale.f * 12)).foregroundColor(Palette.onGlass)
            } else { Text("Strecke starten").font(.system(size: TextScale.f * 14)).foregroundColor(Palette.onGlass) }
        case .plan:
            if let nx = Plans.shared.next {
                Text(nx.title).font(.system(size: TextScale.f * 15, weight: .semibold)).foregroundColor(Palette.text).lineLimit(2)
                if size != .small { Text(nx.detail).font(.system(size: TextScale.f * 12)).foregroundColor(Palette.onGlass).lineLimit(size == .large ? 6 : 2) }
            } else { Text("Plan wählen").font(.system(size: TextScale.f * 14)).foregroundColor(Palette.onGlass) }
        case .gewicht:
            big(n.latestKg.map { String(format: "%.1f", $0) } ?? "--", "kg")
        }
    }

    private var lastNight: [SleepSegment]? {
        let s = w.history.sleep.filter { $0.end > Date().addingTimeInterval(-18 * 3600) }
        return s.isEmpty ? nil : s
    }

    private func big(_ v: String, _ u: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(v).font(.system(size: TextScale.f * (size == .small ? 28 : 32), weight: .bold)).foregroundColor(Palette.text).minimumScaleFactor(0.5).lineLimit(1)
            Text(u).font(.system(size: TextScale.f * 12, weight: .medium)).foregroundColor(Palette.onGlass).lineLimit(1)
        }
    }
    private func bar(_ f: Double) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.glassBar(pal.accent).opacity(0.18))
                Capsule().fill(Palette.glassBar(pal.accent)).frame(width: g.size.width * min(1, max(0, f)))
            }
        }.frame(height: 6)
    }
    private func weekBars(_ value: @escaping (Date) -> Double) -> some View {
        let cal = Calendar.current
        let days = (0..<7).reversed().map { cal.date(byAdding: .day, value: -$0, to: cal.startOfDay(for: Date()))! }
        let vals = days.map(value)
        let top = max(vals.max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                VStack(spacing: 3) {
                    Capsule().fill(Palette.glassBar(pal.accent).opacity(i == 6 ? 1 : 0.6)).frame(height: max(4, CGFloat(vals[i] / top) * 110))
                    Text(d.formatted(.dateTime.weekday(.narrow))).font(.system(size: TextScale.f * 10)).foregroundColor(Palette.onGlass)
                }.frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - Hinzufügen (wie die Widget-Galerie beim iPhone)

struct AddToHomeView: View {
    let page: Int
    @EnvironmentObject var w: WatchManager
    @Environment(\.dismiss) var dismiss
    @Environment(\.palette) var pal
    @ObservedObject private var store = HomeStore.shared
    @State private var size: WidgetSize = .small
    @State private var q = ""

    var body: some View {
        NavigationStack {
            ZStack {
                HUDBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Image(systemName: "magnifyingglass").foregroundColor(Palette.dim)
                            TextField("Widgets und Symbole suchen", text: $q).foregroundColor(Palette.text)
                        }.padding(12).background(GlassBackground(shape: Capsule()))
                        Text("Widgets").font(.system(size: TextScale.f * 22, weight: .bold)).foregroundColor(Palette.text)
                        Picker("Größe", selection: $size) { ForEach(WidgetSize.allCases, id: \.self) { Text($0.label).tag($0) } }.pickerStyle(.segmented)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            if match("herz puls") {
                                gallery("Herz", "heart.fill") { store.add(HomeItem(kind: .heart, size: size == .small ? .medium : size), page: page) }
                            }
                            if match("coach frag") {
                                gallery("Coach-Leiste", "sparkles") { store.add(HomeItem(kind: .coach), page: page) }
                            }
                            ForEach(WidgetKind.allCases.filter { match($0.title) }) { k in
                                gallery(k.title, k.symbol) { store.add(.w(k, size), page: page) }
                            }
                        }
                        Text("Symbole").font(.system(size: TextScale.f * 22, weight: .bold)).foregroundColor(Palette.text).padding(.top, 6)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 16) {
                            ForEach(Dest.searchable.filter { match($0.title + " " + $0.keywords) }) { d in
                                AppIcon(dest: d) { store.add(.app(d), page: page); dismiss() }
                            }
                        }
                    }.padding(16)
                }
            }
            .navigationTitle("Hinzufügen").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } } }
        }
    }

    private func match(_ s: String) -> Bool { q.isEmpty || s.lowercased().contains(q.lowercased()) }

    private func gallery(_ t: String, _ sym: String, add: @escaping () -> Void) -> some View {
        Button { add(); dismiss() } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: sym).font(.system(size: TextScale.f * 22, weight: .semibold)).foregroundColor(pal.accent)
                Text(t).font(.system(size: TextScale.f * 15, weight: .semibold)).foregroundColor(Palette.text)
                Text("+ \(size.label)").font(.system(size: TextScale.f * 12)).foregroundColor(Palette.dim)
            }
            .padding(14).frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .background(GlassBackground(shape: RoundedRectangle(cornerRadius: 26, style: .continuous)))
        }.buttonStyle(PressScale())
    }
}

// MARK: - Umschalter (Doppeltipp auf Home)

struct SwitcherView: View {
    @ObservedObject private var router = Router.shared
    @Environment(\.palette) var pal
    @State private var drag: [String: CGFloat] = [:]

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
                .onTapGesture { withAnimation(.spring(response: 0.35)) { router.switcher = false } }
            VStack(spacing: 16) {
                Text(router.recents.isEmpty ? "Noch nichts geöffnet" : "Zuletzt geöffnet").font(.system(size: TextScale.f * 15, weight: .semibold)).foregroundColor(Palette.dim)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
                        ForEach(router.recents.reversed(), id: \.self) { key in card(key) }
                    }
                    .padding(.horizontal, 40)
                }
                Text("Nach oben wischen zum Schließen · tippen zum Öffnen").font(.system(size: TextScale.f * 12)).foregroundColor(Palette.dim)
            }
        }
    }

    private func card(_ key: String) -> some View {
        let info = Router.recentInfo(key)
        return VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: info.symbol).font(.system(size: TextScale.f * 13, weight: .bold)).foregroundColor(.white)
                    .frame(width: 26, height: 26).background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(info.color))
                Text(info.title).font(.system(size: TextScale.f * 14, weight: .semibold)).foregroundColor(Palette.text)
                Spacer()
            }
            ZStack {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(LinearGradient(colors: [info.color.opacity(0.85), info.color.opacity(0.35), Palette.bg], startPoint: .top, endPoint: .bottom))
                VStack(spacing: 14) {
                    Image(systemName: info.symbol).font(.system(size: TextScale.f * 54, weight: .semibold)).foregroundColor(.white)
                    Text(info.title).font(.system(size: TextScale.f * 20, weight: .bold)).foregroundColor(.white)
                }
            }
            .frame(width: 210, height: 400)
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.25)))
            .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
        }
        .frame(width: 210)
        .offset(y: min(0, drag[key] ?? 0))
        .opacity(1 + Double(min(0, drag[key] ?? 0)) / 400)
        .gesture(
            DragGesture()
                .onChanged { drag[key] = $0.translation.height }
                .onEnded { v in
                    if v.translation.height < -120 { withAnimation { router.recents.removeAll { $0 == key } } }
                    withAnimation(.spring()) { drag[key] = 0 }
                }
        )
        .onTapGesture {
            withAnimation(.spring(response: 0.35)) { router.switcher = false }
            router.openRecent(key)
        }
    }
}
