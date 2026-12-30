import Combine
import Foundation

/// Geteilte Rekorde und Rekord-Duelle, Server: rekorde/server/021_rekorde.sql. Android: cloud/RecordCloud.kt, Web: RecCloud in js/ui-rekorde.js.
@MainActor
final class RecordCloud: ObservableObject {
    static let shared = RecordCloud()

    struct Shared: Codable, Hashable {
        var user_id: String; var name: String?; var key: String; var title: String; var unit: String; var value: Double; var detail: String?
    }
    struct Duel: Codable, Hashable, Identifiable {
        var id: String; var creator: String; var creator_name: String?; var key: String; var title: String; var unit: String
        var starts_at: String; var ends_at: String; var joined: Bool; var members: Int?
        var start: Date { Social.date(starts_at) ?? .distantPast }
        var end: Date { Social.date(ends_at) ?? .distantPast }
        var running: Bool { end > Date() }
        var route: Bool { key.hasPrefix("route:") }
    }
    struct Rank: Codable, Hashable, Identifiable {
        var user_id: String; var name: String?; var joined: Bool; var value: Double?; var detail: String?; var rank: Int?
        var id: String { user_id }
    }
    /// Was dieses Gerät dem Server zuletzt geschickt hat, je Konto. `known`: schon nachgesehen, was andere Geräte teilen
    private struct Sent: Codable { var s: [String: String] = [:]; var d: [String: String] = [:]; var seen: [String] = []; var known = false }

    /// Freunde sehen alle Rekorde (freiwillig, anfangs aus)
    @Published private(set) var all = false
    @Published private(set) var keys = Set<String>()
    /// nil, solange noch nichts geladen ist
    @Published private(set) var duels: [Duel]?
    @Published private(set) var failed = false

    private let d = UserDefaults.standard
    private var bag = Set<AnyCancellable>()
    private var account: String?
    private var me: String? { Cloud.shared.session?.userID }
    private var can: Bool { Cloud.shared.loggedIn && Pro.shared.isPro && Consent.shared.health && !Screenshots.active }
    private var running: Task<Void, Never>?

    private init() {
        account = me
        take()
        let poke: [AnyPublisher<Void, Never>] = [
            Rec.shared.$board.map { _ in }.eraseToAnyPublisher(), $all.map { _ in }.eraseToAnyPublisher(), $keys.map { _ in }.eraseToAnyPublisher(),
            Cloud.shared.$session.map { _ in }.eraseToAnyPublisher(), Pro.shared.$info.map { _ in }.eraseToAnyPublisher(), Consent.shared.objectWillChange.map { _ in }.eraseToAnyPublisher(),
        ]
        Publishers.MergeMany(poke).debounce(for: .seconds(2.5), scheduler: DispatchQueue.main).sink { [weak self] in self?.refresh() }.store(in: &bag)
    }

    /// Beim Öffnen der App und nach Änderungen: abgleichen und neue Einladungen holen
    func refresh() { Task { await sync() } }

    /// Der Schalter gehört zum Konto, nicht zum Gerät
    private func take() {
        all = d.bool(forKey: "records.all.\(account ?? "")")
        keys = Set(d.stringArray(forKey: "records.keys.\(account ?? "")") ?? [])
        duels = nil
    }
    private func checkAccount() { if account != me { account = me; take() } }

    private var sent: Sent {
        get { d.data(forKey: "records.sent.\(account ?? "")").flatMap { try? JSONDecoder().decode(Sent.self, from: $0) } ?? Sent() }
        set { d.set(try? JSONEncoder().encode(newValue), forKey: "records.sent.\(account ?? "")") }
    }

    func setAll(_ on: Bool) { checkAccount(); all = on; d.set(on, forKey: "records.all.\(account ?? "")") }
    private func setKeys(_ k: Set<String>) { keys = k; d.set(k.sorted(), forKey: "records.keys.\(account ?? "")") }
    func share(_ key: String, _ on: Bool) { checkAccount(); setKeys(on ? keys.union([key]) : keys.subtracting([key])) }
    private func shares(_ key: String) -> Bool { !key.hasPrefix("route:") && (all || keys.contains(key)) }

    private func stamp(_ e: RecEntry?) -> String { e.map { "\(Int64(($0.value * 100).rounded()))|\($0.date)" } ?? "-" }
    /// Der Server ersetzt nur Schlechteres oder genau das, was dieses Gerät geschickt hat, damit sich zwei Geräte nicht stören
    private func old(_ s: String?) -> Any { s.flatMap { Double($0.components(separatedBy: "|")[0]) }.map { $0 / 100 as Any } ?? NSNull() }
    private func cut(_ s: String?) -> Any { s.map { String($0.prefix(60)) as Any } ?? NSNull() }

    private func rpc(_ name: String, _ args: [String: Any] = [:]) async throws -> Data { try await Cloud.shared.raw("/rest/v1/rpc/\(name)", method: "POST", body: args) }

    /// Immer nur ein Abgleich zur gleichen Zeit, der nächste wartet
    func sync() async {
        let before = running
        let t = Task { await before?.value; await self.run() }
        running = t
        await t.value
    }
    private func run() async {
        checkAccount()
        guard Cloud.shared.loggedIn, let user = account else { return }
        // Wechselt mittendrin das Konto, nicht weitermachen
        func same() throws { if me != user { throw CancellationError() } }
        do {
            try await pushShares(same)
            if can { try await fetchDuels(same); try await pushDuels(same) }
        } catch {}   // beim nächsten Mal
    }

    private func pushShares(_ same: () throws -> Void) async throws {
        if can, !sent.known {   // auf einem anderen Gerät schon geteilt
            let l = try JSONDecoder().decode([Shared].self, from: await rpc("friend_records")).filter { $0.user_id == me }.map(\.key)
            try same()
            if !l.isEmpty { setKeys(keys.union(l)) }
            sent.known = true
        }
        // Ohne Einwilligung kommt nichts Neues dazu, und schon Geteiltes verschwindet
        var board: [RecEntry] = []
        if can { guard let b = Rec.shared.board else { return }; board = b.filter { shares($0.key) } } else if Consent.shared.health { return }
        let now = Set(board.map(\.key))
        for (k, s) in sent.s where !now.contains(k) {
            _ = try await rpc("unshare_record", ["p_key": k, "p_old": can && shares(k) ? old(s) : NSNull()])
            try same()
            sent.s[k] = nil
        }
        for e in board.prefix(500) where sent.s[e.key] != stamp(e) {
            _ = try await rpc("share_record", ["p_key": e.key, "p_title": cut(Rec.shared.title(e.key)), "p_unit": e.unit.rawValue, "p_value": e.value, "p_detail": cut(e.detail),
                                               "p_at": Social.iso(Date(ms: e.date)), "p_old": old(sent.s[e.key])])
            try same()
            sent.s[e.key] = stamp(e)
        }
    }

    private func fetchDuels(_ same: () throws -> Void) async throws {
        do {
            let l = try JSONDecoder().decode([Duel].self, from: await rpc("my_record_duels")).filter { !Moderation.shared.isBlocked($0.creator) }
            try same()
            duels = l; failed = false
            let seen = Set(sent.seen), fresh = l.filter { !$0.joined && $0.running && !seen.contains($0.id) }
            guard let n = fresh.first else { return }
            let more = fresh.count == 1 ? "" : fresh.count == 2 ? " und ein weiteres Duell" : " und \(fresh.count - 1) weitere Duelle"
            Notifier.shared.post("\(n.creator_name ?? "Ein Freund") fordert dich heraus", n.title + more, id: "duel")
            sent.seen = Array((sent.seen + fresh.map(\.id)).suffix(200))
        } catch {
            if !(error is CancellationError) { failed = true; if duels == nil { duels = [] } }
            throw error
        }
    }

    private func pushDuels(_ same: () throws -> Void) async throws {
        guard Rec.shared.board != nil else { return }
        let tries = Rec.shared.tries
        for x in duels ?? [] where x.joined && !x.route && Date() < x.end.addingTimeInterval(2 * 86400) {
            let e = RecordRules.best(tries, key: x.key, from: x.start.ms, to: x.end.ms), s = stamp(e), was = sent.d[x.id] ?? "-"
            guard was != s else { continue }
            _ = try await rpc("submit_record_duel", ["p_duel": x.id, "p_value": e.map { $0.value as Any } ?? NSNull(), "p_detail": cut(e?.detail),
                                                     "p_at": e.map { Social.iso(Date(ms: $0.date)) as Any } ?? NSNull(), "p_old": old(was)])
            try same()
            sent.d[x.id] = s
        }
    }

    /// nil = geklappt, sonst was schiefging
    private func act(_ f: () async throws -> Void) async -> String? {
        do { try await f(); return nil } catch { return error.localizedDescription }
    }
    func create(key: String, title: String, unit: RecUnit, days: Int, friends: [String]) async -> String? {
        await act { _ = try await rpc("create_record_duel", ["p_key": key, "p_title": cut(title), "p_unit": unit.rawValue, "p_days": days, "p_friends": friends]); await sync() }
    }
    func join(_ x: Duel) async -> String? { await act { _ = try await rpc("join_record_duel", ["p_duel": x.id]); await sync() } }
    func leave(_ x: Duel) async -> String? { await act { _ = try await rpc("leave_record_duel", ["p_duel": x.id]); await sync() } }

    private func list<T: Decodable>(_ t: T.Type, _ name: String, _ args: [String: Any] = [:]) async -> [T] {
        do { let l = try JSONDecoder().decode([T].self, from: await rpc(name, args)); failed = false; return l } catch { failed = true; return [] }
    }
    func friendRecords() async -> [Shared] {
        #if targetEnvironment(simulator)
        if Self.demo { return Self.sampleRecords }
        #endif
        return await list(Shared.self, "friend_records").filter { $0.user_id != me && !Moderation.shared.isBlocked($0.user_id) }
    }
    func standings(_ x: Duel) async -> [Rank] {
        #if targetEnvironment(simulator)
        if Self.demo { return Self.sampleRanks }
        #endif
        return await list(Rank.self, "record_duel_standings", ["p_duel": x.id]).filter { !Moderation.shared.isBlocked($0.user_id) }
    }

    /// Einmal in den Feed, unabhängig vom Schalter für alle Trainings
    func feed(_ e: RecEntry) async -> String? {
        let p = RecordRules.parts(e.key), sport = p[0] == "sport" ? p[1] : p[0] == "lift" ? "strength" : "other"
        let row: [String: Any] = ["client_id": "pr-\(e.key)-\(e.date / 1000)", "sport": sport, "title": String("🏆 Rekord: \(Rec.shared.title(e.key)) \(Rec.shared.value(e))".prefix(80))]
        return await act { _ = try await Cloud.shared.raw("/rest/v1/feed_posts?on_conflict=user_id,client_id", method: "POST", body: [row], prefer: "resolution=ignore-duplicates,return=minimal") }
    }

    /// Beispiele für die Bilder, nur im Simulator
    private(set) static var demo = false
    #if targetEnvironment(simulator)
    func sample(tab: Int) {
        guard Screenshots.active else { return }
        Self.demo = true; Rec.shared.tab = tab
        StrengthLog.shared.demo()
        func day(_ n: Double) -> String { Social.iso(Date().addingTimeInterval(n * 86400)) }
        duels = [Duel(id: "1", creator: "b", creator_name: "Lena", key: "lift:pushup:reps", title: "Liegestütze", unit: "reps", starts_at: day(-1), ends_at: day(5), joined: false, members: 3),
                 Duel(id: "2", creator: "a", creator_name: "Du", key: "sport:run:5000", title: "Laufen, 5 km", unit: "time", starts_at: day(-2), ends_at: day(12), joined: true, members: 3)]
    }
    private static let sampleRecords = [
        Shared(user_id: "b", name: "Lena", key: "sport:run:5000", title: "Laufen, 5 km", unit: "time", value: 1702), Shared(user_id: "c", name: "Tom", key: "sport:run:5000", title: "Laufen, 5 km", unit: "time", value: 1911),
        Shared(user_id: "c", name: "Tom", key: "own:boxsack-treffer-in-3-minuten:count", title: "Boxsack, Treffer in 3 Minuten", unit: "count", value: 310),
    ]
    private static let sampleRanks = [Rank(user_id: "b", name: "Lena", joined: true, value: 1702, rank: 1), Rank(user_id: "a", name: "Anna", joined: true, value: 1711, rank: 2), Rank(user_id: "c", name: "Tom", joined: false)]
    #endif
}
