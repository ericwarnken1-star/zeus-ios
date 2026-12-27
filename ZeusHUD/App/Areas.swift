import Combine
import SwiftUI

// „Meine Bereiche“ und Seiten mit Reitern in der Oberfläche. Die Regeln stehen in AreaRules.swift.

/// Welche Bereiche ausgeblendet sind
@MainActor
final class Areas: ObservableObject {
    static let shared = Areas()
    @Published private(set) var off = Set(UserDefaults.standard.stringArray(forKey: "areas.off") ?? []) {
        didSet { UserDefaults.standard.set(off.sorted(), forKey: "areas.off") }
    }

    func set(_ key: String, _ on: Bool) { if on { off.remove(key) } else { off.insert(key) } }
    func hidden(_ d: Dest) -> Bool { AreaRules.hidden(d.rawValue, off) }
    func menu(_ l: [Dest]) -> [Dest] { l.filter { $0.main == $0 && !hidden($0) } }
    func home(_ screens: [[HomeItem]]) -> [[HomeItem]] { AreaRules.home(screens, off) }
    /// Hinweis in der Suche: wo die Seite steckt oder dass ihr Bereich ausgeblendet ist
    func note(_ d: Dest) -> String { hidden(d) ? "Ausgeblendet" : d.main == d ? "" : d.main.title }
}

extension Dest {
    /// Seite, unter der diese im Menü steht
    var main: Dest { Dest(rawValue: AreaRules.main(rawValue)) ?? self }
    /// Reiter, falls hier mehrere Seiten zusammengelegt sind
    var tabs: [(Dest, String)]? { AreaRules.tabs(rawValue)?.compactMap { t in Dest(rawValue: t.page).map { ($0, t.name) } } }
}

extension HomeItem: AreaTile {
    var page: String? {
        switch kind {
        case .app: return dest?.rawValue
        case .widget: return widget?.dest.rawValue
        case .coach: return Dest.coach.rawValue
        case .folder, .heart: return nil
        }
    }
    var isPage: Bool { kind == .app }
    var inner: [String]? {
        get { kind == .folder ? apps.map(\.rawValue) : nil }
        set { apps = (newValue ?? []).compactMap(Dest.init(rawValue:)) }
    }
}

// MARK: - Seiten mit Reitern

private struct PageTabKey: EnvironmentKey { static let defaultValue: Binding<Dest>? = nil }
extension EnvironmentValues {
    /// Gewählter Reiter, nil auf Seiten ohne Reiter
    var pageTab: Binding<Dest>? { get { self[PageTabKey.self] } set { self[PageTabKey.self] = newValue } }
}

/// Mehrere Seiten unter einer Überschrift. Ein Wechsel bleibt auf derselben Seite, „Zurück“ verlässt sie.
struct TabbedPage<Page: View>: View {
    @State private var tab: Dest
    private let page: (Dest) -> Page
    init(_ start: Dest, @ViewBuilder page: @escaping (Dest) -> Page) { _tab = State(initialValue: start); self.page = page }
    var body: some View {
        page(tab)
            .environment(\.pageTab, $tab)
            .environment(\.pageTint, tab.main.pageTint)
            .onReceive(Router.shared.turn) { if $0.main == tab.main { tab = $0 } }
    }
}

/// Kopf einer Seite, die auch als Reiter vorkommt: dort Überschrift und Reiter, sonst `own`
struct PageHead<Own: View>: View {
    private let own: Own
    @Environment(\.pageTab) private var tab
    init(@ViewBuilder own: () -> Own) { self.own = own() }
    var body: some View {
        if let tab, let tabs = tab.wrappedValue.tabs {
            VStack(alignment: .leading, spacing: 14) {
                TabHeader(title: tab.wrappedValue.main.title)
                Segmented(options: tabs, selection: tab)
            }
        } else { own }
    }
}

// MARK: - Einstellungen › Meine Bereiche

struct AreaSwitches: View {
    @ObservedObject private var areas = Areas.shared
    @Environment(\.palette) private var pal
    var body: some View {
        VStack(spacing: 14) {
            ForEach(AreaRules.list, id: \.key) { a in
                let d = Dest(rawValue: a.pages[0]) ?? .alle
                HStack(spacing: 12) {
                    IconChip(symbol: d.symbol, color: Hue.of(d.color, pal), size: 36)
                    Toggle(isOn: Binding(get: { !areas.off.contains(a.key) }, set: { on in withAnimation { areas.set(a.key, on) } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.name).font(HUDFont.body(17)).foregroundColor(Palette.text)
                            Text(a.what).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                        }
                        .multilineTextAlignment(.leading)
                    }
                    .tint(pal.accent)
                }
            }
        }
    }
}
