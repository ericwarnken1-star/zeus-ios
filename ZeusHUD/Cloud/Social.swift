import SwiftUI
import CoreLocation
import MapKit

// MARK: Modelle

struct Challenge: Codable, Identifiable, Hashable {
    var id: String
    var creator: String
    var title: String
    var metric: String
    var starts_at: String
    var ends_at: String

    var start: Date { Social.date(starts_at) ?? Date() }
    var end: Date { Social.date(ends_at) ?? Date() }
    var metricLabel: String { Social.metrics.first { $0.0 == metric }?.1 ?? metric }
    var running: Bool { Date() >= start && Date() < end }
}

struct ChallengeRank: Codable, Identifiable, Hashable {
    var user_id: String; var username: String?; var display_name: String?; var total: Double?; var rank: Int
    var id: String { user_id }
    var name: String { display_name ?? username ?? "?" }
}

struct FeedPost: Codable, Identifiable, Hashable {
    var id: String; var user_id: String; var name: String?; var sport: String; var title: String?
    var duration_s: Int?; var distance_m: Double?; var kcal: Double?; var avg_hr: Double?
    var created_at: String; var kudos: Int; var my_kudos: Bool; var comments: Int
}

struct FeedComment: Codable, Identifiable, Hashable {
    var id: String; var user_id: String; var body: String; var created_at: String
}

struct LiveFriend: Codable, Identifiable, Hashable {
    var user_id: String; var name: String?; var lat: Double; var lon: Double; var bpm: Int?
    var sport: String?; var meters: Double?; var started_at: String?; var updated_at: String
    var id: String { user_id }
}

enum Social {
    static let metrics = [("steps", "Schritte"), ("kcal", "Kalorien (Training)"), ("distance_m", "Distanz"), ("workout_minutes", "Trainingsminuten")]
    static func date(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
    static func iso(_ d: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: d)
    }
    static func value(_ v: Double, metric: String) -> String {
        switch metric {
        case "distance_m": return String(format: "%.1f km", locale: german, v / 1000)
        case "workout_minutes": return "\(Int(v)) min"
        case "kcal": return "\(Int(v).formatted()) kcal"
        default: return Int(v).formatted(.number.locale(german))
        }
    }
    static func ago(_ s: String) -> String {
        guard let d = date(s) else { return "" }
        let m = Int(Date().timeIntervalSince(d) / 60)
        if m < 1 { return "gerade eben" }
        if m < 60 { return "vor \(m) min" }
        if m < 1440 { return "vor \(m / 60) h" }
        return d.formatted(.dateTime.day().month().hour().minute())
    }

    /// Feed-Teilen ist freiwillig und standardmäßig aus
    static var shareToFeed: Bool {
        get { UserDefaults.standard.bool(forKey: "feed.share") }
        set { UserDefaults.standard.set(newValue, forKey: "feed.share") }
    }
}

/// Text für eine leere Liste. Kam die Abfrage nicht durch, steht da das statt „Noch nichts da“.
struct EmptyNote: View {
    let text: String
    @ObservedObject private var cloud = Cloud.shared
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(cloud.unreachable ? "Der Server ist gerade nicht erreichbar. Prüf deine Internetverbindung und öffne die Seite noch einmal." : text)
            .font(HUDFont.body(15)).foregroundColor(cloud.unreachable ? Palette.amber : Palette.dim)
    }
}

// MARK: Server

extension Cloud {
    func decode<T: Decodable>(_ t: T.Type, _ path: String, method: String = "GET", body: Any? = nil) async -> T? {
        guard loggedIn, let d = try? await raw(path, method: method, body: body) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }

    // Challenges
    func challenges() async -> [Challenge] {
        await decode([Challenge].self, "/rest/v1/challenges?select=id,creator,title,metric,starts_at,ends_at&order=ends_at.desc&limit=50") ?? []
    }
    func standings(_ c: Challenge) async -> [ChallengeRank] {
        await decode([ChallengeRank].self, "/rest/v1/rpc/challenge_standings", method: "POST", body: ["c": c.id]) ?? []
    }
    func createChallenge(title: String, metric: String, days: Int, friends: [String]) async -> Bool {
        guard loggedIn else { return false }
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .day, value: days, to: start)!
        do {
            let d = try await raw("/rest/v1/challenges", method: "POST",
                                  body: ["title": String(title.prefix(60)), "metric": metric, "starts_at": Social.iso(start), "ends_at": Social.iso(end)],
                                  prefer: "return=representation")
            guard let c = try JSONDecoder().decode([Challenge].self, from: d).first else { return false }
            if !friends.isEmpty {
                _ = try await raw("/rest/v1/challenge_members", method: "POST",
                                  body: friends.map { ["challenge_id": c.id, "user_id": $0] }, prefer: "return=minimal")
            }
            status = "Challenge „\(c.title)“ gestartet."
            return true
        } catch {
            status = "Challenge: \(error.localizedDescription)"
            return false
        }
    }
    func leaveChallenge(_ c: Challenge) async {
        guard let me = session?.userID else { return }
        if c.creator == me { _ = try? await raw("/rest/v1/challenges?id=eq.\(c.id)", method: "DELETE") }
        else { _ = try? await raw("/rest/v1/challenge_members?challenge_id=eq.\(c.id)&user_id=eq.\(me)", method: "DELETE") }
    }

    // Feed
    func feed() async -> [FeedPost] { await decode([FeedPost].self, "/rest/v1/rpc/feed", method: "POST", body: ["lim": 50]) ?? [] }
    func postToFeed(sport: String, title: String, start: Date, seconds: Int, meters: Double?, kcal: Double, avgHR: Double?) {
        guard loggedIn, Social.shareToFeed, Pro.shared.isPro, Consent.shared.allowsUpload() else { return }
        var row: [String: Any] = ["client_id": "\(sport)-\(Int(start.timeIntervalSince1970))", "sport": sport, "title": String(title.prefix(80)),
                                  "duration_s": seconds, "kcal": kcal]
        if let meters, meters > 0 { row["distance_m"] = meters }
        if let avgHR { row["avg_hr"] = avgHR }
        Task { _ = try? await raw("/rest/v1/feed_posts?on_conflict=user_id,client_id", method: "POST", body: [row], prefer: "resolution=ignore-duplicates,return=minimal") }
    }
    func toggleKudos(_ p: FeedPost) async {
        guard let me = session?.userID else { return }
        if p.my_kudos { _ = try? await raw("/rest/v1/feed_kudos?post_id=eq.\(p.id)&user_id=eq.\(me)", method: "DELETE") }
        else { _ = try? await raw("/rest/v1/feed_kudos", method: "POST", body: ["post_id": p.id], prefer: "return=minimal") }
    }
    /// nil: Der Server war nicht zu erreichen
    func comments(_ p: FeedPost) async -> [FeedComment]? {
        await decode([FeedComment].self, "/rest/v1/feed_comments?post_id=eq.\(p.id)&select=id,user_id,body,created_at&order=created_at.asc")
    }
    /// false: nicht angekommen
    func comment(_ p: FeedPost, _ text: String) async -> Bool {
        (try? await raw("/rest/v1/feed_comments", method: "POST", body: ["post_id": p.id, "body": String(text.prefix(500))], prefer: "return=minimal")) != nil
    }
    func deletePost(_ p: FeedPost) async { _ = try? await raw("/rest/v1/feed_posts?id=eq.\(p.id)", method: "DELETE") }

    // Live-Standort (nur nach Zustimmung, endet automatisch mit dem Training)
    func sendLive(_ l: CLLocation, bpm: Int?, sport: String, meters: Double, started: Date) {
        guard loggedIn, Pro.shared.isPro else { return }
        var row: [String: Any] = ["lat": l.coordinate.latitude, "lon": l.coordinate.longitude, "sport": sport, "meters": meters,
                                  "started_at": Social.iso(started), "updated_at": Social.iso(Date())]
        // Ohne frischen Puls leeren, sonst sehen Freunde den alten Wert weiter
        row["bpm"] = bpm.flatMap { Consent.shared.health ? $0 as Any : nil } ?? NSNull()
        Task { _ = try? await raw("/rest/v1/live_positions?on_conflict=user_id", method: "POST", body: [row], prefer: "resolution=merge-duplicates,return=minimal") }
    }
    func stopLive() {
        guard let me = session?.userID else { return }
        Task { _ = try? await raw("/rest/v1/live_positions?user_id=eq.\(me)", method: "DELETE") }
    }
    func liveFriends() async -> [LiveFriend] { await decode([LiveFriend].self, "/rest/v1/rpc/live_friends", method: "POST", body: [String: Any]()) ?? [] }

    func name(of id: String) -> String {
        if id == session?.userID { return "Du" }
        return friends.first { $0.id == id }?.name ?? "Freund"
    }
}

// MARK: Ansichten

/// Gemeinsamer Bereich: Feed, Challenges, Live
struct SocialView: View {
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mod = Moderation.shared
    @Environment(\.palette) var pal
    @State private var tab = 0

    var body: some View {
        ZStack {
            HUDBackground()
            VStack(spacing: 10) {
                PhotoSpace(.freunde, compact: true)
                Segmented(options: [(0, "Feed"), (1, "Challenges"), (2, "Live")], selection: $tab).padding(.horizontal, 16).padding(.top, 8)
                Button { Rec.shared.tab = 2; Router.shared.open(.rekorde) } label: { Label("Rekord-Duelle", systemImage: "trophy.fill") }.buttonStyle(HUDButtonStyle()).padding(.horizontal, 16)
                if !cloud.loggedIn {
                    Panel {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Für Feed, Challenges und Live bitte anmelden.").font(HUDFont.body(16))
                            NavigationLink("Zum Konto") { AccountView() }.buttonStyle(HUDButtonStyle(filled: true))
                        }
                    }.padding(16)
                    Spacer()
                } else {
                    switch tab {
                    case 0: FeedView()
                    case 1: ChallengesView()
                    default: LiveFriendsView()
                    }
                }
            }
        }
        .navigationTitle("Freunde & Feed")
        .navigationBarTitleDisplayMode(.inline)
        .task { await cloud.loadFriends() }
    }
}

/// Weg zu „Freund hinzufügen“ und „Freund einladen“ aus leeren Listen
private struct AddFriendsLink: View {
    var body: some View {
        NavigationLink { AccountView() } label: { Label("Freunde hinzufügen", systemImage: "person.badge.plus") }.buttonStyle(HUDButtonStyle())
    }
}

struct FeedView: View {
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mod = Moderation.shared
    @Environment(\.palette) var pal
    @State private var posts: [FeedPost] = []
    @State private var share = Social.shareToFeed
    @State private var open: FeedPost?
    @State private var loading = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Panel {
                    Toggle(isOn: $share) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Meine Trainings im Feed zeigen").font(HUDFont.body(16))
                            Text("Nur deine Freunde sehen Sportart, Dauer, Distanz, Kalorien und deinen Durchschnittspuls. Keine Karte, kein Standort.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                        }
                    }.tint(pal.accent).onChange(of: share) { Social.shareToFeed = $0 }
                }
                if loading { ProgressView().tint(pal.accent).frame(maxWidth: .infinity) }
                if !loading && posts.isEmpty {
                    EmptyNote("Noch nichts im Feed. Sobald du oder deine Freunde ein Training teilen, steht es hier.")
                    AddFriendsLink()
                }
                ForEach(posts.filter { !Moderation.shared.isBlocked($0.user_id) }) { p in card(p) }
            }.padding(16)
        }
        .refreshable { await load() }
        .task { await load() }
        .sheet(item: $open) { CommentsView(post: $0).environment(\.palette, pal) }
    }

    private func load() async {
        let new = await cloud.feed()
        // Ohne Verbindung bleibt stehen, was schon da ist
        if !new.isEmpty || !cloud.unreachable { posts = new }
        loading = false
    }

    private func card(_ p: FeedPost) -> some View {
        let sp = Sports.by(p.sport)
        return Panel {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(sp.icon) \(p.user_id == cloud.session?.userID ? "Du" : (p.name ?? "Freund"))").font(HUDFont.body(16, bold: true)).foregroundColor(Palette.text)
                    Spacer()
                    Text(Social.ago(p.created_at)).font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                    ReportMenu(kind: "post", targetID: p.id, user: p.user_id)
                }
                Text(p.title ?? sp.name).font(HUDFont.body(15)).foregroundColor(pal.accent)
                HStack(spacing: 14) {
                    if let s = p.duration_s { stat(durationText(s), "Zeit") }
                    if let m = p.distance_m, m > 0 { stat(String(format: "%.2f km", locale: german, m / 1000), "Distanz") }
                    if let k = p.kcal { stat("\(Int(k))", "kcal") }
                    if let h = p.avg_hr { stat("\(Int(h))", "Ø Puls") }
                }
                HStack(spacing: 10) {
                    Button { Task { await cloud.toggleKudos(p); await load() } } label: {
                        Label(p.kudos > 0 ? "\(p.kudos)" : "Kudos", systemImage: p.my_kudos ? "hands.clap.fill" : "hands.clap")
                    }
                    .accessibilityLabel(p.my_kudos ? "Kudos zurücknehmen, \(p.kudos)" : "Kudos geben, \(p.kudos)")
                    .buttonStyle(HUDButtonStyle(active: p.my_kudos))
                    Button { open = p } label: { Label("\(p.comments)", systemImage: "bubble.left.fill") }.accessibilityLabel("Kommentare, \(p.comments)").buttonStyle(HUDButtonStyle())
                    if p.user_id == cloud.session?.userID {
                        AskButton(title: "Beitrag löschen?", text: "Deine Freunde sehen ihn dann nicht mehr. Dein Training bleibt gespeichert.", yes: "Löschen") {
                            Task { await cloud.deletePost(p); await load() }
                        } label: { Image(systemName: "trash").accessibilityLabel("Beitrag löschen") }.buttonStyle(HUDButtonStyle()).frame(width: 56)
                    }
                }
            }
        }
    }

    private func stat(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(v).font(HUDFont.display(14)).foregroundColor(Palette.text)
            Text(l).font(HUDFont.mono(9)).foregroundColor(Palette.dim)
        }
    }
}

struct CommentsView: View {
    let post: FeedPost
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mod = Moderation.shared
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var items: [FeedComment] = []
    @State private var text = ""
    @State private var note = ""
    @State private var sending = false

    var body: some View {
        ZStack {
            HUDBackground()
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Kommentare").font(HUDFont.title).foregroundColor(Palette.text)
                    Spacer()
                    Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if items.isEmpty && note.isEmpty { EmptyNote("Noch keine Kommentare.") }
                        ForEach(items.filter { !Moderation.shared.isBlocked($0.user_id) }) { c in
                            Panel {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text("\(cloud.name(of: c.user_id)) · \(Social.ago(c.created_at))").font(HUDFont.mono(10)).foregroundColor(pal.accent)
                                        Spacer()
                                        ReportMenu(kind: "comment", targetID: c.id, user: c.user_id)
                                    }
                                    Text(c.body).font(HUDFont.body(15))
                                }
                            }
                        }
                    }
                }
                if !note.isEmpty { Text(note).font(HUDFont.body(14)).foregroundColor(Palette.amber).fixedSize(horizontal: false, vertical: true) }
                HStack {
                    TextField("Kommentar schreiben …", text: $text).textFieldStyle(HUDFieldStyle())
                    Button("Senden") { Task { await send() } }
                        .buttonStyle(HUDButtonStyle(filled: true)).frame(width: 110).disabled(sending)
                }
            }.padding(16)
        }
        .task { await load() }
    }

    private func load() async {
        if let new = await cloud.comments(post) { items = new; note = "" }
        else { note = "Die Kommentare ließen sich nicht laden. Prüfe deine Internetverbindung." }
    }

    /// Der Text bleibt stehen, bis der Kommentar wirklich angekommen ist
    private func send() async {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !sending else { return }
        sending = true
        defer { sending = false }
        guard await cloud.comment(post, t) else {
            note = "Der Kommentar ist nicht angekommen. Dein Text steht noch da. Prüfe deine Internetverbindung oder kürze ihn etwas."
            return
        }
        text = ""
        await load()
    }
}

struct ChallengesView: View {
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mod = Moderation.shared
    @Environment(\.palette) var pal
    @State private var list: [Challenge] = []
    @State private var standings: [String: [ChallengeRank]] = [:]
    @State private var creating = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Button { creating = true } label: { Label("Neue Challenge", systemImage: "plus") }.buttonStyle(HUDButtonStyle(filled: true))
                if list.isEmpty {
                    EmptyNote("Fordere deine Freunde heraus: Wer schafft in 7 Tagen die meisten Schritte, Kilometer oder Trainingsminuten?")
                    AddFriendsLink()
                }
                ForEach(list) { c in card(c) }
            }.padding(16)
        }
        .refreshable { await load() }
        .task { await load() }
        .sheet(isPresented: $creating, onDismiss: { Task { await load() } }) { NewChallengeView().environment(\.palette, pal) }
    }

    private func load() async {
        let new = await cloud.challenges()
        // Ohne Verbindung bleibt stehen, was schon da ist
        guard !new.isEmpty || !cloud.unreachable else { return }
        list = new.filter { !mod.isBlocked($0.creator) }
        for c in list { standings[c.id] = await cloud.standings(c) }
    }

    private func card(_ c: Challenge) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    IconChip(symbol: "trophy.fill", color: Hue.of(Hue.level, pal), size: 30)
                    Text(c.title).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text)
                    Spacer()
                    Text(c.running ? "Läuft" : (Date() < c.start ? "Startet bald" : "Beendet")).font(HUDFont.mono(10))
                        .foregroundColor(c.running ? Palette.green : Palette.dim)
                }
                Text("\(c.metricLabel) · bis \(c.end.formatted(.dateTime.weekday(.abbreviated).day().month()))").font(HUDFont.mono(11)).foregroundColor(pal.accent)
                let rows = standings[c.id] ?? []
                let top = rows.first?.total ?? 0
                ForEach(rows.filter { !mod.isBlocked($0.user_id) }) { r in
                    HStack(spacing: 8) {
                        Text(r.rank == 1 ? "🥇" : r.rank == 2 ? "🥈" : r.rank == 3 ? "🥉" : "\(r.rank).").frame(width: 28, alignment: .leading)
                        Text(r.user_id == cloud.session?.userID ? "Du" : r.name).font(HUDFont.body(15)).lineLimit(1)
                        Spacer()
                        Text(Social.value(r.total ?? 0, metric: c.metric)).font(HUDFont.display(14)).foregroundColor(Palette.text)
                        ReportMenu(kind: "user", targetID: r.user_id, user: r.user_id)
                    }
                    GeometryReader { g in
                        Capsule().fill(pal.accent.opacity(0.7)).frame(width: max(4, g.size.width * CGFloat((r.total ?? 0) / max(top, 1))), height: 4)
                    }.frame(height: 4)
                }
                let mine = c.creator == cloud.session?.userID
                AskButton(title: mine ? "Challenge löschen?" : "Aus der Challenge austreten?", text: mine ? "Sie verschwindet für alle, die mitmachen." : "Du stehst dann nicht mehr in der Rangliste.",
                          yes: mine ? "Löschen" : "Austreten") {
                    Task { await cloud.leaveChallenge(c); await load() }
                } label: { Text(mine ? "Challenge löschen" : "Austreten") }.buttonStyle(HUDButtonStyle())
            }
        }
    }
}

struct NewChallengeView: View {
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mod = Moderation.shared
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var title = "Wochen-Duell"
    @State private var metric = "steps"
    @State private var days = 7
    @State private var picked = Set<String>()
    @State private var busy = false

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Neue Challenge").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Abbrechen") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                    }
                    TextField("Name", text: $title).textFieldStyle(HUDFieldStyle())
                    Label2(text: "Was zählt")
                    Picker("", selection: $metric) { ForEach(Social.metrics, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.menu).tint(pal.accent)
                    Stepper(value: $days, in: 1...60) { Text("Dauer: \(days) Tage").font(HUDFont.body(16)) }
                    Label2(text: "Freunde einladen")
                    let ok = cloud.friends.filter { !$0.pending }
                    if ok.isEmpty { Text("Füge zuerst unter Konto Freunde hinzu.").font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                    ForEach(ok) { f in
                        Button {
                            if picked.contains(f.id) { picked.remove(f.id) } else { picked.insert(f.id) }
                        } label: {
                            HStack {
                                Image(systemName: picked.contains(f.id) ? "checkmark.square.fill" : "square").foregroundColor(pal.accent)
                                Text(f.name).font(HUDFont.body(16)).foregroundColor(Palette.text)
                                Spacer()
                            }.padding(.vertical, 4).frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(SoftPress()).accessibilityAddTraits(picked.contains(f.id) ? .isSelected : [])
                    }
                    Button(busy ? "Einen Moment …" : "Challenge starten") {
                        busy = true
                        Task {
                            if await cloud.createChallenge(title: title, metric: metric, days: days, friends: Array(picked)) { dismiss() }
                            busy = false
                        }
                    }.buttonStyle(HUDButtonStyle(filled: true)).disabled(busy || title.isEmpty)
                    if !cloud.status.isEmpty { Text(cloud.status).font(HUDFont.body(13)).foregroundColor(Palette.dim) }
                }.padding(16)
            }
        }
        .task { await cloud.loadFriends() }
    }
}

struct LiveFriendsView: View {
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mod = Moderation.shared
    @Environment(\.palette) var pal
    @State private var live: [LiveFriend] = []
    @State private var region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 51.2, longitude: 10.4), span: MKCoordinateSpan(latitudeDelta: 8, longitudeDelta: 8))
    let timer = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Panel {
                    Text("Hier siehst du Freunde, die gerade trainieren und ihren Standort freigegeben haben. Deinen eigenen Standort teilst du nur, wenn du beim GPS-Training „Live teilen“ einschaltest. Er wird beim Beenden gelöscht.")
                        .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                Map(coordinateRegion: $region, annotationItems: live) { f in
                    MapAnnotation(coordinate: CLLocationCoordinate2D(latitude: f.lat, longitude: f.lon)) {
                        VStack(spacing: 2) {
                            Text(Sports.by(f.sport ?? "run").icon).font(HUDFont.ui(22))
                            Text(f.name ?? "Freund").font(HUDFont.mono(10)).padding(3).background(.ultraThinMaterial, in: Capsule())
                        }
                    }
                }
                .frame(height: 300).clipShape(RoundedRectangle(cornerRadius: 18))
                if live.isEmpty { EmptyNote("Gerade ist niemand live unterwegs.") }
                ForEach(live.filter { !mod.isBlocked($0.user_id) }) { f in
                    Panel {
                        HStack {
                            Text("\(Sports.by(f.sport ?? "run").icon) \(f.name ?? "Freund")").font(HUDFont.body(16, bold: true))
                            ReportMenu(kind: "user", targetID: f.user_id, user: f.user_id)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                if let m = f.meters { Text(String(format: "%.2f km", locale: german, m / 1000)).font(HUDFont.display(14)) }
                                Text((f.bpm.map { "♥ \($0) · " } ?? "") + Social.ago(f.updated_at)).font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                            }
                        }
                    }
                }
            }.padding(16)
        }
        .task { await load(fit: true) }
        .onReceive(timer) { _ in Task { await load(fit: false) } }
    }

    private func load(fit: Bool) async {
        let new = await cloud.liveFriends()
        // Ohne Verbindung bleibt stehen, was schon da ist (die Uhrzeit steht dabei)
        if !new.isEmpty || !cloud.unreachable { live = new.filter { !mod.isBlocked($0.user_id) } }
        if fit, let f = live.first {
            region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: f.lat, longitude: f.lon), span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08))
        }
    }
}
