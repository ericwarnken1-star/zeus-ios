import Combine
import Foundation

/// Zutaten des Wochenplans für die Einkaufsliste der Zentrale (Android: cloud/MealShare.kt).
/// Hochgeladen werden nur Zutat, Menge und Tag (`MealPlans.shareRow`), und nur mit eingeschaltetem Schalter.
/// Die Zentrale liest die Zeile mit dem Verknüpfungs-Code (link_shopping).
@MainActor
final class MealShare: ObservableObject {
    static let shared = MealShare()
    private static let table = "/rest/v1/meal_shopping"
    private let d = UserDefaults.standard
    private var watch: AnyCancellable?
    private var busy = false
    private var again = false

    private func key(_ uid: String) -> String { "mealshare.on.\(uid)" }
    /// Zuletzt hochgeladener Stand. Fehlt er, liegt nichts von diesem iPhone auf dem Server.
    private func sentKey(_ uid: String) -> String { "mealshare.sent.\(uid)" }

    /// Schalter, gilt je Konto
    var on: Bool {
        get { Cloud.shared.session.map { d.bool(forKey: key($0.userID)) } ?? false }
        set {
            guard let uid = Cloud.shared.session?.userID else { return }
            objectWillChange.send()
            d.set(newValue, forKey: key(uid))
        }
    }

    private init() {}

    /// Beim Start: auf Änderungen achten. Mehrere kurz hintereinander (Abhaken im Laden) gehen zusammen raus.
    func start() {
        guard watch == nil, !Screenshots.active else { return }
        watch = MealPlans.shared.objectWillChange.merge(with: objectWillChange)
            .debounce(for: .seconds(2), scheduler: DispatchQueue.main)
            .sink { _ in Task { @MainActor in await MealShare.shared.sync() } }
    }

    /// Den Stand auf dem Server angleichen. Was nicht klappt, holt der nächste Aufruf nach (Änderung oder Öffnen der App).
    func sync() async {
        if busy { again = true; return }
        busy = true
        repeat { again = false; await push() } while again
        busy = false
    }

    private func push() async {
        guard let uid = Cloud.shared.session?.userID else { return }
        let sent = d.string(forKey: sentKey(uid)), plans = MealPlans.shared
        let row = on ? plans.week.map { MealPlans.shareRow($0, plans.shop, plans.recipes) } : nil
        guard let row, let data = try? JSONSerialization.data(withJSONObject: row, options: .sortedKeys), let text = String(data: data, encoding: .utf8) else {
            if sent != nil { try? await delete(uid) }
            return
        }
        if text == sent { return }
        // Vor dem Senden merken, dass dort etwas liegen kann: Geht nur die Antwort verloren, wird später trotzdem gelöscht
        if sent == nil { d.set("", forKey: sentKey(uid)) }
        do {
            _ = try await Cloud.shared.raw("\(Self.table)?on_conflict=user_id", method: "POST", body: row, prefer: "resolution=merge-duplicates,return=minimal")
            d.set(text, forKey: sentKey(uid))
        } catch {}
    }

    /// Schalter aus und Zeile sofort löschen, auch wenn sie von einem anderen Gerät stammt. Ohne Netz wird das Löschen nachgeholt.
    func stop() async throws {
        guard let uid = Cloud.shared.session?.userID else { return }
        on = false
        while busy { try await Task.sleep(nanoseconds: 100_000_000) }
        if d.string(forKey: sentKey(uid)) == nil { d.set("", forKey: sentKey(uid)) }
        try await delete(uid)
    }

    private func delete(_ uid: String) async throws {
        _ = try await Cloud.shared.raw("\(Self.table)?user_id=eq.\(uid)", method: "DELETE")
        d.removeObject(forKey: sentKey(uid))
    }
}
