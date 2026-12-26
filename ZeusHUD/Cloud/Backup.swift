import SwiftUI

/// Automatische Datensicherung auf deinen eigenen DigiFit-Server (einmal täglich, wenn angemeldet).
/// Zyklus-Daten werden bewusst nicht hochgeladen.
@MainActor
final class Backup: ObservableObject {
    static let shared = Backup()
    @Published var auto: Bool = UserDefaults.standard.object(forKey: "backup.auto") as? Bool ?? true {
        didSet { UserDefaults.standard.set(auto, forKey: "backup.auto") }
    }
    @Published private(set) var last: Date? = UserDefaults.standard.object(forKey: "backup.last") as? Date
    @Published var status = ""
    @Published var busy = false

    /// Feste Liste: nur diese Dateien gehen in die Sicherung. Nicht dabei: Zyklus, Stimmung, Medikamente, Blutdruck-Tagebuch, Laborwerte, Blutzucker, Coach-Verlauf.
    static let allowedFiles: [String] = ["history.json", "live.json", "workouts.json", "records.json", "badges.json", "lifts.json",
                                         "plan-ai.json", "plan-done.json", "foods.json", "water.json", "weights.json",
                                         "goals.json", "fasts.json", "home.json"]
    private static let keyPrefixes = ["xp.", "adv.", "zeus.", "feed.", "run.", "backup.auto", "fluselo.", "recents"]
    private static let excludedKeys: Set<String> = ["zeus.claudeKey", "zeus.onboarded"]

    @Published var remoteFound: Date?   // Sicherung auf dem Server, die dieses iPhone noch nicht kennt
    private var docs: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    private var uid: String? { Cloud.shared.session?.userID }
    private func objectPath(_ name: String) -> String? { uid.map { "/storage/v1/object/backups/\($0)/\(name)" } }
    private var path: String? { objectPath("digifit-backup.json") }
    /// Dieses iPhone darf die Sicherung dieses Kontos überschreiben (nach Prüfung oder Entscheidung)
    private var deviceOK: Bool {
        get { uid.map { UserDefaults.standard.bool(forKey: "backup.ok.\($0)") } ?? false }
        set { if let uid { UserDefaults.standard.set(newValue, forKey: "backup.ok.\(uid)") } }
    }

    /// Beim Öffnen der App: sichern, wenn die letzte Sicherung älter als ein Tag ist
    func autoIfDue() {
        guard auto, Cloud.shared.loggedIn, Pro.shared.isPro, Consent.shared.health, !UserDefaults.standard.bool(forKey: "screenshots") else { return }
        if deviceOK, let l = last, Date().timeIntervalSince(l) < 86_400 { return }
        Task { await backupNow(automatic: true) }
    }

    /// Prüft, ob auf dem Server schon eine Sicherung liegt (Datum), nil = keine
    private func remoteDate() async throws -> Date?? {
        guard let path else { return nil }
        do {
            let d = try await Cloud.shared.rawData(path.replacingOccurrences(of: "/object/", with: "/object/authenticated/"), method: "GET")
            let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
            return .some((o?["created"] as? String).flatMap { ISO8601DateFormatter().date(from: $0) })
        } catch {
            let m = error.localizedDescription.lowercased()
            if m.contains("not found") || m.contains("not_found") || m.contains("404") { return .none }
            throw error
        }
    }

    func backupNow(automatic: Bool = false, replace: Bool = false) async {
        guard let path else { status = "Bitte zuerst anmelden."; return }
        guard Pro.shared.isPro else { status = "Die Cloud-Sicherung gehört zu DigiFit Pro."; return }
        guard Consent.shared.allowsUpload() else { status = "Ohne deine Einwilligung wird nichts hochgeladen (Mehr › Datenschutz)."; return }
        if busy || restoring { return }
        busy = true; defer { busy = false }
        // Erste Sicherung von diesem iPhone: nie still eine vorhandene Sicherung überschreiben
        if !deviceOK && !replace {
            do {
                if let found = try await remoteDate() {
                    remoteFound = found ?? Date.distantPast
                    status = "Auf dem Server liegt schon eine Sicherung. Bitte wähle: wiederherstellen oder durch dieses iPhone ersetzen."
                    if automatic { Router.shared.flash("Sicherung gefunden: unter Mehr › Sicherung wiederherstellen") }
                    return
                }
            } catch {
                status = "Sicherung nicht möglich: \(error.localizedDescription)"; return
            }
        }
        var files: [String: String] = [:]
        for n in Self.allowedFiles {
            if let d = try? Data(contentsOf: docs.appendingPathComponent(n)) { files[n] = d.base64EncodedString() }
        }
        var prefs: [String: Any] = [:]
        for (k, v) in UserDefaults.standard.dictionaryRepresentation()
        where Self.keyPrefixes.contains(where: { k.hasPrefix($0) }) && !Self.excludedKeys.contains(k) {
            if JSONSerialization.isValidJSONObject([v]) { prefs[k] = v }
        }
        let body: [String: Any] = ["version": 2, "created": ISO8601DateFormatter().string(from: Date()), "files": files, "prefs": prefs]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { status = "Sicherung fehlgeschlagen."; return }
        do {
            // Vorherigen Stand als zweite Sicherung behalten
            if let uid {
                _ = try? await Cloud.shared.raw("/storage/v1/object/backups", method: "DELETE", body: ["prefixes": ["\(uid)/digifit-backup-vorher.json"]])
                _ = try? await Cloud.shared.raw("/storage/v1/object/copy", method: "POST",
                                                body: ["bucketId": "backups", "sourceKey": "\(uid)/digifit-backup.json", "destinationKey": "\(uid)/digifit-backup-vorher.json"])
            }
            _ = try await Cloud.shared.rawData(path, method: "POST", data: data, headers: ["x-upsert": "true", "Content-Type": "application/json"])
            deviceOK = true; remoteFound = nil
            last = Date(); UserDefaults.standard.set(last, forKey: "backup.last")
            status = "Gesichert: \(files.count) Dateien, \(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file))."
        } catch {
            status = "Sicherung fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    /// Nach dem Wiederherstellen keine Sicherung, bis die App neu gestartet ist
    @Published private(set) var restoring = false

    /// Stellt die Sicherung wieder her. Danach App neu starten.
    func restore(previous: Bool = false) async -> Bool {
        guard let path = objectPath(previous ? "digifit-backup-vorher.json" : "digifit-backup.json") else { status = "Bitte zuerst anmelden."; return false }
        busy = true; defer { busy = false }
        do {
            let d = try await Cloud.shared.rawData(path.replacingOccurrences(of: "/object/", with: "/object/authenticated/"), method: "GET")
            guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let files = o["files"] as? [String: String] else {
                status = "Keine gültige Sicherung gefunden."; return false
            }
            restoring = true
            Storage.frozen = true
            for (n, b64) in files where Self.allowedFiles.contains(n) {
                if let data = Data(base64Encoded: b64) { try? data.write(to: docs.appendingPathComponent(n), options: .atomic) }
            }
            for (k, v) in (o["prefs"] as? [String: Any]) ?? [:]
            where Self.keyPrefixes.contains(where: { k.hasPrefix($0) }) && !Self.excludedKeys.contains(k) {
                UserDefaults.standard.set(v, forKey: k)
            }
            deviceOK = true; remoteFound = nil
            status = "Wiederhergestellt (\(files.count) Dateien). Bitte DigiFit jetzt ganz schließen und neu öffnen. Bis dahin speichert die App nichts, damit nichts überschrieben wird."
            return true
        } catch {
            status = "Wiederherstellen fehlgeschlagen: \(error.localizedDescription)"
            return false
        }
    }

    /// Vor dem Löschen des Kontos: beide Sicherungsdateien entfernen
    func deleteRemote() async throws {
        guard let uid else { return }
        _ = try await Cloud.shared.raw("/storage/v1/object/backups", method: "DELETE",
                                       body: ["prefixes": ["\(uid)/digifit-backup.json", "\(uid)/digifit-backup-vorher.json"]])
    }
}

struct BackupView: View {
    @ObservedObject private var b = Backup.shared
    @ObservedObject private var cloud = Cloud.shared
    @Environment(\.palette) var pal
    @State private var confirm = false
    @State private var confirmPrev = false
    @State private var replaceConfirm = false

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Panel {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Automatische Datensicherung", systemImage: "arrow.clockwise.icloud.fill").font(.system(size: TextScale.f * 17, weight: .semibold)).foregroundColor(Palette.text)
                            Text("Einmal am Tag sichert DigiFit deine Daten (Messwerte der Uhr, Trainings, Rekorde, Kraft-Logbuch, Pläne, Essen, Wasser, Gewicht, Ziele, Startseite, Level) auf deinen eigenen DigiFit-Server. Nur du kommst daran. Zyklus, Stimmung, Medikamente, das Blutdruck-Tagebuch, Laborwerte, Blutzucker und der Coach-Verlauf bleiben nur auf dem iPhone. Der vorherige Stand wird zusätzlich aufbewahrt.")
                                .font(.system(size: TextScale.f * 14)).foregroundColor(Palette.dim)
                            Toggle("Automatisch sichern", isOn: $b.auto).tint(pal.accent).foregroundColor(Palette.text)
                            Text(b.last.map { "Letzte Sicherung: \($0.formatted(.dateTime.day().month().hour().minute()))" } ?? "Noch keine Sicherung")
                                .font(.system(size: TextScale.f * 13, weight: .medium)).foregroundColor(Palette.dim)
                        }
                    }
                    if let f = b.remoteFound {
                        Panel {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Sicherung auf dem Server gefunden", systemImage: "exclamationmark.icloud.fill").font(.system(size: TextScale.f * 16, weight: .semibold)).foregroundColor(Palette.amber)
                                Text(f == .distantPast ? "Es liegt schon eine Sicherung für dein Konto vor." : "Es liegt eine Sicherung vom \(f.formatted(.dateTime.day().month().year().hour().minute())) vor.")
                                    .font(.system(size: TextScale.f * 14)).foregroundColor(Palette.text)
                                Button("Wiederherstellen") { Task { _ = await b.restore() } }.buttonStyle(HUDButtonStyle(filled: true))
                                Button("Durch dieses iPhone ersetzen") { replaceConfirm = true }.buttonStyle(HUDButtonStyle())
                            }
                        }
                    }
                    if !cloud.loggedIn {
                        Text("Zum Sichern bitte zuerst anmelden.").font(.system(size: TextScale.f * 15)).foregroundColor(Palette.amber)
                        Button("Zum Konto") { Router.shared.open(.konto) }.buttonStyle(HUDButtonStyle(filled: true))
                    } else {
                        Button(b.busy ? "…" : "Jetzt sichern") { Task { await b.backupNow() } }.buttonStyle(HUDButtonStyle(filled: true)).disabled(b.busy)
                        Button("Wiederherstellen") { confirm = true }.buttonStyle(HUDButtonStyle()).disabled(b.busy)
                        Button("Vorherige Sicherung wiederherstellen") { confirmPrev = true }.buttonStyle(HUDButtonStyle()).disabled(b.busy)
                    }
                    if !b.status.isEmpty { Text(b.status).font(.system(size: TextScale.f * 14)).foregroundColor(Palette.green) }
                    Text("Zusätzlich sind deine Daten im normalen iPhone-Backup (iCloud oder Computer) enthalten.")
                        .font(.system(size: TextScale.f * 12)).foregroundColor(Palette.dim)
                }
                .padding(16).padding(.bottom, 60)
            }
        }
        .navigationTitle("Datensicherung")
        .confirmationDialog("Sicherung wiederherstellen? Die Daten auf diesem iPhone werden durch die Sicherung ersetzt.", isPresented: $confirm, titleVisibility: .visible) {
            Button("Wiederherstellen", role: .destructive) { Task { _ = await b.restore() } }
        }
        .confirmationDialog("Die vorletzte Sicherung wiederherstellen? Die Daten auf diesem iPhone werden ersetzt.", isPresented: $confirmPrev, titleVisibility: .visible) {
            Button("Vorherige wiederherstellen", role: .destructive) { Task { _ = await b.restore(previous: true) } }
        }
        .confirmationDialog("Die Sicherung auf dem Server durch den Stand dieses iPhones ersetzen? Der alte Stand bleibt als „vorherige Sicherung“ erhalten.", isPresented: $replaceConfirm, titleVisibility: .visible) {
            Button("Ersetzen", role: .destructive) { Task { await b.backupNow(replace: true) } }
        }
    }
}

// MARK: - Schriftgröße und Kontrast

enum TextScale {
    static var big: Bool { UserDefaults.standard.bool(forKey: "zeus.bigText") }
    static var contrast: Bool { UserDefaults.standard.bool(forKey: "zeus.contrast") }
    static var f: CGFloat { big ? 1.18 : 1 }
}

// MARK: - Kurze Einführung beim ersten Start

struct OnboardingView: View {
    @Environment(\.palette) var pal
    @AppStorage("zeus.onboarded") private var onboarded = false
    @AppStorage("zeus.design") private var design = AppDesign.glas.rawValue
    @AppStorage("zeus.bigText") private var big = false
    @State private var step = 0

    private let pages: [(String, String, String)] = [
        ("heart.fill", "Willkommen bei DigiFit", "Deine Uhr, dein Training, dein Essen und dein Coach in einer App. Das Herz auf der Startseite schlägt mit deinem Puls."),
        ("applewatch", "Uhr verbinden", "Tippe unten auf „Mehr“, dann auf „Uhr & Live-Werte“. Dort steht Schritt für Schritt, wie du die Uhr verbindest."),
        ("heart.text.square.fill", "Apple Health", "DigiFit schreibt Puls, Schlaf, Schritte und Trainings in Apple Health und liest frühere Daten, wenn du es erlaubst. Alles bleibt auf deinem iPhone."),
        ("apps.iphone", "Startseite wie beim iPhone", "Lange auf ein Symbol drücken → „Bearbeiten“. Dann verschieben, Ordner bilden, Widgets hinzufügen. Wischen wechselt die Seite."),
        ("hand.tap.fill", "Herz-Knopf unten", "Einmal tippen bringt dich nach Hause. Doppelt tippen zeigt alles, was du zuletzt offen hattest."),
        ("paintbrush.fill", "Dein Look", "Such dir ein Design aus. Du kannst es später unter Mehr › Aussehen ändern."),
    ]

    var body: some View {
        ZStack {
            HUDBackground()
            VStack(spacing: 22) {
                HStack { Spacer(); if step < pages.count - 1 { Button("Überspringen") { onboarded = true }.foregroundColor(Palette.dim) } }
                Spacer()
                let p = pages[step]
                Image(systemName: p.0).font(.system(size: TextScale.f * 70, weight: .semibold)).foregroundColor(pal.accent)
                    .frame(width: 140, height: 140).background(GlassBackground(shape: RoundedRectangle(cornerRadius: 36, style: .continuous)))
                Text(p.1).font(.system(size: TextScale.f * 28, weight: .bold)).foregroundColor(Palette.text).multilineTextAlignment(.center)
                Text(p.2).font(.system(size: TextScale.f * 17)).foregroundColor(Palette.dim).multilineTextAlignment(.center).padding(.horizontal, 10)
                if step == pages.count - 1 {
                    HStack(spacing: 10) {
                        ForEach(AppDesign.allCases) { d in
                            Button(d.label.replacingOccurrences(of: "Schlicht ", with: "")) { design = d.rawValue }
                                .font(.system(size: TextScale.f * 13, weight: .semibold)).padding(.horizontal, 10).frame(height: 34)
                                .background(Capsule().fill(design == d.rawValue ? pal.accent : Color.white.opacity(0.12)))
                                .foregroundColor(design == d.rawValue ? .white : Palette.text)
                        }
                    }
                    Toggle("Größere Schrift", isOn: $big).tint(pal.accent).foregroundColor(Palette.text).padding(.horizontal, 30)
                }
                Spacer()
                HStack(spacing: 8) {
                    ForEach(pages.indices, id: \.self) { i in Circle().fill(Palette.text.opacity(i == step ? 0.95 : 0.3)).frame(width: 7, height: 7) }
                }
                Button(step == pages.count - 1 ? "Los geht's" : "Weiter") {
                    if step == pages.count - 1 { onboarded = true } else { withAnimation { step += 1 } }
                }
                .buttonStyle(HUDButtonStyle(filled: true))
            }
            .padding(24)
        }
    }
}
