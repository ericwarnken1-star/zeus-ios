import Foundation
import Security

/// Verbindung zum DigiFit-Server (Supabase): Konto, Sync, Freunde, Rangliste, KI-Coach.
/// Nur der öffentliche Schlüssel steht in der App. Alle Daten sind per Row Level Security geschützt.
@MainActor
final class Cloud: ObservableObject {
    static let shared = Cloud()
    static let url = URL(string: "https://lysvcbekyxsykoyhclse.supabase.co")!
    static let anonKey = "sb_publishable_-tNJBQok5I9hst-mBbW3EQ_SLPAlgwG"

    struct Session: Codable { var access: String; var refresh: String; var expires: Date; var userID: String; var email: String }
    struct Profile: Codable, Hashable { var id: String; var username: String?; var display_name: String? }
    struct Friend: Identifiable, Hashable { var id: String; var name: String; var pending: Bool; var incoming: Bool }
    struct Rank: Codable, Identifiable, Hashable {
        var user_id: String; var username: String?; var display_name: String?; var total: Double; var rank: Int
        var id: String { user_id }
        var name: String { display_name ?? username ?? "?" }
    }

    @Published private(set) var session: Session? = Keychain.load()
    @Published var profile: Profile?
    @Published var friends: [Friend] = []
    @Published var status = ""
    @Published var busy = false
    @Published var lastSync: Date? = Keychain.load().flatMap { UserDefaults.standard.object(forKey: "cloud.lastSync.\($0.userID)") as? Date }

    var loggedIn: Bool { session != nil }
    /// Die letzte Abfrage kam nicht durch. Leere Listen sagen dann das statt „Noch nichts da“.
    @Published private(set) var unreachable = false
    private func reached(_ ok: Bool, _ path: String) { if path.hasPrefix("/rest"), unreachable == ok { unreachable = !ok } }

    /// Vorher war ein anderes Konto angemeldet: erst fragen, ob ältere Daten von diesem iPhone in das neue Konto sollen
    @Published var accountSwitch = false

    private init() { if let uid = session?.userID { UserDefaults.standard.set(uid, forKey: "cloud.lastUser") } }

    /// Hochladen dürfen Pro und wer Fluselo verbunden hat, immer nur mit Einwilligung
    private var uploadPaid: Bool { Pro.shared.isPro || UserDefaults.standard.bool(forKey: "cloud.fluselo") }

    // MARK: HTTP

    struct CloudError: LocalizedError { let message: String; var code: Int = 0; var errorDescription: String? { message } }

    private func request(_ path: String, method: String = "GET", body: Data? = nil, auth: Bool = true,
                         headers: [String: String] = [:]) async throws -> Data {
        let ai = path.hasPrefix("/functions/v1/coach") || path == "/functions/v1/angebote"
        if ai && !Consent.shared.allowsAI() {
            throw CloudError(message: "Bitte zuerst der Übermittlung an Anthropic zustimmen.")
        }
        if auth { try await refreshIfNeeded() }
        let used = session?.access
        do { return try await send(path, method: method, body: body, auth: auth, headers: headers) } catch let e as CloudError where e.code == 401 && auth && session != nil && path.hasPrefix("/rest") {
            // Ein einzelnes 401 meldet nicht gleich ab: erst die Anmeldung erneuern und einmal wiederholen
            try await refreshIfNeeded(rejected: used)
            do { return try await send(path, method: method, body: body, auth: auth, headers: headers) } catch let e2 as CloudError where e2.code == 401 {
                expired()
                throw e2
            }
        }
    }

    private func send(_ path: String, method: String, body: Data?, auth: Bool, headers: [String: String]) async throws -> Data {
        let ai = path.hasPrefix("/functions/v1/coach") || path == "/functions/v1/angebote"
        var r = URLRequest(url: URL(string: path, relativeTo: Self.url)!)
        r.httpMethod = method
        r.timeoutInterval = ["/functions/v1/coach-essen", "/functions/v1/coach-training", "/functions/v1/angebote"].contains(path) ? 160 : 60 // ein ganzer Plan oder Prospekt braucht länger
        r.setValue(Self.anonKey, forHTTPHeaderField: "apikey")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if auth, let s = session { r.setValue("Bearer \(s.access)", forHTTPHeaderField: "Authorization") }
        headers.forEach { r.setValue($0.value, forHTTPHeaderField: $0.key) }
        r.httpBody = body
        let data: Data, resp: URLResponse
        do { (data, resp) = try await URLSession.shared.data(for: r) } catch let e as URLError where e.code != .cancelled {
            reached(false, path)
            throw CloudError(message: e.code == .timedOut ? "Der Server antwortet gerade nicht. Bitte später noch einmal versuchen." : "Keine Verbindung zum Server. Ist Internet an?")
        }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        reached(code < 500, path)
        guard (200..<300).contains(code) else {
            let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let msg = (obj?["error"] as? String) ?? (obj?["msg"] as? String) ?? (obj?["error_description"] as? String)
                ?? (obj?["message"] as? String) ?? "Serverfehler \(code)"
            if code == 429 && ai {
                let lim = (obj?["limit"] as? Int) ?? (Pro.shared.isPro ? Pro.proCoachPerDay : Pro.freeCoachPerDay)
                Pro.shared.coachLimitReached()
                throw CloudError(message: (Pro.shared.isPro || !Pro.salesEnabled)
                    ? "Tageslimit erreicht: \(lim) KI-Anfragen pro Tag. Morgen geht es weiter."
                    : "Tageslimit erreicht: \(lim) KI-Anfragen pro Tag mit Free. Mit Pro sind es \(Pro.proCoachPerDay).")
            }
            throw CloudError(message: Self.german(msg), code: code)
        }
        return data
    }

    private static let unconfirmed = "Bitte erst den Link in der Bestätigungs-E-Mail antippen."
    private static let known = "Zu dieser E-Mail gibt es schon ein Konto. Melde dich an oder setz dein Passwort neu."

    private static func german(_ m: String) -> String {
        let l = m.lowercased()
        if l.contains("invalid login") { return "E-Mail oder Passwort falsch." }
        if l.contains("email not confirmed") { return unconfirmed }
        if l.contains("already registered") { return known }
        if l.contains("password should be") { return "Das Passwort ist zu kurz." }
        if l.contains("weak") { return "Dieses Passwort ist zu leicht zu erraten. Bitte nimm ein anderes." }
        if l.contains("validate email") { return "Diese E-Mail-Adresse stimmt nicht ganz. Bitte prüf sie noch einmal." }
        if l.contains("not authorized") { return "An diese Adresse können wir gerade keine E-Mail schicken. Bitte schreib uns an \(Legal.supportMail)." }
        if l.contains("only request this after") { return "Wir haben dir gerade erst eine E-Mail geschickt. Bitte warte eine Minute." }
        if l.contains("email rate limit") { return "Gerade wurden zu viele E-Mails verschickt. Bitte versuch es in einer Stunde noch einmal." }
        if l.contains("duplicate key") && l.contains("username") { return "Dieser Benutzername ist schon vergeben." }
        if l.contains("rate limit") { return "Zu viele Versuche. Bitte kurz warten." }
        return m
    }

    /// Für Erweiterungen (Routen): Anfrage mit JSON-Körper
    func raw(_ path: String, method: String = "GET", body: Any? = nil, prefer: String? = nil) async throws -> Data {
        try await request(path, method: method, body: body.map { json($0) }, headers: prefer.map { ["Prefer": $0] } ?? [:])
    }

    /// Anfrage ohne Anmelde-Token (POST mit JSON): für Wetter und Regenradar, damit nichts mit dem Konto verknüpft ist
    func anon(_ path: String, body: Any) async throws -> Data {
        try await request(path, method: "POST", body: json(body), auth: false)
    }

    /// Rohdaten senden (z. B. Datensicherung in den Speicher)
    func rawData(_ path: String, method: String = "POST", data: Data? = nil, headers: [String: String] = [:]) async throws -> Data {
        try await request(path, method: method, body: data, headers: headers)
    }

    /// Datei hochladen, ohne sie ganz in den Speicher zu holen. `progress`: Anteil 0 bis 1
    func upload(_ path: String, file: URL, type: String, progress: @escaping @MainActor (Double) -> Void) async throws {
        try await refreshIfNeeded()
        var r = URLRequest(url: URL(string: path, relativeTo: Self.url)!)
        r.httpMethod = "POST"; r.timeoutInterval = 120
        r.setValue(Self.anonKey, forHTTPHeaderField: "apikey")
        r.setValue(type, forHTTPHeaderField: "Content-Type")
        if let s = session { r.setValue("Bearer \(s.access)", forHTTPHeaderField: "Authorization") }
        let data: Data, resp: URLResponse
        do { (data, resp) = try await URLSession.shared.upload(for: r, fromFile: file, delegate: UploadWatch(progress)) } catch let e as URLError where e.code != .cancelled {
            throw CloudError(message: "Die Verbindung ist abgebrochen. Bitte versuch es noch einmal.")
        }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            throw CloudError(message: o?["message"] as? String ?? "Serverfehler \(code)", code: code)
        }
    }

    /// Meldet, wie viel eines Uploads schon draußen ist
    private final class UploadWatch: NSObject, URLSessionTaskDelegate {
        let progress: @MainActor (Double) -> Void
        init(_ p: @escaping @MainActor (Double) -> Void) { progress = p }
        func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
            guard totalBytesExpectedToSend > 0 else { return }
            let p = Double(totalBytesSent) / Double(totalBytesExpectedToSend), tell = progress
            Task { @MainActor in tell(p) }
        }
    }

    private func json(_ obj: Any) -> Data { (try? JSONSerialization.data(withJSONObject: obj)) ?? Data() }

    // MARK: Konto

    private func takeSession(_ data: Data) throws {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let access = o["access_token"] as? String, let refresh = o["refresh_token"] as? String,
              let user = o["user"] as? [String: Any], let id = user["id"] as? String else {
            throw CloudError(message: "Unerwartete Antwort vom Server")
        }
        let exp = (o["expires_in"] as? Double) ?? 3600
        let d = UserDefaults.standard
        if let last = d.string(forKey: "cloud.lastUser"), last != id, d.object(forKey: "cloud.uploadFrom.\(id)") == nil {
            // Anderes Konto als zuletzt: ältere Daten auf dem iPhone erst nach Rückfrage in dieses Konto
            d.set(Date(), forKey: "cloud.uploadFrom.\(id)")
            accountSwitch = true
        }
        d.set(id, forKey: "cloud.lastUser")
        session = Session(access: access, refresh: refresh, expires: Date().addingTimeInterval(exp - 60), userID: id, email: user["email"] as? String ?? "")
        Keychain.save(session)
        lastSync = UserDefaults.standard.object(forKey: "cloud.lastSync.\(id)") as? Date
    }

    /// Antwort auf die Kontowechsel-Frage: ja = auch ältere Daten von diesem iPhone in dieses Konto sichern
    func takeOldData(_ yes: Bool) {
        accountSwitch = false
        if yes, let uid = session?.userID { UserDefaults.standard.set(Date.distantPast, forKey: "cloud.uploadFrom.\(uid)") }
    }

    private static func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Neues Konto, dessen Link in der E-Mail noch nicht angetippt ist. `sent`: zuletzt verschickt
    struct Waiting: Equatable { var mail: String; var sent: Date }
    @Published var waiting: Waiting?

    /// Ohne diese Angabe führt der Link in der E-Mail auf eine Seite, die es nicht gibt
    private static let confirmed = "?redirect_to=https%3A%2F%2Fericwarnken1-star.github.io%2Fzeus-ios%2Fbestaetigt.html"

    func signUp(email: String, password: String) async {
        await run {
            let d = try await self.request("/auth/v1/signup" + Self.confirmed, method: "POST", body: self.json(["email": Self.trim(email), "password": password]), auth: false)
            if (try? self.takeSession(d)) != nil {
                self.status = "Konto erstellt und angemeldet."
                await self.loadProfile()
            } else {
                // Bekannte Adresse: der Server meldet keinen Fehler, schickt aber auch keine E-Mail
                let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
                if let ids = (o?["user"] as? [String: Any] ?? o)?["identities"] as? [Any], ids.isEmpty { throw CloudError(message: Self.known) }
                self.waiting = Waiting(mail: Self.trim(email), sent: Date())
            }
        }
    }

    /// Die E-Mail mit dem Bestätigungs-Link noch einmal schicken
    func resend() async {
        guard let mail = waiting?.mail else { return }
        await run {
            _ = try await self.request("/auth/v1/resend" + Self.confirmed, method: "POST", body: self.json(["type": "signup", "email": mail]), auth: false)
            self.waiting = Waiting(mail: mail, sent: Date())
            self.status = "Die E-Mail ist noch einmal unterwegs."
        }
    }

    func signIn(email: String, password: String) async {
        await run {
            let d: Data
            do {
                d = try await self.request("/auth/v1/token?grant_type=password", method: "POST", body: self.json(["email": Self.trim(email), "password": password]), auth: false)
            } catch let e as CloudError where e.message == Self.unconfirmed {
                if self.waiting == nil { self.waiting = Waiting(mail: Self.trim(email), sent: .distantPast) }
                throw e
            }
            try self.takeSession(d)
            self.waiting = nil
            self.status = "Angemeldet."
            await self.loadProfile()
        }
    }

    /// „Passwort vergessen“: Supabase schickt einen Link zum Zurücksetzen
    func resetPassword(email: String) async {
        await run {
            _ = try await self.request("/auth/v1/recover?redirect_to=https%3A%2F%2Fericwarnken1-star.github.io%2Fzeus-ios%2Fpasswort.html", method: "POST", body: self.json(["email": Self.trim(email)]), auth: false)
            self.status = "Wenn es ein Konto mit dieser E-Mail gibt, kommt gleich ein Link zum Zurücksetzen des Passworts."
        }
    }

    func signOut() {
        if let s = session {
            let h = ["Authorization": "Bearer \(s.access)"]
            Task {
                // Laufendes „Live mit Freunden“ beenden, bevor die Anmeldung weg ist
                _ = try? await self.send("/rest/v1/live_positions?user_id=eq.\(s.userID)", method: "DELETE", body: nil, auth: false, headers: h)
                _ = try? await self.send("/auth/v1/logout", method: "POST", body: nil, auth: false, headers: h)
            }
        }
        RunSession.shared.shareLive = false
        UserDefaults.standard.removeObject(forKey: "cloud.fluselo")
        accountSwitch = false
        session = nil; profile = nil; friends = []; lastSync = nil
        Keychain.save(nil)
        Pro.shared.clear()
        Moderation.shared.reset()
        status = "Abgemeldet."
    }

    /// Läuft gerade eine Erneuerung? Zwei gleichzeitig würden sich gegenseitig ungültig machen.
    private var refreshing: Task<Void, Error>?

    /// Anmeldung erneuern, wenn sie abläuft. Mit `rejected` (Zugang, den der Server gerade mit 401 abgelehnt hat)
    /// sofort, außer ein anderer Aufruf hat das inzwischen schon getan.
    private func refreshIfNeeded(rejected: String? = nil) async throws {
        if let t = refreshing { try await t.value }
        guard let s = session else { return }
        guard rejected == nil ? s.expires < Date() : s.access == rejected else { return }
        if let t = refreshing { return try await t.value }
        let t = Task { @MainActor in
            defer { self.refreshing = nil }
            try await self.renew(s)
        }
        refreshing = t
        try await t.value
    }

    private func renew(_ s: Session) async throws {
        do {
            let d = try await send("/auth/v1/token?grant_type=refresh_token", method: "POST", body: json(["refresh_token": s.refresh]), auth: false, headers: [:])
            // Inzwischen abgemeldet: nicht wieder anmelden
            guard session?.refresh == s.refresh else { return }
            try takeSession(d)
        } catch let e as CloudError where (400...403).contains(e.code) {
            // Der Server lehnt die Anmeldung ab (abgelaufen oder widerrufen): abmelden statt still zu scheitern
            if session?.refresh == s.refresh { expired() }
            throw e
        }
    }

    private func expired() {
        signOut()
        status = "Deine Anmeldung ist abgelaufen. Bitte melde dich neu an."
    }

    private func run(_ work: @escaping () async throws -> Void) async {
        busy = true; status = ""
        defer { busy = false }
        do { try await work() } catch { status = error.localizedDescription }
    }

    func loadProfile() async {
        guard let s = session else { return }
        if let d = try? await request("/rest/v1/profiles?id=eq.\(s.userID)&select=id,username,display_name"),
           let p = try? JSONDecoder().decode([Profile].self, from: d).first { profile = p }
    }

    func saveProfile(username: String, displayName: String) async {
        guard let s = session else { return }
        let u = Self.trim(username).lowercased(), name = Self.trim(displayName)
        guard u.range(of: "^[a-z0-9_]{3,20}$", options: .regularExpression) != nil else {
            status = "Benutzername: 3–20 Zeichen, nur a–z, 0–9 und _."; return
        }
        await run {
            _ = try await self.request("/rest/v1/profiles?id=eq.\(s.userID)", method: "PATCH",
                                       body: self.json(["username": u, "display_name": name.isEmpty ? u : String(name.prefix(40))]))
            await self.loadProfile()
            self.status = "Profil gespeichert."
        }
    }

    // MARK: Sync

    nonisolated private func ts(_ d: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: d)
    }

    private func upsert(_ table: String, conflict: String, rows: [[String: Any]]) async throws {
        var i = 0
        while i < rows.count {
            let chunk = Array(rows[i..<min(i + 500, rows.count)])
            _ = try await request("/rest/v1/\(table)?on_conflict=\(conflict)", method: "POST", body: json(chunk),
                                  headers: ["Prefer": "resolution=merge-duplicates,return=minimal"])
            i += 500
        }
    }

    /// Lädt alles hoch, was seit dem letzten Sync dazugekommen ist (1 Tag Überlappung, Server verhindert Dubletten)
    func sync(history h: HistoryData, live: LiveLog, full: Bool = false) async {
        guard loggedIn else { return }
        guard uploadPaid else { status = "Die Cloud-Sicherung gehört zu DigiFit Pro."; return }
        guard Consent.shared.allowsUpload() else { status = "Ohne deine Einwilligung wird nichts hochgeladen (Mehr › Datenschutz)."; return }
        // 8 Tage Überlappung: die Uhr liefert beim Abgleich Werte der letzten Woche nach. Der Server verhindert Dubletten.
        // Nach einem Kontowechsel: Daten von vor der Anmeldung nur, wenn die Person zugestimmt hat.
        let floor = session.flatMap { UserDefaults.standard.object(forKey: "cloud.uploadFrom.\($0.userID)") as? Date } ?? .distantPast
        let since = max(floor, full ? .distantPast : (lastSync ?? .distantPast).addingTimeInterval(-8 * 86_400))
        await run {
            var samples: [[String: Any]] = []
            func add(_ kind: String, _ list: [Sample]) { for p in list where p.t > since { samples.append(["kind": kind, "t": self.ts(p.t), "value": p.v, "value2": NSNull()]) } }
            add("hr", h.hr); add("spo2", h.spo2); add("stress", h.stress); add("resting_hr", live.restingHR); add("resp", live.resp)
            for b in live.bp where b.t > since { samples.append(["kind": "bp", "t": self.ts(b.t), "value": Double(b.sys), "value2": Double(b.dia)]) }
            // Dubletten innerhalb eines Uploads entfernen (gleiche Art + Zeit)
            var seen = Set<String>()
            samples = samples.filter { seen.insert("\($0["kind"]!)\($0["t"]!)").inserted }
            let steps: [[String: Any]] = h.steps.filter { $0.t > since }.map { ["t": self.ts($0.t), "seconds": $0.seconds, "steps": $0.steps, "meters": $0.meters, "kcal": $0.kcal] }
            let sleep: [[String: Any]] = h.sleep.filter { $0.end > since }.map { ["start_at": self.ts($0.start), "end_at": self.ts($0.end), "stage": $0.stage.rawValue] }
            // Trainings, deren Hochladen beim Beenden nicht geklappt hat (z. B. ohne Netz)
            // Nachgetragene liegen oft weiter zurück und sind nur wenige: immer mitschicken
            let trainings = WorkoutLog.all().filter { $0.end > since || ($0.manual == true && $0.end > floor) }.map {
                self.row(kind: $0.kind, start: $0.start, end: $0.end, seconds: $0.seconds, kcal: $0.kcal, avgHR: $0.avgHR.map { Int($0) }, maxHR: $0.maxHR.map { Int($0) }, meters: $0.meters)
            }
            try await self.upsert("health_samples", conflict: "user_id,kind,t", rows: samples)
            try await self.upsert("step_blocks", conflict: "user_id,t", rows: steps)
            try await self.upsert("sleep_segments", conflict: "user_id,start_at", rows: sleep)
            try await self.upsert("workouts", conflict: "user_id,client_id", rows: trainings)
            self.lastSync = Date()
            if let uid = self.session?.userID { UserDefaults.standard.set(self.lastSync, forKey: "cloud.lastSync.\(uid)") }
            self.status = "Gesichert: \(samples.count) Messwerte, \(steps.count) Schritt-Blöcke, \(sleep.count) Schlafabschnitte, \(trainings.count) Trainings."
        }
    }

    /// Training hochladen (für Ranglisten nach Trainingsminuten und Kalorien)
    func uploadWorkout(kind: String, start: Date, end: Date, kcal: Double, avgHR: Int?, maxHR: Int?, meters: Double?, seconds: Double? = nil) {
        guard loggedIn, uploadPaid, Consent.shared.allowsUpload() else { return }
        let r = row(kind: kind, start: start, end: end, seconds: seconds ?? end.timeIntervalSince(start), kcal: kcal, avgHR: avgHR, maxHR: maxHR, meters: meters)
        Task { try? await upsert("workouts", conflict: "user_id,client_id", rows: [r]) }
    }

    /// Von Hand eingetragenes Training auch auf dem Server und im Feed löschen
    func deleteWorkout(kind: String, start: Date) {
        guard let me = session?.userID else { return }
        let id = "\(kind)-\(Int(start.timeIntervalSince1970))"
        Task { for t in ["workouts", "feed_posts"] { _ = try? await raw("/rest/v1/\(t)?user_id=eq.\(me)&client_id=eq.\(id)", method: "DELETE") } }
    }

    /// `seconds`: Trainingszeit ohne Pausen
    private func row(kind: String, start: Date, end: Date, seconds: Double, kcal: Double, avgHR: Int?, maxHR: Int?, meters: Double?) -> [String: Any] {
        var row: [String: Any] = ["client_id": "\(kind)-\(Int(start.timeIntervalSince1970))", "kind": kind,
                                  "started_at": ts(start), "ended_at": ts(end), "duration_s": Int(seconds), "kcal": kcal]
        // Alle Felder immer mitsenden (leer = null), sonst lehnt der Server gemischte Uploads ab
        row["avg_hr"] = avgHR.map { $0 as Any } ?? NSNull()
        row["max_hr"] = maxHR.map { $0 as Any } ?? NSNull()
        row["distance_m"] = meters.map { $0 as Any } ?? NSNull()
        return row
    }

    // MARK: Freunde

    func loadFriends() async {
        guard let s = session,
              let d = try? await request("/rest/v1/friendships?select=requester,addressee,status"),
              let rows = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] else { return }
        let others = rows.compactMap { r -> (String, Bool, Bool)? in
            guard let a = r["requester"] as? String, let b = r["addressee"] as? String else { return nil }
            let other = a == s.userID ? b : a
            return (other, (r["status"] as? String) == "pending", b == s.userID)
        }
        var names: [String: String] = [:]
        if !others.isEmpty {
            let ids = others.map(\.0).joined(separator: ",")
            if let pd = try? await request("/rest/v1/profiles?id=in.(\(ids))&select=id,username,display_name"),
               let ps = try? JSONDecoder().decode([Profile].self, from: pd) {
                for p in ps { names[p.id] = p.display_name ?? p.username ?? "?" }
            }
        }
        friends = others.map { Friend(id: $0.0, name: names[$0.0] ?? "?", pending: $0.1, incoming: $0.2) }
            .sorted { ($0.pending ? 0 : 1, $0.name.abcKey) < ($1.pending ? 0 : 1, $1.name.abcKey) }
    }

    func addFriend(username text: String) async {
        let username = AccountRules.friendName(text)
        await run {
            let d = try await self.request("/rest/v1/rpc/find_user", method: "POST", body: self.json(["name": username]))
            guard let p = try JSONDecoder().decode([Profile].self, from: d).first else { throw CloudError(message: "Niemand mit dem Benutzernamen „\(username)“ gefunden.") }
            guard p.id != self.session?.userID else { throw CloudError(message: "Das bist du selbst.") }
            _ = try await self.request("/rest/v1/friendships", method: "POST", body: self.json(["requester": self.session!.userID, "addressee": p.id]),
                                       headers: ["Prefer": "return=minimal"])
            self.status = "Anfrage an \(p.display_name ?? p.username ?? "") geschickt."
            await self.loadFriends()
        }
    }

    func accept(_ f: Friend) async {
        await run {
            _ = try await self.request("/rest/v1/friendships?requester=eq.\(f.id)&addressee=eq.\(self.session!.userID)", method: "PATCH",
                                       body: self.json(["status": "accepted", "accepted_at": self.ts(Date())]))
            await self.loadFriends()
        }
    }

    func remove(_ f: Friend) async {
        guard let me = session?.userID else { return }
        await run {
            _ = try await self.request("/rest/v1/friendships?or=(and(requester.eq.\(me),addressee.eq.\(f.id)),and(requester.eq.\(f.id),addressee.eq.\(me)))", method: "DELETE")
            await self.loadFriends()
        }
    }

    func leaderboard(metric: String, from: Date, to: Date) async -> [Rank] {
        guard loggedIn,
              let d = try? await request("/rest/v1/rpc/friends_leaderboard", method: "POST",
                                         body: json(["metric": metric, "from_ts": ts(from), "to_ts": ts(to)])) else { return [] }
        return (try? JSONDecoder().decode([Rank].self, from: d)) ?? []
    }

    // MARK: KI-Coach

    func identifyEquipment(jpeg: Data) async throws -> (id: String, name: String, tip: String) {
        let body = json(["mode": "equipment", "image": jpeg.base64EncodedString(),
                         "ids": Catalog.equipment.map(\.id), "names": Catalog.equipment.map(\.name)])
        let d = try await request("/functions/v1/coach", method: "POST", body: body)
        let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
        guard let id = o?["id"] as? String else { throw CloudError(message: (o?["error"] as? String) ?? "Keine Antwort") }
        return (id, o?["name"] as? String ?? "", o?["tip"] as? String ?? "")
    }

    func coach(messages: [(role: String, text: String)], context: String) async throws -> String {
        guard loggedIn else { throw CloudError(message: "Für den Coach bitte zuerst unter Mehr › Konto anmelden.") }
        let body = json(["messages": messages.map { ["role": $0.role, "content": $0.text] }, "context": context])
        let d = try await request("/functions/v1/coach", method: "POST", body: body)
        let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
        if let r = o?["reply"] as? String { return r }
        throw CloudError(message: (o?["error"] as? String) ?? "Keine Antwort")
    }
}

/// Anmeldedaten sicher im Schlüsselbund
enum Keychain {
    private static let account = "digifit.session"
    static func save(_ s: Cloud.Session?) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
        guard let s, let data = try? JSONEncoder().encode(s) else { return }
        var add = q
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
    static func load() -> Cloud.Session? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return try? JSONDecoder().decode(Cloud.Session.self, from: d)
    }
}
