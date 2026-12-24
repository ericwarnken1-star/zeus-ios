import SwiftUI
import StoreKit

/// Pro-Abo über Apple In-App-Kauf (StoreKit 2).
/// Abo-Gruppe „DigiFit Pro“ mit zwei Produkten, je 1 Woche gratis als Einführungsangebot.
/// Jeder Kauf trägt die Supabase-Nutzer-ID als appAccountToken, damit der Server ihn dem Konto zuordnen kann.
/// Nach dem Kauf (und beim Start) geht die von Apple signierte Transaktion an die Funktion "apple-iap",
/// die die Signatur prüft und das Abo in my_plan() einträgt.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()
    static let monthlyID = "de.zeushud.app.pro.monat"
    static let yearlyID = "de.zeushud.app.pro.jahr"
    static let verifyPath = "/functions/v1/apple-iap"

    @Published private(set) var products: [Product] = []
    /// Aktives Apple-Abo auf diesem Gerät (von StoreKit geprüft)
    @Published private(set) var entitlement: StoreKit.Transaction? {
        didSet { Pro.shared.objectWillChange.send() }
    }
    /// Server sagt: dieses Apple-Abo gehört zu einem anderen DigiFit-Konto
    @Published private(set) var foreign = false {
        didSet { Pro.shared.objectWillChange.send() }
    }
    /// Zählt für dieses Konto als Pro
    var grantsPro: Bool { entitlement != nil && !foreign }
    @Published var busy = false
    @Published var message = ""
    private var updates: Task<Void, Never>?

    var monthly: Product? { products.first { $0.id == Self.monthlyID } }
    var yearly: Product? { products.first { $0.id == Self.yearlyID } }

    /// Beim App-Start: Updates hören, Produkte und Berechtigungen laden
    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                await self?.handle(result)
            }
        }
        Task { await loadProducts(); await refreshEntitlement(sendToServer: true) }
    }

    func loadProducts() async {
        guard products.isEmpty else { return }
        do {
            products = try await Product.products(for: [Self.monthlyID, Self.yearlyID]).sorted { $0.price < $1.price }
        } catch {
            message = "Der App Store ist gerade nicht erreichbar."
        }
    }

    /// Aktuelle Berechtigung aus StoreKit lesen
    func refreshEntitlement(sendToServer: Bool) async {
        var best: (StoreKit.Transaction, VerificationResult<StoreKit.Transaction>)?
        for await r in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let t) = r, t.productType == .autoRenewable, t.revocationDate == nil,
                  [Self.monthlyID, Self.yearlyID].contains(t.productID) else { continue }
            if let e = t.expirationDate, e < Date() { continue }
            if best == nil || (t.expirationDate ?? .distantFuture) > (best!.0.expirationDate ?? .distantFuture) { best = (t, r) }
        }
        entitlement = best?.0
        if sendToServer, let r = best?.1 { await send(r) }
    }

    func buy(_ p: Product) async {
        guard let s = Cloud.shared.session, let uid = UUID(uuidString: s.userID) else {
            message = "Bitte zuerst anmelden, damit Pro auf all deinen Geräten gilt."; return
        }
        busy = true; message = ""
        defer { busy = false }
        do {
            switch try await p.purchase(options: [.appAccountToken(uid)]) {
            case .success(let r):
                await handle(r)
                message = entitlement != nil ? "Danke! Pro ist aktiv." : ""
            case .pending:
                message = "Der Kauf wartet noch auf eine Bestätigung (zum Beispiel durch die Familienfreigabe)."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = "Kauf nicht möglich: \(error.localizedDescription)"
        }
    }

    /// „Käufe wiederherstellen“ (von Apple verlangt)
    func restore() async {
        busy = true; message = ""
        defer { busy = false }
        do { try await AppStore.sync() } catch { message = "Wiederherstellen hat nicht geklappt."; return }
        await refreshEntitlement(sendToServer: true)
        message = entitlement != nil ? "Pro wurde wiederhergestellt." : "Kein aktives Pro-Abo bei dieser Apple-ID gefunden."
    }

    /// Apple-Abo-Verwaltung in der App öffnen
    func manage() {
        guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else {
            UIApplication.shared.open(URL(string: "https://apps.apple.com/account/subscriptions")!); return
        }
        Task { try? await AppStore.showManageSubscriptions(in: scene) }
    }

    private func handle(_ r: VerificationResult<StoreKit.Transaction>) async {
        guard case .verified(let t) = r else { return }
        await send(r)
        await refreshEntitlement(sendToServer: false)
        await t.finish()
    }

    /// Signierte Transaktion an den Server, damit my_plan() Pro meldet (Coach-Limit, andere Geräte, Android)
    private func send(_ r: VerificationResult<StoreKit.Transaction>) async {
        guard Cloud.shared.loggedIn else { return }
        do {
            _ = try await Cloud.shared.raw(Self.verifyPath, method: "POST", body: ["jws": r.jwsRepresentation])
            foreign = false
        } catch let e as Cloud.CloudError where e.code == 403 {
            foreign = true
            message = "Dieses Apple-Abo gehört zu einem anderen DigiFit-Konto. Melde dich dort an, oder kaufe Pro mit diesem Konto neu, dann zieht das Abo hierher um."
        } catch {
            // 400/500/kein Netz: lokal gilt das von Apple geprüfte Abo trotzdem, beim nächsten Start erneut senden
        }
        await Pro.shared.refresh()
    }
}

/// Kauf-Bereich der Pro-Seite (Apple In-App-Kauf)
struct StoreBuyPanel: View {
    @ObservedObject private var store = Store.shared
    @ObservedObject private var pro = Pro.shared
    @ObservedObject private var cloud = Cloud.shared
    @Environment(\.palette) var pal
    @Environment(\.openURL) private var openURL
    var onLogin: () -> Void

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                if Screenshots.screen == "pro" {
                    // Nur für Bildschirmfotos (Simulator ohne App Store): so sieht der Kauf aus
                    Label2(text: "Pro holen")
                    Button("Monatlich · 4,99 € · 1 Woche gratis") {}.buttonStyle(HUDButtonStyle(filled: true))
                    Button("Jährlich · 34,99 € · 1 Woche gratis") {}.buttonStyle(HUDButtonStyle())
                    Button("Käufe wiederherstellen") {}.buttonStyle(HUDButtonStyle())
                    Text(terms).font(HUDFont.body(11)).foregroundColor(Palette.dim)
                } else if !cloud.loggedIn {
                    Text("Pro gilt für dein DigiFit-Konto, also auf all deinen Geräten. Bitte zuerst anmelden.")
                        .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                    Button("Anmelden oder registrieren") { onLogin() }.buttonStyle(HUDButtonStyle(filled: true))
                } else if store.grantsPro {
                    Button("Abo verwalten oder kündigen") { store.manage() }.buttonStyle(HUDButtonStyle(filled: true))
                    Text("Dein Abo läuft über deine Apple-ID. Kündigen geht jederzeit in den Abo-Einstellungen.")
                        .font(HUDFont.body(12)).foregroundColor(Palette.dim)
                } else if pro.isPro {
                    // Pro über die Website gekauft (Stripe): dort verwalten
                    Text("Dein Pro-Abo hast du über die DigiFit-Website abgeschlossen. Verwalten und kündigen geht dort.")
                        .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    Button("Abo verwalten") { openURL(Pro.portal) }.buttonStyle(HUDButtonStyle())
                } else {
                    Label2(text: "Pro holen")
                    if store.products.isEmpty {
                        HStack { ProgressView().tint(pal.accent); Text("Preise werden geladen …").font(HUDFont.body(13)).foregroundColor(Palette.dim) }
                    }
                    if let m = store.monthly { buyButton(m, filled: true) }
                    if let y = store.yearly { buyButton(y, filled: false) }
                    Button("Käufe wiederherstellen") { Task { await store.restore() } }.buttonStyle(HUDButtonStyle())
                    Text(terms).font(HUDFont.body(11)).foregroundColor(Palette.dim)
                }
                if store.busy { ProgressView().tint(pal.accent) }
                if !store.message.isEmpty { Text(store.message).font(HUDFont.body(13)).foregroundColor(Palette.amber) }
            }
        }
        .task { await store.loadProducts() }
    }

    private func buyButton(_ p: Product, filled: Bool) -> some View {
        let year = p.id == Store.yearlyID
        let trial = p.subscription?.introductoryOffer?.paymentMode == .freeTrial
        let title = (year ? "Jährlich · " : "Monatlich · ") + p.displayPrice + (trial ? " · 1 Woche gratis" : "")
        return Button(title) { Task { await store.buy(p) } }
            .buttonStyle(HUDButtonStyle(filled: filled))
            .disabled(store.busy)
    }

    private var terms: String {
        "Abgerechnet wird über deine Apple-ID. Das Abo verlängert sich automatisch um dieselbe Laufzeit zum angezeigten Preis, "
        + "wenn du es nicht mindestens 24 Stunden vor Ende kündigst. Nach der Gratiswoche beginnt das bezahlte Abo. "
        + "Verwalten und kündigen in den Einstellungen deiner Apple-ID. Es gelten die AGB und die Datenschutzerklärung."
    }
}
