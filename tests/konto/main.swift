import Foundation

func check(_ what: String, _ ok: Bool) { if !ok { print("FEHLER: \(what)"); exit(1) } }
typealias R = AccountRules
for t in [" @Ben_99 ", "ben_99", "https://ericwarnken1-star.github.io/zeus-ios/app/#freund=ben_99", R.inviteText("ben_99")] { check("friendName \(t)", R.friendName(t) == "ben_99") }
check("ohne E-Mail", R.gap(email: "anna", password: "12345678", fresh: false) == "Bitte gib deine E-Mail-Adresse ein.")
check("ohne Passwort", R.gap(email: "a@b.de", password: "", fresh: false) == "Bitte gib dein Passwort ein.")
check("alt darf kurz sein", R.gap(email: " a@b.de ", password: "123456", fresh: false) == nil)
check("neu mindestens 8", R.gap(email: "a@b.de", password: "1234567", fresh: true) == "Das Passwort braucht mindestens 8 Zeichen.")
check("neu mit 8", R.gap(email: "a@b.de", password: "12345678", fresh: true) == nil)
print("Konto: 9 Fälle in Ordnung")
