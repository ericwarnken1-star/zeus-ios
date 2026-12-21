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
        set { if newValue, !Screenshots.active { TopPresenter.present(ProView(showClose: true)) } }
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

    var isPro: Bool {
        if Screenshots.active { return true }
        guard Cloud.shared.loggedIn, let i = info, i.plan == "pro",
              let c = checked, Date().timeIntervalSince(c) < 7 * 86400 else { return false }
        return true
    }

    func allows(_ d: Dest) -> Bool { isPro || !Self.locked.contains(d) }

    /// Status neu holen: beim Start, beim Zurückkehren in die App und nach dem Kauf
    func refresh() async {
        guard Cloud.shared.loggedIn else { clear(); return }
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

    func clear() {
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
        }
    }
}

/// Pro-Seite: Status, Vergleich, Kaufen, Abo verwalten
struct ProView: View {
    var feature: String?
    @ObservedObject private var pro = Pro.shared
    @ObservedObject private var cloud = Cloud.shared
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Environment(\.openURL) private var openURL
    @State private var showAccount = false
    var showClose = false

    init(feature: String? = nil, showClose: Bool = false) { self.feature = feature; self.showClose = showClose }

    private let rows: [(String, String, String)] = [
        ("Uhr, Live-Puls, SpO₂, Schritte, Schlaf, Training", "✓", "✓"),
        ("Apple Health", "✓", "✓"),
        ("Verlauf und Statistik", "7 Tage", "alles"),
        ("KI-Coach (Chat, Fotos, Wochenplan)", "3 / Tag", "25 / Tag"),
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
                    HStack {
                        Text("DIGIFIT PRO").font(HUDFont.display(20, black: true)).foregroundColor(Palette.text)
                        Spacer()
                        if showClose { Button("FERTIG") { TopPresenter.close() }.buttonStyle(HUDButtonStyle()).frame(width: 100) }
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
                    Text("Bezahlt wird sicher über Stripe im Browser. Kündigen geht jederzeit unter „Abo verwalten“.")
                        .font(HUDFont.body(12)).foregroundColor(Palette.dim)
                    Text("Mit dem Kauf gelten die AGB. Das Abo verlängert sich automatisch und ist jederzeit zum Ende der Laufzeit kündbar.")
                        .font(HUDFont.body(12)).foregroundColor(Palette.dim)
                    LegalLinks()
                }
                .padding(16).padding(.bottom, 60)
                .frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
        }
        .sheet(isPresented: $showAccount) { AccountView().environmentObject(w).environment(\.palette, pal) }
        .task { await pro.refresh() }
    }

    private var statusPanel: some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                Label2(text: "DEIN PLAN")
                HStack {
                    Text(pro.isPro ? "Pro" : "Free").font(HUDFont.display(26, black: true)).foregroundColor(pro.isPro ? pal.accent : Palette.text)
                    if pro.info?.test == true {
                        Text("TESTMODUS").font(HUDFont.mono(11)).foregroundColor(.white)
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
                    Text("FREE").font(HUDFont.mono(12)).foregroundColor(Palette.dim).frame(width: 64)
                    Text("PRO").font(HUDFont.mono(12)).foregroundColor(pal.accent).frame(width: 64)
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

    @ViewBuilder private var buyPanel: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                if !cloud.loggedIn {
                    Button("ANMELDEN ODER REGISTRIEREN") { showAccount = true }.buttonStyle(HUDButtonStyle(filled: true))
                } else if pro.isPro && pro.info != nil {
                    Button("ABO VERWALTEN ODER KÜNDIGEN") { openURL(Pro.portal) }.buttonStyle(HUDButtonStyle(filled: true))
                    HStack(spacing: 14) {
                        Link("Kündigen ohne App", destination: Legal.kuendigen)
                        Link("Widerrufen", destination: Legal.widerrufen)
                    }.font(HUDFont.body(13, bold: true)).foregroundColor(pal.accent)
                } else {
                    Label2(text: "PRO HOLEN · 7 TAGE GRATIS")
                    Button("MONATLICH · 4,99 €") { if let u = pro.buyURL(yearly: false) { openURL(u) } }.buttonStyle(HUDButtonStyle(filled: true))
                    Button("JÄHRLICH · 34,99 € (SPART 41 %)") { if let u = pro.buyURL(yearly: true) { openURL(u) } }.buttonStyle(HUDButtonStyle())
                    Button("ABO VERWALTEN") { openURL(Pro.portal) }.buttonStyle(HUDButtonStyle())
                    if pro.info?.test == true || pro.info == nil {
                        Text("Testmodus: Es wird nichts abgebucht. Testkarte 4242 4242 4242 4242, Datum in der Zukunft, beliebige Prüfziffer.")
                            .font(HUDFont.body(12)).foregroundColor(Palette.dim)
                    }
                }
                if cloud.loggedIn {
                    Button("STATUS AKTUALISIEREN") { Task { await pro.refresh() } }.buttonStyle(HUDButtonStyle())
                }
            }
        }
    }
}
