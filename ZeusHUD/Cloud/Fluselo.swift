import SwiftUI

/// Verbindung mit Fluselo: Fluselo bekommt nur eine Tageszusammenfassung (Schlaf, Ruhepuls, Schritte, Trainingsminuten), nie Rohdaten.
struct FluseloLinkView: View {
    @ObservedObject private var cloud = Cloud.shared
    @Environment(\.palette) var pal
    @AppStorage("fluselo.url") private var fluseloURL = "https://fluselo.netlify.app/"
    @State private var link: (created: Date?, used: Date?)? = nil
    @State private var checked = false
    @State private var offline = false
    @State private var consent = false
    @State private var code = ""
    @State private var msg = ""
    @State private var busy = false

    var body: some View {
        ZStack {
            HUDBackground()
            GuideScroll {
                VStack(alignment: .leading, spacing: 12) {
                    PhotoSpace(.freunde)
                    GuideCard("fluselo")
                    Panel {
                        VStack(alignment: .leading, spacing: 6) {
                            Label2(text: "Was Fluselo bekommt")
                            Text("Nur eine Tageszusammenfassung: Schlafdauer und Tiefschlaf, Aufwachzeit, Ruhepuls, Schritte heute und gestern, Trainingsminuten und ein Vorschlag, wie voll dein Tag sein darf. Keine einzelnen Messwerte, kein Standort. Zutaten aus dem Essensplan nur, wenn du das auf der Einkaufsliste einschaltest.")
                                .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                            Text("Du kannst die Verbindung jederzeit trennen. Dann bekommt Fluselo sofort nichts mehr.")
                                .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                        }
                    }
                    if !cloud.loggedIn {
                        Text("Melde dich zuerst an. Fluselo liest die Zusammenfassung von deinem DigiFit-Server.")
                            .font(HUDFont.body(15)).foregroundColor(Palette.amber)
                        NavigationLink("Zum Konto") { AccountView() }.buttonStyle(HUDButtonStyle(filled: true))
                    } else {
                        status
                        if let l = link, l.created != nil {
                            AskButton(title: "Von Fluselo trennen?", text: "Fluselo bekommt dann keine Tageszusammenfassung mehr. Du kannst dich jederzeit neu verbinden.", yes: "Trennen") { Task { await revoke() } } label: { Text("Verbindung trennen") }.buttonStyle(HUDButtonStyle(active: true))
                            Button("Neuen Code erzeugen") { askConnect() }.buttonStyle(HUDButtonStyle())
                        } else if offline {
                            Button("Noch einmal versuchen") { Task { await load() } }.buttonStyle(HUDButtonStyle())
                        } else {
                            Toggle(isOn: $consent) {
                                Text("Ich bin einverstanden, dass Fluselo diese Tageszusammenfassung abrufen darf.").font(HUDFont.body(15))
                            }.tint(pal.accent)
                            Button(busy ? "Einen Moment …" : "Mit Fluselo verbinden") { askConnect() }
                                .buttonStyle(HUDButtonStyle(filled: true)).disabled(!consent || busy)
                        }
                        if !code.isEmpty {
                            Panel {
                                VStack(alignment: .leading, spacing: 6) {
                                    Label2(text: "Verknüpfungs-Code (nur einmal sichtbar)")
                                    Text(code).font(HUDFont.mono(11)).textSelection(.enabled)
                                    Text("Derselbe Code gilt auch für unsere App „Die Zentrale“. Wer ihn hat, kann die Zusammenfassung lesen. Gib ihn deshalb nur in diesen beiden Apps ein.")
                                        .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                                    Button("Code kopieren") { UIPasteboard.general.string = code; msg = "Code kopiert. Füge ihn in Fluselo ein (Profil › DigiFit)." }
                                        .buttonStyle(HUDButtonStyle())
                                }
                            }
                        }
                        Label2(text: "Fluselo-Adresse")
                        TextField("https://…", text: $fluseloURL).textFieldStyle(HUDFieldStyle())
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        Text("Wenn die Adresse eingetragen ist, öffnet DigiFit Fluselo nach dem Verbinden direkt. Sonst Code kopieren und in Fluselo einfügen.")
                            .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    }
                    if !msg.isEmpty { Text(msg).font(HUDFont.body(14)).foregroundColor(Palette.green) }
                }
                .padding(16)
            }
        }
        .navigationTitle("Fluselo")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    @ViewBuilder private var status: some View {
        Panel {
            VStack(alignment: .leading, spacing: 4) {
                Label2(text: "Status")
                if !checked { ProgressView().tint(pal.accent) }
                else if let l = link, let c = l.created {
                    Label("Verbunden seit \(c.formatted(.dateTime.day().month().year()))", systemImage: "checkmark.circle.fill").font(HUDFont.body(16, bold: true)).foregroundColor(Palette.green)
                    Text(l.used.map { "Zuletzt abgerufen: \($0.formatted(.dateTime.day().month().hour().minute()))" } ?? "Fluselo hat noch nichts abgerufen.")
                        .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                } else if offline {
                    Text("Der Server ist gerade nicht erreichbar. Prüf deine Internetverbindung.").font(HUDFont.body(15)).foregroundColor(Palette.amber)
                } else {
                    Text("Nicht verbunden").font(HUDFont.body(16, bold: true))
                }
            }
        }
    }

    private func load() async {
        defer { checked = true }
        guard cloud.loggedIn else { link = nil; offline = false; return }
        // Ohne Antwort ist offen, ob die Verbindung besteht. Dann bleibt der letzte Stand stehen.
        guard let d = try? await cloud.raw("/rest/v1/app_links?app=eq.wusel&revoked_at=is.null&select=created_at,last_used_at&order=created_at.desc&limit=1"),
              let rows = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] else { offline = true; return }
        offline = false
        UserDefaults.standard.set(!rows.isEmpty, forKey: "cloud.fluselo")
        guard let r = rows.first else { link = nil; return }
        link = ((r["created_at"] as? String).flatMap(Social.date), (r["last_used_at"] as? String).flatMap(Social.date))
    }

    /// Ohne gespeicherte Werte hätte Fluselo nichts zum Lesen, deshalb zuerst die Einwilligung dafür
    private func askConnect() { Consent.shared.withHealth { Task { await connect() } } }

    private func connect() async {
        busy = true; defer { busy = false }
        do {
            let d = try await cloud.raw("/rest/v1/rpc/create_app_link", method: "POST", body: ["p_app": "wusel"])
            let tok = (try? JSONSerialization.jsonObject(with: d, options: .fragmentsAllowed)) as? String
                ?? String(data: d, encoding: .utf8)?.trimmingCharacters(in: CharacterSet(charactersIn: "\"\n "))
            guard let tok, tok.hasPrefix("dfl_") else { msg = "Unerwartete Antwort vom Server."; return }
            code = tok
            msg = "Verbunden."
            UserDefaults.standard.set(true, forKey: "cloud.fluselo")
            // Werte gleich mitsichern, damit Fluselo sofort etwas zum Lesen hat
            if let w = WatchManager.current { Task { await cloud.sync(history: w.history, live: w.live) } }
            let base = fluseloURL.trimmingCharacters(in: .whitespaces)
            if base.hasPrefix("https://"), let u = URL(string: base.replacingOccurrences(of: "#.*$", with: "", options: .regularExpression) + "#digifit=" + tok) {
                await UIApplication.shared.open(u)
            }
            await load()
        } catch {
            msg = "Verbinden fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    private func revoke() async {
        do {
            _ = try await cloud.raw("/rest/v1/rpc/revoke_app_link", method: "POST", body: ["p_app": "wusel"])
            try? await MealShare.shared.stop()
            UserDefaults.standard.set(false, forKey: "cloud.fluselo")
            link = nil; code = ""; msg = "Getrennt. Fluselo bekommt keine Werte mehr."
        } catch {
            msg = "Trennen hat nicht geklappt, Fluselo kann noch lesen: \(error.localizedDescription)"
        }
        await load()
    }
}
