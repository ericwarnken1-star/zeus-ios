import Foundation

func check(_ ok: Bool, _ s: String) { if !ok { print("FEHLER:", s); exit(1) } }
let json = #"{"id":"t","nr":1001,"category":"uhr","subject":"Uhr","status":"answered","updated_at":"2026-12-28T12:00:00.123456+00:00","unread":true,"messages":[{"id":1,"author":"user","body":"Hallo","files":[{"path":"u/t/a.mp4","name":"a.mp4","type":"video/mp4","size":9},{"name":"ohne Pfad"}],"at":"2026-12-28T12:00:00+00:00"},{"author":"team"}]}"#
let o = try! JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]
let t = SupportTicket(o)!
check(t.nr == 1001 && t.kind == "Uhr und Geräte" && t.statusText == "Beantwortet" && t.unread, "Ticket")
check(t.updated.timeIntervalSince1970 == 1_798_459_200, "Zeit mit Nachkommastellen: \(t.updated.timeIntervalSince1970)")
check(t.messages.count == 2 && t.messages[0].files.count == 1 && t.messages[0].files[0].video && t.messages[1].body.isEmpty, "Nachrichten")
check(SupportTicket(["nr": 1]) == nil, "ohne Kennung")
// Der Server verlangt <Konto>/<Ticket>/<Datei>.<Endung> in Kleinbuchstaben
let p = SupportRules.path(user: "ABCDEF00-0000-4000-8000-000000000001", ticket: UUID().uuidString, file: UUID().uuidString, ext: "MOV")
check(p.range(of: "^[0-9a-f-]{36}/[0-9a-f-]{36}/[0-9a-f-]{36}\\.mov$", options: .regularExpression) != nil, "Pfad \(p)")
check(SupportRules.chatText([(true, "Hallo"), (false, "Hi"), (true, "")]) == "Ich: Hallo\n\nKI: Hi\n\nIch: (Anhang)", "Gespräch")
check(SupportRules.chatText([(true, String(repeating: "a", count: 20_000)), (false, "Ende")]).hasSuffix("KI: Ende"), "Ende bleibt")
check(SupportRules.body(summary: "", questions: ["a", "", "b"]) == "a\nb" && SupportRules.body(summary: "s", questions: ["a"]) == "s", "Beschreibung")
print("Support in Ordnung")
