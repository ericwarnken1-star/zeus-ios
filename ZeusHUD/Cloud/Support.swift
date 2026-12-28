import Combine
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

/// Ein Bild oder Video, das mitgehen soll. Es liegt als Kopie im Zwischenspeicher der App. `path` steht nach dem Hochladen fest.
final class SupportAttachment: Identifiable {
    let id = UUID().uuidString.lowercased()
    let name: String, url: URL, type: String, ext: String
    var path: String?
    var video: Bool { type.hasPrefix("video/") }
    init(name: String, url: URL, type: String, ext: String) { self.name = name; self.url = url; self.type = type; self.ext = ext }
}

/// Video aus der Fotoauswahl: iOS gibt es nur kurz frei, deshalb gleich kopieren
struct SupportMovie: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { SentTransferredFile($0.url) } importing: { r in
            let to = Support.folder.appendingPathComponent(UUID().uuidString + "." + r.file.pathExtension.lowercased())
            try FileManager.default.copyItem(at: r.file, to: to)
            return SupportMovie(url: to)
        }
    }
}

struct SupportChatLine: Identifiable { let id = UUID(); let mine: Bool; let text: String; var files: [SupportAttachment] = [] }
/// Vorschlag, daraus ein Ticket zu machen. `error`: Die KI-Hilfe war nicht erreichbar.
struct SupportOffer { var category = "frage", subject = "", summary = "", error = "" }

/// Das Ticket, das gerade geschrieben wird. Die Kennung bleibt bei einem zweiten Versuch gleich, so entsteht es nie doppelt.
@MainActor
final class SupportDraft: ObservableObject, Identifiable {
    let id = UUID().uuidString.lowercased()
    @Published var kind: String
    @Published var subject: String
    @Published var body: String
    @Published var chat = false
    @Published var consent = false
    @Published var files: [SupportAttachment]
    let hasChat: Bool
    init(kind: String, subject: String, body: String, files: [SupportAttachment], hasChat: Bool) {
        self.kind = kind; self.subject = subject; self.body = body; self.files = files; self.hasChat = hasChat
    }
}

/// Support: erst die KI-Hilfe, was sie nicht löst, geht als Ticket mit Bildern und Videos ans Team (Android: cloud/Support.kt, Web: js/ui-support.js).
/// Das Gespräch mit der KI bleibt im Arbeitsspeicher. Auf den Server kommt es nur, wenn man es einem Ticket beilegt.
@MainActor
final class Support: ObservableObject {
    static let shared = Support()

    /// Zustimmung zur KI-Hilfe, getrennt von der für den Coach
    var ai: Bool { Consent.shared.supportAI }
    @Published private(set) var tickets: [SupportTicket]?
    @Published private(set) var error = ""
    @Published private(set) var unread = 0
    @Published private(set) var chat: [SupportChatLine] = []
    @Published private(set) var busy = false
    @Published private(set) var offer: SupportOffer?
    @Published var files: [SupportAttachment] = []
    private var talk = 0
    private var account: AnyCancellable?, consent: AnyCancellable?

    private var me: String? { Cloud.shared.session?.userID }
    nonisolated static var folder: URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("support", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    private init() {
        try? FileManager.default.removeItem(at: Self.folder)   // Kopien vom letzten Mal
        consent = Consent.shared.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        // Ein anderes Konto sieht nichts vom vorigen
        account = Cloud.shared.$session.map { $0?.userID }.removeDuplicates().dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            guard let self else { return }
            self.tickets = nil; self.unread = 0; self.error = ""; self.clearChat()
        }
    }

    func allowAI(_ on: Bool) { Consent.shared.supportAI = on; if !on { clearChat() } }
    func clearChat() { talk += 1; chat = []; files = []; offer = nil; busy = false }

    private var info: [String: Any] {
        let i = Bundle.main.infoDictionary
        var u = utsname(); uname(&u)
        let model = withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return ["platform": "ios", "version": "\(i?["CFBundleShortVersionString"] as? String ?? "") (\(i?["CFBundleVersion"] as? String ?? ""))", "device": "\(model), iOS \(UIDevice.current.systemVersion)"]
    }

    private func call(_ body: [String: Any]) async throws -> [String: Any] {
        let d = try await Cloud.shared.raw("/functions/v1/support", method: "POST", body: body)
        guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { throw Cloud.CloudError(message: "Unerwartete Antwort vom Server") }
        return o
    }
    private func ticket(_ body: [String: Any]) async throws -> SupportTicket {
        guard let t = SupportTicket(try await call(body)) else { throw Cloud.CloudError(message: "Unerwartete Antwort vom Server") }
        put(t)
        return t
    }

    private func show(_ l: [SupportTicket]) { tickets = l; unread = l.filter(\.unread).count }
    private func put(_ t: SupportTicket) { show([t] + (tickets ?? []).filter { $0.id != t.id }) }

    /// Ohne Netz bleibt der letzte Stand stehen
    func load() async {
        guard let uid = me, !Screenshots.active else { return }
        do {
            let d = try await Cloud.shared.raw("/rest/v1/rpc/support_mine", method: "POST", body: [String: Any]())
            let l = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] ?? []
            if me == uid { show(l.compactMap { SupportTicket($0) }); error = "" }
        } catch { if me == uid, !(error is CancellationError) { self.error = error.localizedDescription } }
    }

    /// Beim Öffnen der App: Gibt es eine neue Antwort?
    func check() async {
        guard let uid = me, !Screenshots.active, let d = try? await Cloud.shared.raw("/rest/v1/rpc/support_unread", method: "POST", body: [String: Any]()),
              let n = Int(String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)), me == uid else { return }
        if n > unread { Router.shared.flash("Der Support hat dir geantwortet. Du findest es unter Mehr › Support.") }
        unread = n
    }

    func seen(_ t: SupportTicket) async {
        guard t.unread else { return }
        var n = t; n.unread = false; put(n)
        _ = try? await Cloud.shared.raw("/rest/v1/rpc/support_seen", method: "POST", body: ["p_ticket": t.id])
    }

    func close(_ t: SupportTicket) async throws {
        _ = try await Cloud.shared.raw("/rest/v1/rpc/support_seen", method: "POST", body: ["p_ticket": t.id, "p_close": true] as [String: Any])
        await load()
    }

    /// Widerruf der Einwilligung: weg mit allen Nachrichten und Dateien
    func delete(_ t: SupportTicket) async throws {
        _ = try await Cloud.shared.raw("/rest/v1/rpc/support_delete", method: "POST", body: ["p_ticket": t.id])
        show((tickets ?? []).filter { $0.id != t.id })
    }

    // MARK: KI-Hilfe

    /// Falsch, wenn es nichts zu fragen gibt
    @discardableResult func ask(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy, !t.isEmpty || files.contains(where: { !$0.video }) else { return false }
        chat.append(SupportChatLine(mine: true, text: t, files: files)); files = []; offer = nil; busy = true
        let no = talk, lines = Array(chat.suffix(12)).map { (mine: $0.mine, text: $0.text, pics: $0.files.filter { !$0.video }.map(\.url)) }, info = info
        Task {
            do {
                await Consent.shared.sendPending("support_ai")   // Der Server antwortet erst, wenn er die Zustimmung kennt
                let messages = await Task.detached(priority: .userInitiated) {
                    lines.map { l -> [String: Any] in
                        var m: [String: Any] = ["role": l.mine ? "user" : "assistant", "content": l.text]
                        let pics = l.pics.compactMap { Self.jpeg($0, side: 1200, quality: 0.75)?.base64EncodedString() }
                        if !pics.isEmpty { m["images"] = pics }
                        return m
                    }
                }.value
                let r = try await call(["mode": "ask", "info": info, "messages": messages])
                guard no == talk else { return }
                chat.append(SupportChatLine(mine: false, text: r["reply"] as? String ?? ""))
                if r["ticket"] as? Bool == true { offer = SupportOffer(category: r["category"] as? String ?? "frage", subject: r["subject"] as? String ?? "", summary: r["summary"] as? String ?? "") }
            } catch { if no == talk { offer = SupportOffer(error: error.localizedDescription) } }
            if no == talk { busy = false }
        }
        return true
    }

    // MARK: Ticket

    func newDraft() -> SupportDraft {
        let mine = chat.filter(\.mine)
        return SupportDraft(kind: offer?.category ?? "frage", subject: offer?.subject ?? "", body: SupportRules.body(summary: offer?.summary ?? "", questions: mine.map(\.text)),
                            files: Array((mine.flatMap(\.files) + files).suffix(SupportRules.maxFiles)), hasChat: !mine.isEmpty)
    }

    /// Klappt es nicht, bleibt der Entwurf stehen
    func create(_ d: SupportDraft, progress: @escaping @MainActor (Double) -> Void) async throws -> SupportTicket {
        let up = try await upload(d.files, ticket: d.id, progress: progress)
        let t = try await ticket(["mode": "create", "id": d.id, "category": d.kind, "subject": d.subject, "body": d.body,
                                  "chat": d.chat ? SupportRules.chatText(chat.map { ($0.mine, $0.text) }) as Any : NSNull(), "info": info, "files": up, "consent": SupportRules.consentVersion])
        clearChat()
        return t
    }

    func reply(_ id: String, _ text: String, _ l: [SupportAttachment], progress: @escaping @MainActor (Double) -> Void) async throws {
        let up = try await upload(l, ticket: id, progress: progress)
        _ = try await ticket(["mode": "reply", "id": id, "body": text, "files": up])
    }

    // MARK: Bilder und Videos

    /// Verkleinert und ohne Aufnahmeort
    nonisolated static func jpeg(_ i: UIImage, side: CGFloat, quality: CGFloat) -> Data? {
        let w = i.size.width * i.scale, h = i.size.height * i.scale, f = min(1, side / max(w, h, 1))
        let size = CGSize(width: max(1, (w * f).rounded()), height: max(1, (h * f).rounded())), form = UIGraphicsImageRendererFormat()
        form.scale = 1; form.opaque = true
        return UIGraphicsImageRenderer(size: size, format: form).jpegData(withCompressionQuality: quality) { _ in i.draw(in: CGRect(origin: .zero, size: size)) }
    }
    nonisolated static func jpeg(_ u: URL, side: CGFloat, quality: CGFloat) -> Data? { UIImage(contentsOfFile: u.path).flatMap { jpeg($0, side: side, quality: quality) } }

    static func image(_ d: Data) async throws -> SupportAttachment {
        let u = folder.appendingPathComponent(UUID().uuidString + ".jpg")
        let ok = await Task.detached(priority: .userInitiated) { () -> Bool in
            guard let i = UIImage(data: d), let j = jpeg(i, side: 1600, quality: 0.82) else { return false }
            return (try? j.write(to: u, options: .atomic)) != nil
        }.value
        guard ok else { throw Cloud.CloudError(message: "Dieses Bild lässt sich nicht öffnen. Nimm bitte ein anderes.") }
        return SupportAttachment(name: "Bild.jpg", url: u, type: "image/jpeg", ext: "jpg")
    }

    static func movie(_ u: URL) throws -> SupportAttachment {
        let ext = u.pathExtension.lowercased(), size = (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard let type = SupportRules.videos[ext] else { try? FileManager.default.removeItem(at: u); throw Cloud.CloudError(message: "Dieses Video-Format geht leider nicht. Nimm bitte MP4 oder MOV.") }
        guard size <= SupportRules.maxBytes else { try? FileManager.default.removeItem(at: u); throw Cloud.CloudError(message: "Das Video ist größer als 50 MB. Nimm bitte ein kürzeres auf.") }
        return SupportAttachment(name: "Video.\(ext)", url: u, type: type, ext: ext == "m4v" ? "mp4" : ext)
    }

    /// Lädt hoch, was noch nicht oben ist. `progress`: Anteil 0 bis 1 über alles.
    private func upload(_ l: [SupportAttachment], ticket: String, progress: @escaping @MainActor (Double) -> Void) async throws -> [[String: Any]] {
        guard let uid = me else { throw Cloud.CloudError(message: "Bitte melde dich erst an.") }
        let sizes = l.map { Double((try? $0.url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }, total = max(1, sizes.reduce(0, +))
        var done = 0.0
        for (a, size) in zip(l, sizes) {
            let path = SupportRules.path(user: uid, ticket: ticket, file: a.id, ext: a.ext)
            if a.path != path {
                let before = done
                do { try await Cloud.shared.upload("/storage/v1/object/support/\(path)", file: a.url, type: a.type) { progress((before + $0 * size) / total) } } catch {
                    let m = error.localizedDescription
                    if m.contains("row-level") { throw Cloud.CloudError(message: "Für heute sind genug Anhänge angekommen. Schick das Ticket ohne diesen Anhang.") }
                    // Schon da: Der letzte Versuch kam an, nur die Antwort nicht
                    if !m.contains("exists"), !m.contains("Duplicate") { throw error }
                }
                a.path = path
            }
            done += size; progress(done / total)
        }
        return l.map { ["path": $0.path ?? "", "name": $0.name] }
    }

    /// Holt einen Anhang vom Server in den Zwischenspeicher
    func fetch(_ f: SupportFile) async throws -> URL {
        let u = Self.folder.appendingPathComponent((f.path as NSString).lastPathComponent)
        if !FileManager.default.fileExists(atPath: u.path) { try await Cloud.shared.rawData("/storage/v1/object/authenticated/support/\(f.path)", method: "GET").write(to: u, options: .atomic) }
        return u
    }

    #if targetEnvironment(simulator)
    /// Beispiel für die Bilder der Prüf-Abläufe
    func sample(chat on: Bool) {
        Consent.shared.supportAI = true
        if on {
            chat = [SupportChatLine(mine: true, text: "Meine Uhr verbindet sich nicht"), SupportChatLine(mine: false, text: "Schließ zuerst die alte App **FitCloudPro**. Dann:\n1. Bluetooth aus- und einschalten\n2. Uhr nah ans iPhone halten"), SupportChatLine(mine: true, text: "Klappt nicht"), SupportChatLine(mine: false, text: "Das muss sich unser Team ansehen.")]
            offer = SupportOffer(category: "uhr", subject: "Uhr verbindet sich nicht", summary: "Die Uhr verbindet sich nicht, auch nach dem Neustart.")
        }
        let at = "2026-12-28T12:00:00+00:00"
        show([SupportTicket(["id": "t1", "nr": 1001, "category": "uhr", "subject": "Uhr verbindet sich nicht", "status": "answered", "updated_at": at, "unread": true, "messages": [
            ["author": "user", "body": "Die Uhr verbindet sich nicht.", "at": at], ["author": "chat", "body": "Ich: Hallo", "at": at], ["author": "team", "body": "Bitte setz die Uhr einmal zurück und probier es noch einmal.", "at": at]]])!])
    }
    #endif
}
