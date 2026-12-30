import SwiftUI
import UniformTypeIdentifiers

/// Umzug aufs neue iPhone: eine Datei mit Passwort, in der alles steckt, was DigiFit auf diesem iPhone speichert, auch das,
/// was nie auf den Server geht (Blutdruck, Laborwerte, Blutzucker, Medikamente, Stimmung, Zyklus, Rezepte …).
/// Die Datei erstellt und verschickt nur der Nutzer selbst, kein Server ist beteiligt.
@MainActor
enum Transfer {
    /// Einstellungen, die mitziehen (Anfang des Namens). Jede neue Einstellung gehört hierher oder in `stay`,
    /// das prüft `tests/umzug/schluessel.py`.
    static let move = ["adv.", "xp.", "angebote.plz", "areas.off", "backup.auto", "bp.pdf.", "bp.remind.", "bp.toHealth", "clock.", "cycle.on", "feed.share", "fluselo.", "glucose.hi", "glucose.lo", "glucose.mmol",
                       "goal.steps", "home.bp", "home.werte", "menu.", "pantry.", "recents", "run.",
                       "zeus.age", "zeus.bigText", "zeus.contrast", "zeus.design", "zeus.fast.", "zeus.heartStyle", "zeus.n.", "zeus.onboarded", "zeus.plan", "zeus.sports.", "zeus.weight"]
    /// Bleibt auf dem alten iPhone: Anmeldung, Einwilligungen, eigene Schlüssel, Pro, gekoppelte Geräte, Merker dieses iPhones und Schalter der Prüf-Abläufe
    static let stay = ["anleitung", "backup.last", "backup.ok.", "blocked.users", "bp.out", "bp.photo", "bp.test", "cloud.", "coach.", "consent.", "einstellungen.suche", "entdecken.", "glucose.asked", "gym.test", "home.edit", "home.page", "home.tidy",
                       "import.days.", "intro.page", "lab.photo", "lockscreen.interval", "neues.demo", "pro.", "records.", "rescue.test", "screen", "scroll.y", "speech.", "start.test", "suche.text", "sugar.days", "switcher", "transfer.", "tune.demo", "wellness.tab", "werte.tab", "woche.",
                       "widget.snapshot", "zeus.autoHealth", "zeus.central", "zeus.claudeKey", "zeus.health.", "zeus.med.actions", "zeus.noprompt", "zeus.peripheral", "zeus.sensors", "zeus.tab", "zeus.token"]
    /// Wecker stehen auf der Uhr und werden von dort gelesen, laufende Trainings bleiben hier
    static let stayFiles: Set<String> = ["alarms.json", "run-active.json", "workout-active.json", "start-test.json", "family-list.json", "link-log.json", "night-lock.json", "strava.json"]

    private static var undoURL: URL { Storage.url("vor-umzug.bin") }
    private static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    static var lastSaved: Date? {
        get { UserDefaults.standard.object(forKey: "transfer.last") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "transfer.last") }
    }
    /// Stand vor dem letzten Zurückholen, liegt 30 Tage im Ordner der App
    static var undoDate: Date? { Storage.modified("vor-umzug.bin") }
    static func forgetUndo() { try? FileManager.default.removeItem(at: undoURL) }

    /// Beim Start: alten Stand nach 30 Tagen löschen. Wahr, wenn gerade Daten zurückgeholt wurden.
    static func start() -> Bool {
        if let d = undoDate, Date().timeIntervalSince(d) > 30 * 86_400 { forgetUndo() }
        guard UserDefaults.standard.bool(forKey: "transfer.welcome") else { return false }
        UserDefaults.standard.removeObject(forKey: "transfer.welcome")
        return true
    }

    /// Nur was wirklich gespeichert ist, ohne Vorgaben von iOS und Angaben beim Start
    private static func own() -> [String: Any] { Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0) } ?? [:] }
    private static func moves(_ key: String) -> Bool { move.contains { key.hasPrefix($0) } && !stay.contains { key.hasPrefix($0) } }

    private static func names() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: Storage.url("x").deletingLastPathComponent().path)) ?? []).filter { TransferFile.validName($0) && !stayFiles.contains($0) }.sorted()
    }
    private static func collect() -> TransferFile.Content {
        var files: [String: String] = [:]
        for n in names() { files[n] = try? String(contentsOf: Storage.url(n), encoding: .utf8) }
        return .init(created: Date(), files: files, prefs: own().filter { moves($0.key) })
    }

    /// Fertige Datei im Zwischenspeicher, zum Sichern in „Dateien“ oder zum Senden mit AirDrop
    static func export(password: String) async throws -> URL {
        let text = try TransferFile.pack(collect(), app: version)
        let data = try await Task.detached(priority: .userInitiated) { try TransferFile.seal(text, password: password) }.value
        let day = Date().formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("DigiFit-Umzug-\(day).digifit")
        try data.write(to: url, options: .atomic)
        return url
    }

    static func open(_ data: Data, password: String) async throws -> TransferFile.Content {
        try TransferFile.unpack(try await Task.detached(priority: .userInitiated) { try TransferFile.unseal(data, password: password) }.value)
    }

    /// Ersetzt alles auf diesem iPhone durch den Inhalt der Datei. Danach muss die App neu geöffnet werden, bis dahin speichert sie nichts.
    static func restore(_ c: TransferFile.Content) throws {
        let now = try TransferFile.pack(collect(), app: version) as NSData
        do { try (now.compressed(using: .zlib) as Data).write(to: undoURL, options: .atomic); try apply(c) } catch {
            forgetUndo()
            throw (error as? TransferProblem) ?? noSpace
        }
        UserDefaults.standard.set(true, forKey: "transfer.welcome")
    }

    /// Zurück zum Stand vor dem letzten Zurückholen
    static func undo() throws {
        try apply(TransferFile.unpack((try Data(contentsOf: undoURL) as NSData).decompressed(using: .zlib) as Data))
        forgetUndo()
    }

    private static let noSpace = TransferProblem("Auf dem iPhone ist nicht genug Platz.")

    private static func apply(_ c: TransferFile.Content) throws {
        // Ab hier speichert die laufende App nichts mehr, sonst überschreibt sie die neuen Daten mit ihren alten
        Storage.frozen = true
        let files = c.files.filter { !stayFiles.contains($0.key) }
        // Erst alles schreiben, dann umbenennen: Ist der Speicher voll, bleibt der alte Stand ganz
        do { for (n, t) in files { try Data(t.utf8).write(to: Storage.url(n + ".neu"), options: .atomic) } } catch {
            for n in files.keys { try? FileManager.default.removeItem(at: Storage.url(n + ".neu")) }
            Storage.frozen = false
            throw noSpace
        }
        Wellness.shared.meds.forEach(MedReminder.remove)
        for n in names() where files[n] == nil { try? FileManager.default.removeItem(at: Storage.url(n)) }
        for n in files.keys {
            try? FileManager.default.removeItem(at: Storage.url(n))
            try? FileManager.default.moveItem(at: Storage.url(n + ".neu"), to: Storage.url(n))
        }
        UserDefaults.standard.set(try? PropertyListSerialization.data(fromPropertyList: c.prefs, format: .binary, options: 0), forKey: "transfer.prefs")
        setPrefs(c.prefs)
        // Zuletzt, denn damit schließt sich die Einführung und mit einem anderen Design wird die Oberfläche neu aufgebaut
        UserDefaults.standard.set(true, forKey: "zeus.onboarded")
        TransferState.shared.finished = true
    }

    private static func setPrefs(_ new: [String: Any]) {
        for k in own().keys where moves(k) && new[k] == nil && k != "zeus.onboarded" { UserDefaults.standard.removeObject(forKey: k) }
        for (k, v) in new where moves(k) { UserDefaults.standard.set(v, forKey: k) }
    }

    /// Ganz am Anfang des ersten Starts danach: Was die App bis zum Schließen noch an alten Einstellungen geschrieben hat, wird wieder ersetzt
    static func prepare() {
        guard let d = UserDefaults.standard.data(forKey: "transfer.prefs") else { return }
        UserDefaults.standard.removeObject(forKey: "transfer.prefs")
        if let p = (try? PropertyListSerialization.propertyList(from: d, format: nil)) as? [String: Any] { setPrefs(p); UserDefaults.standard.set(true, forKey: "zeus.onboarded") }
    }
}

#if targetEnvironment(simulator)
extension Transfer {
    /// Prüf-Ablauf `tests/umzug/simulator.sh`: sichern, alles verändern, zurückholen, rückgängig machen und noch einmal zurückholen
    static func simulatorTest() async {
        let d = UserDefaults.standard, pw = " Grüße vom Handy 7 ", day = Date(timeIntervalSince1970: 1_790_000_000)
        func put(_ n: String, _ t: String) { try? Data(t.utf8).write(to: Storage.url(n), options: .atomic) }
        func get(_ n: String) -> String? { try? String(contentsOf: Storage.url(n), encoding: .utf8) }
        var out: [String: Any] = [:]
        put("umzug-eins.json", "[\"Übung\", 1]"); put("alarms.json", "[1]")
        d.set(day, forKey: "zeus.n.umzug"); d.set("cyber", forKey: "zeus.design"); d.set("alt", forKey: "cloud.umzug")
        do {
            let data = try Data(contentsOf: try await export(password: pw))
            try data.write(to: Storage.url("umzug-test.digifit"))
            out["geheim"] = data.range(of: Data("umzug-eins".utf8)) == nil
            put("umzug-eins.json", "[2]"); put("umzug-zwei.json", "[3]"); put("alarms.json", "[4]")
            d.set(5, forKey: "zeus.n.umzug"); d.set(6, forKey: "zeus.n.neu"); d.set("hell", forKey: "zeus.design"); d.set("neu", forKey: "cloud.umzug")
            do { _ = try await open(data, password: "falsches Passwort"); out["falsch"] = "ging auf" } catch { out["falsch"] = error.localizedDescription }
            let c = try await open(data, password: "Grüße vom Handy 7".decomposedStringWithCanonicalMapping)
            func moved() -> Bool {
                get("umzug-eins.json") == "[\"Übung\", 1]" && get("umzug-zwei.json") == nil && get("alarms.json") == "[4]" && d.object(forKey: "zeus.n.umzug") as? Date == day
                    && d.object(forKey: "zeus.n.neu") == nil && d.string(forKey: "zeus.design") == "cyber" && d.string(forKey: "cloud.umzug") == "neu"
            }
            try restore(c); out["da"] = moved()
            try undo()
            out["rueckgaengig"] = get("umzug-eins.json") == "[2]" && get("umzug-zwei.json") == "[3]" && d.integer(forKey: "zeus.n.umzug") == 5 && d.integer(forKey: "zeus.n.neu") == 6 && undoDate == nil
            try restore(c); out["wiederDa"] = moved() && undoDate != nil
            // Was die alte App jetzt noch schreibt, darf nach dem Neustart nicht mehr da sein
            Storage.save([9], "umzug-eins.json"); d.set("hell", forKey: "zeus.design"); d.set(6, forKey: "zeus.n.neu")
        } catch { out["fehler"] = error.localizedDescription }
        if let j = try? JSONSerialization.data(withJSONObject: out, options: [.sortedKeys]) { try? j.write(to: Storage.url("start-test.json")) }
    }
}
#endif

/// Wahr, sobald neue Daten liegen und die App neu geöffnet werden muss. Der Hinweis liegt über allem (`ZeusApp`).
@MainActor
final class TransferState: ObservableObject {
    static let shared = TransferState()
    @Published var finished = false
}

// MARK: - Seite „Umzug“

struct TransferView: View {
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Neues iPhone? Wenn du es aus iCloud oder direkt vom alten iPhone einrichtest, kommt DigiFit mit allen Daten von selbst mit.").font(HUDFont.body(17)).foregroundColor(Palette.text)
                    Text("Richtest du es neu ein, pack hier alles in eine Datei mit Passwort, auch Blutdruck, Laborwerte und Medikamente. Auf dem neuen iPhone holst du damit alles zurück.").font(HUDFont.body(17)).foregroundColor(Palette.text)
                    TransferSave()
                    TransferLoad()
                    TransferUndo()
                    Text("Nicht in der Datei sind deine Anmeldung, deine Einwilligungen, eigene KI-Schlüssel, deine Fortschrittsfotos und die Verbindung zur Uhr. Fotos sicherst du vorher einzeln unter Essen › Körpermaße und Fotos. Melde dich auf dem neuen iPhone einfach neu an und verbinde die Uhr. Der Umzug geht von iPhone zu iPhone.")
                        .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                .padding(16).padding(.bottom, 60).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle("Umzug")
    }
}

private struct PasswordField: View {
    let hint: String
    @Binding var text: String
    let show: Bool
    var body: some View {
        Group { if show { TextField(hint, text: $text) } else { SecureField(hint, text: $text) } }
            .textContentType(.oneTimeCode)   // sonst schlägt iOS ein starkes Passwort vor, das niemand auf dem neuen iPhone kennt
            .textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(HUDFieldStyle()).accessibilityLabel(hint)
    }
}

private struct TransferSave: View {
    @State private var pw = ""
    @State private var again = ""
    @State private var show = false
    @State private var busy = false
    @State private var info = ""
    @State private var good = false
    @State private var file: URL?
    @State private var share = false
    @State private var last = Transfer.lastSaved
    @Environment(\.palette) private var pal

    private func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hint: String? {
        if pw.isEmpty { return nil }
        if trim(pw).count < TransferFile.minPassword { return "Das Passwort braucht mindestens \(TransferFile.minPassword) Zeichen." }
        return !again.isEmpty && trim(again) != trim(pw) ? "Die beiden Passwörter sind verschieden." : nil
    }
    private var ready: Bool { !busy && hint == nil && !pw.isEmpty && !again.isEmpty }

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Auf dem alten iPhone: sichern")
                PasswordField(hint: "Passwort ausdenken", text: $pw, show: show)
                PasswordField(hint: "Passwort wiederholen", text: $again, show: show)
                Toggle("Passwort zeigen", isOn: $show).tint(pal.accent).font(HUDFont.body(17)).foregroundColor(Palette.text)
                if let hint { Text(hint).font(HUDFont.body(16)).foregroundColor(Palette.amber) }
                Text("Merk dir das Passwort gut. Ohne das Passwort kommt niemand an die Daten, auch wir nicht.").font(HUDFont.body(16)).foregroundColor(Palette.text)
                Button(busy ? "Einen Moment …" : "Datei sichern oder senden") { make() }
                    .buttonStyle(HUDButtonStyle(filled: true)).disabled(!ready)
                if !info.isEmpty { Text(info).font(HUDFont.body(16)).foregroundColor(good ? Palette.green : Palette.amber) }
                if let last { Text("Zuletzt gesichert: \(last.formatted(date: .long, time: .shortened)) Uhr").font(HUDFont.body(14)).foregroundColor(Palette.dim) }
            }
        }
        .sheet(isPresented: $share) {
            if let file {
                TransferShare(url: file) { done in
                    guard done else { return }
                    last = Date(); Transfer.lastSaved = last
                    pw = ""; again = ""; good = true
                    info = "Gesichert. Schau auf dem neuen iPhone nach, ob die Datei da ist, bevor du hier etwas löschst."
                }
            }
        }
    }

    private func make() {
        hideKeyboard(); busy = true; info = ""
        Task {
            do { file = try await Transfer.export(password: pw); share = true }
            catch { good = false; info = "Die Datei konnte nicht erstellt werden: \(error.localizedDescription)" }
            busy = false
        }
    }
}

/// Teilen-Fenster, das Bescheid sagt, ob wirklich gesichert oder gesendet wurde
private struct TransferShare: UIViewControllerRepresentable {
    let url: URL
    let done: (Bool) -> Void
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let c = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        c.completionWithItemsHandler = { _, ok, _, _ in done(ok) }
        return c
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// Datei wählen, Passwort eingeben, Inhalt bestätigen. Auch in der Einführung beim ersten Start zu sehen.
struct TransferLoad: View {
    @Environment(\.palette) private var pal
    @State private var file: Data?
    @State private var pw = ""
    @State private var show = false
    @State private var busy = false
    @State private var error = ""
    @State private var picking = false
    @State private var content: TransferFile.Content?

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Auf dem neuen iPhone: zurückholen")
                if let c = content { confirm(c) } else { choose }
                if !error.isEmpty { Text(error).font(HUDFont.body(16)).foregroundColor(Palette.amber) }
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.data, .item]) { load($0) }
    }

    @ViewBuilder private var choose: some View {
        if file == nil {
            Text("Such die Datei „DigiFit-Umzug“ aus, die du auf dem alten iPhone gesichert hast.").font(HUDFont.body(16)).foregroundColor(Palette.text)
        } else {
            Text("Datei gefunden. Gib jetzt das Passwort ein, das du dir auf dem alten iPhone ausgedacht hast.").font(HUDFont.body(16)).foregroundColor(Palette.text)
            PasswordField(hint: "Passwort", text: $pw, show: show)
            Toggle("Passwort zeigen", isOn: $show).tint(pal.accent).font(HUDFont.body(17)).foregroundColor(Palette.text)
            Button(busy ? "Einen Moment …" : "Öffnen") { open() }.buttonStyle(HUDButtonStyle(filled: true)).disabled(busy || pw.isEmpty)
        }
        Button(file == nil ? "Datei auswählen" : "Andere Datei auswählen") { hideKeyboard(); error = ""; picking = true }.buttonStyle(HUDButtonStyle(filled: file == nil)).disabled(busy)
    }

    @ViewBuilder private func confirm(_ c: TransferFile.Content) -> some View {
        Text("Diese Daten zurückholen?").font(HUDFont.body(19, bold: true)).foregroundColor(Palette.text)
        Text("Gesichert am \(c.created.formatted(date: .long, time: .shortened)) Uhr" + (c.summary.isEmpty ? "." : ":\n" + c.summary.joined(separator: "\n"))).font(HUDFont.body(17)).foregroundColor(Palette.text)
        Text("Alles, was jetzt in DigiFit auf diesem iPhone steht, wird ersetzt. Danach schließt du DigiFit einmal und öffnest es neu. 30 Tage lang kannst du unter „Umzug“ zum jetzigen Stand zurück.").font(HUDFont.body(16)).foregroundColor(Palette.text)
        Button("Zurückholen") {
            do { try Transfer.restore(c) } catch { content = nil; self.error = error.localizedDescription }
        }
        .buttonStyle(HUDButtonStyle(filled: true))
        Button("Abbrechen") { content = nil }.buttonStyle(HUDButtonStyle())
    }

    private func load(_ r: Result<URL, Error>) {
        guard case .success(let u) = r else { return }
        let ok = u.startAccessingSecurityScopedResource(); defer { if ok { u.stopAccessingSecurityScopedResource() } }
        let size = (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard size <= TransferFile.maxFile, let d = try? Data(contentsOf: u) else { error = "Die Datei ließ sich nicht lesen."; return }
        guard TransferFile.looksRight(d) else { error = "Das ist keine Umzugsdatei von DigiFit. Ihr Name fängt mit „DigiFit-Umzug“ an."; return }
        file = d; pw = ""; error = ""
    }

    private func open() {
        guard let file else { return }
        hideKeyboard(); busy = true; error = ""
        Task {
            do { content = try await Transfer.open(file, password: pw) } catch { self.error = error.localizedDescription }
            busy = false
        }
    }
}

/// iOS-Apps dürfen sich nicht selbst neu starten, deshalb macht das der Nutzer
struct TransferFinished: View {
    var body: some View {
        ZStack {
            HUDBackground()
            VStack(spacing: 16) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 64)).foregroundColor(Palette.green).accessibilityHidden(true)
                Text("Fast fertig").font(HUDFont.ui(28, .bold)).foregroundColor(Palette.text).accessibilityAddTraits(.isHeader)
                Text("Schließ DigiFit jetzt ganz und öffne es neu. Danach sind deine Daten da.").font(HUDFont.body(19)).foregroundColor(Palette.text)
                Text("So geht es: Wisch vom unteren Rand nach oben, halte kurz an und schieb DigiFit nach oben weg. Hat dein iPhone einen runden Knopf, drück ihn zweimal.").font(HUDFont.body(17)).foregroundColor(Palette.dim)
            }
            .multilineTextAlignment(.center).padding(24).frame(maxWidth: 480)
        }
        .ignoresSafeArea(.keyboard).accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
    }
}

private struct TransferUndo: View {
    @State private var date = Transfer.undoDate
    @State private var ask = false
    @State private var askDelete = false
    @State private var error = ""
    private var day: String { date.map { "\($0.formatted(date: .long, time: .shortened)) Uhr" } ?? "" }

    var body: some View {
        if date != nil {
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    Label2(text: "Stand vor dem Zurückholen")
                    Text("Was vorher auf diesem iPhone war, liegt hier noch vom \(day). Nach 30 Tagen wird es gelöscht.").font(HUDFont.body(16)).foregroundColor(Palette.text)
                    Button("Zu diesem Stand zurück") { ask = true }.buttonStyle(HUDButtonStyle())
                    Button("Alten Stand löschen") { askDelete = true }.buttonStyle(HUDButtonStyle())
                    if !error.isEmpty { Text(error).font(HUDFont.body(16)).foregroundColor(Palette.amber) }
                }
            }
            .confirmationDialog("Zum alten Stand zurück? Die zurückgeholten Daten verschwinden wieder von diesem iPhone.", isPresented: $ask, titleVisibility: .visible) {
                Button("Zum alten Stand", role: .destructive) { do { try Transfer.undo() } catch { self.error = error.localizedDescription } }
            }
            .confirmationDialog("Alten Stand löschen? Deine jetzigen Daten bleiben.", isPresented: $askDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) { Transfer.forgetUndo(); date = nil }
            }
        }
    }
}
