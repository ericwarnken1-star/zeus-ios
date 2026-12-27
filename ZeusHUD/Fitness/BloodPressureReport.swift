import SwiftUI
import UserNotifications

// Blutdruck-Tagebuch: tägliche Erinnerung ans Messen und PDF für die Arztpraxis.
// Gleicher Aufbau wie unter Android (BpReminder.kt, BpReport.kt). Ohne Bewertung der Werte.

/// Liegt wie das Tagebuch nur auf dem iPhone: Schlüssel mit „bp.“ sind nicht in der Sicherung
@MainActor
final class BPReminder: ObservableObject {
    static let shared = BPReminder()
    nonisolated static let prefix = "zeus.bp."
    static let maxTimes = 6
    /// Morgens und abends
    static let standard = [8 * 60, 20 * 60]

    @Published private(set) var on: Bool
    /// Minuten seit Mitternacht
    @Published private(set) var minutes: [Int]
    @Published private(set) var denied = false

    private init() {
        let d = UserDefaults.standard
        on = d.bool(forKey: "bp.remind.on")
        let m = (d.array(forKey: "bp.remind.times") as? [Int] ?? []).filter { (0..<1440).contains($0) }
        minutes = m.isEmpty ? Self.standard : m
    }

    /// Ohne Uhrzeit gibt es keine Erinnerung
    func set(on: Bool, minutes m: [Int]) {
        let list = Array(Set(m).sorted().prefix(Self.maxTimes)), first = on && !self.on
        self.on = on && !list.isEmpty
        minutes = list.isEmpty ? Self.standard : list
        UserDefaults.standard.set(self.on, forKey: "bp.remind.on")
        UserDefaults.standard.set(minutes, forKey: "bp.remind.times")
        schedule()
        Task {
            if first { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) }
            await check()
        }
    }

    /// Sind Mitteilungen in den iPhone-Einstellungen ausgeschaltet?
    /// iOS verwirft Erinnerungen, die vor der Erlaubnis geplant werden. Fehlen welche, werden sie hier nachgeholt.
    func check() async {
        let c = UNUserNotificationCenter.current()
        let status = await c.notificationSettings().authorizationStatus
        denied = status == .denied
        guard on, status != .denied, status != .notDetermined else { return }
        let planned = await c.pendingNotificationRequests().filter { $0.identifier.hasPrefix(Self.prefix) }.count
        if on, planned != minutes.count { schedule() }
    }

    private func schedule() {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: (0..<Self.maxTimes).map { "\(Self.prefix)\($0)" })
        guard on else { return }
        for (i, m) in minutes.enumerated() {
            let n = UNMutableNotificationContent()
            n.title = "Blutdruck messen"
            n.body = "Setz dich vorher ein paar Minuten ruhig hin. Tippe hier, um die Werte einzutragen."
            n.sound = .default
            c.add(UNNotificationRequest(identifier: "\(Self.prefix)\(i)", content: n,
                                        trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: m / 60, minute: m % 60), repeats: true)))
        }
    }
}

// MARK: PDF (A4)

struct BPReport {
    private struct Row { let e: BPEntry; let note: [String]; let h: CGFloat }

    static let size = CGSize(width: 595, height: 842)
    private static let m: CGFloat = 42, head: CGFloat = 18, limit: CGFloat = 842 - 48, nextTable: CGFloat = 60
    private static let xTime: CGFloat = 128, xSys: CGFloat = 178, xDia: CGFloat = 238, xPulse: CGFloat = 304, xNote: CGFloat = 346
    private static let gray = UIColor(red: 95 / 255, green: 99 / 255, blue: 108 / 255, alpha: 1), rule = UIColor(red: 205 / 255, green: 208 / 255, blue: 214 / 255, alpha: 1)
    private static let blue = UIColor(red: 20 / 255, green: 70 / 255, blue: 160 / 255, alpha: 1), orange = UIColor(red: 205 / 255, green: 85 / 255, blue: 15 / 255, alpha: 1)

    private let list: [BPEntry]
    private let who: String
    private let notes: Bool
    private let now: Date
    private var pages: [[Row]] = [[]]
    var pageCount: Int { pages.count }

    init?(_ entries: [BPEntry], name: String, birth: String, notes withNotes: Bool, now: Date = Date()) {
        guard !entries.isEmpty else { return nil }
        list = entries.sorted { $0.date < $1.date }
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines), b = birth.trimmingCharacters(in: .whitespacesAndNewlines)
        who = [n, b.isEmpty ? "" : "geboren am \(b)"].filter { !$0.isEmpty }.joined(separator: ", ")
        notes = withNotes && entries.contains { !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        self.now = now
        var y = firstTable + Self.head
        for e in list {
            let t = e.note.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            let l = notes ? Self.wrap(t, Self.font(9), Self.size.width - Self.m - Self.xNote) : []
            let r = Row(e: e, note: l, h: CGFloat(max(1, l.count)) * 11 + 6)
            if y + r.h > Self.limit { pages.append([]); y = Self.nextTable + Self.head }
            pages[pages.count - 1].append(r)
            y += r.h
        }
    }

    /// Datei zum Teilen. Sie liegt nur im Zwischenspeicher der App.
    func write() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Blutdruck-Tagebuch.pdf")
        let f = UIGraphicsPDFRendererFormat()
        f.documentInfo = [kCGPDFContextTitle as String: "Blutdruck-Tagebuch", kCGPDFContextCreator as String: "DigiFit"]
        let d = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: Self.size), format: f).pdfData { c in
            for i in pages.indices { c.beginPage(); draw(i, c.cgContext) }
        }
        guard (try? d.write(to: url, options: [.atomic, .completeFileProtection])) != nil else { return nil }
        return url
    }

    /// Verlauf nur, wenn es mehr als eine Messung gibt
    private var firstTable: CGFloat { list.count > 1 ? 392 : 214 }

    private func draw(_ page: Int, _ c: CGContext) {
        let m = Self.m, w = Self.size.width, gray = Self.gray
        var y: CGFloat
        if page == 0 {
            Self.text("Blutdruck-Tagebuch", m, 62, Self.font(22, true))
            if !who.isEmpty { Self.text(who, m, 82, Self.font(11), fit: w - 2 * m) }
            let a = Self.day.string(from: list[0].date), b = Self.day.string(from: list[list.count - 1].date)
            Self.text(a == b ? "Messungen vom \(a)" : "Messungen vom \(a) bis \(b)", m, who.isEmpty ? 82 : 98, Self.font(11), gray)
            summary(c)
            if list.count > 1 { chart(c) }
            y = firstTable
        } else {
            Self.text(["Blutdruck-Tagebuch", who].filter { !$0.isEmpty }.joined(separator: " · "), m, 46, Self.font(10), gray, fit: w - 2 * m)
            y = Self.nextTable
        }
        for (t, x) in [("Datum", m), ("Uhrzeit", Self.xTime), ("Systolisch", Self.xSys), ("Diastolisch", Self.xDia), ("Puls", Self.xPulse)] {
            Self.text(t, x, y + 12, Self.font(9, true), gray)
        }
        if notes { Self.text("Notiz", Self.xNote, y + 12, Self.font(9, true), gray) }
        y += Self.head
        for r in pages[page] {
            Self.line(c, m, y, w - m, y)
            Self.text(Self.rowDay.string(from: r.e.date), m, y + 12, Self.font(10))
            Self.text(Self.clock.string(from: r.e.date), Self.xTime, y + 12, Self.font(10))
            Self.text("\(r.e.sys)", Self.xSys, y + 12, Self.font(10, true))
            Self.text("\(r.e.dia)", Self.xDia, y + 12, Self.font(10, true))
            Self.text(r.e.pulse.map(String.init) ?? "–", Self.xPulse, y + 12, Self.font(10))
            for (i, s) in r.note.enumerated() { Self.text(s, Self.xNote, y + 12 + CGFloat(i) * 11, Self.font(9)) }
            y += r.h
        }
        Self.line(c, m, y, w - m, y)
        Self.text("Selbst gemessene Werte, ohne Bewertung. Blutdruck in mmHg, Puls pro Minute. Erstellt mit DigiFit am \(Self.day.string(from: now)).", m, Self.size.height - 28, Self.font(8), gray)
        let s = "Seite \(page + 1) von \(pages.count)"
        Self.text(s, w - m - Self.width(s, Self.font(8)), Self.size.height - 28, Self.font(8), gray)
    }

    private func summary(_ c: CGContext) {
        let x: [CGFloat] = [Self.m, 200, 262, 372, 482], gray = Self.gray, right = Self.size.width - Self.m
        for (i, t) in ["Durchschnitt", "Anzahl", "Systolisch (von–bis)", "Diastolisch (von–bis)", "Puls"].enumerated() { Self.text(t, x[i], 126, Self.font(9, true), gray) }
        var y: CGFloat = 132
        let am = list.filter { Calendar.current.component(.hour, from: $0.date) < 12 }, pm = list.filter { Calendar.current.component(.hour, from: $0.date) >= 12 }
        for (t, l) in [("Alle Messungen", list), ("Vormittags (vor 12 Uhr)", am), ("Nachmittags und abends", pm)] {
            Self.line(c, Self.m, y, right, y)
            let s = BPStats(l)
            Self.text(t, x[0], y + 15, Self.font(10))
            Self.text("\(l.count)", x[1], y + 15, Self.font(10))
            for (i, v) in [(s?.sys, s?.sysRange), (s?.dia, s?.diaRange)].enumerated() {
                let vs = v.0.map(String.init) ?? "–"
                Self.text(vs, x[2 + i], y + 15, Self.font(12, true))
                if let r = v.1 { Self.text("(\(r.lowerBound)–\(r.upperBound))", x[2 + i] + Self.width(vs, Self.font(12, true)) + 5, y + 15, Self.font(9), gray) }
            }
            Self.text(s?.pulse.map(String.init) ?? "–", x[4], y + 15, Self.font(10))
            y += 22
        }
        Self.line(c, Self.m, y, right, y)
    }

    /// Verlauf: oben systolisch (Kreise), unten diastolisch (Quadrate, gestrichelt), damit es auch schwarz-weiß lesbar bleibt
    private func chart(_ c: CGContext) {
        let l = Self.m + 26, r = Self.size.width - Self.m, top: CGFloat = 236, bottom: CGFloat = 354
        let lo = (list.map(\.dia).min()! - 5) / 10 * 10, hi = (list.map(\.sys).max()! + 14) / 10 * 10
        func dot(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat) { c.setFillColor(Self.blue.cgColor); c.fillEllipse(in: CGRect(x: x - s, y: y - s, width: 2 * s, height: 2 * s)) }
        func box(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat) { c.setFillColor(Self.orange.cgColor); c.fill(CGRect(x: x - s, y: y - s, width: 2 * s, height: 2 * s)) }
        Self.text("mmHg", Self.m, 223, Self.font(8), Self.gray)
        dot(l + 11, 220, 3); Self.text("Systolisch", l + 18, 223, Self.font(9))
        box(l + 82, 220, 3); Self.text("Diastolisch", l + 90, 223, Self.font(9))
        func py(_ v: Int) -> CGFloat { bottom - (bottom - top) * CGFloat(v - lo) / CGFloat(hi - lo) }
        let step = hi - lo > 100 ? 40 : 20
        for v in stride(from: (lo + step - 1) / step * step, through: hi, by: step) {
            Self.line(c, l, py(v), r, py(v))
            Self.text("\(v)", Self.m, py(v) + 3, Self.font(8), Self.gray)
        }
        let t0 = list[0].date, span = max(1, list[list.count - 1].date.timeIntervalSince(t0))
        func px(_ e: BPEntry) -> CGFloat { l + 4 + (r - l - 8) * CGFloat(e.date.timeIntervalSince(t0) / span) }
        for (color, dash, value) in [(Self.blue, [CGFloat](), \BPEntry.sys), (Self.orange, [4, 2.5], \BPEntry.dia)] {
            c.saveGState()
            c.setStrokeColor(color.cgColor); c.setLineWidth(1.2); c.setLineDash(phase: 0, lengths: dash)
            c.addLines(between: list.map { CGPoint(x: px($0), y: py($0[keyPath: value])) })
            c.strokePath()
            c.restoreGState()
        }
        let s: CGFloat = list.count > 80 ? 1.4 : 2.4
        for e in list { dot(px(e), py(e.sys), s); box(px(e), py(e.dia), s) }
        let a = Self.day.string(from: t0), b = Self.day.string(from: list[list.count - 1].date)
        Self.text(a, l, bottom + 13, Self.font(8), Self.gray)
        if a != b { Self.text(b, r - Self.width(b, Self.font(8)), bottom + 13, Self.font(8), Self.gray) }
    }

    // MARK: Hilfen

    private static func formatter(_ f: String) -> DateFormatter {
        let d = DateFormatter()
        d.locale = Locale(identifier: "de_DE"); d.dateFormat = f
        return d
    }
    private static let day = formatter("dd.MM.yyyy"), rowDay = formatter("EEE dd.MM.yyyy"), clock = formatter("HH:mm")

    private static func font(_ s: CGFloat, _ bold: Bool = false) -> UIFont { .systemFont(ofSize: s, weight: bold ? .bold : .regular) }
    private static func width(_ s: String, _ f: UIFont) -> CGFloat { (s as NSString).size(withAttributes: [.font: f]).width }

    /// `y` ist die Grundlinie der Schrift
    private static func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ f: UIFont, _ color: UIColor = .black, fit: CGFloat? = nil) {
        var t = s
        if let w = fit, width(s, f) > w {
            while !t.isEmpty, width(t + "…", f) > w { t.removeLast() }
            t += "…"
        }
        (t as NSString).draw(at: CGPoint(x: x, y: y - f.ascender), withAttributes: [.font: f, .foregroundColor: color])
    }
    private static func line(_ c: CGContext, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) {
        c.setStrokeColor(rule.cgColor); c.setLineWidth(0.6)
        c.move(to: CGPoint(x: x1, y: y1)); c.addLine(to: CGPoint(x: x2, y: y2)); c.strokePath()
    }

    /// Zeilenumbruch an Leerzeichen, überlange Wörter werden getrennt
    private static func wrap(_ s: String, _ f: UIFont, _ w: CGFloat) -> [String] {
        var out: [String] = [], cur = ""
        for word in s.split(separator: " ").map(String.init) {
            let next = cur.isEmpty ? word : cur + " " + word
            if width(next, f) <= w { cur = next; continue }
            if !cur.isEmpty { out.append(cur) }
            cur = ""
            for ch in word {
                if !cur.isEmpty, width(cur + String(ch), f) > w { out.append(cur); cur = "" }
                cur.append(ch)
            }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }
}

// MARK: Ansichten

struct BPReminderPanel: View {
    @ObservedObject private var r = BPReminder.shared
    @Environment(\.palette) var pal
    @Environment(\.scenePhase) private var phase
    @State private var newTime = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Ans Messen erinnern", isOn: Binding(get: { r.on }, set: { r.set(on: $0, minutes: r.minutes) }))
                    .tint(pal.accent).font(HUDFont.body(16)).foregroundColor(Palette.text)
                if r.on { times } else {
                    Text("Jeden Tag zu deinen Uhrzeiten, zum Beispiel morgens und abends.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                }
            }
        }
        .task { await r.check() }
        .onChange(of: phase) { p in if p == .active { Task { await r.check() } } }
    }

    @ViewBuilder private var times: some View {
        ForEach(r.minutes, id: \.self) { t in
            let s = String(format: "%02d:%02d Uhr", t / 60, t % 60)
            HStack {
                Text(s).font(HUDFont.display(17)).foregroundColor(Palette.text)
                Spacer()
                if r.minutes.count > 1 {
                    Button("Entfernen") { r.set(on: true, minutes: r.minutes.filter { $0 != t }) }
                        .buttonStyle(HUDButtonStyle()).frame(width: 130).accessibilityLabel("\(s) entfernen")
                }
            }
        }
        if r.minutes.count < BPReminder.maxTimes {
            HStack {
                DatePicker("Neue Uhrzeit", selection: $newTime, displayedComponents: .hourAndMinute).labelsHidden()
                Button {
                    let c = Calendar.current.dateComponents([.hour, .minute], from: newTime)
                    r.set(on: true, minutes: r.minutes + [(c.hour ?? 0) * 60 + (c.minute ?? 0)])
                } label: { Label("Uhrzeit", systemImage: "plus") }.accessibilityLabel("Uhrzeit hinzufügen").buttonStyle(HUDButtonStyle())
            }
        }
        if r.denied {
            Text("Mitteilungen sind für DigiFit ausgeschaltet, deshalb kommt keine Erinnerung an.").font(HUDFont.body(14)).foregroundColor(Palette.amber)
            Button("Mitteilungen erlauben") {
                if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
            }.buttonStyle(HUDButtonStyle())
        }
    }
}

/// Angaben für das PDF. Name und Geburtsdatum bleiben auf dem iPhone.
struct BPPDFView: View {
    let list: [BPEntry]
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @AppStorage("bp.pdf.name") private var name = ""
    @AppStorage("bp.pdf.birth") private var birth = ""
    @AppStorage("bp.pdf.notes") private var notes = true
    @State private var file: URL?
    @State private var share = false
    @State private var failed = false

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("PDF für die Arztpraxis").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Abbrechen") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                    }
                    Text("\(list.count) \(list.count == 1 ? "Messung" : "Messungen") aus dem gewählten Zeitraum, mit Durchschnitt, Verlauf und Tabelle.")
                        .font(HUDFont.body(15)).foregroundColor(Palette.dim)
                    TextField("Name (optional)", text: $name).textFieldStyle(HUDFieldStyle()).textContentType(.name)
                    TextField("Geburtsdatum (optional)", text: $birth).textFieldStyle(HUDFieldStyle()).keyboardType(.numbersAndPunctuation)
                    Toggle("Notizen mit aufnehmen", isOn: $notes).tint(pal.accent).font(HUDFont.body(16)).foregroundColor(Palette.text)
                    Text("Das PDF entsteht auf deinem iPhone. Du entscheidest, an wen du es schickst.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    if failed { Text("Das PDF konnte nicht erstellt werden.").font(HUDFont.body(15)).foregroundColor(Palette.red) }
                    Button("Erstellen") {
                        file = BPReport(list, name: String(name.prefix(60)), birth: String(birth.prefix(20)), notes: notes)?.write()
                        failed = file == nil; share = file != nil
                    }.buttonStyle(HUDButtonStyle(filled: true))
                }.padding(16)
            }
        }
        .sheet(isPresented: $share) { if let file { ShareSheet(items: [file]) } }
    }
}

#if targetEnvironment(simulator)
extension BPReport {
    /// Nur für den Prüf-Ablauf
    @MainActor static func simulatorTest() async {
        let long = "nach dem Treppensteigen gemessen, danach fünf Minuten gesessen und noch einmal wiederholt, weil der erste Wert unsicher war"
        let start = Calendar.current.startOfDay(for: Date())
        let list: [BPEntry] = (0..<60).map { i in
            let day = Calendar.current.date(byAdding: .day, value: i / 2 - 30, to: start)!
            return BPEntry(date: day.addingTimeInterval(TimeInterval((i % 2 == 0 ? 7 : 20) * 3600 + i * 60)), sys: 122 + (i * 5) % 23, dia: 74 + (i * 3) % 14,
                           pulse: i % 7 == 3 ? nil : 60 + (i * 7) % 15, note: i % 9 == 2 ? "linker Arm" : i % 9 == 5 ? long : i % 9 == 7 ? String(repeating: "x", count: 200) : "")
        }
        let r = BPReport(list, name: "Erika Mustermann", birth: "01.02.1960", notes: true)
        if let u = r?.write(), let d = try? Data(contentsOf: u) { try? d.write(to: Storage.url("bp-test.pdf")) }
        // Wie beim ersten Einschalten: erst planen, dann kommt die Erlaubnis (still, ohne Abfrage), dann nachholen
        BPReminder.shared.set(on: true, minutes: [1200, 480, 480])
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .provisional])
        await BPReminder.shared.check()
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        let p = await UNUserNotificationCenter.current().pendingNotificationRequests().filter { $0.identifier.hasPrefix(BPReminder.prefix) }
        let t = p.compactMap { ($0.trigger as? UNCalendarNotificationTrigger).map { "\($0.dateComponents.hour ?? -1):\($0.dateComponents.minute ?? -1) \($0.repeats)" } }.sorted()
        try? "SEITEN \(r?.pageCount ?? 0) GEPLANT \(t)".write(to: Storage.url("bp-test.txt"), atomically: true, encoding: .utf8)
    }
}
#endif
