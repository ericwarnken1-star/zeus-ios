import AuthenticationServices
import Combine
import SwiftUI

/// Schickt fertige Trainings von selbst zu Strava. Der Zugang zu Strava liegt nur auf dem Server (Funktion „strava“).
/// Solange der nicht freigeschaltet ist, zeigt die App nichts davon. Android: cloud/Strava.kt, Web: js/strava.js
@MainActor
final class Strava: ObservableObject {
    static let shared = Strava()

    /// Gilt für ein Konto. `ready`: Der Server hat Strava freigegeben.
    private struct Link: Codable { var uid: String?; var ready = false; var s = StravaState() }

    @Published private var link: Link
    @Published private(set) var busy = false
    private var running = false
    private var checked = Date.distantPast
    private var login: StravaLogin?
    private var account: AnyCancellable?

    private var me: String? { Cloud.shared.session?.userID }
    /// Ein anderes Konto erbt nichts
    private var cur: Link { link.uid == me ? link : Link(uid: me) }
    var state: StravaState { cur.s }
    /// Zu sehen erst, wenn der Server Strava freigegeben hat
    var visible: Bool { Cloud.shared.loggedIn && cur.ready }

    private init() {
        link = Storage.load("strava.json", as: Link.self) ?? Link()
        account = Cloud.shared.$session.map { $0?.userID }.removeDuplicates().dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            guard let self else { return }
            self.checked = .distantPast; self.link = self.cur; Self.clean(self.state.wait); self.open()
        }
    }

    private func save(_ change: (inout Link) -> Void) {
        var l = cur
        change(&l); link = l
        Storage.save(l, "strava.json")
    }

    private func call(_ body: [String: Any]) async throws -> [String: Any] {
        let d = try await Cloud.shared.raw("/functions/v1/strava", method: "POST", body: body)
        guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { throw Cloud.CloudError(message: "Unerwartete Antwort vom Server") }
        return o
    }

    // MARK: Schicken

    /// Beim Öffnen: höchstens einmal in der Stunde nachsehen, ob es Strava gibt und das Konto noch verbunden ist. Danach Liegengebliebenes schicken.
    func open() {
        guard let uid = me, !Screenshots.active else { return }
        Task {
            if Date().timeIntervalSince(checked) > 3600 {
                do {
                    let r = try await call(["action": "status"])
                    guard me == uid else { return }
                    checked = Date()
                    save { $0.ready = r["ready"] as? Bool == true; $0.s.on = r["connected"] as? Bool == true }
                } catch {
                    if (error as? Cloud.CloudError)?.code == 404, me == uid { checked = Date(); save { $0.ready = false } }
                    return
                }
            }
            await flush()
        }
    }

    /// Ein Training ist fertig. Die ganze Aufzeichnung liegt bis zum Hochladen daneben, weil die App selbst nur einen Teil der Punkte behält.
    func saved(kind: String, start: Date, seconds: Double, meters: Double?, kcal: Double, hr: [Sample], route: [TrackPoint] = []) {
        guard state.on, StravaRules.takes(manual: false, secs: seconds) else { return }
        let id = Self.ms(start), name = Sports.by(kind).name
        save { $0.s = StravaRules.add($0.s, id) }
        Task {
            await Task.detached(priority: .utility) {
                let b = Self.body(kind: kind, name: name, start: start, seconds: seconds, meters: meters, kcal: kcal, hr: hr, route: route)
                if let d = try? JSONSerialization.data(withJSONObject: b) { Self.keep(d, id) }
            }.value
            await flush()
        }
    }

    /// Ein älteres Training selbst schicken
    func push(_ w: LoggedWorkout) {
        save { $0.s = StravaRules.add($0.s, Self.ms(w.start)) }
        Task { await flush() }
    }

    /// Gelöscht, bevor es rausging
    func forget(_ w: LoggedWorkout) {
        let id = Self.ms(w.start)
        guard state.wait.contains(id) else { return }
        Self.drop(id)
        save { $0.s = StravaRules.forget($0.s, id) }
    }

    func flush() async {
        guard !running, state.on, !state.wait.isEmpty else { return }
        running = true
        defer { running = false }
        let uid = me
        var tried: Set<Int64> = []
        save { $0.s = StravaRules.tidy($0.s, now: Self.ms(Date())) }
        Self.clean(state.wait)
        // Kommt währenddessen eins dazu, geht es gleich mit
        while let id = state.wait.first(where: { !tried.contains($0) }) {
            tried.insert(id)
            guard let w = WorkoutLog.all().first(where: { Self.ms($0.start) == id }) else {
                Self.drop(id); save { $0.s = StravaRules.forget($0.s, id) }
                continue
            }
            let next: (StravaState) -> StravaState
            do {
                let r = try await call(await upload(w, id))
                if r["state"] as? String == "bad" {
                    let why = r["error"] as? String ?? "Strava hat dieses Training nicht angenommen."
                    next = { StravaRules.rejected($0, id, why) }
                } else {
                    let nr = (r["activity"] as? NSNumber)?.int64Value
                    next = { StravaRules.arrived($0, id, nr) }
                }
            } catch {
                guard me == uid, let e = error as? Cloud.CloudError else { return }
                if e.code == 409 { save { $0.s.on = false }; Router.shared.flash(e.message); return }
                // 422: Mit diesem Training stimmt etwas nicht. Alles andere (kein Netz, Strava überlastet) geht beim nächsten Mal.
                guard e.code == 422 else { return }
                next = { StravaRules.rejected($0, id, e.message) }
            }
            guard me == uid else { return }
            Self.drop(id)
            save { $0.s = next($0.s) }
        }
    }

    private func upload(_ w: LoggedWorkout, _ id: Int64) async -> [String: Any] {
        if let d = try? Data(contentsOf: Self.file(id)), let b = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] { return b }
        let x = await WorkoutTraces.load(w, watch: WatchManager.current?.history.hr ?? [])
        return Self.body(kind: w.kind, name: Sports.by(w.kind).name, start: w.start, seconds: w.seconds, meters: w.meters, kcal: w.kcal, hr: x.hr, route: x.route)
    }

    nonisolated private static func body(kind: String, name: String, start: Date, seconds: Double, meters: Double?, kcal: Double, hr: [Sample], route: [TrackPoint]) -> [String: Any] {
        let beats = hr.filter { $0.v > 0 }.map { RunFile.Beat(t: ms($0.t), v: $0.v) }, t = ms(start)
        var b: [String: Any] = ["action": "upload", "sport": kind, "name": name, "start": t, "offset": TimeZone.current.secondsFromGMT(for: start) / 60, "secs": Int(seconds), "meters": meters ?? 0]
        if let k = RunFile.kind(points: route.count, beats: beats.count) {
            b["kind"] = k
            b["file"] = k == "gpx" ? RunFile.gpx(name: name, sport: kind, route: route, hr: beats) : RunFile.tcx(sport: kind, start: t, secs: seconds, meters: meters ?? 0, kcal: kcal, hr: beats)
        }
        return b
    }

    nonisolated static func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded()) }

    // Eigener Ordner: Umzug und Sicherung nehmen ihn nicht mit
    nonisolated private static var folder: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("strava") }
    nonisolated private static func file(_ id: Int64) -> URL { folder.appendingPathComponent("\(id).json") }
    nonisolated private static func keep(_ d: Data, _ id: Int64) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? d.write(to: file(id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    nonisolated private static func drop(_ id: Int64) { try? FileManager.default.removeItem(at: file(id)) }

    /// Nur was noch wartet, bleibt liegen
    nonisolated private static func clean(_ wait: [Int64]) {
        let on = Set(wait.map { "\($0).json" })
        for f in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where !on.contains(f) { try? FileManager.default.removeItem(at: folder.appendingPathComponent(f)) }
    }

    // MARK: Verbinden

    private func work(_ block: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do { try await block() } catch { Router.shared.flash(error.localizedDescription) }
        }
    }

    func connect() {
        work { [self] in
            guard let t = try await call(["action": "start", "from": "ios"])["url"] as? String, t.hasPrefix("https://www.strava.com/"), let url = URL(string: t) else {
                throw Cloud.CloudError(message: "Unerwartete Antwort vom Server")
            }
            let l = StravaLogin()
            login = l
            defer { login = nil }
            guard let back = await l.run(url) else { return }   // Fenster geschlossen
            var q: [String: String] = [:]
            for i in URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems ?? [] { q[i.name] = i.value }
            // Der Server schreibt Leerzeichen als „+“
            guard q["error"] == nil, let code = q["code"] else { throw Cloud.CloudError(message: "Strava wurde nicht verbunden.") }
            _ = try await call(["action": "finish", "code": code, "scope": (q["scope"] ?? "").replacingOccurrences(of: "+", with: " "), "state": q["state"] ?? ""])
            save { $0.ready = true; $0.s.on = true }
            Router.shared.flash("Strava ist verbunden.")
        }
    }

    func disconnect() {
        work { [self] in
            _ = try await call(["action": "disconnect"])
            state.wait.forEach(Self.drop)
            save { $0.s.on = false; $0.s.wait = [] }
            Router.shared.flash("Strava ist getrennt.")
        }
    }

    /// Vor dem Löschen des Kontos: auch bei Strava abmelden, sonst stünde DigiFit dort weiter in der Liste
    func leave() async { if state.on { _ = try? await call(["action": "disconnect"]) } }
}

/// Anmeldung bei Strava im Fenster von iOS. Zurück geht es über digifit://strava.
@MainActor
private final class StravaLogin: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func run(_ url: URL) async -> URL? {
        await withCheckedContinuation { (c: CheckedContinuation<URL?, Never>) in
            var open = true
            func end(_ back: URL?) { if open { open = false; c.resume(returning: back) } }
            let s = ASWebAuthenticationSession(url: url, callbackURLScheme: "digifit") { back, _ in DispatchQueue.main.async { end(back) } }
            s.presentationContextProvider = self
            session = s
            if !s.start() { end(nil) }
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first { $0.isKeyWindow } }.first ?? ASPresentationAnchor()
    }
}

// MARK: - Seite

/// Seite „Strava“, zu öffnen unter Einstellungen › Sichern und Umziehen
struct StravaView: View {
    @ObservedObject private var strava = Strava.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var pal
    private static let texts = [
        "Jedes Training, das du mit DigiFit aufzeichnest, geht danach von selbst zu Strava: Sportart, Zeit, Strecke mit Start und Ziel, Höhe und Puls.",
        "Das gilt für alle Geräte, auf denen du mit diesem Konto angemeldet bist. Die Daten laufen über unseren Server, wir speichern sie dort dafür nicht. Strava sitzt in den USA.",
        "Wer deine Trainings bei Strava sieht, legst du in Strava fest. Schau dort am besten vorher unter „Privatsphäre“ nach.",
    ]

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Strava").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    if !strava.visible { MealNote(text: "Strava steht in DigiFit gerade nicht zur Verfügung.", size: 15) } else if strava.state.on { connected } else { offer }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .flashBar()
    }

    @ViewBuilder private var offer: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Self.texts, id: \.self) { Text($0).font(HUDFont.body(16)).foregroundColor(Palette.text).frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
        Button("Zustimmen und mit Strava verbinden") { strava.connect() }.buttonStyle(HUDButtonStyle(filled: true)).disabled(strava.busy)
        MealNote(text: "Du kannst die Verbindung hier jederzeit wieder trennen.", size: 14)
    }

    @ViewBuilder private var connected: some View {
        let s = strava.state
        Panel {
            HStack(spacing: 12) {
                IconChip(symbol: "figure.run", color: Hue.of(Hue.training, pal), size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Strava").font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text)
                    Text(StravaRules.label(s)).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                Spacer(minLength: 0)
            }
        }
        MealNote(text: "Neue Trainings gehen von selbst zu Strava. Nachgetragene und importierte bleiben hier.", size: 15)
        if !s.wait.isEmpty { Button("Jetzt schicken") { Task { await strava.flush() } }.buttonStyle(HUDButtonStyle(filled: true)).disabled(strava.busy) }
        if !s.bad.isEmpty { MealNote(text: "\(s.bad.count == 1 ? "1 Training hat" : "\(s.bad.count) Trainings hat") Strava nicht angenommen. Der Grund steht im Training.", size: 14) }
        AskButton(title: "Strava trennen?", text: "Neue Trainings gehen dann nicht mehr zu Strava. Was schon dort ist, bleibt.", yes: "Trennen") { strava.disconnect() } label: { Text("Strava trennen") }
            .buttonStyle(HUDButtonStyle()).disabled(strava.busy)
        MealNote(text: "Löschst du ein Training in DigiFit, bleibt es bei Strava. Dort löschst du es selbst.", size: 14)
    }
}

/// Auf der Seite eines Trainings
struct StravaOfWorkout: View {
    let workout: LoggedWorkout
    @ObservedObject private var strava = Strava.shared
    @Environment(\.palette) private var pal

    var body: some View {
        if strava.visible {
            let s = strava.state, id = Strava.ms(workout.start), text = StravaRules.line(s, id)
            if StravaRules.canSend(s, id, manual: workout.manual == true, secs: workout.seconds, now: Strava.ms(Date())) {
                VStack(alignment: .leading, spacing: 8) {
                    if let text { MealNote(text: text, size: 15) }
                    Button(text == nil ? "An Strava schicken" : "Noch einmal an Strava schicken") { strava.push(workout) }.buttonStyle(HUDButtonStyle())
                }
            } else if let text {
                Panel {
                    HStack(spacing: 12) {
                        IconChip(symbol: "figure.run", color: Hue.of(Hue.training, pal), size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(text).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text)
                            if let l = StravaRules.link(s.sent["\(id)"]), let u = URL(string: l) { SwiftUI.Link("Auf Strava ansehen", destination: u).font(HUDFont.body(15, bold: true)).foregroundColor(pal.accent) }
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }
}
