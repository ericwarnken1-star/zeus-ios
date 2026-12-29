import AVKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

// Seite „Support“, neues Ticket und ein Ticket mit seinen Antworten. Android: ui/SupportScreen.kt, Web: js/ui-support.js

private let aiNote = "Deine Fragen und Bilder hier beantwortet die KI Claude. Sie gehen dafür an Anthropic in den USA und können dort bis zu 30 Tage gespeichert werden, bei Verdacht auf Missbrauch auch länger. Deine Messwerte schicken wir nicht mit. Schreib bitte keine Passwörter und nur das über deine Gesundheit, was für die Frage nötig ist. Mit gehen auch die Version der App, dein Gerät und ob du Pro hast. Mit „Einverstanden, KI fragen“ willigst du ein, dass DigiFit das alles an Anthropic in den USA übermittelt, auch Angaben zu deiner Gesundheit, die du schreibst oder zeigst. Du kannst die KI-Hilfe hier jederzeit wieder ausschalten. Antworten können falsch sein."
private let questions = ["Meine Uhr verbindet sich nicht", "Ich habe Pro gekauft, es ist aber nicht aktiv", "Wie nehme ich meine Daten auf ein neues Handy mit?"]

private func timeText(_ d: Date) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "de_DE"); f.dateFormat = "dd.MM., HH:mm"; return f.string(from: d) }
private func statusColor(_ s: String) -> Color { s == "answered" ? Palette.green : s == "closed" ? Palette.dim : Palette.amber }
private func percent(_ p: Double) -> String { p < 1 ? "Anhänge werden geladen … \(Int(p * 100)) %" : "Wird gesendet …" }

private struct Page<C: View>: View {
    var title = ""
    @ViewBuilder let content: C
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PhotoSpace(.mehr)
                    HStack {
                        Text(title).font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        if title != "Support" { Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100) }
                    }
                    content
                }
                .padding(16).frame(maxWidth: 520).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }
}

struct SupportView: View {
    @ObservedObject private var support = Support.shared
    @ObservedObject private var cloud = Cloud.shared
    @Environment(\.palette) private var pal
    @State private var input = ""
    @State private var draft: SupportDraft?
    @State private var open: SupportTicket?
    @State private var sent: SupportTicket?

    var body: some View {
        Page(title: "Support") {
            if cloud.loggedIn || Screenshots.active { list; if support.ai { chat } else { consent } } else { login }
            MealNote(text: "Anleitungen Schritt für Schritt findest du auch ohne Support.")
            Button { Router.shared.open(.anleitung) } label: { Label("Anleitungen ansehen", systemImage: "questionmark.circle.fill") }.buttonStyle(HUDButtonStyle())
        }
        .task(id: cloud.session?.userID) { await support.load() }
        // Erst wenn das Formular ganz zu ist, das Ticket öffnen
        .sheet(item: $draft, onDismiss: { if let t = sent { sent = nil; open = t } }) { d in NewTicketView(d: d) { sent = $0; draft = nil }.environment(\.palette, pal).flashBar() }
        .sheet(item: $open) { t in TicketView(id: t.id).environment(\.palette, pal).flashBar() }
    }

    private func write() { draft = support.newDraft() }

    private var login: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                Text("Wie können wir helfen?").font(HUDFont.body(20, bold: true)).foregroundColor(Palette.text)
                MealNote(text: "Mit einem kostenlosen Konto hilft dir hier zuerst eine KI. Was sie nicht löst, schickst du uns als Ticket, auch mit Bildern und Videos. Unsere Antwort findest du dann hier.", size: 15)
                Button("Anmelden oder Konto erstellen") { Router.shared.open(.konto) }.buttonStyle(HUDButtonStyle(filled: true))
                MealNote(text: "Du kannst dich nicht anmelden? Dann schreib uns eine E-Mail.", size: 15)
                Button { UIApplication.shared.open(Legal.support) } label: { Label(Legal.supportMail, systemImage: "envelope.fill") }.buttonStyle(HUDButtonStyle())
            }
        }
    }

    private var consent: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                Text("Wie können wir helfen?").font(HUDFont.body(20, bold: true)).foregroundColor(Palette.text)
                MealNote(text: "Frag zuerst die KI-Hilfe, sie antwortet sofort. Klappt es damit nicht, schickst du uns ein Ticket.", size: 15)
                MealNote(text: aiNote)
                Button { support.allowAI(true) } label: { Label("Einverstanden, KI fragen", systemImage: "sparkles") }.buttonStyle(HUDButtonStyle(filled: true))
                Button { write() } label: { Label("Ohne KI ein Ticket schreiben", systemImage: "square.and.pencil") }.buttonStyle(HUDButtonStyle())
                LegalLinks()
            }
        }
    }

    @ViewBuilder private var list: some View {
        let all = support.tickets ?? [], l = all.filter { $0.status != "closed" || $0.unread } + all.filter { $0.status == "closed" && !$0.unread }.prefix(5)
        if !l.isEmpty {
            Label2(text: "Deine Tickets")
            Panel { VStack(spacing: 4) { ForEach(l) { t in Button { open = t } label: { row(t) }.buttonStyle(.plain) } } }
        } else if !support.error.isEmpty { MealNote(text: support.error, color: Palette.amber) }
    }

    private func row(_ t: SupportTicket) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(t.subject).font(HUDFont.body(16)).foregroundColor(Palette.text).multilineTextAlignment(.leading)
                Text("#\(String(t.nr)) · \(timeText(t.updated))").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                Text(t.statusText).font(HUDFont.body(13)).foregroundColor(statusColor(t.status))
            }.frame(maxWidth: .infinity, alignment: .leading)
            if t.unread { Circle().fill(Palette.red).frame(width: 12, height: 12).accessibilityLabel("Neue Antwort") }
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim)
        }
        .frame(minHeight: 52).contentShape(Rectangle())
    }

    private func send(_ t: String) {
        if support.ask(t) { if t == input { input = "" } } else if !support.busy, !support.files.isEmpty {
            Router.shared.flash("Videos kann die KI nicht ansehen. Schreib deine Frage dazu, im Ticket geht das Video mit.")
        }
    }

    @ViewBuilder private var chat: some View {
        Label2(text: "KI-Hilfe")
        if support.chat.isEmpty {
            MealNote(text: "Beschreib dein Problem oder wähle eine Frage. Ein Bild vom Bildschirm hilft oft.", size: 15)
            ForEach(questions, id: \.self) { q in AskCard(symbol: "questionmark.circle.fill", color: Dest.support.color, text: q) { send(q) } }
        }
        ForEach(support.chat) { m in
            Bubble(mine: m.mine) {
                if !m.mine { CoachText(text: m.text) } else if !m.text.isEmpty { Text(m.text).font(HUDFont.body(15)).textSelection(.enabled) }
                if !m.files.isEmpty { Tiles(items: m.files.map { .init($0) }) }
            }
        }
        if support.busy { HStack { ProgressView().tint(pal.accent); Text("Die KI-Hilfe denkt nach …").font(HUDFont.body(14)).foregroundColor(Palette.dim) } }
        if let o = support.offer {
            if !o.error.isEmpty { MealNote(text: o.error, color: Palette.amber, size: 15) }
            Button { write() } label: { Label("Ticket ans Team schicken", systemImage: "envelope.fill") }.buttonStyle(HUDButtonStyle(filled: true))
        }
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                TextField("Was klappt nicht?", text: $input, axis: .vertical).lineLimit(2...6).textFieldStyle(HUDFieldStyle())
                    .onChange(of: input) { if $0.count > 2000 { input = String($0.prefix(2000)) } }
                Picked(files: $support.files)
                HStack(spacing: 8) {
                    AttachButton(title: "Bild oder Video", files: $support.files)
                    Button("Senden") { send(input) }.buttonStyle(HUDButtonStyle(filled: support.offer == nil))
                        .disabled(support.busy || (input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && support.files.isEmpty))
                }
                MealNote(text: "Antworten von Claude, einer KI. Sie können falsch sein.", size: 13)
            }
        }
        if support.offer == nil { Button { write() } label: { Label("Lieber gleich ein Ticket schreiben", systemImage: "square.and.pencil") }.buttonStyle(HUDButtonStyle()) }
        if !support.chat.isEmpty { Button("Gespräch löschen") { support.clearChat() }.buttonStyle(HUDButtonStyle()) }
        Button("KI-Hilfe ausschalten") { support.allowAI(false) }.buttonStyle(HUDButtonStyle())
    }
}

struct NewTicketView: View {
    @ObservedObject var d: SupportDraft
    let done: (SupportTicket) -> Void
    @State private var busy = ""
    @State private var error = ""

    var body: some View {
        Page(title: "Neues Ticket") {
            Label2(text: "Art")
            WrapLayout { ForEach(SupportTicket.kinds, id: \.0) { k in Chip(text: k.1, on: d.kind == k.0, color: nil) { d.kind = k.0 } } }
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Worum geht es? (kurz)", text: $d.subject).textFieldStyle(HUDFieldStyle()).onChange(of: d.subject) { if $0.count > 120 { d.subject = String($0.prefix(120)) } }
                    TextField("Was ist passiert? Was hast du schon versucht?", text: $d.body, axis: .vertical).lineLimit(6...14).textFieldStyle(HUDFieldStyle())
                        .onChange(of: d.body) { if $0.count > 4000 { d.body = String($0.prefix(4000)) } }
                    Picked(files: $d.files)
                    AttachButton(title: "Bilder oder Videos anhängen", files: $d.files)
                    MealNote(text: "Bis zu \(SupportRules.maxFiles) Anhänge, je Video höchstens 50 MB. Schau vorher, ob etwas zu sehen ist, das wir nicht sehen sollen. Videos können den Aufnahmeort enthalten.", size: 13)
                    if d.hasChat { Toggle("Gespräch mit der KI mitschicken", isOn: $d.chat).font(HUDFont.body(16)).foregroundColor(Palette.text) }
                }
            }
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(SupportRules.consent, isOn: $d.consent).font(HUDFont.body(15)).foregroundColor(Palette.text)
                        .onChange(of: d.consent) { if $0 { error = "" } }
                    LegalLinks()
                }
            }
            if !error.isEmpty { MealNote(text: error, color: Palette.amber, size: 15) }
            Button(busy.isEmpty ? "Ticket abschicken" : busy) { send() }.buttonStyle(HUDButtonStyle(filled: true)).disabled(!busy.isEmpty)
            MealNote(text: "Wir sehen dazu deinen Namen, deine E-Mail-Adresse, ob du Pro hast, dein iPhone-Modell und die Version der App. Messwerte hängen wir nicht an. Unsere Antwort steht hier unter Support, einen Hinweis bekommst du per E-Mail.")
        }
        .interactiveDismissDisabled(!busy.isEmpty)
    }

    private func send() {
        guard !d.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { error = "Bitte beschreib kurz dein Problem."; return }
        guard d.consent else { error = "Bitte stimme zuerst der Einwilligung zu."; return }
        error = ""; busy = "Wird gesendet …"
        Task {
            do {
                let t = try await Support.shared.create(d) { busy = percent($0) }
                Router.shared.flash("Ticket #\(t.nr) ist angekommen.")
                done(t)
            } catch { self.error = error.localizedDescription }
            busy = ""
        }
    }
}

struct TicketView: View {
    let id: String
    @ObservedObject private var support = Support.shared
    @State private var text = ""
    @State private var files: [SupportAttachment] = []
    @State private var busy = ""
    @State private var error = ""
    @State private var talk = false
    @State private var deleting = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Page(title: "Ticket") {
            if let t = support.tickets?.first(where: { $0.id == id }) { content(t) } else {
                MealNote(text: support.tickets != nil ? "Dieses Ticket gibt es nicht mehr." : support.error.isEmpty ? "Wird geladen …" : support.error, size: 15)
            }
        }
        .task {
            if let t = support.tickets?.first(where: { $0.id == id }) { await support.seen(t) }
            await support.load()
            if let t = support.tickets?.first(where: { $0.id == id }) { await support.seen(t) }
        }
    }

    @ViewBuilder private func content(_ t: SupportTicket) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 4) {
                Text(t.subject).font(HUDFont.body(20, bold: true)).foregroundColor(Palette.text)
                Text("#\(String(t.nr)) · \(t.kind)").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                Text(t.statusText).font(HUDFont.body(14)).foregroundColor(statusColor(t.status))
            }
        }
        ForEach(Array(t.messages.enumerated()), id: \.offset) { _, m in
            if m.author == "chat" {
                DisclosureGroup("Gespräch mit der KI", isExpanded: $talk) { MealNote(text: m.body).frame(maxWidth: .infinity, alignment: .leading) }.font(HUDFont.body(15)).foregroundColor(Palette.dim)
            } else {
                Bubble(mine: m.author == "user") {
                    if m.author == "team" { Text("DigiFit-Team").font(HUDFont.body(13, bold: true)) }
                    if !m.body.isEmpty { Text(m.body).font(HUDFont.body(15)).textSelection(.enabled) }
                    if !m.files.isEmpty { Tiles(items: m.files.map { .init($0) }) }
                    Text(timeText(m.at)).font(HUDFont.body(13)).opacity(0.85)
                }
            }
        }
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                TextField("Deine Antwort", text: $text, axis: .vertical).lineLimit(3...10).textFieldStyle(HUDFieldStyle()).onChange(of: text) { if $0.count > 4000 { text = String($0.prefix(4000)) } }
                Picked(files: $files)
                AttachButton(title: "Bilder oder Videos anhängen", files: $files)
                if !error.isEmpty { MealNote(text: error, color: Palette.amber, size: 15) }
                Button(busy.isEmpty ? "Antworten" : busy) { send() }.buttonStyle(HUDButtonStyle(filled: true))
                    .disabled(!busy.isEmpty || (text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && files.isEmpty))
            }
        }
        if t.status == "closed" { MealNote(text: "Dieses Ticket ist erledigt. Mit einer neuen Antwort öffnest du es wieder.") } else {
            Button { Task { do { try await support.close(t); Router.shared.flash("Danke, das Ticket ist erledigt.") } catch { self.error = error.localizedDescription } } } label: { Label("Hat sich erledigt", systemImage: "checkmark") }
                .buttonStyle(HUDButtonStyle())
        }
        Button { deleting = true } label: { Label("Ticket löschen", systemImage: "trash") }.buttonStyle(HUDButtonStyle())
            .alert("Ticket löschen?", isPresented: $deleting) {
                Button("Löschen", role: .destructive) { Task { do { try await support.delete(t); Router.shared.flash("Das Ticket ist gelöscht."); dismiss() } catch { self.error = error.localizedDescription } } }
                Button("Abbrechen", role: .cancel) {}
            } message: { Text("Alle Nachrichten, Bilder und Videos darin werden gelöscht. Das lässt sich nicht rückgängig machen.") }
    }

    private func send() {
        error = ""; busy = "Wird gesendet …"
        Task {
            do { try await support.reply(id, text, files) { busy = percent($0) }; text = ""; files = [] } catch { self.error = error.localizedDescription }
            busy = ""
        }
    }
}

// MARK: - Bausteine

private struct Bubble<C: View>: View {
    let mine: Bool
    @ViewBuilder let content: C
    @Environment(\.palette) private var pal
    var body: some View {
        HStack {
            if mine { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 8) { content }
                .foregroundColor(mine ? pal.onAccent : Palette.text)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(mine ? pal.accent : Palette.dim.opacity(0.18)))
            if !mine { Spacer(minLength: 40) }
        }
    }
}

/// Bilder und Videos aus der Mediathek wählen. Dafür braucht die App keine Erlaubnis für alle Fotos.
private struct AttachButton: View {
    let title: String
    @Binding var files: [SupportAttachment]
    @State private var picked: [PhotosPickerItem] = []
    @State private var loading = false

    var body: some View {
        PhotosPicker(selection: $picked, maxSelectionCount: SupportRules.maxFiles, matching: .any(of: [.images, .videos]), preferredItemEncoding: .compatible) {
            Label(loading ? "Wird geladen …" : title, systemImage: "camera.fill")
        }
        .buttonStyle(HUDButtonStyle()).disabled(loading)
        .onChange(of: picked) { items in
            guard !items.isEmpty else { return }
            loading = true
            Task { @MainActor in
                for i in items {
                    if files.count >= SupportRules.maxFiles { Router.shared.flash("Höchstens \(SupportRules.maxFiles) Anhänge."); break }
                    do { files.append(try await read(i)) } catch { Router.shared.flash((error as? Cloud.CloudError)?.message ?? "Das ließ sich nicht laden. Liegt es in iCloud? Dann brauchst du Internet.") }
                }
                picked = []; loading = false
            }
        }
    }

    private func read(_ i: PhotosPickerItem) async throws -> SupportAttachment {
        if i.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
            guard let m = try await i.loadTransferable(type: SupportMovie.self) else { throw Cloud.CloudError(message: "Dieses Video lässt sich nicht öffnen.") }
            return try Support.movie(m.url)
        }
        guard let d = try await i.loadTransferable(type: Data.self) else { throw Cloud.CloudError(message: "Dieses Bild lässt sich nicht öffnen. Nimm bitte ein anderes.") }
        return try await Support.image(d)
    }
}

private struct Picked: View {
    @Binding var files: [SupportAttachment]
    var body: some View { if !files.isEmpty { Tiles(items: files.map { .init($0) }) { id in files.removeAll { $0.id == id } } } }
}

/// `url`: liegt schon auf dem iPhone, `remote`: auf dem Server
private struct TileItem: Identifiable {
    let id: String, name: String, video: Bool
    var url: URL?
    var remote: SupportFile?
    init(_ a: SupportAttachment) { id = a.id; name = a.name; video = a.video; url = a.url }
    init(_ f: SupportFile) { id = f.path; name = f.name; video = f.video; remote = f }
}

private struct Tiles: View {
    let items: [TileItem]
    var remove: ((String) -> Void)?
    var body: some View { WrapLayout { ForEach(items) { i in TileView(t: i, remove: remove.map { r in { r(i.id) } }) } } }
}

private struct TileView: View {
    let t: TileItem
    let remove: (() -> Void)?
    @State private var small: UIImage?
    @State private var big: Big?
    private struct Big: Identifiable { let url: URL; var id: URL { url } }

    private func file() async throws -> URL {
        if let u = t.url { return u }
        guard let r = t.remote else { throw Cloud.CloudError(message: "Der Anhang ist gerade nicht erreichbar.") }
        return try await Support.shared.fetch(r)
    }

    var body: some View {
        Button {
            Task { do { big = Big(url: try await file()) } catch { Router.shared.flash("Der Anhang ist gerade nicht erreichbar.") } }
        } label: {
            ZStack {
                Color.gray.opacity(0.3)
                if let small { Image(uiImage: small).resizable().scaledToFill() } else { Image(systemName: t.video ? "play.fill" : "photo").font(.system(size: 22)) }
            }
            .frame(width: 72, height: 72).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel((t.video ? "Video: " : "Bild: ") + t.name)
        .overlay(alignment: .topTrailing) {
            if let remove {
                Button(action: remove) { Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundColor(.white).frame(width: 28, height: 28).background(Circle().fill(Color.black.opacity(0.8))) }
                    .buttonStyle(.plain).accessibilityLabel("Anhang entfernen").offset(x: 6, y: -6)
            }
        }
        .task(id: t.id) {
            guard !t.video, small == nil, let u = try? await file() else { return }
            small = await Task.detached { UIImage(contentsOfFile: u.path)?.preparingThumbnail(of: CGSize(width: 216, height: 216)) }.value
        }
        .sheet(item: $big) { b in
            Page(title: t.video ? "Video" : "Bild") {
                if t.video { VideoPlayer(player: AVPlayer(url: b.url)).frame(height: 440).clipShape(RoundedRectangle(cornerRadius: 14)) } else if let i = UIImage(contentsOfFile: b.url.path) {
                    Image(uiImage: i).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 14)).accessibilityLabel(t.name)
                }
            }
        }
    }
}
