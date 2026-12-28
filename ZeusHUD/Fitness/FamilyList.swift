#if canImport(Combine)
import Combine
#endif
import Foundation

/// Stand auf diesem iPhone, gilt nur für das Konto `uid`. Bleibt beim Abmelden liegen und ist nach dem Anmelden wieder da.
struct FamilyState: Codable, Equatable {
    var uid: String?; var list: String?; var since: Int64 = 0; var rev: Int64 = 0; var code: String?; var until: String?
    var members: [FamilyMember] = []; var items: [FamilyItem] = []; var ops: [FamilyOp] = []; var links: [String: FamilyLink] = [:]
    /// Liegt die eigene Einkaufsliste mit auf der gemeinsamen?
    var mine = false

    var on: Bool { list != nil }
    var me: FamilyMember? { members.first { $0.id == uid } }
    var others: [FamilyMember] { members.filter { $0.id != uid } }
    var view: [FamilyItem] { FamilyRules.apply(items, ops, me: uid ?? "") }
}

/// Gemeinsame Einkaufsliste (Android: fitness/FamilyList.kt, Web: js/familienliste.js).
/// Jede Änderung wartet hier als `FamilyOp`, bis der Server sie hat. So geht Abhaken auch ohne Netz.
@MainActor
final class FamilyList: ObservableObject {
    static let shared = FamilyList()
    private static let file = "family-list.json"

    /// Stand des angemeldeten Kontos
    @Published private(set) var state = FamilyState()
    /// nil: noch nicht gefragt, false: der Server kann es noch nicht
    @Published private(set) var ready: Bool?
    /// Der letzte Abgleich ging nicht durch
    @Published private(set) var failed = false
    @Published private(set) var busy = false
    @Published var msg = ""
    private var stored = Storage.load("family-list.json", as: FamilyState.self) ?? FamilyState()
    private var queue: Task<Void, Never>?
    private var waiting: Task<Void, Never>?
    private var uid: String? { Cloud.shared.session?.userID }

    private init() { load() }

    /// Antwort des Servers. `same`: nichts Neues
    private struct Answer: Decodable {
        var s: String?; var names: [String]?; var list: String?; var since: Int64?; var rev: Int64?; var same: Bool?; var code: String?; var until: String?
        var members: [FamilyMember]?; var items: [FamilyItem]?; var full: [String]?
    }

    #if canImport(Combine)
    private var watch: Set<AnyCancellable> = []
    /// Beim Start: auf Anmeldung und Änderungen achten. Mehrere Änderungen kurz hintereinander gehen zusammen hinaus.
    func start() {
        guard watch.isEmpty, !Screenshots.active else { return }
        Cloud.shared.$session.map { $0?.userID }.removeDuplicates().receive(on: DispatchQueue.main)
            .sink { _ in Task { @MainActor in FamilyList.shared.load(); FamilyList.shared.syncIfOn() } }.store(in: &watch)
        MealPlans.shared.objectWillChange.debounce(for: .seconds(1.5), scheduler: DispatchQueue.main)
            .sink { _ in Task { @MainActor in FamilyList.shared.syncIfOn() } }.store(in: &watch)
    }
    #endif

    /// Nur der Stand des angemeldeten Kontos zählt
    func load() { state = uid != nil && stored.uid == uid ? stored : FamilyState(); failed = false }
    func syncIfOn() { if state.on { sync() } }
    private func put(_ s: FamilyState) { stored = s; stored.uid = uid; Storage.save(stored, Self.file); if state != stored { state = stored } }
    /// Konto gelöscht: auch hier nichts behalten
    func clear() { stored = FamilyState(); Storage.save(stored, Self.file); state = stored }

    // MARK: Abgleich

    private static func newId() -> String { UUID().uuidString.lowercased() } // der Server schreibt Kennungen klein
    private static func shelf(_ name: String) -> String { RecipeText.shelf(RecipeText.ingredient(name)?.name ?? name) }
    private func marked(_ ops: [FamilyOp]) -> [FamilyOp] { ops.map { var o = $0; o.k = String(Self.newId().prefix(8)); return o } }

    /// Eigene Einkaufsliste in der Form für den Abgleich
    private func local() -> [LocalItem] {
        let p = MealPlans.shared, from = "z:\(Int64((p.week?.start.timeIntervalSince1970 ?? 0) * 1000)):"
        return p.items.map { LocalItem(key: from + $0.id, name: $0.name, amount: $0.amount, cat: $0.cat, done: p.shop.checked.contains($0.id)) }
            + p.shop.own.map { LocalItem(key: "e:\($0.id.uuidString)", name: $0.name, amount: "", cat: Self.shelf($0.name), done: $0.done) }
    }

    /// Eigene und gemeinsame Liste angleichen, noch ohne Server
    private func merge() {
        var s = state
        guard s.on else { return }
        let r = FamilyRules.merge(local: local(), links: s.links, view: s.view, me: s.uid ?? "", mine: s.mine, newId: Self.newId)
        if !r.ops.isEmpty || r.links != s.links { s.links = r.links; s.ops += marked(r.ops); put(s) }
        if r.done.isEmpty && r.drop.isEmpty { return }
        var shop = MealPlans.shared.shop
        for (k, v) in r.done where k.hasPrefix("z:") {
            let id = String(k.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false)[2])
            if v { shop.checked.insert(id) } else { shop.checked.remove(id) }
        }
        shop.own.removeAll { r.drop.contains("e:\($0.id.uuidString)") }
        for i in shop.own.indices { if let v = r.done["e:\(shop.own[i].id.uuidString)"] { shop.own[i].done = v } }
        MealPlans.shared.shop = shop
    }

    /// Eins nach dem anderen. Mehrere Rufe während eines laufenden Abgleichs werden zu einem.
    @discardableResult
    func sync() -> Task<Void, Never> {
        if let waiting { return waiting }
        let before = queue
        let t = Task {
            await before?.value
            waiting = nil
            do { try await pass() } catch { if Self.gone(error) { ready = false } else if uid != nil { failed = true } }
        }
        waiting = t; queue = t
        return t
    }

    private static func gone(_ e: Error) -> Bool { (e as? Cloud.CloudError).map { $0.code == 404 || $0.message.lowercased().contains("could not find") } ?? false }

    private func rpc(_ name: String, _ body: [String: Any] = [:]) async throws -> Data { try await Cloud.shared.raw("/rest/v1/rpc/\(name)", method: "POST", body: body) }
    private func ask(_ name: String, _ body: [String: Any] = [:]) async throws -> Answer { try JSONDecoder().decode(Answer.self, from: try await rpc(name, body)) }

    private func pass() async throws {
        guard let me = uid else { return }
        for _ in 0..<5 {
            merge()
            let s = state, send = Array(s.ops.prefix(FamilyRules.maxOps)), ops = try JSONSerialization.jsonObject(with: JSONEncoder().encode(send))
            let r = try await ask("shopping_sync", ["p_list": s.list ?? NSNull(), "p_rev": s.rev, "p_ops": ops])
            if uid != me { return }
            ready = true; if failed { failed = false }
            take(r, send); merge()
            if state.ops.isEmpty { return }
        }
    }

    /// Antwort des Servers übernehmen. `sent`: Änderungen, die er jetzt hat
    private func take(_ r: Answer, _ sent: [FamilyOp] = []) {
        var s = state
        let had = Set(sent.compactMap(\.k)), full = Set(r.full ?? [])
        guard let list = r.list else {
            if s.on { forget(); Router.shared.flash("Du bist nicht mehr in der gemeinsamen Liste.") }
            return
        }
        s.ops.removeAll { $0.k.map(had.contains) ?? false }
        if r.same == true { if !sent.isEmpty { put(s) }; return }
        // Andere Liste oder neu dazugekommen: alte Verbindungen gelten nicht mehr
        if list != s.list || r.since != s.since { s.links = [:]; s.ops = [] }
        for (k, l) in s.links where full.contains(l.id) { s.links[k]!.id = "" }
        s.list = list; s.since = r.since ?? 0; s.rev = r.rev ?? 0; s.code = r.code; s.until = r.until; s.members = r.members ?? []; s.items = r.items ?? []
        put(s)
        if !full.isEmpty { Router.shared.flash("Die gemeinsame Liste ist voll. Entferne erst Erledigtes.") }
    }

    /// Raus aus der Liste. Was ich dort direkt eingetragen habe und noch fehlt, kommt auf meine eigene Liste.
    private func forget() {
        let s = state, linked = Set(s.links.values.map(\.id)), keep = s.view.filter { $0.by == s.uid && !$0.done && !linked.contains($0.id) }
        put(FamilyState())
        if !keep.isEmpty { MealPlans.shared.shop.own += keep.map { OwnItem(name: $0.name) } }
    }

    /// Kann der Server gemeinsame Listen schon? Ohne Anmeldung sagt er nur „erst anmelden“, das heißt ja.
    func probe() {
        if ready == true || Screenshots.active { return }
        if uid != nil { sync(); return }
        Task {
            do { _ = try await Cloud.shared.anon("/rest/v1/rpc/shopping_sync", body: [String: Any]()) }
            catch { if (error as? Cloud.CloudError)?.code == 401 { ready = true } else if Self.gone(error) { ready = false } }
        }
    }

    /// Offene Einträge der Einkaufsliste. Liegt die eigene Liste auf der gemeinsamen, zählt die.
    var open: Int { state.on && state.mine ? state.view.filter { !$0.done }.count : MealPlans.shared.open }
    /// Was offen auf der Liste steht, Name ohne Menge
    var openNames: [String] {
        state.on && state.mine ? state.view.filter { !$0.done }.map { Everyday.entry($0.name).name }.once() : MealPlans.shared.openNames
    }

    // MARK: Einträge auf der gemeinsamen Liste

    private func change(_ ops: [FamilyOp]) { var s = state; s.ops += marked(ops); put(s); merge(); sync() }
    /// Die Liste als Zeilen. Ohne Menge ist es von Hand geschrieben.
    var rows: [ShopRow] { state.view.map { ShopRow(id: $0.id, name: $0.name, amount: $0.amount, done: $0.done, cat: $0.cat, own: $0.amount.isEmpty) } }
    /// Getipptes auf die Liste, auch mehreres auf einmal, ohne Doppeltes. Liefert, was passiert ist (Everyday.swift).
    @discardableResult func add(_ text: String) -> ShopTake {
        let t = Everyday.take(text, rows), p = MealPlans.shared
        let ops = t.drop.map { FamilyOp(op: "del", id: $0) } + t.open.map { FamilyOp(op: "done", id: $0, done: false) }
            + t.add.map { FamilyOp(op: "add", id: Self.newId(), name: $0, amount: "", cat: Self.shelf($0)) }
        if !ops.isEmpty { change(ops) }
        if !t.add.isEmpty { p.often = Everyday.bought(p.often, t.add, Date()) }
        return t
    }
    func check(_ x: FamilyItem) { change([FamilyOp(op: "done", id: x.id, done: !x.done)]) }

    /// Schlüssel für den Vorrat: der eigene Eintrag dahinter, sonst der gemeinsame selbst
    func stockKey(_ id: String) -> String {
        guard let k = state.links.first(where: { $0.value.id == id })?.key else { return "fam:\(id)" }
        return k.hasPrefix("e:") ? "own:" + k.dropFirst(2) : String(k.split(separator: ":", maxSplits: 2).last ?? "")
    }

    /// Von der gemeinsamen Liste nehmen; liefert, wie es zurückgeht
    func remove(_ l: [FamilyItem]) -> () -> Void {
        let before = state, ids = Set(l.map(\.id)), links = before.links.filter { ids.contains($0.value.id) }, own = MealPlans.shared.shop.own
        change(l.map { FamilyOp(op: "del", id: $0.id) })
        return { [weak self] in
            guard let self, self.state.on, self.state.list == before.list else { return }
            var s = self.state
            s.links.merge(links) { _, old in old }
            s.ops += self.marked(l.flatMap { x in [FamilyOp(op: "add", id: x.id, name: x.name, amount: x.amount, cat: x.cat)] + (x.done ? [FamilyOp(op: "done", id: x.id, done: true)] : []) })
            self.put(s)
            let have = Set(MealPlans.shared.shop.own.map(\.id)), back = own.filter { !have.contains($0.id) && links["e:\($0.id.uuidString)"] != nil }
            if !back.isEmpty { MealPlans.shared.shop.own += back }
            self.merge(); self.sync()
        }
    }

    var mine: Bool {
        get { state.mine }
        set { var s = state; s.mine = newValue; put(s); merge(); sync() }
    }

    // MARK: Anlegen, einladen, beitreten, gehen

    @discardableResult
    private func act(_ work: @escaping () async throws -> Void) -> Task<Void, Never>? {
        guard !busy else { return nil }
        busy = true; msg = ""
        let before = queue
        let t = Task {
            await before?.value
            do { try await work() } catch { msg = Self.gone(error) ? "Gemeinsame Listen sind auf dem Server gerade noch nicht freigeschaltet. Bitte versuch es später noch einmal." : error.localizedDescription }
            busy = false
        }
        queue = t
        return t
    }

    func start(name: String, mine: Bool) {
        act { [self] in
            take(try await ask("shopping_start", ["p_name": name]))
            var s = state; s.mine = mine; put(s)
            if state.me?.owner == true { take(try await ask("shopping_code", ["p_new": false])) }
            try await pass()
        }
    }
    /// Einladungs-Code holen; `fresh`: den alten ungültig machen
    func newCode(_ fresh: Bool) { act { [self] in take(try await ask("shopping_code", ["p_new": fresh])) } }

    private static func say(_ s: String?) -> String {
        switch s {
        case "invalid": return "Dieser Code stimmt nicht oder ist abgelaufen. Lass dir einen neuen schicken."
        case "full": return "In dieser Liste sind schon 8 Personen."
        case "slow_down": return "Das waren zu viele Versuche. Bitte probier es in einer Stunde noch einmal."
        case "already": return "Du bist schon in einer gemeinsamen Liste."
        default: return "Das hat nicht geklappt."
        }
    }
    /// Nachsehen, wessen Liste es ist
    func look(_ code: String, found: @escaping ([String]) -> Void) {
        act { [self] in
            let r = try await ask("shopping_join", ["p_code": code, "p_name": "", "p_ok": false])
            if r.s == "already" { try await pass() }
            if r.s == "found" { found(r.names ?? []) } else { msg = Self.say(r.s) }
        }
    }
    func join(_ code: String, name: String, mine: Bool) {
        act { [self] in
            let r = try await ask("shopping_join", ["p_code": code, "p_name": name, "p_ok": true])
            guard r.s == "joined" else { msg = Self.say(r.s); return }
            take(r)
            var s = state; s.mine = mine; put(s)
            Router.shared.flash("Du bist dabei")
            try await pass()
        }
    }
    func leave() { act { [self] in _ = try await rpc("shopping_leave"); forget() } }
    func kick(_ id: String) { act { [self] in _ = try await rpc("shopping_leave", ["p_user": id]); try await pass() } }

    var untilText: String {
        // Der Server schreibt „2027-01-03T10:00:00.123456+00:00“, das Datum genügt
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        guard let d = f.date(from: String((state.until ?? "").prefix(19))) else { return "" }
        let o = DateFormatter(); o.locale = Locale(identifier: "de_DE"); o.dateFormat = "d. MMMM"
        return o.string(from: d)
    }
    var inviteText: String {
        "Komm in meine Einkaufsliste bei DigiFit.\nCode: \(FamilyRules.show(state.code ?? "")) (gilt bis \(untilText))\nIn der App: Einkaufen › Gemeinsame Liste\nOhne App im Browser: https://ericwarnken1-star.github.io/zeus-ios/app/#liste=\(state.code ?? "")"
    }

    #if targetEnvironment(simulator)
    /// Beispiel für die Bildschirmfotos
    func demo(owner: Bool = true, mine: Bool = true) {
        func i(_ n: String, _ m: String, _ c: String, _ done: Bool, _ by: String, _ who: String? = nil) -> FamilyItem { FamilyItem(id: n, name: n, amount: m, cat: c, done: done, by: by, done_by: who) }
        state = FamilyState(uid: "a", list: "l", code: owner ? "K7QXM2PA" : nil, until: owner ? "2027-01-03T10:00:00+00:00" : nil,
                            members: [FamilyMember(id: "a", name: "Anna", owner: owner), FamilyMember(id: "b", name: "Ben", owner: !owner), FamilyMember(id: "c", name: "Carla", owner: false)],
                            items: [i("Tomaten", "4 Stück", "obst", false, "a"), i("Bananen", "", "obst", false, "c"), i("Milch", "1 l", "kuehl", true, "a", "b"), i("Nudeln", "250 g", "vorrat", true, "a", "a"),
                                    i("Schokoladenbrotaufstrich ohne Palmöl", "", "vorrat", false, "b"), i("TK-Erbsen", "", "tk", false, "b")], mine: mine)
        ready = true
    }
    func demoOut() { ready = true }
    #endif
}
