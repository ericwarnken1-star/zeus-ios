import Foundation
import CryptoKit
import CommonCrypto

/// Verständliche Meldung, wenn eine Umzugsdatei nicht passt
struct TransferProblem: LocalizedError {
    let text: String
    init(_ text: String) { self.text = text }
    var errorDescription: String? { text }
}

/// Die Umzugsdatei: verschlüsselt mit dem Passwort des Nutzers. Aufbau auf Android (`cloud/Transfer.kt`) und iPhone gleich:
/// „DIGIFIT“, 1 Byte Fassung, 4 Byte Runden (Big Endian), 16 Byte Salz, 12 Byte Startwert, dann AES-256-GCM (Prüfsumme am Ende).
/// Der Schlüssel kommt aus PBKDF2-HMAC-SHA256 über das Passwort (ohne Leerzeichen am Rand, Unicode NFC, UTF-8), der Kopf ist mit abgesichert.
/// Darin steckt JSON, gepackt mit Deflate ohne Kopf: version, platform, created (Millisekunden), app, files {Name: Text}, prefs.
/// `prefs` ist je System anders: hier {"plist": Base64 einer Property List}, damit auch Datumswerte erhalten bleiben.
enum TransferFile {
    static let minPassword = 8
    static let maxFile = 100_000_000
    static let format: UInt8 = 1
    static let rounds: UInt32 = 600_000
    private static let magic = Data("DIGIFIT".utf8)
    private static let head = 7 + 1 + 4 + 16 + 12
    private static let damaged = "Die Datei ist beschädigt."

    struct Content {
        var created: Date
        var files: [String: String]
        var prefs: [String: Any]

        /// Was drin ist, in Worten: „112 Blutdruck-Messungen“
        var summary: [String] {
            TransferFile.counted.compactMap { file, one, many in
                guard let t = files[file], let n = ((try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [Any])?.count, n > 0 else { return nil }
                return n == 1 ? "1 \(one)" : "\(n.formatted(.number.locale(Locale(identifier: "de_DE")))) \(many)"
            }
        }
    }

    private static let counted = [
        ("workouts.json", "Training", "Trainings"), ("foods.json", "Essens-Eintrag", "Essens-Einträge"), ("weights.json", "Gewichtswert", "Gewichtswerte"),
        ("bp-diary.json", "Blutdruck-Messung", "Blutdruck-Messungen"), ("labs.json", "Laborbefund", "Laborbefunde"), ("glucose.json", "Zuckerwert", "Zuckerwerte"),
        ("meds.json", "Medikament", "Medikamente"), ("mood.json", "Stimmungs-Eintrag", "Stimmungs-Einträge"), ("measures.json", "Tag mit Körpermaßen", "Tage mit Körpermaßen"), ("recipes.json", "Rezept", "Rezepte"),
    ]

    /// Nur einfache Namen, damit eine fremde Datei nichts außerhalb des App-Ordners schreibt
    static func validName(_ n: String) -> Bool { n.range(of: "^[a-z0-9-]{1,40}\\.json\\z", options: .regularExpression) != nil }

    // MARK: Schreiben

    static func pack(_ c: Content, app: String) throws -> Data {
        let plist = try PropertyListSerialization.data(fromPropertyList: c.prefs, format: .binary, options: 0)
        return try JSONSerialization.data(withJSONObject: ["version": Int(format), "platform": "ios", "created": Int(c.created.timeIntervalSince1970 * 1000), "app": app,
                                                           "files": c.files, "prefs": ["plist": plist.base64EncodedString()]] as [String: Any])
    }

    static func seal(_ text: Data, password: String, rounds: UInt32 = TransferFile.rounds) throws -> Data {
        var h = magic
        h.append(format)
        withUnsafeBytes(of: rounds.bigEndian) { h.append(contentsOf: $0) }
        let salt = random(16), iv = random(12)
        h.append(salt); h.append(iv)
        let box = try AES.GCM.seal((text as NSData).compressed(using: .zlib) as Data, using: key(password, salt, rounds), nonce: AES.GCM.Nonce(data: iv), authenticating: h)
        return h + box.ciphertext + box.tag
    }

    private static func random(_ n: Int) -> Data {
        var g = SystemRandomNumberGenerator()
        return Data((0..<n).map { _ in UInt8.random(in: 0...255, using: &g) })
    }

    private static func key(_ password: String, _ salt: Data, _ rounds: UInt32) throws -> SymmetricKey {
        let pw = Array(password.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping.utf8).map { Int8(bitPattern: $0) }
        var out = [UInt8](repeating: 0, count: 32)
        guard CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pw, pw.count, [UInt8](salt), salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds, &out, 32) == kCCSuccess
        else { throw TransferProblem("Das Passwort ließ sich nicht verarbeiten.") }
        return SymmetricKey(data: out)
    }

    // MARK: Lesen

    /// Sieht am Anfang nach, ob es überhaupt eine Umzugsdatei ist, bevor jemand sein Passwort eintippt
    static func looksRight(_ d: Data) -> Bool { d.count > head + 16 && d.prefix(magic.count) == magic }

    static func unseal(_ file: Data, password: String) throws -> Data {
        let d = Data(file)   // zählt ab 0, auch wenn es ein Ausschnitt war
        guard looksRight(d) else { throw TransferProblem("Das ist keine Umzugsdatei von DigiFit.") }
        guard d[7] == format else { throw TransferProblem("Diese Datei kommt aus einer neueren DigiFit-Version. Bitte aktualisiere DigiFit zuerst.") }
        let rounds = d[8..<12].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        guard (100_000...5_000_000).contains(rounds) else { throw TransferProblem(damaged) }
        let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: d[28..<40]), ciphertext: d[head..<(d.count - 16)], tag: d.suffix(16))
        guard let plain = try? AES.GCM.open(box, using: key(password, Data(d[12..<28]), rounds), authenticating: d.prefix(head)) else {
            throw TransferProblem("Das Passwort stimmt nicht, oder die Datei ist beschädigt.")
        }
        guard let text = try? (plain as NSData).decompressed(using: .zlib) as Data else { throw TransferProblem(damaged) }
        return text
    }

    static func unpack(_ text: Data) throws -> Content {
        guard let o = (try? JSONSerialization.jsonObject(with: text)) as? [String: Any] else { throw TransferProblem(damaged) }
        guard (o["version"] as? Int ?? 0) <= Int(format) else { throw TransferProblem("Diese Datei kommt aus einer neueren DigiFit-Version. Bitte aktualisiere DigiFit zuerst.") }
        guard o["platform"] as? String == "ios" else {
            throw TransferProblem("Diese Datei kommt von einem Android-Handy. Der Umzug geht bisher nur von iPhone zu iPhone und von Android zu Android.")
        }
        let files = (o["files"] as? [String: String] ?? [:]).filter { validName($0.key) }
        guard !files.isEmpty else { throw TransferProblem("In dieser Datei sind keine Daten.") }
        let plist = ((o["prefs"] as? [String: Any])?["plist"] as? String).flatMap { Data(base64Encoded: $0) }
        let prefs = plist.flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) } as? [String: Any]
        return Content(created: Date(timeIntervalSince1970: (o["created"] as? Double ?? 0) / 1000), files: files, prefs: prefs ?? [:])
    }
}
