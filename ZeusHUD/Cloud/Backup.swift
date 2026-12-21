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

    private static let excluded: Set<String> = ["cycle.json"]
    private static let keyPrefixes = ["xp.", "adv.", "zeus.", "feed.", "run.", "backup.auto", "wusel.", "coach.", "recents"]

    private var docs: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    private var path: String? { Cloud.shared.session.map { "/storage/v1/object/backups/\($0.userID)/digifit-backup.json" } }

    /// Beim Öffnen der App: sichern, wenn die letzte Sicherung älter als ein Tag ist
    func autoIfDue() {
        guard auto, Cloud.shared.loggedIn, Pro.shared.isPro, Consent.shared.health, !UserDefaults.standard.bool(forKey: "screenshots") else { return }
        if let l = last, Date().timeIntervalSince(l) < 86_400 { return }
        Task { await backupNow() }
    }

    func backupNow() async {
        guard let path else { status = "Bitte zuerst anmelden."; return }
        guard Pro.shared.isPro else { status = "Die Cloud-Sicherung gehört zu DigiFit Pro."; return }
        guard Consent.shared.allowsUpload() else { status = "Ohne deine Einwilligung wird nichts hochgeladen (Mehr › Datenschutz)."; return }
        busy = true; defer { busy = false }
        var files: [String: String] = [:]
        let names = (try? FileManager.default.contentsOfDirectory(atPath: docs.path)) ?? []
        for n in names where n.hasSuffix(".json") && !Self.excluded.contains(n) {
            if let d = try? Data(contentsOf: docs.appendingPathComponent(n)) { files[n] = d.base64EncodedString() }
        }
        var prefs: [String: Any] = [:]
        for (k, v) in UserDefaults.standard.dictionaryRepresentation() where Self.keyPrefixes.contains(where: { k.hasPrefix($0) }) {
            if JSONSerialization.isValidJSONObject([v]) { prefs[k] = v }
        }
        let body: [String: Any] = ["version": 1, "created": ISO8601DateFormatter().string(from: Date()), "files": files, "prefs": prefs]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { status = "Sicherung fehlgeschlagen."; return }
        do {
            _ = try await Cloud.shared.rawData(path, method: "POST", data: data, headers: ["x-upsert": "true", "Content-Type": "application/json"])
            last = Date(); UserDefaults.standard.set(last, forKey: "backup.last")
            status = "Gesichert: \(files.count) Dateien, \(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file))."
        } catch {
            status = "Sicherung fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    /// Stellt die Sicherung wieder her. Danach App neu starten.
    func restore() async -> Bool {
        guard let path else { status = "Bitte zuerst anmelden."; return false }
        busy = true; defer { busy = false }
        do {
            let d = try await Cloud.shared.rawData(path.replacingOccurrences(of: "/object/", with: "/object/authenticated/"), method: "GET")
            guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let files = o["files"] as? [String: String] else {
                status = "Keine gültige Sicherung gefunden."; return false
            }
            for (n, b64) in files where n.hasSuffix(".json") && !n.contains("/") {
                if let data = Data(base64Encoded: b64) { try? data.write(to: docs.appendingPathComponent(n), options: .atomic) }
            }
            for (k, v) in (o["prefs"] as? [String: Any]) ?? [:] where Self.keyPrefixes.contains(where: { k.hasPrefix($0) }) {
                UserDefaults.standard.set(v, forKey: k)
            }
            status = "Wiederhergestellt (\(files.count) Dateien). Bitte DigiFit einmal ganz schließen und neu öffnen."
            return true
        } catch {
            status = "Wiederherstellen fehlgeschlagen: \(error.localizedDescription)"
            return false
        }
    }
}

struct BackupView: View {
    @ObservedObject private var b = Backup.shared
    @ObservedObject private var cloud = Cloud.shared
    @Environment(\.palette) var pal
    @State private var confirm = false

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Panel {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Automatische Datensicherung", systemImage: "arrow.clockwise.icloud.fill").font(.system(size: TextScale.f * 17, weight: .semibold)).foregroundColor(Palette.text)
                            Text("Einmal am Tag sichert DigiFit deine Daten (Training, Essen, Gewicht, Pläne, Startseite, Level …) auf deinen eigenen DigiFit-Server. Nur du kommst daran. Zyklus-Daten bleiben nur auf dem iPhone.")
                                .font(.system(size: TextScale.f * 14)).foregroundColor(Palette.dim)
                            Toggle("Automatisch sichern", isOn: $b.auto).tint(pal.accent).foregroundColor(Palette.text)
                            Text(b.last.map { "Letzte Sicherung: \($0.formatted(.dateTime.day().month().hour().minute()))" } ?? "Noch keine Sicherung")
                                .font(.system(size: TextScale.f * 13, weight: .medium)).foregroundColor(Palette.dim)
                        }
                    }
                    if !cloud.loggedIn {
                        Text("Zum Sichern bitte zuerst anmelden.").font(.system(size: TextScale.f * 15)).foregroundColor(Palette.amber)
                        Button("ZUM KONTO") { Router.shared.open(.konto) }.buttonStyle(HUDButtonStyle(filled: true))
                    } else {
                        Button(b.busy ? "…" : "JETZT SICHERN") { Task { await b.backupNow() } }.buttonStyle(HUDButtonStyle(filled: true)).disabled(b.busy)
                        Button("WIEDERHERSTELLEN") { confirm = true }.buttonStyle(HUDButtonStyle()).disabled(b.busy)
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
        ("applewatch", "Uhr verbinden", "Tippe oben links auf „Uhr“. DigiFit sucht deine Zeus 2.0 per Bluetooth. Bestätige die Kopplung auf der Uhr."),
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
                Text(p.1).font(.system(size: TextScale.f * 28, weight: .bold, design: .rounded)).foregroundColor(Palette.text).multilineTextAlignment(.center)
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
                Button(step == pages.count - 1 ? "LOS GEHT'S" : "WEITER") {
                    if step == pages.count - 1 { onboarded = true } else { withAnimation { step += 1 } }
                }
                .buttonStyle(HUDButtonStyle(filled: true))
            }
            .padding(24)
        }
    }
}
