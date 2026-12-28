import CryptoKit
import SwiftUI

/// Antwort der RPC my_plan()
struct PlanInfo: Codable, Equatable {
    let plan: String
    let status: String?
    let interval: String?
    let until: String?
    let cancel_at_period_end: Bool?
    let test: Bool?

    var untilDate: Date? {
        guard let until else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: until) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: until)
    }
}

/// Free / Pro: Status vom Server (my_plan), lokal gemerkt (ohne Netz höchstens 7 Tage gültig)
@MainActor
final class Pro: ObservableObject {
    static let shared = Pro()

    @Published private(set) var info: PlanInfo?
    @Published private(set) var checked: Date?
    /// Pro-Seite über allem zeigen
    var paywall: Bool {
        get { false }
        set { if newValue, Self.salesEnabled, !Screenshots.active { TopPresenter.present(ProView(showClose: true)) } }
    }
    @Published var loading = false

    static let monthly = "https://buy.stripe.com/test_fZu4gs2mN8khaymdlF1Nu04"
    static let yearly = "https://buy.stripe.com/test_bJe7sE7H7cAxbCqepJ1Nu05"
    static let portal = URL(string: "https://billing.stripe.com/p/login/test_dRm00c1iJ9oleOC95p1Nu00")!

    /// Funktionen, die nur mit Pro gehen (Coach-Limit setzt der Server selbst durch)
    static let locked: Set<Dest> = [.tagesform, .plan, .kraft, .routen, .backup, .freunde]
    static let freeCoachPerDay = 3
    static let proCoachPerDay = 25

    private init() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: "pro.info") { info = try? JSONDecoder().decode(PlanInfo.self, from: data) }
        checked = d.object(forKey: "pro.checked") as? Date
    }

    /// Version 1 im App Store ist kostenlos: kein Verkauf, alle Funktionen frei (nur der KI-Coach bleibt beim Server-Limit).
    /// Für den Pro-Start per Update auf true setzen.
    nonisolated static let salesEnabled = false

    var isPro: Bool {
        if !Self.salesEnabled { return true }
        if Screenshots.active { return Screenshots.screen != "pro" }
        if Store.shared.grantsPro { return true }   // Apple-Abo auf diesem Gerät
        guard Cloud.shared.loggedIn, let i = info, i.plan == "pro",
              let c = checked, Date().timeIntervalSince(c) < 7 * 86400 else { return false }
        return true
    }

    func allows(_ d: Dest) -> Bool { isPro || !Self.locked.contains(d) }

    /// Status neu holen: beim Start, beim Zurückkehren in die App und nach dem Kauf
    func refresh() async {
        guard Cloud.shared.loggedIn else { clear(); return }
        XP.shared.setBoss(Self.boss(Cloud.shared.session?.userID))
        loading = true
        defer { loading = false }
        guard let data = try? await Cloud.shared.raw("/rest/v1/rpc/my_plan", method: "POST", body: [String: Any]()) else { return }
        let dec = JSONDecoder()
        let p = (try? dec.decode(PlanInfo.self, from: data)) ?? (try? dec.decode([PlanInfo].self, from: data))?.first
        guard let p else { return }
        info = p
        checked = Date()
        let d = UserDefaults.standard
        d.set(try? JSONEncoder().encode(p), forKey: "pro.info")
        d.set(checked, forKey: "pro.checked")
    }

    /// Gehört das Konto dem Chef? Nur für das Level und die Herz-Stile, Rechte gibt es dadurch keine.
    /// `is_admin` auf dem Server hilft hier nicht: Mit Zwei-Faktor-Anmeldung sagt es in der App immer nein.
    /// Verglichen wird ein Abdruck, die Kennung selbst steht nicht im Code.
    nonisolated static func boss(_ user: String?) -> Bool {
        guard let user else { return false }
        return SHA256.hash(data: Data("digifit-chef:\(user.lowercased())".utf8)).map { String(format: "%02x", $0) }.joined()
            == "30a4ab2694a666d5abdc8a5cafdabb31e54e2d0c60805774dc9109c0f8f46fed"
    }

    func clear() {
        XP.shared.setBoss(false)
        info = nil; checked = nil
        UserDefaults.standard.removeObject(forKey: "pro.info")
        UserDefaults.standard.removeObject(forKey: "pro.checked")
    }

    /// Kauf-Link mit Nutzer-ID und E-Mail, damit der Kauf sofort dem Konto zugeordnet wird
    func buyURL(yearly: Bool) -> URL? {
        guard let s = Cloud.shared.session else { return nil }
        var c = URLComponents(string: yearly ? Self.yearly : Self.monthly)!
        c.queryItems = [URLQueryItem(name: "client_reference_id", value: s.userID),
                        URLQueryItem(name: "prefilled_email", value: s.email)]
        // "+" in E-Mails sonst als Leerzeichen gelesen
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url
    }

    /// Coach hat 429 geantwortet: Tageslimit erreicht
    func coachLimitReached() {
        if !isPro { paywall = true }
    }

    func requirePro() { paywall = true }
}

/// Zeigt den Inhalt nur mit Pro, sonst die Pro-Seite
struct ProGate<Content: View>: View {
    let feature: String
    let content: () -> Content
    @ObservedObject private var pro = Pro.shared
    init(_ feature: String, @ViewBuilder content: @escaping () -> Content) {
        self.feature = feature; self.content = content
    }
    var body: some View {
        if pro.isPro { content() } else { ProView(feature: feature) }
    }
}

/// Kleines Schloss auf Symbolen gesperrter Funktionen
struct ProLockBadge: View {
    let dest: Dest
    var size: CGFloat = 60
    @ObservedObject private var pro = Pro.shared
    init(dest: Dest, size: CGFloat = 60) { self.dest = dest; self.size = size }
    var body: some View {
        if !pro.allows(dest) {
            Image(systemName: "lock.fill")
                .font(.system(size: max(9, size * 0.17), weight: .bold))
                .foregroundColor(.white)
                .padding(max(4, size * 0.07))
                .background(Circle().fill(Color.black.opacity(0.55)))
                .overlay(Circle().stroke(Color.white.opacity(0.5), lineWidth: 1))
                .offset(x: size * 0.08, y: -size * 0.08)
                .accessibilityLabel("Gehört zu Pro")
        }
    }
}

/// Pro-Seite: Status, Vergleich, Kaufen, Abo verwalten
struct ProView: View {
    var feature: String?
    @ObservedObject private var pro = Pro.shared
    @ObservedObject private var cloud = Cloud.shared
    @Environment(\.palette) var pal
    @Environment(\.openURL) private var openURL
    @State private var showAccount = false
    var showClose = false

    init(feature: String? = nil, showClose: Bool = false) { self.feature = feature; self.showClose = showClose }

    private let rows: [(String, String, String)] = [
        ("Uhr, Live-Puls, SpO₂, Schritte, Schlaf, Training", "✓", "✓"),
        ("Apple Health", "✓", "✓"),
        ("Verlauf und Statistik", "7 Tage", "Alles"),
        ("KI-Coach (Chat, Fotos, Pläne)", "3 / Tag", "25 / Tag"),
        ("Tagesform, Belastung, Schlaf-Score", "–", "✓"),
        ("Trainingspläne, Kraft-Logbuch, Routen", "–", "✓"),
        ("Cloud-Sicherung", "–", "✓"),
        ("Freunde, Ranglisten, Challenges, Feed", "–", "✓"),
    ]

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PageHead { EmptyView() }
                    HStack {
                        Text("DigiFit Pro").font(HUDFont.display(20, black: true)).foregroundColor(Palette.text)
                        Spacer()
                        if showClose { Button("Fertig") { TopPresenter.close() }.buttonStyle(HUDButtonStyle()).frame(width: 100) }
                    }
                    if let feature {
                        HStack(spacing: 10) {
                            Image(systemName: "lock.fill").foregroundColor(pal.accent)
                            Text("„\(feature)“ gehört zu DigiFit Pro.").font(HUDFont.body(16, bold: true)).foregroundColor(Palette.text)
                        }
                    }
                    statusPanel
                    comparison
                    buyPanel
                    LegalLinks()
                }
                .padding(16).padding(.bottom, 60)
                .frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
        }
        .sheet(isPresented: $showAccount) { if let w = WatchManager.current { AccountView().environmentObject(w).environment(\.palette, pal) } }
        .task { await pro.refresh() }
    }

    private var statusPanel: some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                Label2(text: "Dein Plan")
                HStack {
                    Text(pro.isPro ? "Pro" : "Free").font(HUDFont.display(26, black: true)).foregroundColor(pro.isPro ? pal.accent : Palette.text)
                    if pro.info?.test == true {
                        Text("Testmodus").font(HUDFont.mono(11)).foregroundColor(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(Palette.amber))
                    }
                    Spacer()
                    if pro.loading { ProgressView().tint(pal.accent) }
                }
                if let i = pro.info, i.plan == "pro" {
                    Text(statusText(i)).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                if !cloud.loggedIn {
                    Text("Ohne Konto bist du bei Free. Für Pro bitte zuerst anmelden.").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                if let c = pro.checked {
                    Text("Geprüft: \(c.formatted(date: .abbreviated, time: .shortened))").font(HUDFont.body(12)).foregroundColor(Palette.dim)
                }
            }
        }
    }

    private func statusText(_ i: PlanInfo) -> String {
        var parts: [String] = []
        switch i.status {
        case "trialing": parts.append("Gratis-Testphase")
        case "active": parts.append("Aktiv")
        case "past_due": parts.append("Zahlung offen")
        case "canceled": parts.append("Gekündigt")
        default: break
        }
        if let iv = i.interval { parts.append(iv == "year" ? "jährlich" : "monatlich") }
        if let u = i.untilDate {
            let d = u.formatted(date: .abbreviated, time: .omitted)
            parts.append(i.cancel_at_period_end == true ? "endet am \(d)" : (i.status == "trialing" ? "Test bis \(d)" : "verlängert sich am \(d)"))
        }
        return parts.joined(separator: " · ")
    }

    private var comparison: some View {
        Panel {
            VStack(spacing: 8) {
                HStack {
                    Text("").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Free").font(HUDFont.mono(12)).foregroundColor(Palette.dim).frame(width: 64)
                    Text("Pro").font(HUDFont.mono(12)).foregroundColor(pal.accent).frame(width: 64)
                }
                ForEach(rows, id: \.0) { r in
                    HStack {
                        Text(r.0).font(HUDFont.body(14)).foregroundColor(Palette.text).frame(maxWidth: .infinity, alignment: .leading)
                        Text(r.1).font(HUDFont.body(13)).foregroundColor(Palette.dim).frame(width: 64)
                        Text(r.2).font(HUDFont.body(13, bold: true)).foregroundColor(pal.accent).frame(width: 64)
                    }
                    Divider().opacity(0.3)
                }
            }
        }
    }

    private var buyPanel: some View {
        StoreBuyPanel(onLogin: { showAccount = true })
    }
}
