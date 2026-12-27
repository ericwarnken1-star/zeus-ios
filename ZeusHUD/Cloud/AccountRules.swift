import Foundation

/// Regeln rund ums Konto, die auf iPhone, Android und im Browser gleich sind (geprüft in tests/konto)
enum AccountRules {
    static let site = "https://ericwarnken1-star.github.io/zeus-ios"

    /// So viele Zeichen braucht ein neues Passwort (wie auf der Seite passwort.html). Ältere Konten dürfen kürzere haben.
    static let minPassword = 8

    /// Was beim Anmelden (`fresh`: neues Konto) noch fehlt, oder nil, wenn alles da ist
    static func gap(email: String, password: String, fresh: Bool) -> String? {
        if email.trimmingCharacters(in: .whitespaces).range(of: "^\\S+@\\S+\\.\\S+$", options: .regularExpression) == nil { return "Bitte gib deine E-Mail-Adresse ein." }
        if password.isEmpty { return "Bitte gib dein Passwort ein." }
        if fresh && password.count < minPassword { return "Das Passwort braucht mindestens \(minPassword) Zeichen." }
        return nil
    }

    /// Benutzername aus „name“, „@name“ oder dem Link einer Einladung
    static func friendName(_ text: String) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let r = t.range(of: "freund=[a-z0-9_]{3,20}", options: .regularExpression) { return String(t[r].dropFirst(7)) }
        return t.hasPrefix("@") ? String(t.dropFirst()) : t
    }

    /// Einladung zum Verschicken; der Link öffnet DigiFit im Browser, dort steht der Name schon im Feld
    static func inviteText(_ username: String) -> String {
        "Lass uns bei DigiFit zusammen trainieren.\nMein Benutzername: \(username)\nIn der App: Konto › Freund hinzufügen\nOhne App im Browser: \(site)/app/#freund=\(username)"
    }
}
