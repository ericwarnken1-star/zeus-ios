import SwiftUI

/// Anmelden, Konto erstellen und Passwort zurücksetzen. Meldungen stehen direkt über dem Knopf.
struct LoginPanel: View {
    /// Läuft nach jeder erfolgreichen Anmeldung
    let done: () async -> Void
    @ObservedObject private var cloud = Cloud.shared
    @Environment(\.palette) var pal
    @State private var fresh = false
    @State private var email = ""
    @State private var password = ""
    @State private var show = false

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                if let w = cloud.waiting { mail(w) } else { form }
                LegalLinks()
            }
        }
    }

    @ViewBuilder private var form: some View {
        Segmented(options: [(false, "Anmelden"), (true, "Konto erstellen")], selection: Binding(get: { fresh }, set: { fresh = $0; cloud.status = "" }))
        Text(fresh ? "Kostenlos. Damit kannst du den Coach fragen und DigiFit mit Fluselo verbinden, \(Pro.salesEnabled ? "mit Pro auch " : "")deine Daten sichern und Freunde hinzufügen."
             : "Gleiches Konto wie in der Android-App, im Browser und in Fluselo.")
            .font(HUDFont.body(13)).foregroundColor(Palette.dim)
        TextField("E-Mail", text: $email).textContentType(.emailAddress).keyboardType(.emailAddress)
            .textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(HUDFieldStyle())
            .onChange(of: email) { _ in cloud.status = "" }
        HStack(spacing: 8) {
            Group {
                let hint = fresh ? "Passwort (mind. \(AccountRules.minPassword) Zeichen)" : "Passwort"
                if show { TextField(hint, text: $password).textInputAutocapitalization(.never).autocorrectionDisabled() } else { SecureField(hint, text: $password) }
            }
            .textContentType(fresh ? .newPassword : .password).textFieldStyle(HUDFieldStyle()).submitLabel(.go).onSubmit { go(create: fresh) }
            .onChange(of: password) { _ in cloud.status = "" }
            Button { show.toggle() } label: {
                Image(systemName: show ? "eye.slash" : "eye").font(.system(size: 17)).foregroundColor(pal.accent).frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(PressScale()).accessibilityLabel(show ? "Passwort verbergen" : "Passwort zeigen")
        }
        note
        Button(cloud.busy ? "Einen Moment …" : fresh ? "Konto erstellen" : "Anmelden") { go(create: fresh) }
            .buttonStyle(HUDButtonStyle(filled: true)).disabled(cloud.busy)
        if fresh {
            Text("Mit der Registrierung akzeptierst du die AGB und hast die Datenschutzerklärung gelesen. Gesundheitsdaten lädt die App erst hoch, wenn du extra zustimmst.")
                .font(HUDFont.body(13)).foregroundColor(Palette.dim)
        } else {
            link("Passwort vergessen?") {
                if let g = AccountRules.gap(email: email, password: "x", fresh: false) { cloud.status = g } else { Task { await cloud.resetPassword(email: email) } }
            }
        }
    }

    /// Konto ist angelegt, es fehlt nur noch der Link aus der E-Mail
    @ViewBuilder private func mail(_ w: Cloud.Waiting) -> some View {
        Label2(text: "Fast geschafft")
        Text("Schau in dein Postfach").font(HUDFont.display(20)).foregroundColor(Palette.text)
        Text("Wir haben eine E-Mail an \(w.mail) geschickt. Tipp auf den Link darin und melde dich dann hier an. Nichts da? Sieh auch im Spam-Ordner nach.")
            .font(HUDFont.body(15)).foregroundColor(Palette.text)
        note
        Button(cloud.busy ? "Einen Moment …" : "Link angetippt, jetzt anmelden") {
            if password.isEmpty { email = w.mail; fresh = false; cloud.status = ""; cloud.waiting = nil } else { go(create: false) }
        }.buttonStyle(HUDButtonStyle(filled: true)).disabled(cloud.busy)
        TimelineView(.periodic(from: .now, by: 1)) { t in
            let left = Int((60 - t.date.timeIntervalSince(w.sent)).rounded(.up))
            Button { Task { await cloud.resend() } } label: { Label(left > 0 ? "Noch einmal schicken in \(min(left, 60)) s" : "E-Mail noch einmal schicken", systemImage: "envelope") }
                .buttonStyle(HUDButtonStyle()).disabled(left > 0 || cloud.busy)
        }
        link("Andere E-Mail-Adresse nehmen") { cloud.status = ""; cloud.waiting = nil }
    }

    @ViewBuilder private var note: some View {
        if !cloud.status.isEmpty { Text(cloud.status).font(HUDFont.body(15)).foregroundColor(Palette.amber) }
    }

    private func link(_ t: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(t).font(HUDFont.body(14, bold: true)).foregroundColor(pal.accent).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(PressScale())
    }

    private func go(create: Bool) {
        if let g = AccountRules.gap(email: email, password: password, fresh: create) { cloud.status = g; return }
        guard !cloud.busy else { return }
        Task {
            if create { await cloud.signUp(email: email, password: password) } else { await cloud.signIn(email: email, password: password) }
            await done()
        }
    }
}
