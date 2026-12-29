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
        tidyOnce()
        addBloodPressureOnce()
        addValuesOnce()
    }

    /// In Ordnern einmalig aufräumen: statt der einzelnen Reiter („Statistik“, „Vorrat“ …) nur noch ihre gemeinsame Seite
    private func tidyOnce() {
        guard !UserDefaults.standard.bool(forKey: "home.tidy") else { return }
        UserDefaults.standard.set(true, forKey: "home.tidy")
        let new = AreaRules.tidy(pages)
        if new != pages { pages = new }
    }

    /// Wer schon eine eigene Startseite hat, bekommt „Meine Werte“ einmalig in den Ordner mit Blutdruck oder Medikamenten
    private func addValuesOnce() {
        guard !UserDefaults.standard.bool(forKey: "home.werte") else { return }
        UserDefaults.standard.set(true, forKey: "home.werte")
        guard !pages.joined().contains(where: { $0.dest == .werte || $0.apps.contains(.werte) }) else { return }
        for p in pages.indices { for i in pages[p].indices where pages[p][i].kind == .folder && (pages[p][i].apps.contains(.blutdruck) || pages[p][i].apps.contains(.medis)) {
            pages[p][i].apps.insert(.werte, at: 0)
            return
        } }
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

    /// Standard für neue Nutzer. Training, Essen, Coach und Mehr stehen immer in der Leiste unten und deshalb nicht noch einmal hier.
    /// Oben die schnellen Griffe, darunter die Ordner; Seite 2 zeigt nur Werte.
    static var defaults: [[HomeItem]] {
        [
            [HomeItem(kind: .coach), HomeItem(kind: .heart, size: .large),
             .app(.tagesform), .app(.gps), .app(.wasser), .app(.uhr),
             .folder("Fitness", Dest.fTraining.children.filter { $0 != .training }),
             .folder("Wohlbefinden", Dest.fWohl.children), .folder("Freunde", Dest.fFreunde.children), .app(.level)],
            [.w(.herz, .medium), .w(.schritte, .small), .w(.schlaf, .small), .w(.gegessen, .medium), .w(.tagesform, .small), .w(.wasser, .small),
             .w(.level, .small), .w(.abenteuer, .small), .w(.plan, .medium)],
        ]
    }

    /// Entfernen oder zurücksetzen, mit „Rückgängig“
    @MainActor func undoable(_ text: String, _ change: () -> Void) {
        let old = pages
        change()
        Router.shared.flash(text) { [weak self] in withAnimation { self?.pages = old } }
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

    /// Zugriff über die Kennung: der Platz kann sich ändern oder wegfallen, während der Ordner noch zu sehen ist
    func binding(_ item: HomeItem) -> Binding<HomeItem> {
        Binding(get: { self.locate(item.id).map { self.pages[$0.0][$0.1] } ?? item },
                set: { v in if let l = self.locate(item.id) { self.pages[l.0][l.1] = v } })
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
    @ObservedObject private var areas = Areas.shared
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
        let screens = areas.home(store.pages)
        NavigationStack(path: $router.homePath) {
            ZStack {
                HUDBackground(wallpaper: true)
                VStack(spacing: 0) {
                    if !editing { WeekBanner().padding(.horizontal, 12).padding(.top, 4) }
                    topBar.padding(.horizontal, 16)
                    GeometryReader { area in
                        // Leiste und Seitenpunkte liegen über der Seite
                        let reserve = covered / 2 + 27
                        TabView(selection: $page) {
                            ForEach(Array(screens.indices), id: \.self) { p in
                                ScrollView(showsIndicators: false) {
                                    PageGrid(items: screens[p], room: area.size.height - 8 - reserve, page: p, scores: scores, style: style,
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
                    FolderOverlay(item: store.binding(store.pages[loc.0][loc.1]), editing: editing) { withAnimation(.spring(response: 0.35)) { openFolder = nil } }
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
        .onChange(of: router.editHome) { _ in withAnimation { editing = true } }
        .onChange(of: router.closeFolder) { _ in withAnimation { openFolder = nil; editing = false; page = 0 } }
        .modifier(LiveScores(scores: $scores))
        .sheet(isPresented: $adding) { AddToHomeView(page: page).environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $search) { SearchView().environment(\.palette, pal) }
    }

    private var connected: Bool { w.linked }

    @ViewBuilder private var topBar: some View {
        if editing {
            HStack {
                Button { adding = true } label: {
                    Image(systemName: "plus").font(.system(size: TextScale.f * 17, weight: .bold)).frame(width: 44, height: 44)
                        .background(GlassBackground(shape: Circle()))
                }.accessibilityLabel("Etwas hinzufügen")
                Spacer()
                Menu {
                    Button("Standard wiederherstellen", role: .destructive) { withAnimation { store.undoable("Startseite zurückgesetzt") { store.resetToDefault() }; page = 0 } }
                } label: {
                    Image(systemName: "arrow.counterclockwise").font(.system(size: TextScale.f * 15, weight: .bold)).frame(width: 44, height: 44)
                        .background(GlassBackground(shape: Circle()))
                }.accessibilityLabel("Startseite zurücksetzen")
                Button("Neue Seite") { store.pages.append([]); withAnimation { page = store.pages.count - 1 } }
                    .font(HUDFont.ui(15, .semibold)).padding(.horizontal, 14).frame(height: 44)
                    .background(GlassBackground(shape: Capsule()))
                Button("Fertig") { withAnimation { editing = false } }
                    .font(HUDFont.ui(15, .bold)).padding(.horizontal, 16).frame(height: 44)
                    .background(Capsule().fill(pal.accent)).foregroundColor(pal.onAccent)
            }
            .foregroundColor(Palette.text)
            .padding(.vertical, 6)
        } else {
            HStack(spacing: 16) {
                Button { router.open(.uhr) } label: {
                    HStack(spacing: 6) {
                        Circle().fill(connected ? Palette.green : w.paired ? Palette.amber : Palette.dim).frame(width: 8, height: 8)
                        Text(connected ? "Uhr" + (w.battery.map { " · \($0) %" } ?? "") : w.paired ? "Uhr getrennt" : "Uhr verbinden").font(HUDFont.ui(15, .semibold))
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
        let least = max(full * 0.82, 69 + (AppDesign.current.techy ? 17 : 15) * TextScale.f)
        let fitting = (room - fixed) / CGFloat(max(1, rows - flat.count))
        // Ist Platz übrig, werden die Reihen höher, damit unten keine Lücke bleibt. Davon hat vor allem das Herz etwas.
        let row = fitting >= least ? min(fitting, full * 1.22) : full
        // Kleine iPhones: Reicht es knapp nicht, gibt nur das große Herz nach, die Symbole behalten ihre Mindesthöhe
        let heart = Set(placed.filter { $0.0.kind == .heart && $0.0.span.w == 4 }.flatMap { $0.2..<($0.2 + $0.0.span.h) })
        if fitting < least, !heart.isEmpty {
            let left = (room - fixed - CGFloat(rows - flat.count - heart.count) * least) / CGFloat(heart.count)
            if left >= full * 0.7 { return (0..<rows).map { flat.contains($0) ? min(full, 68) : heart.contains($0) ? left : least } }
        }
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
    @Environment(\.accessibilityReduceMotion) private var calm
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
                    Button { withAnimation { store.undoable("Von der Startseite entfernt") { store.remove(item.id) } } } label: {
                        Image(systemName: "minus").font(.system(size: TextScale.f * 12, weight: .heavy)).foregroundColor(.black)
                            .frame(width: 24, height: 24).background(Circle().fill(Color(white: 0.88)))
                            .shadow(radius: 2)
                    }
                    .accessibilityLabel("Von der Startseite entfernen")
                    .offset(x: item.isIcon ? 6 : 0, y: -4)
                    .transition(.scale)
                }
            }
            .rotationEffect(.degrees(editing && !calm ? (wiggle ? 1.6 : -1.6) * (item.isIcon ? 1 : 0.35) : 0))
            .animation(editing ? .easeInOut(duration: 0.13).repeatForever(autoreverses: true).delay(Double(abs(item.id.hashValue % 7)) * 0.02) : .default, value: wiggle)
            .onChange(of: editing) { e in wiggle = e && !calm }
            .onAppear { if editing && !calm { wiggle = true } }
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
                    Button { withAnimation { editing = true } } label: { Label("Startseite bearbeiten", systemImage: "apps.iphone") }
                    if item.kind == .widget || item.kind == .heart { sizeButtons }
                    Button(role: .destructive) { withAnimation { store.undoable("Von der Startseite entfernt") { store.remove(item.id) } } } label: { Label("Entfernen", systemImage: "minus.circle") }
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
                IconShape(size: size, tint: dest.color) {
                    ZStack {
                        IconFill(color: dest.color)
                        Image(systemName: dest.symbol).font(.system(size: TextScale.f * size * 0.42, weight: .semibold)).foregroundColor(IconFill.ink(dest.color))
                    }
                }
                .shadow(color: .black.opacity(0.25), radius: 5, y: 3)
                .overlay(alignment: .topTrailing) { ProLockBadge(dest: dest, size: size) }
                .overlay(alignment: .topTrailing) { if dest == .tagesform { DueBadge() } }
                if showLabel {
                    Text(dest.title).font(HUDFont.ui(12, .medium)).foregroundColor(Palette.text)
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
    var tint: Color? = nil
    @ViewBuilder var content: C
    var body: some View {
        content
            .frame(width: size, height: size)
            .clipShape(IconOutline(size: size))
            .overlay(IconOutline(size: size).stroke(tint.map(IconFill.rim) ?? IconFill.edge, lineWidth: 1))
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
    /// Glas und Schlicht dunkel: dunkles Glas mit farbigem Zeichen, passend zu den Fotos
    static var deep: Bool { AppDesign.current == .glas || AppDesign.current == .dunkel }
    /// Farbe des Zeichens auf der Fläche
    static func ink(_ c: Color) -> Color { deep ? c.blended(.white, 0.38) : .white }
    /// Rand eines Symbols
    static func rim(_ c: Color) -> LinearGradient {
        deep ? LinearGradient(colors: [c.blended(.white, 0.45).opacity(0.55), c.opacity(0.28), c.blended(.white, 0.25).opacity(0.38)], startPoint: .topLeading, endPoint: .bottomTrailing) : edge
    }
    var body: some View {
        if Self.deep {
            LinearGradient(colors: [color.blended(UIColor(hex: 0x20222c), 0.66), color.blended(UIColor(hex: 0x101118), 0.87)], startPoint: .topLeading, endPoint: .bottomTrailing)
        } else {
            color.overlay(LinearGradient(colors: [.white.opacity(0.18), .clear, .black.opacity(0.10)], startPoint: .top, endPoint: .bottom))
        }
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
                                IconFill(color: d.color).frame(width: 13, height: 13).clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                                    .overlay(Image(systemName: d.symbol).font(.system(size: TextScale.f * 6.5, weight: .bold)).foregroundColor(IconFill.ink(d.color)))
                            }
                        }
                    }
                }
                .shadow(color: .black.opacity(0.2), radius: 5, y: 3)
                Text(item.name).font(HUDFont.ui(12, .medium)).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.75)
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
    @ObservedObject private var areas = Areas.shared
    init(item: Binding<HomeItem>, editing: Bool, close: @escaping () -> Void) { _item = item; self.editing = editing; self.close = close }

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).ignoresSafeArea().onTapGesture(perform: close)
            VStack(spacing: 18) {
                if editing {
                    TextField("Ordnername", text: $item.name).multilineTextAlignment(.center)
                        .font(HUDFont.ui(28, .bold)).foregroundColor(Palette.text)
                } else {
                    Text(item.name).font(HUDFont.ui(28, .bold)).foregroundColor(Palette.text)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 18) {
                    ForEach(item.apps.filter { !areas.hidden($0) }, id: \.self) { d in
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
                                    }.accessibilityLabel("\(d.title) aus dem Ordner nehmen").offset(x: 8, y: -4)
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

    /// Fluselo steht unten rechts neben dem Puls. Eigener Knopf über dem Herz-Knopf, damit ein Tipp auf ihn seine Seite öffnet.
    private func buddy(_ share: CGFloat, _ most: CGFloat, bubble: Bool) -> some View {
        GeometryReader { g in
            FluseloAtHeart(scores: scores, height: min(most, g.size.height * share), bubble: bubble)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }

    private var heart: some View {
        VStack(spacing: 2) {
            Button { Router.shared.open(.uhr) } label: { pulse }.buttonStyle(.plain)
                .overlay { buddy(0.48, 120, bubble: large) }
            if large { Button { Router.shared.open(.uhr) } label: { values }.buttonStyle(.plain) }
        }
    }

    private var pulse: some View {
        VStack(spacing: 2) {
            HeartView(style: style, bpm: w.bpm).frame(maxHeight: .infinity)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(w.bpm.map(String.init) ?? "--")
                    .font(AppDesign.current.techy ? HUDFont.display(large ? 44 : 32, black: true) : .system(size: TextScale.f * (large ? 54 : 38), weight: .bold))
                    .foregroundColor(Palette.text).shadow(color: AppDesign.current.techy ? pal.accent.opacity(0.6) : .clear, radius: 10)
                Text("BPM").font(HUDFont.ui(14, .bold)).foregroundColor(Palette.glassAccent(pal.accent))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
    }

    private var values: some View {
        HStack(spacing: 0) {
            mini("sun.max.fill", Pro.shared.isPro ? (scores.readiness.map { "\($0)" } ?? "--") : "Pro", "Tagesform", Hue.day)
            mini("figure.walk", w.stepsToday.map { $0.formatted() } ?? "--", "Schritte", Hue.steps)
            mini("moon.fill", scores.sleepHours.map { "\(comma1($0)) h" } ?? "--", "Schlaf", Hue.sleep)
        }
        .padding(.vertical, 7).padding(.horizontal, 6)
        .background(GlassBackground(shape: RoundedRectangle(cornerRadius: 24, style: .continuous)))
        .padding(.horizontal, 6).padding(.top, 4)
    }

    /// Farbiges Symbol, Wert und Name nebeneinander (in der Glas-Kapsel unter dem Herz)
    private func mini(_ sym: String, _ v: String, _ l: String, _ c: Color) -> some View {
        HStack(spacing: 7) {
            IconChip(symbol: sym, color: Hue.of(c, pal), size: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(v).font(HUDFont.ui(14, .bold)).foregroundColor(Palette.text).monospacedDigit()
                Text(l).font(HUDFont.ui(12)).foregroundColor(Palette.onGlass)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func mini(_ sym: String, _ v: String, _ l: String) -> some View {
        VStack(spacing: 1) {
            Label(v, systemImage: sym).font(HUDFont.ui(14, .bold)).foregroundColor(Palette.text)
            Text(l).font(HUDFont.ui(12)).foregroundColor(Palette.onGlass)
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
                    mini("map", String(format: "%.2f km", locale: german, run.meters / 1000), run.sport.name)
                    mini("timer", durationText(Int(run.elapsed)), "Zeit")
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
                    mini("timer", durationText(Int(w.workout.elapsed)), w.workout.sport.name)
                    mini("flame.fill", "\(Int(w.workout.kcal))", "kcal")
                }
                Text("Training läuft · tippen zum Öffnen").font(HUDFont.ui(12, .medium)).foregroundColor(Palette.green)
            }
        }
        .buttonStyle(.plain)
        // Über den drei Werten und der Zeile darunter
        .overlay { buddy(0.46, 116, bubble: false).padding(.bottom, TextScale.f * 62) }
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
            .accessibilityLabel(ask.isEmpty ? "Coach öffnen" : "Frage abschicken")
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
    case herz, puls, schritte, tagesform, schlaf, gegessen, wasser, level, abenteuer, plan, gewicht, fluselo
    var id: String { rawValue }
    var title: String {
        [.herz: "Dein Tag", .puls: "Puls", .schritte: "Schritte", .tagesform: "Tagesform", .schlaf: "Schlaf", .gegessen: "Gegessen", .wasser: "Wasser",
         .level: "Level", .abenteuer: "Strecke", .plan: "Trainingsplan", .gewicht: "Gewicht", .fluselo: "Mein Fluselo"][self]!
    }
    var symbol: String {
        [.herz: "heart.fill", .puls: "waveform.path.ecg", .schritte: "figure.walk", .tagesform: "sun.max.fill", .schlaf: "moon.fill", .gegessen: "fork.knife",
         .wasser: "drop.fill", .level: "star.fill", .abenteuer: "mountain.2.fill", .plan: "calendar", .gewicht: "scalemass.fill", .fluselo: "pawprint.fill"][self]!
    }
    var dest: Dest {
        [.herz: .tagesform, .puls: .uhr, .schritte: .statistik, .tagesform: .tagesform, .schlaf: .tagesform, .gegessen: .ernaehrung, .wasser: .ernaehrung,
         .level: .level, .abenteuer: .level, .plan: .plan, .gewicht: .ernaehrung, .fluselo: .buddy][self]!
    }
    var color: Color {
        [.herz: Hue.pulse, .puls: Hue.pulse, .schritte: Hue.steps, .tagesform: Hue.day, .schlaf: Hue.sleep, .gegessen: Hue.food, .wasser: Hue.water,
         .level: Hue.level, .abenteuer: Hue.distance, .plan: Hue.calories, .gewicht: Hue.weight, .fluselo: Dest.buddy.color][self]!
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
    @ObservedObject private var plans = Plans.shared

    init(kind: WidgetKind, scores: DayScores, size: WidgetSize = .small) { self.kind = kind; self.scores = scores; self.size = size }

    private var c: Color { kind == .wasser ? kind.color : Hue.of(kind.color, pal) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        Button { Router.shared.open(kind.dest) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    if AppDesign.current.techy { Image(systemName: kind.symbol).font(.system(size: 13, weight: .semibold)).foregroundColor(c) } else { IconChip(symbol: kind.symbol, color: c, size: 24) }
                    Text(kind.title).font(HUDFont.ui(14, .semibold)).foregroundColor(AppDesign.current.techy ? c : Palette.text.opacity(0.92))
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                if kind == .tagesform && !Pro.shared.isPro { locked } else { content }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background { if kind == .wasser { WaterWaves(fraction: n.waterMl(on: Date()) / max(1, n.goals.waterMl)) } }
            .background(GlassBackground(shape: shape))
            .clipShape(shape)
            // Im dunklen Design braucht Glas keinen Schatten, er würde nur die Kante verschmutzen
            .shadow(color: .black.opacity(AppDesign.current.light ? 0.08 : 0), radius: 10, y: 4)
        }
        .buttonStyle(PressScale())
    }

    private var locked: some View {
        VStack(alignment: .leading, spacing: 3) {
            Spacer(minLength: 0)
            Label { Text("Mit Pro").foregroundColor(Palette.text) } icon: { Image(systemName: "lock.fill").foregroundColor(Color(hex: 0xe8b830)) }
                .font(HUDFont.ui(17, .bold))
            small("Tippen für mehr")
        }
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .herz: hearts
        case .puls:
            Spacer(minLength: 0)
            big(w.bpm.map(String.init) ?? "--", "BPM")
            HRChart(values: w.liveHR.suffix(60).map(\.v), color: c, height: size == .large ? 200 : size == .medium ? 56 : 40)
        case .schritte:
            MiniBars(values: weekSteps, color: c, goal: Double(StepGoal.value)).padding(.top, 10).padding(.bottom, 6)
            big(w.stepsToday.map { $0.formatted() } ?? "--", size == .small ? "" : "von \(StepGoal.value.formatted())")
        case .tagesform:
            ringRow(Double(scores.readiness ?? 0) / 100, scores.readiness.map(String.init) ?? "--", "von 100") { small(scores.readinessText, size == .large ? 8 : 4) }
        case .schlaf:
            if let last = lastNight { Hypnogram(segments: last, height: nil).padding(.top, 10).padding(.bottom, 6) }
            else { Image(systemName: "moon.zzz.fill").font(.system(size: 34)).foregroundColor(Hue.light(c).opacity(0.55)).frame(maxWidth: .infinity, maxHeight: .infinity) }
            if let h = scores.sleepHours { big(comma1(h), "Std." + (Pro.shared.isPro ? (scores.sleepScore.map { " · Score \($0)" } ?? "") : "")) } else { small("Noch keine Nacht") }
        case .gegessen:
            let t = n.totals(on: Date()), g = TuneStore.shared.goals()
            ringRow(t.kcal / max(1, g.kcal), Int(t.kcal.rounded()).formatted(), size == .small ? "kcal" : "von \(Int(g.kcal.rounded()).formatted())") {
                VStack(spacing: 9) {
                    MacroBar(label: "Eiweiß", value: t.protein, goal: g.protein, color: Hue.protein, dim: Palette.onGlass)
                    MacroBar(label: "Kohlenhydrate", value: t.carbs, goal: g.carbs, color: Hue.carbs, dim: Palette.onGlass)
                    MacroBar(label: "Fett", value: t.fat, goal: g.fat, color: Hue.fat, dim: Palette.onGlass)
                }
            }
        case .wasser:
            Spacer(minLength: 0)
            big(liters(n.waterMl(on: Date())), "von \(liters(n.goals.waterMl)) l")
        case .level:
            ringRow(xp.progress, xp.levelText, size == .small ? xp.title : "Level") {
                VStack(alignment: .leading, spacing: 3) {
                    Text(xp.title).font(HUDFont.ui(19, .bold)).foregroundColor(Palette.text)
                    small(xp.boss ? "∞ XP" : "\(xp.points.formatted()) XP · noch \((XP.need(xp.level + 1) - xp.points).formatted()) bis Level \(xp.level + 1)")
                }
            }
        case .abenteuer:
            Trail(fraction: adv.active.map { adv.km / $0.km } ?? 0.62, color: c).padding(.vertical, 8)
            if let a = adv.active {
                big("\(Int(adv.km))", "von \(Int(a.km)) km")
                if size != .small { small("\(a.icon) \(a.name)" + (a.stops.first { $0.0 > adv.km }.map { " · nächste Etappe \($0.1)" } ?? "")) }
            } else { small("Lauf über die Alpen, Etappe für Etappe") }
        case .plan:
            if size == .small { Spacer(minLength: 0) } else { WeekDots(color: c).frame(maxHeight: .infinity) }
            if let nx = plans.next {
                Text(nx.title).font(HUDFont.ui(17, .bold)).foregroundColor(Palette.text).lineLimit(2).minimumScaleFactor(0.8)
                if size != .small { small(nx.detail, size == .large ? 6 : 2) }
                if let p = plans.active { ValueBar(fraction: plans.progress(p), color: c).padding(.top, 8) }
            } else {
                Text("Was trainierst du diese Woche?").font(HUDFont.ui(size == .small ? 15 : 17, .bold)).foregroundColor(Palette.text).lineLimit(3).minimumScaleFactor(0.8)
                if size != .small { small("Such dir einen Plan aus, passend zu dir.") }
            }
        case .gewicht:
            let kg = n.weights.sorted { $0.date < $1.date }.suffix(30).map(\.kg)
            if kg.count > 1 { HRChart(values: Array(kg), color: c, height: nil).padding(.vertical, 6) } else { Spacer(minLength: 0) }
            big(n.latestKg.map(comma1) ?? "--", "kg")
        case .fluselo: FluseloWidget(scores: scores, size: size)
        }
    }

    @ViewBuilder private var hearts: some View {
        let g = DayGoals.build(w)
        switch size {
        case .small: HeartRings(goals: g).padding(.top, 6)
        case .medium:
            HStack(spacing: 20) {
                HeartRings(goals: g).aspectRatio(1.05, contentMode: .fit)
                VStack(alignment: .leading, spacing: 9) { ForEach(g) { GoalLine(goal: $0, dim: Palette.onGlass) } }
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
        case .large:
            HeartRings(goals: g).padding(.vertical, 6)
            HStack { ForEach(g) { GoalLine(goal: $0, dim: Palette.onGlass).frame(maxWidth: .infinity, alignment: .leading) } }
        }
    }

    /// Klein: nur der Ring in der Mitte. Sonst Ring links und Details daneben.
    @ViewBuilder private func ringRow<D: View>(_ f: Double, _ value: String, _ label: String, @ViewBuilder detail: () -> D) -> some View {
        if size == .small {
            GradientRing(fraction: f, color: c, width: 10) { RingValue(value: value, label: label, size: 23, dim: Palette.onGlass) }
                .frame(maxWidth: 104, maxHeight: .infinity).frame(maxWidth: .infinity).padding(.top, 8)
        } else {
            HStack(spacing: 18) {
                GradientRing(fraction: f, color: c, width: 11) { RingValue(value: value, label: label, dim: Palette.onGlass) }.frame(maxWidth: size == .large ? 150 : 104)
                detail().frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity).padding(.top, 6)
        }
    }

    private var lastNight: [SleepSegment]? {
        // Dieselbe Nacht wie bei der Stundenzahl (`Recovery.compute`)
        let s = w.lastNight
        return s.isEmpty ? nil : s
    }

    /// Schritte der letzten 7 Tage, heute zuletzt
    private var weekSteps: [Double] {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        guard let from = cal.date(byAdding: .day, value: -6, to: today) else { return [] }
        var days = [Double](repeating: 0, count: 7)
        // Von hinten, denn der Verlauf ist nach Zeit sortiert und kann Jahre lang sein
        for b in w.history.steps.reversed() {
            if b.t < from { break }
            let i = cal.dateComponents([.day], from: from, to: cal.startOfDay(for: b.t)).day ?? 0
            if days.indices.contains(i) { days[i] += Double(b.steps) }
        }
        days[6] = w.demo ? Double(w.steps ?? 0) : max(days[6], Double(w.steps ?? 0))
        return days
    }

    private func big(_ v: String, _ u: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(v).font(HUDFont.ui(size == .small ? 28 : 32, .bold)).foregroundColor(Palette.text).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
            Text(u).font(HUDFont.ui(12, .medium)).foregroundColor(Palette.onGlass).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
    private func small(_ t: String, _ lines: Int = 2) -> some View {
        Text(t).font(HUDFont.ui(12)).foregroundColor(Palette.onGlass).lineLimit(lines).multilineTextAlignment(.leading)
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
                        SearchField("Widgets und Symbole suchen", text: $q)
                        let found = self.found, widgets = found.widgets, icons = found.icons
                        let heart = found.heart, coach = found.coach, hits = heart || coach || !widgets.isEmpty
                        if !hits && icons.isEmpty {
                            Text("Nichts gefunden. Versuch ein anderes Wort, z. B. „Schlaf“ oder „Wasser“.").font(HUDFont.body(16)).foregroundColor(Palette.dim).padding(4)
                        }
                        if hits {
                            Text("Widgets").font(HUDFont.ui(22, .bold)).foregroundColor(Palette.text).accessibilityAddTraits(.isHeader)
                            Picker("Größe", selection: $size) { ForEach(WidgetSize.allCases, id: \.self) { Text($0.label).tag($0) } }.pickerStyle(.segmented)
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                                if heart {
                                    gallery("Herz", "heart.fill", Hue.pulse) { store.add(HomeItem(kind: .heart, size: size == .small ? .medium : size), page: page) }
                                }
                                if coach {
                                    gallery("Coach-Leiste", "sparkles", Dest.coach.color) { store.add(HomeItem(kind: .coach), page: page) }
                                }
                                ForEach(widgets) { k in
                                    gallery(k.title, k.symbol, k.color) { store.add(.w(k, size), page: page) }
                                }
                            }
                        }
                        if !icons.isEmpty {
                            Text("Symbole").font(HUDFont.ui(22, .bold)).foregroundColor(Palette.text).padding(.top, 6).accessibilityAddTraits(.isHeader)
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 16) {
                                ForEach(icons) { d in
                                    AppIcon(dest: d) { store.add(.app(d), page: page); dismiss() }
                                }
                            }
                        }
                    }.padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Hinzufügen").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } } }
        }
    }

    /// Widgets und Symbole zusammen suchen, damit Tippfehler nur zählen, wenn sonst nichts passt
    private var found: (heart: Bool, coach: Bool, widgets: [WidgetKind], icons: [Dest]) {
        // Was ausgeblendet ist, wäre auf der Startseite nicht zu sehen. Einzelne Reiter wie „Vorrat“ stehen erst beim Suchen da.
        let areas = Areas.shared, kinds = WidgetKind.allCases.filter { !areas.hidden($0.dest) }, first = 2 + kinds.count, coach = !areas.hidden(.coach)
        guard !q.trimmingCharacters(in: .whitespaces).isEmpty else { return (true, coach, kinds, areas.menu(Dest.searchable)) }
        let pages = Dest.searchable.filter { !areas.hidden($0) }
        var list: [(title: String, words: String)] = [(title: "Herz", words: "puls"), (title: "Coach-Leiste", words: "frag ki")]
        list += kinds.map { (title: $0.title, words: "") }
        list += pages.map { (title: $0.title, words: $0.keywords) }
        let hits = Finder.find(q, in: list)
        return (hits.contains(0), coach && hits.contains(1), hits.filter { $0 >= 2 && $0 < first }.map { kinds[$0 - 2] }, hits.filter { $0 >= first }.map { pages[$0 - first] })
    }

    private func gallery(_ t: String, _ sym: String, _ color: Color, add: @escaping () -> Void) -> some View {
        Button { add(); dismiss() } label: {
            VStack(alignment: .leading, spacing: 8) {
                IconChip(symbol: sym, color: Hue.of(color, pal), size: 34)
                Text(t).font(HUDFont.ui(15, .semibold)).foregroundColor(Palette.text)
                Text("+ \(size.label)").font(HUDFont.ui(12)).foregroundColor(Palette.dim)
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
                Text(router.recents.isEmpty ? "Noch nichts geöffnet" : "Zuletzt geöffnet").font(HUDFont.ui(15, .semibold)).foregroundColor(Palette.dim)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
                        ForEach(router.recents.reversed(), id: \.self) { key in card(key) }
                    }
                    .padding(.horizontal, 40)
                }
                Text("Nach oben wischen zum Schließen · tippen zum Öffnen").font(HUDFont.ui(12)).foregroundColor(Palette.dim)
            }
        }
    }

    private func card(_ key: String) -> some View {
        let info = Router.recentInfo(key)
        return VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: info.symbol).font(.system(size: TextScale.f * 13, weight: .bold)).foregroundColor(IconFill.ink(info.color))
                    .frame(width: 26, height: 26).background(IconFill(color: info.color).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous)))
                Text(info.title).font(HUDFont.ui(14, .semibold)).foregroundColor(Palette.text)
                Spacer()
            }
            ZStack {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(LinearGradient(colors: [info.color.opacity(0.85), info.color.opacity(0.35), Palette.bg], startPoint: .top, endPoint: .bottom))
                VStack(spacing: 14) {
                    Image(systemName: info.symbol).font(.system(size: TextScale.f * 54, weight: .semibold)).foregroundColor(.white)
                    Text(info.title).font(HUDFont.ui(20, .bold)).foregroundColor(.white)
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
        .onTapGesture { open(key) }
        .accessibilityElement(children: .ignore).accessibilityLabel(info.title).accessibilityAddTraits(.isButton)
        .accessibilityAction { open(key) }
        .accessibilityAction(named: "Aus der Liste nehmen") { withAnimation { router.recents.removeAll { $0 == key } } }
    }

    private func open(_ key: String) {
        withAnimation(.spring(response: 0.35)) { router.switcher = false }
        router.openRecent(key)
    }
}
