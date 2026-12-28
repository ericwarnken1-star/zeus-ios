import Foundation

// Support: was der Server über Tickets sagt. Gleiche Regeln wie Android (cloud/Support.kt) und Web (js/ui-support.js), geprüft von tests/support.

struct SupportFile: Hashable { let path: String, name: String, type: String; var video: Bool { type.hasPrefix("video/") } }
struct SupportMessage: Hashable { let author: String, body: String, files: [SupportFile], at: Date }

struct SupportTicket: Identifiable, Hashable {
    let id: String, nr: Int, category: String, subject: String
    var status: String
    let updated: Date
    var unread: Bool
    let messages: [SupportMessage]

    static let kinds: [(String, String)] = [("uhr", "Uhr und Geräte"), ("konto", "Konto"), ("abo", "Abo und Bezahlen"), ("fehler", "Fehler in der App"), ("frage", "Frage"), ("idee", "Idee")]
    var kind: String { Self.kinds.first { $0.0 == category }?.1 ?? "Frage" }
    var statusText: String { status == "answered" ? "Beantwortet" : status == "closed" ? "Erledigt" : "Wir kümmern uns" }

    init?(_ o: [String: Any]) {
        guard let id = o["id"] as? String else { return nil }
        self.id = id; nr = o["nr"] as? Int ?? 0; category = o["category"] as? String ?? "frage"; subject = o["subject"] as? String ?? ""
        status = o["status"] as? String ?? "open"; updated = Self.date(o["updated_at"]); unread = o["unread"] as? Bool ?? false
        messages = (o["messages"] as? [[String: Any]] ?? []).map { m in
            SupportMessage(author: m["author"] as? String ?? "team", body: m["body"] as? String ?? "",
                           files: (m["files"] as? [[String: Any]] ?? []).compactMap { f in (f["path"] as? String).map { SupportFile(path: $0, name: f["name"] as? String ?? "Anhang", type: f["type"] as? String ?? "") } }, at: Self.date(m["at"]))
        }
    }

    /// Postgres schreibt bis zu sechs Nachkommastellen, die ISO8601DateFormatter nicht liest
    static func date(_ v: Any?) -> Date {
        guard let s = v as? String else { return Date(timeIntervalSince1970: 0) }
        return ISO8601DateFormatter().date(from: s.replacingOccurrences(of: "\\.[0-9]+", with: "", options: .regularExpression)) ?? Date(timeIntervalSince1970: 0)
    }
}

enum SupportRules {
    static let maxFiles = 6
    /// Einwilligung im Formular und ihre Fassung, überall gleich (Android: Support.CONSENT, Web: SUPPORT_CONSENT)
    static let consentVersion = "2026-12-28"
    static let consent = "Ich willige ein, dass DigiFit meine Nachrichten und Anhänge in diesem Ticket speichert und liest, um mir zu helfen, auch wenn darin Angaben zu meiner Gesundheit stehen. Ich kann das Ticket jederzeit löschen."
    static let maxBytes = 50 * 1024 * 1024
    static let videos = ["mp4": "video/mp4", "m4v": "video/mp4", "mov": "video/quicktime", "webm": "video/webm", "3gp": "video/3gpp"]

    static func path(user: String, ticket: String, file: String, ext: String) -> String { "\(user)/\(ticket)/\(file).\(ext)".lowercased() }

    /// Gespräch als Text fürs Ticket, das Ende ist wichtiger als der Anfang
    static func chatText(_ l: [(mine: Bool, text: String)]) -> String {
        String(l.map { "\($0.mine ? "Ich" : "KI"): \($0.text.isEmpty ? "(Anhang)" : $0.text)" }.joined(separator: "\n\n").suffix(11_000))
    }

    /// Ohne Vorschlag der KI: die eigenen Fragen
    static func body(summary: String, questions: [String]) -> String {
        summary.isEmpty ? String(questions.filter { !$0.isEmpty }.joined(separator: "\n").prefix(4000)) : summary
    }
}
