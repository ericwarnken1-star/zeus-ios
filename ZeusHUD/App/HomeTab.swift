import SwiftUI
import CoreLocation

// MARK: - Eigene Seiten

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
    var wide: Bool { self == .plan || self == .abenteuer }
}

struct PageItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var widget: WidgetKind?
    var link: Dest?
}

struct UserPage: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var icon: String
    var items: [PageItem]
}

final class PageStore: ObservableObject {
    static let shared = PageStore()
    @Published var pages: [UserPage] = Storage.load("pages.json", as: [UserPage].self) ?? [] { didSet { Storage.save(pages, "pages.json") } }
}

/// Widget-Kachel für eigene Seiten
struct WidgetTile: View {
    let kind: WidgetKind
    var scores: DayScores
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @ObservedObject private var n = NutritionStore.shared
    @ObservedObject private var xp = XP.shared
    @ObservedObject private var adv = Adventures.shared

    init(kind: WidgetKind, scores: DayScores) { self.kind = kind; self.scores = scores }

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                Label(kind.title, systemImage: kind.symbol).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundColor(Palette.dim)
                content
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .puls: big(w.bpm.map(String.init) ?? "--", "bpm")
        case .schritte: big((w.steps ?? 0).formatted(), "/ 10.000"); bar(Double(w.steps ?? 0) / 10_000)
        case .tagesform: big(scores.readiness.map(String.init) ?? "--", "/ 100")
        case .schlaf:
            big(scores.sleepHours.map { String(format: "%.1f", $0) } ?? "--", "h")
            Text(scores.sleepScore.map { "Score \($0)" } ?? "").font(.caption).foregroundColor(Palette.dim)
        case .gegessen: big("\(Int(n.totals(on: Date()).kcal))", "/ \(Int(n.goals.kcal)) kcal"); bar(n.totals(on: Date()).kcal / max(1, n.goals.kcal))
        case .wasser:
            big("\(Int(n.waterMl(on: Date())))", "ml")
            Button("+250 ml") { n.addWater(250) }.buttonStyle(HUDButtonStyle())
        case .level: big("Level \(xp.level)", xp.title); bar(xp.progress)
        case .abenteuer:
            if let a = adv.active {
                Text("\(a.icon) \(a.name)").font(.system(size: 15, weight: .semibold)).foregroundColor(Palette.text)
                bar(adv.km / a.km)
                Text(String(format: "%.1f von %.0f km", adv.km, a.km)).font(.caption).foregroundColor(Palette.dim)
            } else { Text("Noch keine Strecke gestartet").font(.system(size: 14)).foregroundColor(Palette.dim) }
        case .plan: PlanCard(readiness: scores.readiness)
        case .gewicht: big(n.latestKg.map { String(format: "%.1f", $0) } ?? "--", "kg")
        }
    }

    private func big(_ v: String, _ u: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(v).font(.system(size: 26, weight: .bold, design: .rounded)).foregroundColor(Palette.text).minimumScaleFactor(0.6).lineLimit(1)
            Text(u).font(.system(size: 12, weight: .medium)).foregroundColor(Palette.dim)
        }
    }
    private func bar(_ f: Double) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(pal.accent.opacity(0.15))
                Capsule().fill(pal.accent).frame(width: g.size.width * min(1, max(0, f)))
            }
        }.frame(height: 5)
    }
}

struct UserPageView: View {
    let page: UserPage
    var scores: DayScores
    @State private var editing = false
    @Environment(\.palette) var pal

    init(page: UserPage, scores: DayScores) { self.page = page; self.scores = scores }

    var body: some View {
        let widgets = page.items.compactMap(\.widget)
        let links = page.items.compactMap(\.link)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("\(page.icon) \(page.name)").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundColor(Palette.text)
                Spacer()
                Button { editing = true } label: { Image(systemName: "slider.horizontal.3").font(.title3) }.foregroundColor(pal.accent)
            }
            if page.items.isEmpty {
                Text("Diese Seite ist noch leer. Tippe oben rechts auf den Regler und füge Widgets und Symbole hinzu.")
                    .font(.system(size: 15)).foregroundColor(Palette.dim)
            }
            ForEach(widgets.filter(\.wide)) { WidgetTile(kind: $0, scores: scores) }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(widgets.filter { !$0.wide }) { WidgetTile(kind: $0, scores: scores) }
            }
            if !links.isEmpty { TileGrid(items: links) }
        }
        .sheet(isPresented: $editing) { PageEditor(page: page).environment(\.palette, pal) }
    }
}

struct PageEditor: View {
    @State var page: UserPage
    var isNew = false
    @ObservedObject private var store = PageStore.shared
    @Environment(\.dismiss) var dismiss
    @Environment(\.palette) var pal
    private let icons = ["⭐️", "🏃", "🚴", "💪", "🍎", "😴", "🧘", "❤️", "🏔", "⛵️", "📊", "🔥"]

    init(page: UserPage, isNew: Bool = false) { _page = State(initialValue: page); self.isNew = isNew }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Name der Seite", text: $page.name)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(icons, id: \.self) { i in
                                Button(i) { page.icon = i }.font(.title2).padding(4)
                                    .background(Circle().fill(page.icon == i ? pal.accent.opacity(0.3) : .clear))
                            }
                        }
                    }
                }
                Section("Auf der Seite") {
                    if page.items.isEmpty { Text("Noch nichts. Unten hinzufügen.").foregroundColor(.secondary) }
                    ForEach(page.items) { it in
                        Label(it.widget?.title ?? it.link?.title ?? "", systemImage: it.widget?.symbol ?? it.link?.symbol ?? "square")
                    }
                    .onDelete { page.items.remove(atOffsets: $0) }
                    .onMove { page.items.move(fromOffsets: $0, toOffset: $1) }
                }
                Section("Widgets hinzufügen") {
                    ForEach(WidgetKind.allCases.filter { k in !page.items.contains { $0.widget == k } }) { k in
                        Button { page.items.append(PageItem(widget: k)) } label: { Label(k.title, systemImage: k.symbol) }
                    }
                }
                Section("Symbole hinzufügen") {
                    ForEach(Dest.searchable.filter { d in !page.items.contains { $0.link == d } }) { d in
                        Button { page.items.append(PageItem(link: d)) } label: { Label(d.title, systemImage: d.symbol) }
                    }
                }
                if !isNew {
                    Section {
                        Button("Seite löschen", role: .destructive) { store.pages.removeAll { $0.id == page.id }; dismiss() }
                    }
                }
            }
            .navigationTitle(isNew ? "Neue Seite" : "Seite bearbeiten").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        if let i = store.pages.firstIndex(where: { $0.id == page.id }) { store.pages[i] = page } else { store.pages.append(page) }
                        dismiss()
                    }.disabled(page.name.isEmpty)
                }
                ToolbarItem(placement: .bottomBar) { EditButton() }
            }
        }
    }
}

// MARK: - Startseite

struct HomeTab: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Binding var style: HeartStyle
    @ObservedObject private var router = Router.shared
    @ObservedObject private var pages = PageStore.shared
    @State private var scores = DayScores()
    @State private var page = 0
    @State private var search = false
    @State private var newPage = false

    init(style: Binding<HeartStyle>) { _style = style }

    var body: some View {
        NavigationStack(path: $router.homePath) {
            ZStack {
                HUDBackground()
                VStack(spacing: 0) {
                    header.padding(.horizontal, 16)
                    TabView(selection: $page) {
                        ScrollView { HomeMain(scores: scores, style: style).padding(.horizontal, 16).padding(.bottom, 60) }.tag(0)
                        ForEach(Array(pages.pages.enumerated()), id: \.element.id) { i, p in
                            ScrollView { UserPageView(page: p, scores: scores).padding(16).padding(.bottom, 60) }.tag(i + 1)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: pages.pages.isEmpty ? .never : .always))
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Dest.self) { DestView(dest: $0, style: $style).environmentObject(w).environment(\.palette, pal) }
        }
        .onAppear { recompute() }
        .sheet(isPresented: $search) { SearchView().environment(\.palette, pal) }
        .sheet(isPresented: $newPage, onDismiss: { if !pages.pages.isEmpty { page = pages.pages.count } }) {
            PageEditor(page: UserPage(name: "Meine Seite", icon: "⭐️", items: [PageItem(widget: .puls), PageItem(widget: .schritte)]), isNew: true)
                .environment(\.palette, pal)
        }
    }

    private func recompute() {
        scores = Recovery.compute(history: w.history, live: w.live, liveHR: w.liveHR, age: w.workout.age, hrv: (today: nil, base: nil), healthResting: [:])
    }

    private var connected: Bool { w.status == .connected || w.demo }

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(page == 0 ? "DigiFit" : (pages.pages[safe: page - 1]?.name ?? "DigiFit"))
                    .font(AppDesign.current.techy ? HUDFont.display(22, black: true) : .system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(Palette.text)
                Button { router.open(.uhr) } label: {
                    HStack(spacing: 5) {
                        Circle().fill(connected ? Palette.green : Palette.amber).frame(width: 7, height: 7)
                        Text(connected ? "Uhr verbunden" + (w.battery.map { " · \($0) %" } ?? "") : "Uhr nicht verbunden")
                            .font(.system(size: 12, weight: .medium)).foregroundColor(Palette.dim)
                    }
                }.buttonStyle(.plain)
            }
            Spacer()
            Button { search = true } label: { Image(systemName: "magnifyingglass") }.accessibilityLabel("Suche")
            Button { newPage = true } label: { Image(systemName: "plus") }.accessibilityLabel("Neue Seite")
            Button { router.open(.konto) } label: { Image(systemName: "person.crop.circle") }.accessibilityLabel("Konto")
        }
        .font(.system(size: 20, weight: .semibold))
        .foregroundColor(Palette.text)
        .padding(.top, 6).padding(.bottom, 4)
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

/// Erste Seite: Coach-Zeile, Herz (oder Karte beim Training), Kacheln
struct HomeMain: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    var scores: DayScores
    let style: HeartStyle
    @ObservedObject private var run = RunSession.shared
    @ObservedObject private var router = Router.shared
    @AppStorage("coach.draft") private var draft = ""
    @AppStorage("coach.autosend") private var autosend = false
    @State private var ask = ""

    init(scores: DayScores, style: HeartStyle) { self.scores = scores; self.style = style }

    var body: some View {
        VStack(spacing: 16) {
            coachBar
            if run.running { runCard } else if w.workout.running { workoutCard } else { heartCard }
            if !router.toast.isEmpty { Text(router.toast).font(.system(size: 14, weight: .medium)).foregroundColor(Palette.green) }
            TileGrid(items: [.tagesform, .gps, .training, .essen, .wasser, .coach, .fAuswertung, .fTraining, .fWohl, .fFreunde, .uhr, .fMehr])
                .padding(.top, 4)
        }
    }

    private var coachBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").foregroundColor(pal.accent)
            TextField("Frag den Coach …", text: $ask).foregroundColor(Palette.text).submitLabel(.send).onSubmit(sendAsk)
            Button(action: sendAsk) {
                Image(systemName: "arrow.right").font(.system(size: 16, weight: .bold)).foregroundColor(.white)
                    .frame(width: 34, height: 34).background(Circle().fill(pal.accent))
            }
        }
        .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 6)
        .background(GlassBackground(shape: Capsule()))
    }

    private func sendAsk() {
        let t = ask.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty { draft = t; autosend = true; ask = "" }
        router.open(.coach)
    }

    // Herz schwebt in der Mitte
    private var heartCard: some View {
        Button { router.open(.uhr) } label: {
            VStack(spacing: 4) {
                HeartView(style: style, bpm: w.bpm).frame(height: 210)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(w.bpm.map(String.init) ?? "--")
                        .font(AppDesign.current.techy ? HUDFont.display(48, black: true) : .system(size: 52, weight: .heavy, design: .rounded))
                        .foregroundColor(Palette.text).shadow(color: pal.accent.opacity(0.6), radius: 10)
                    Text("BPM").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundColor(pal.accent)
                }
                HStack(spacing: 18) {
                    mini("sun.max.fill", scores.readiness.map { "\($0)" } ?? "--", "Tagesform")
                    mini("figure.walk", (w.steps ?? 0).formatted(), "Schritte")
                    mini("bed.double.fill", scores.sleepHours.map { String(format: "%.1f h", $0) } ?? "--", "Schlaf")
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }

    private func mini(_ sym: String, _ v: String, _ l: String) -> some View {
        VStack(spacing: 2) {
            Label(v, systemImage: sym).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundColor(Palette.text)
            Text(l).font(.system(size: 11)).foregroundColor(Palette.dim)
        }
    }

    // Beim Training: Karte schwebt an der Stelle des Herzens
    private var runCard: some View {
        Button { router.open(.gps) } label: {
            VStack(spacing: 10) {
                RouteMap(route: run.route, color: UIColor(pal.accent), guide: run.followPoints)
                    .frame(height: 230).clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.white.opacity(0.3), lineWidth: 1))
                    .shadow(color: pal.accent.opacity(0.35), radius: 16)
                    .allowsHitTesting(false)
                HStack(spacing: 18) {
                    mini("map", String(format: "%.2f km", run.meters / 1000), run.sport.name)
                    mini("timer", String(format: "%d:%02d", Int(run.elapsed) / 60, Int(run.elapsed) % 60), "Zeit")
                    mini("heart.fill", w.bpm.map(String.init) ?? "--", "Puls")
                }
                Text(run.paused ? "Pausiert · tippen zum Öffnen" : "Läuft · tippen zum Öffnen").font(.system(size: 12, weight: .medium)).foregroundColor(Palette.green)
            }
        }
        .buttonStyle(.plain)
    }

    private var workoutCard: some View {
        Button { router.open(.training) } label: {
            VStack(spacing: 8) {
                HeartView(style: style, bpm: w.bpm).frame(height: 150)
                HStack(spacing: 18) {
                    mini("heart.fill", w.bpm.map(String.init) ?? "--", "Puls")
                    mini("timer", String(format: "%d:%02d", Int(w.workout.elapsed) / 60, Int(w.workout.elapsed) % 60), w.workout.sport.name)
                    mini("flame.fill", "\(Int(w.workout.kcal))", "kcal")
                }
                Text("Training läuft · tippen zum Öffnen").font(.system(size: 12, weight: .medium)).foregroundColor(Palette.green)
            }.frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Mehr

struct MoreTab: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Binding var style: HeartStyle
    @ObservedObject private var router = Router.shared

    init(style: Binding<HeartStyle>) { _style = style }

    var body: some View {
        NavigationStack(path: $router.morePath) {
            ZStack {
                HUDBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Mehr").font(.system(size: 28, weight: .bold, design: .rounded)).foregroundColor(Palette.text).padding(.top, 6)
                        ForEach([Dest.fAuswertung, .fTraining, .fWohl, .fFreunde, .fMehr]) { f in
                            Text(f.title).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundColor(Palette.text)
                            TileGrid(items: f.children.filter { $0 != .alle })
                        }
                    }
                    .padding(16).padding(.bottom, 60)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Dest.self) { DestView(dest: $0, style: $style).environmentObject(w).environment(\.palette, pal) }
        }
    }
}
