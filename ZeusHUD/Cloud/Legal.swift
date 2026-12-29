import SwiftUI

// MARK: - Rechtstexte

enum Legal {
    /// Backoffice, der Knopf erscheint nur beim Konto vom Chef (Pro.boss)
    static let backoffice = URL(string: "https://digifit-app.github.io/")!
    static let impressum = URL(string: "https://digifit-app.github.io/impressum.html")!
    static let datenschutz = URL(string: "https://digifit-app.github.io/datenschutz.html")!
    static let agb = URL(string: "https://digifit-app.github.io/agb.html")!
    static let kuendigen = URL(string: "https://digifit-app.github.io/kuendigen.html")!
    static let widerrufen = URL(string: "https://digifit-app.github.io/widerrufen.html")!
    /// Server-Funktion zum Löschen des Kontos (wird vom Server-Teil bereitgestellt)
    static let supportMail = "info@immocal.org"
    static let support = URL(string: "mailto:info@immocal.org?subject=DigiFit")!
    static let deleteRPC = "/rest/v1/rpc/delete_account"
}

/// Drei Links in einer Zeile: Datenschutz · AGB · Impressum
struct LegalLinks: View {
    @Environment(\.palette) var pal
    var body: some View {
        HStack(spacing: 14) {
            Link("Datenschutz", destination: Legal.datenschutz)
            Link("AGB", destination: Legal.agb)
            Link("Impressum", destination: Legal.impressum)
            Link("Support", destination: Legal.support)
        }
        .font(HUDFont.body(13, bold: true)).foregroundColor(pal.accent)
    }
}

// MARK: - Fenster über allem

/// Zeigt ein Fenster über dem obersten offenen Fenster (SwiftUI-Sheets an der Wurzel gehen nicht über offene Sheets)
@MainActor
enum TopPresenter {
    private static weak var shown: UIViewController?
    private static var shownTag = ""

    static var isShowing: Bool { shown?.presentingViewController != nil }

    static func present<V: View>(_ view: V, blocking: Bool = false, tag: String = "") {
        guard !isShowing || tag == "alarm" else { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first,
              var top = window.rootViewController else { return }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        let style = HeartStyle(rawValue: UserDefaults.standard.string(forKey: "zeus.heartStyle") ?? "") ?? .holo
        let pal = Palette(style: style, design: AppDesign.current)
        var root = AnyView(view.environment(\.palette, pal).tint(pal.accent))
        if let w = WatchManager.current { root = AnyView(root.environmentObject(w)) }
        let hc = UIHostingController(rootView: root.preferredColorScheme(AppDesign.current.light ? .light : .dark))
        hc.modalPresentationStyle = .pageSheet
        hc.isModalInPresentation = blocking
        shown = hc; shownTag = tag
        top.present(hc, animated: true)
    }

    static func close() { shown?.dismiss(animated: true) }
    /// Schließt nur, wenn gerade dieses Fenster offen ist
    static func close(tag: String) { if shownTag == tag, isShowing { close() } }
}

// MARK: - Einwilligungen

/// Einwilligungen: nichts ist vorangekreuzt, alles widerrufbar
@MainActor
final class Consent: ObservableObject {
    static let shared = Consent()
    enum Kind: String, Identifiable { case health, ai; var id: String { rawValue } }

    /// Einwilligungen gelten je Konto (Nutzer-ID), damit ein anderes Konto nicht mit fremder Zustimmung sendet
    private let d = UserDefaults.standard
    private var uid: String { Cloud.shared.session?.userID ?? "ohne-konto" }

    /// Fassung der Einwilligungstexte, muss auf Android gleich sein. Bei einer neuen KI-Fassung wird vor der nächsten KI-Anfrage neu gefragt.
    /// 27.12.: Beim Essensplan gehen auch Vorlieben, Unverträglichkeiten und bald ablaufende Lebensmittel an die KI, beim Prospekt-Foto die gewählten Ketten.
    static let versions = ["health": "2026-12-21", "ai": "2026-12-27", "support_ai": "2026-12-28"]

    /// Gesundheitsdaten auf dem eigenen Server speichern (Sync, Workouts, Feed, Sicherung)
    var health: Bool {
        get { d.bool(forKey: "consent.health.\(uid)") }
        set { setLocal("health", newValue); d.set(true, forKey: "consent.health.asked.\(uid)")
            if !newValue { RunSession.shared.shareLive = false }   // Standort und Puls sofort nicht mehr live
            report("health", newValue)
        }
    }
    /// Daten an Anthropic (USA) für Coach, Pläne, Fotos
    var ai: Bool { get { versioned("ai") } set { setVersioned("ai", newValue) } }
    /// KI-Hilfe im Support, getrennt von Coach, Plänen und Fotos
    var supportAI: Bool { get { versioned("support_ai") } set { setVersioned("support_ai", newValue) } }

    private func versioned(_ kind: String) -> Bool { d.bool(forKey: "consent.\(kind).\(uid)") && d.string(forKey: "consent.\(kind).version.\(uid)") == Self.versions[kind] }
    private func setVersioned(_ kind: String, _ v: Bool) { d.set(Self.versions[kind], forKey: "consent.\(kind).version.\(uid)"); setLocal(kind, v); report(kind, v) }
    private func granted(_ kind: String) -> Bool { kind == "health" ? health : versioned(kind) }

    private func setLocal(_ kind: String, _ v: Bool) { objectWillChange.send(); d.set(v, forKey: "consent.\(kind).\(uid)") }

    /// Zustimmung oder Widerruf an den Server melden. Ohne Netz gemerkt und beim nächsten Start gesendet.
    private func report(_ kind: String, _ granted: Bool) {
        guard Cloud.shared.loggedIn else { return }
        d.set(granted, forKey: "consent.pending.\(uid).\(kind)")
        Task { await sendPending(kind) }
    }

    @discardableResult
    func sendPending(_ kind: String) async -> Bool {
        let key = "consent.pending.\(uid).\(kind)"
        guard Cloud.shared.loggedIn, let granted = d.object(forKey: key) as? Bool else { return true }
        // Eine noch nicht gemeldete Zustimmung zur alten Fassung nicht als neue melden
        if granted && kind != "health" && !versioned(kind) { d.removeObject(forKey: key); return true }
        do {
            _ = try await Cloud.shared.raw("/rest/v1/rpc/set_consent", method: "POST",
                                           body: ["p_kind": kind, "p_version": Self.versions[kind] ?? "", "p_granted": granted])
            d.removeObject(forKey: key)
            return true
        } catch { return false }
    }

    /// Beim Start und nach der Anmeldung: Offenes senden, Stand vom Server übernehmen (Widerruf auf einem anderen Gerät)
    func syncWithServer() async {
        guard Cloud.shared.loggedIn else { return }
        for k in ["health", "ai", "support_ai"] { await sendPending(k) }
        guard let data = try? await Cloud.shared.raw("/rest/v1/consents?select=kind,version,granted&order=id.desc&limit=20"),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
        for k in ["health", "ai", "support_ai"] {
            let local = granted(k)
            if let latest = rows.first(where: { $0["kind"] as? String == k }), let g = latest["granted"] as? Bool {
                if !g && local { setLocal(k, false); if k == "health" { RunSession.shared.shareLive = false } }   // auf einem anderen Gerät widerrufen
                if g && !local && k == "health" { d.set(true, forKey: "consent.health.asked.\(uid)") }
            } else if local {
                report(k, true)                                    // früher erteilt: einmal nachmelden
            }
        }
    }

    /// Gesundheitsdaten vom Server löschen: zuerst Uploads stoppen (Widerruf melden), dann löschen
    func deleteHealthData() async throws {
        setLocal("health", false)
        d.set(true, forKey: "consent.health.asked.\(uid)")
        d.set(false, forKey: "consent.pending.\(uid).health")
        guard await sendPending("health") else { throw Cloud.CloudError(message: "Widerruf konnte nicht gemeldet werden. Bitte mit Internet erneut versuchen.") }
        // Die Zutatenliste für die Zentrale kennt delete_health_data nicht, sie wird extra gelöscht
        try await MealShare.shared.stop()
        _ = try await Cloud.shared.raw("/rest/v1/rpc/delete_health_data", method: "POST", body: [String: Any]())
        Cloud.shared.lastSync = nil
        if let u = Cloud.shared.session?.userID { UserDefaults.standard.removeObject(forKey: "cloud.lastSync.\(u)") }
    }

    /// Fragt über allem nach (auch wenn schon ein Fenster offen ist)
    var ask: Kind? {
        get { nil }
        set { if let k = newValue, !Screenshots.active { TopPresenter.present(ConsentSheet(kind: k), blocking: true) } }
    }

    private init() {}

    var healthAsked: Bool { d.bool(forKey: "consent.health.asked.\(uid)") }

    /// Angemeldet, aber noch nie gefragt (auch bestehende Konten): einmal fragen
    func askHealthIfNeeded() {
        if Cloud.shared.loggedIn && !healthAsked && !Screenshots.active && !TopPresenter.isShowing { ask = .health }
    }

    /// Vor dem Upload: true nur mit Einwilligung
    func allowsUpload() -> Bool {
        if Screenshots.active { return true }
        if !health && !healthAsked { askHealthIfNeeded() }
        return health
    }

    /// Vor Coach, Plänen und Foto-Erkennung
    func allowsAI() -> Bool {
        if ai || Screenshots.active { return true }
        ask = .ai
        return false
    }

    /// Was nach der Zustimmung weitergehen soll
    private var pending: (kind: Kind, then: () -> Void, otherwise: (() -> Void)?)?

    /// Fragt wenn nötig nach und macht nach der Zustimmung gleich weiter, bei „Nicht jetzt“ mit `otherwise`.
    /// Nie aufrufen, solange sich noch ein Fenster (z. B. die Kamera) schließt: Es nimmt die Frage sonst mit weg.
    func withAI(otherwise: (() -> Void)? = nil, _ then: @escaping () -> Void) {
        if ai || Screenshots.active { then() } else { pending = (.ai, then, otherwise); ask = .ai }
    }
    func withHealth(_ then: @escaping () -> Void) {
        if health || Screenshots.active { then() } else { pending = (.health, then, nil); ask = .health }
    }
    fileprivate func answered(_ kind: Kind, _ yes: Bool) {
        let p = pending; pending = nil
        guard let p, p.kind == kind else { return }
        if yes { p.then() } else { p.otherwise?() }
    }
}

struct ConsentSheet: View {
    let kind: Consent.Kind
    @ObservedObject private var consent = Consent.shared
    @Environment(\.palette) var pal
    @State private var checked = false
    private func dismiss() { TopPresenter.close() }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Image(systemName: kind == .health ? "lock.shield.fill" : "sparkles")
                        .font(.system(size: 44)).foregroundColor(pal.accent).padding(.top, 20)
                    Text(kind == .health ? "Gesundheitsdaten sichern" : "KI-Funktionen nutzen")
                        .font(HUDFont.display(22, black: true)).foregroundColor(Palette.text)
                    Text(kind == .health ? healthText : aiText).font(HUDFont.body(15)).foregroundColor(Palette.text)
                    Toggle(isOn: $checked) {
                        Text(kind == .health
                             ? "Ich willige ein, dass DigiFit meine Gesundheitsdaten auf dem DigiFit-Server in der EU speichert: Puls, Ruhepuls, SpO₂, Stress, Atemfrequenz, Blutdruck, Schlaf, Schritte, Distanz, Kalorien und Trainings. Mit der automatischen Sicherung auch Kraft-Logbuch, Trainingspläne, Essen, Wasser, Gewicht, Ziele und Fasten. Zyklus, Stimmung, Medikamente, das Blutdruck-Tagebuch, Laborwerte und Blutzucker werden nie hochgeladen."
                             : "Ich willige ein, dass DigiFit diese Angaben, auch Gesundheitsdaten, zur Beantwortung an Anthropic in den USA übermittelt.")
                            .font(HUDFont.body(14, bold: true))
                    }
                    .tint(pal.accent)
                    Text("Du kannst die Einwilligung jederzeit unter Mehr › Datenschutz widerrufen.")
                        .font(HUDFont.body(12)).foregroundColor(Palette.dim)
                    LegalLinks()
                    Button("Zustimmen") {
                        if kind == .health { consent.health = true } else { consent.ai = true }
                        // Zustimmung zuerst melden, dann geht der erste Upload bzw. die erste KI-Anfrage los
                        Task { await consent.sendPending(kind.rawValue); dismiss(); consent.answered(kind, true) }
                    }
                    .buttonStyle(HUDButtonStyle(filled: true)).disabled(!checked)
                    Button("Nicht jetzt") {
                        if kind == .health { consent.health = false } else { consent.ai = false }
                        dismiss(); consent.answered(kind, false)
                    }
                    .buttonStyle(HUDButtonStyle())
                }
                .padding(20).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
        }
        .interactiveDismissDisabled()
    }

    private var healthText: String {
        "Für Sicherung, Freunde, Ranglisten und Fluselo werden deine Messwerte auf deinem DigiFit-Server in der EU gespeichert. Das sind Gesundheitsdaten, deshalb fragen wir dich ausdrücklich. Ohne Einwilligung bleibt alles nur auf deinem iPhone und es wird nichts hochgeladen. Zyklus, Stimmung, Medikamente, das Blutdruck-Tagebuch, Laborwerte und Blutzucker werden nie hochgeladen."
    }
    private var aiText: String {
        """
        Coach, Trainingsplan, Essensplan und die Fotos von Essen, Fitnessgeräten und Prospekten beantwortet die KI Claude. Dafür gehen an Anthropic in den USA immer nur die Angaben für die Funktion, die du gerade nutzt:

        • Coach: deine Nachrichten und eine Zusammenfassung deiner Werte, zum Beispiel Alter, Gewicht, Tagesform, Schlaf, Puls, Schritte, Essen und Training

        • Trainingsplan: dein Ziel, deine Vorlieben, was du schonen möchtest, dein Wunsch, dein Alter und dieselbe Zusammenfassung

        • Essensplan: deine Vorlieben und Unverträglichkeiten, dein Kalorien- und Eiweißziel, vorhandene Zutaten und was bald aufgebraucht werden soll

        • Fotos: das Foto, beim Prospekt auch deine Supermarkt-Ketten

        Darunter sind Gesundheitsdaten. Blutdruck-Tagebuch, Laborwerte, Blutzucker, Medikamente, Stimmung und Zyklus schickt DigiFit nie an die KI. Anthropic nutzt die Daten nicht zum Training der KI und kann sie bis zu 30 Tage speichern, bei Verdacht auf Missbrauch auch länger. Die Antworten können falsch sein und ersetzen keine ärztliche Beratung.
        """
    }
}

// MARK: - Datenschutz-Seite

struct PrivacyView: View {
    @ObservedObject private var consent = Consent.shared
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mod = Moderation.shared
    @Environment(\.palette) var pal
    @State private var confirmDelete = false
    @State private var confirmHealth = false
    @State private var deletingHealth = false
    @State private var deleting = false
    @State private var msg = ""

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Datenschutz & Rechtliches").font(HUDFont.title).foregroundColor(Palette.text)
                    Panel {
                        VStack(alignment: .leading, spacing: 10) {
                            Label2(text: "Rechtstexte")
                            Link(destination: Legal.datenschutz) { row("hand.raised.fill", "Datenschutzerklärung") }
                            Link(destination: Legal.agb) { row("doc.text.fill", "AGB") }
                            Link(destination: Legal.impressum) { row("building.2.fill", "Impressum") }
                            Link(destination: Legal.kuendigen) { row("xmark.circle.fill", "Abo kündigen") }
                            Button { Router.shared.open(.support) } label: { row("bubble.left.and.text.bubble.right.fill", "Support") }.buttonStyle(.plain)
                            Link(destination: Legal.widerrufen) { row("arrow.uturn.backward.circle.fill", "Vertrag widerrufen") }
                        }
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 10) {
                            Label2(text: "Einwilligungen")
                            Toggle(isOn: $consent.health) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Gesundheitsdaten auf dem Server").font(HUDFont.body(15))
                                    Text("Sicherung, Freunde, Ranglisten, Feed, Fluselo. Aus: Es wird nichts mehr hochgeladen.").font(HUDFont.body(12)).foregroundColor(Palette.dim)
                                }
                            }.tint(pal.accent)
                            Toggle(isOn: $consent.ai) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("KI-Funktionen (Coach, Pläne, Fotos)").font(HUDFont.body(15))
                                    Text("Laufen über Anthropic (USA): Coach, Trainingsplan, Essensplan, Essen-Foto, Prospekt-Foto, Geräte-Scan. Daten können dort bis zu 30 Tage gespeichert werden.").font(HUDFont.body(12)).foregroundColor(Palette.dim)
                                }
                            }.tint(pal.accent)
                            Text("Nach dem Widerruf lädt DigiFit nichts mehr hoch. Was schon auf dem Server liegt, löschst du weiter unten mit „Gesundheitsdaten löschen“.")
                                .font(HUDFont.body(12)).foregroundColor(Palette.dim)
                        }
                    }
                    if cloud.loggedIn && !mod.blocked.isEmpty {
                        Panel {
                            VStack(alignment: .leading, spacing: 8) {
                                Label2(text: "Blockierte Nutzer")
                                ForEach(Array(mod.blocked).sorted(), id: \.self) { u in
                                    HStack {
                                        Text(cloud.name(of: u)).font(HUDFont.body(15))
                                        Spacer()
                                        Button("Aufheben") { Task { await mod.unblock(u) } }.buttonStyle(HUDButtonStyle()).frame(width: 120)
                                    }
                                }
                            }
                        }
                    }
                    if cloud.loggedIn {
                        Panel {
                            VStack(alignment: .leading, spacing: 10) {
                                Label2(text: "Gesundheitsdaten vom Server löschen")
                                Text("Löscht Messwerte, Schritte, Schlaf, Trainings, die Sicherungen und die Zutatenliste für die Zentrale auf dem Server und beendet das Hochladen (Widerruf). Konto, Freunde, Routen und Beiträge bleiben. Die Daten auf deinem iPhone bleiben.")
                                    .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                                Button(deletingHealth ? "Wird gelöscht …" : "Gesundheitsdaten löschen") { confirmHealth = true }
                                    .buttonStyle(HUDButtonStyle()).disabled(deletingHealth)
                            }
                        }
                        Panel {
                            VStack(alignment: .leading, spacing: 10) {
                                Label2(text: "Konto löschen")
                                Text("Löscht dein DigiFit-Konto mit allen Daten auf dem Server: Messwerte, Trainings, Routen, Feed, Freunde und Sicherungen. Das Konto gilt auch für Fluselo, dort ist es danach ebenfalls weg. Ein über die Website abgeschlossenes Pro-Abo wird dabei sofort beendet. Ein Abo über Apple kündigst du bitte vorher selbst in den Abo-Einstellungen deiner Apple-ID, das kann DigiFit nicht für dich tun. Die Daten auf deinem iPhone bleiben.")
                                    .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                                Button { confirmDelete = true } label: { Text(deleting ? "Wird gelöscht …" : "Konto endgültig löschen").foregroundColor(Palette.red) }
                                    .buttonStyle(HUDButtonStyle()).disabled(deleting)
                            }
                        }
                    }
                    if !msg.isEmpty { Text(msg).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                }
                .padding(16).padding(.bottom, 60)
            }
        }
        .confirmationDialog("Gesundheitsdaten vom Server löschen? Das Hochladen wird damit beendet.", isPresented: $confirmHealth, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                Task {
                    deletingHealth = true; defer { deletingHealth = false }
                    do { try await consent.deleteHealthData(); msg = "Deine Gesundheitsdaten werden vom Server gelöscht. Sicherungsdateien folgen in wenigen Minuten." }
                    catch { msg = "Löschen ging nicht: \(error.localizedDescription)" }
                }
            }
            Button("Abbrechen", role: .cancel) {}
        }
        .confirmationDialog("Konto wirklich löschen? Das gilt auch für Fluselo und kann nicht rückgängig gemacht werden.",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Konto löschen", role: .destructive) { Task { await deleteAccount() } }
            Button("Abbrechen", role: .cancel) {}
        }
    }

    private func row(_ sym: String, _ t: String) -> some View {
        HStack {
            Image(systemName: sym).frame(width: 24).foregroundColor(pal.accent)
            Text(t).font(HUDFont.body(15)).foregroundColor(Palette.text)
            Spacer()
            Image(systemName: "arrow.up.right.square").foregroundColor(Palette.dim)
        }
    }

    private func deleteAccount() async {
        deleting = true; msg = ""
        defer { deleting = false }
        do {
            do { try await Backup.shared.deleteRemote() }
            catch { msg = "Die Sicherung auf dem Server ließ sich nicht löschen, deshalb wurde abgebrochen: \(error.localizedDescription)"; return }
            await Strava.shared.leave()
            _ = try await cloud.raw(Legal.deleteRPC, method: "POST", body: [String: Any]())
            FamilyList.shared.clear()
            cloud.signOut()
            Pro.shared.clear()
            Moderation.shared.reset()
            consent.health = false; consent.ai = false
            msg = "Dein Konto wurde gelöscht."
        } catch {
            msg = "Löschen ging nicht: \(error.localizedDescription)"
        }
    }
}

// MARK: - Melden und Blockieren

@MainActor
final class Moderation: ObservableObject {
    static let shared = Moderation()
    @Published private(set) var blocked: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "blocked.users") ?? [])

    func isBlocked(_ uid: String?) -> Bool { uid.map { blocked.contains($0) } ?? false }

    func load() async {
        guard Cloud.shared.loggedIn,
              let d = try? await Cloud.shared.raw("/rest/v1/user_blocks?select=blocked"),
              let rows = try? JSONDecoder().decode([[String: String]].self, from: d) else { return }
        blocked = Set(rows.compactMap { $0["blocked"] }).union(unsent)
        save()
        // Sperren, die ohne Netz nicht beim Server ankamen, nachsenden
        for u in unsent where (try? await Cloud.shared.raw("/rest/v1/rpc/block_user", method: "POST", body: ["u": u])) != nil { unsent.remove(u) }
    }

    func block(_ uid: String) async {
        blocked.insert(uid); save()
        do {
            _ = try await Cloud.shared.raw("/rest/v1/rpc/block_user", method: "POST", body: ["u": uid])
            Router.shared.flash("Nutzer blockiert")
        } catch {
            unsent.insert(uid)
            Router.shared.flash("Auf diesem iPhone blockiert. Der Server war nicht erreichbar, die Sperre wird nachgesendet.")
        }
    }

    func unblock(_ uid: String) async {
        do {
            _ = try await Cloud.shared.raw("/rest/v1/rpc/unblock_user", method: "POST", body: ["u": uid])
            blocked.remove(uid); unsent.remove(uid); save()
            Router.shared.flash("Blockierung aufgehoben")
        } catch { Router.shared.flash("Aufheben ging nicht: \(error.localizedDescription)") }
    }

    /// kind: post, comment, route oder user
    func report(kind: String, targetID: String, reason: String) async {
        do {
            _ = try await Cloud.shared.raw("/rest/v1/rpc/report_content", method: "POST",
                                           body: ["kind": kind, "target_id": targetID, "reason": reason])
            Router.shared.flash("Danke, wir prüfen das")
        } catch { Router.shared.flash("Melden ging nicht: \(error.localizedDescription)") }
    }

    func reset() { blocked = []; unsent = []; save() }

    /// Noch nicht beim Server angekommene Sperren
    private var unsent: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "blocked.users.unsent") ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: "blocked.users.unsent") }
    }

    private func save() { UserDefaults.standard.set(Array(blocked), forKey: "blocked.users") }
}

/// „…“-Menü zum Melden und Blockieren (kind: post, comment, route, user)
struct ReportMenu: View {
    let kind: String
    let targetID: String
    let user: String?
    @State private var askReason = false
    @State private var askBlock = false
    @Environment(\.palette) var pal
    static let reasons = ["Spam oder Werbung", "Beleidigung oder Hass", "Unangemessener Inhalt", "Falsche oder gefährliche Angaben", "Sonstiges"]

    var body: some View {
        if user == nil || user != Cloud.shared.session?.userID {
            Menu {
                Button { askReason = true } label: { Label("Melden", systemImage: "flag") }
                if user != nil {
                    Button(role: .destructive) { askBlock = true } label: { Label("Nutzer blockieren", systemImage: "hand.raised") }
                }
            } label: {
                Image(systemName: "ellipsis.circle").font(.system(size: 18)).foregroundColor(Palette.dim).padding(4).accessibilityLabel("Melden oder blockieren")
            }
            .confirmationDialog("Warum meldest du das?", isPresented: $askReason, titleVisibility: .visible) {
                ForEach(Self.reasons, id: \.self) { r in
                    Button(r) { Task { await Moderation.shared.report(kind: kind, targetID: targetID, reason: r) } }
                }
                Button("Abbrechen", role: .cancel) {}
            }
            .confirmationDialog("Diesen Nutzer blockieren? Du siehst dann keine Beiträge, Kommentare und Routen mehr von dieser Person. Eine gemeinsame Einkaufsliste endet damit.",
                                isPresented: $askBlock, titleVisibility: .visible) {
                Button("Blockieren", role: .destructive) { if let user { Task { await Moderation.shared.block(user) } } }
                Button("Abbrechen", role: .cancel) {}
            }
        }
    }
}
