import SwiftUI

// „Für den Arzttermin“: Fragen, Medikamente und die wichtigsten Werte auf einem Blatt (PDF, A4).
// Gleicher Aufbau wie auf Android (fitness/DoctorReport.kt) und im Web (js/arzttermin.js). Nur eigene Werte, ohne Bewertung.

/// Eigene Fragen und welche Teile nicht mit aufs Blatt sollen. Bleibt auf dem iPhone.
@MainActor
final class DoctorNotes: ObservableObject {
    static let shared = DoctorNotes()
    private static let file = "arzttermin.json"
    private struct Saved: Codable { var questions = ""; var off: Set<String> = [] }
    @Published private var saved: Saved = Storage.load(DoctorNotes.file, as: Saved.self) ?? Saved() { didSet { Storage.save(saved, DoctorNotes.file) } }

    var questions: String { get { saved.questions } set { saved.questions = String(newValue.prefix(2000)) } }
    func uses(_ id: String) -> Bool { !saved.off.contains(id) }
    func use(_ id: String, _ on: Bool) { if on { saved.off.remove(id) } else { saved.off.insert(id) } }
}

/// Ein Abschnitt mit Tabelle. `cols`: Überschrift und Anteil an der Breite, `short`: kurz für den Schalter („3 Einträge“)
struct DoctorPart: Identifiable {
    let id: String, title: String, short: String
    let cols: [(name: String, share: CGFloat)]
    let rows: [[String]]

    static let day: DateFormatter = { let d = DateFormatter(); d.locale = german; d.dateFormat = "dd.MM.yyyy"; return d }()
    private static func n(_ k: Int, _ one: String, _ many: String) -> String { "\(k.formatted(.number.locale(german))) \(k == 1 ? one : many)" }

    /// Nur Abschnitte, zu denen es etwas gibt
    @MainActor
    static func all(meds: [Medication], bp: [BPEntry], sugar: [Glucose], labs: [LabStore.Series], watch: DailyInput, weights: [WeightEntry], now: Date = Date()) -> [DoctorPart] {
        let cal = Calendar.current, from = cal.date(byAdding: .day, value: -29, to: cal.startOfDay(for: now)) ?? now
        var out: [DoctorPart] = []
        if !meds.isEmpty {
            let rows = meds.sorted { $0.name.lowercased() < $1.name.lowercased() }.map { m in
                [m.name, m.dose.isEmpty ? "–" : m.dose, m.minutes.sorted().map(Today.clock).joined(separator: ", ")]
            }
            out.append(DoctorPart(id: "medis", title: "Medikamente und Nahrungsergänzung", short: n(meds.count, "Eintrag", "Einträge"), cols: [("Name", 4), ("Dosis", 3), ("Uhrzeiten", 3)], rows: rows))
        }
        let list = bp.filter { $0.date >= from }
        if let all = BPStats(list) {
            func row(_ t: String, _ l: [BPEntry]) -> [String]? { BPStats(l).map { [t, "\($0.count)", "\($0.sys)/\($0.dia)", $0.pulse.map { "\($0)" } ?? "–"] } }
            func hour(_ e: BPEntry) -> Int { cal.component(.hour, from: e.date) }
            let s = all.sysRange, d = all.diaRange
            let rows: [[String]?] = [row("Alle Messungen", list), row("Vormittags (vor 12 Uhr)", list.filter { hour($0) < 12 }), row("Nachmittags und abends", list.filter { hour($0) >= 12 }),
                        ["Niedrigster bis höchster", "", "\(s.lowerBound)–\(s.upperBound) / \(d.lowerBound)–\(d.upperBound)", ""]]
            out.append(DoctorPart(id: "blutdruck", title: "Blutdruck, letzte 30 Tage", short: n(all.count, "Messung", "Messungen"),
                                  cols: [("Durchschnitt", 4), ("Messungen", 2), ("mmHg", 2), ("Puls", 2)], rows: rows.compactMap { $0 }))
        }
        if let s = GlucoseStore.Stats(sugar.filter { $0.t >= from }, nil) {
            let g = GlucoseStore.shared
            out.append(DoctorPart(id: "zucker", title: "Blutzucker, letzte 30 Tage", short: n(s.count, "Wert", "Werte"), cols: [("", 4), ("", 6)],
                                  rows: [["Durchschnitt", "\(g.show(s.avg)) \(g.unit) aus \(n(s.count, "Wert", "Werten"))"], ["Niedrigster bis höchster", "\(g.show(s.lo))–\(g.show(s.hi)) \(g.unit)"]]))
        }
        if !labs.isEmpty {
            let rows = labs.map { s -> [String] in
                let v = s.last.v, range = LabStore.rangeText(v), old = s.points.dropLast().last
                return [v.name, "\(LabStore.text(v)) \(v.unit)".trimmingCharacters(in: .whitespaces), range.isEmpty ? "–" : range, day.string(from: s.last.date), old.map { LabStore.text($0.v) } ?? "–"]
            }
            out.append(DoctorPart(id: "labor", title: "Laborwerte, jeweils der neueste", short: n(labs.count, "Wert", "Werte"),
                                  cols: [("Wert", 3.4), ("Ergebnis", 2.4), ("Bereich laut Befund", 2.2), ("Datum", 1.5), ("Davor", 1.5)], rows: rows))
        }
        func mean(_ m: [Date: Double]) -> (value: Double, count: Int)? {
            let v = m.filter { $0.key >= from && $0.key <= now && $0.value > 0 }.map(\.value)
            guard !v.isEmpty else { return nil }
            return (value: v.reduce(0, +) / Double(v.count), count: v.count)
        }
        func kg(_ w: WeightEntry) -> String { "\(MedStock.num((w.kg * 10).rounded() / 10)) kg am \(day.string(from: w.date))" }
        var more: [[String]] = []
        if let w = weights.filter({ $0.date <= now }).max(by: { $0.date < $1.date }) {
            let limit = cal.date(byAdding: .day, value: -20, to: cal.startOfDay(for: w.date)) ?? w.date
            let old = weights.filter { $0.date < limit }.max { $0.date < $1.date }
            more.append(["Gewicht", kg(w) + (old.map { ", davor " + kg($0) } ?? "")])
        }
        if let r = mean(watch.resting) { more.append(["Ruhepuls", "Ø \(Int(r.value.rounded())) pro Minute aus \(n(r.count, "Tag", "Tagen"))"]) }
        if let s = mean(watch.sleepHours) { more.append(["Schlaf", "Ø \(sleepTime(s.value * 60)) pro Nacht aus \(n(s.count, "Nacht", "Nächten"))"]) }
        if let s = mean(watch.steps) { more.append(["Schritte", "Ø \(Int(s.value.rounded()).formatted(.number.locale(german))) am Tag aus \(n(s.count, "Tag", "Tagen"))"]) }
        if !more.isEmpty {
            out.append(DoctorPart(id: "uhr", title: "Weitere Werte, letzte 30 Tage", short: more.map { $0[0] }.joined(separator: ", "), cols: [("", 4), ("", 6)], rows: more))
        }
        return out
    }
}

// MARK: PDF (A4)

struct DoctorReport {
    private static let size = BPReport.size, m: CGFloat = 42, limit: CGFloat = 842 - 48
    private var width: CGFloat { Self.size.width - 2 * Self.m }

    private let who: String
    private let now: Date
    private var pages: [[(CGContext) -> Void]] = []
    private var y: CGFloat = 0

    init(name: String, birth: String, questions: String, parts: [DoctorPart], now: Date = Date()) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines), b = birth.trimmingCharacters(in: .whitespacesAndNewlines)
        who = [n, b.isEmpty ? "" : "geboren am \(b)"].filter { !$0.isEmpty }.joined(separator: ", ")
        self.now = now
        page()
        let q = questions.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty {
            title("Meine Fragen und Beschwerden", keep: 16)
            let f = BPReport.font(11)
            for l in q.components(separatedBy: .newlines) {
                let lines = BPReport.wrap(l, f, width)
                for s in lines.isEmpty ? [""] : lines { need(15); text(s, Self.m, y + 11, f); y += 15 }
            }
            y += 14
        }
        parts.forEach { table($0) }
    }

    private mutating func put(_ d: @escaping (CGContext) -> Void) { pages[pages.count - 1].append(d) }
    private mutating func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ f: UIFont, _ color: UIColor = .black, fit: CGFloat? = nil) { put { _ in BPReport.text(s, x, y, f, color, fit: fit) } }
    private mutating func need(_ h: CGFloat) { if y + h > Self.limit { page() } }

    private mutating func page() {
        pages.append([])
        if pages.count == 1 {
            text("Für den Arzttermin", Self.m, 62, BPReport.font(22, true))
            if !who.isEmpty { text(who, Self.m, 82, BPReport.font(11), fit: width) }
            let line: CGFloat = who.isEmpty ? 82 : 98
            text("Zusammengestellt am \(DoctorPart.day.string(from: now))", Self.m, line, BPReport.font(11), BPReport.gray)
            y = line + 26
        } else {
            text(["Für den Arzttermin", who].filter { !$0.isEmpty }.joined(separator: " · "), Self.m, 46, BPReport.font(10), BPReport.gray, fit: width)
            y = 62
        }
    }

    /// `keep`: So viel muss darunter noch auf die Seite passen, damit keine Überschrift allein steht
    private mutating func title(_ s: String, keep: CGFloat) { need(24 + keep); text(s, Self.m, y + 14, BPReport.font(14, true)); y += 24 }

    private mutating func rule() { let at = y; put { BPReport.line($0, Self.m, at, Self.size.width - Self.m, at) } }

    private mutating func head(_ t: DoctorPart, _ x: [CGFloat]) {
        guard t.cols.contains(where: { !$0.name.isEmpty }) else { return }
        for (i, c) in t.cols.enumerated() { text(c.name, x[i], y + 10, BPReport.font(9, true), BPReport.gray) }
        y += 16
    }

    private mutating func table(_ t: DoctorPart) {
        let sum = t.cols.reduce(0) { $0 + $1.share }
        var x = [Self.m]
        for c in t.cols { x.append(x[x.count - 1] + width * c.share / sum) }
        title(t.title, keep: 42); head(t, x)
        for r in t.rows {
            let cells = r.enumerated().map { i, s in BPReport.wrap(s, BPReport.font(10, i == 0), x[i + 1] - x[i] - 8) }
            let h = CGFloat(max(1, cells.map(\.count).max() ?? 1)) * 12 + 7
            if y + h > Self.limit { page(); title(t.title + " (weiter)", keep: 0); head(t, x) }
            rule()
            for (i, l) in cells.enumerated() { for (k, s) in l.enumerated() { text(s, x[i], y + 13 + CGFloat(k) * 12, BPReport.font(10, i == 0)) } }
            y += h
        }
        rule(); y += 20
    }

    /// Datei zum Teilen. Sie liegt nur im Zwischenspeicher der App.
    func write() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Arzttermin.pdf"), f = UIGraphicsPDFRendererFormat()
        f.documentInfo = [kCGPDFContextTitle as String: "Für den Arzttermin", kCGPDFContextCreator as String: "DigiFit"]
        let d = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: Self.size), format: f).pdfData { c in
            for i in pages.indices {
                c.beginPage()
                pages[i].forEach { $0(c.cgContext) }
                let foot = BPReport.font(8), s = "Seite \(i + 1) von \(pages.count)"
                BPReport.text("Eigene Angaben, abgelesene Laborwerte und eigene Messungen, ohne Bewertung. Erstellt mit DigiFit.", Self.m, Self.size.height - 28, foot, BPReport.gray)
                BPReport.text(s, Self.size.width - Self.m - BPReport.width(s, foot), Self.size.height - 28, foot, BPReport.gray)
            }
        }
        guard (try? d.write(to: url, options: [.atomic, .completeFileProtection])) != nil else { return nil }
        return url
    }
}

// MARK: Ansicht

/// Fragen aufschreiben und auswählen, was aufs Blatt kommt
struct DoctorView: View {
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var notes = DoctorNotes.shared
    @Environment(\.palette) private var pal
    @Environment(\.dismiss) private var dismiss
    // Dieselben Angaben wie im Blutdruck-PDF
    @AppStorage("bp.pdf.name") private var name = ""
    @AppStorage("bp.pdf.birth") private var birth = ""
    @StateObject private var reader = HealthReader()
    @State private var parts: [DoctorPart] = []
    @State private var file: URL?
    @State private var share = false
    @State private var failed = false

    var body: some View {
        let chosen = parts.filter { notes.uses($0.id) }
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Für den Arzttermin").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Schließen") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                    }
                    Label2(text: "Meine Fragen und Beschwerden")
                    // Wird beim Tippen gespeichert: So lassen sich Fragen über Tage sammeln
                    TextField("Z. B. Seit wann, wie oft, was hilft", text: Binding(get: { notes.questions }, set: { notes.questions = $0 }), axis: .vertical).lineLimit(4...10).textFieldStyle(HUDFieldStyle())
                    if parts.isEmpty { hint("Werte und Medikamente kommen dazu, sobald du welche eingetragen hast.") } else {
                        Label2(text: "Kommt mit aufs Blatt")
                        ForEach(parts) { p in
                            Toggle(isOn: Binding(get: { notes.uses(p.id) }, set: { notes.use(p.id, $0) })) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.title.components(separatedBy: ",")[0]).font(HUDFont.body(16)).foregroundColor(Palette.text)
                                    hint(p.short)
                                }
                            }.tint(pal.accent)
                        }
                    }
                    TextField("Name (optional)", text: $name).textFieldStyle(HUDFieldStyle()).textContentType(.name)
                    TextField("Geburtsdatum (optional)", text: $birth).textFieldStyle(HUDFieldStyle()).keyboardType(.numbersAndPunctuation)
                    hint("Das PDF entsteht auf deinem iPhone. Du entscheidest, an wen du es schickst.")
                    if failed { Text("Das PDF konnte nicht erstellt werden.").font(HUDFont.body(15)).foregroundColor(Palette.red) }
                    Button("Erstellen") {
                        hideKeyboard()
                        file = DoctorReport(name: String(name.prefix(60)), birth: String(birth.prefix(20)), questions: notes.questions, parts: chosen).write()
                        failed = file == nil; share = file != nil
                    }
                    .buttonStyle(HUDButtonStyle(filled: true)).disabled(chosen.isEmpty && notes.questions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }.padding(16)
            }
        }
        .sheet(isPresented: $share) { if let file { ShareSheet(items: [file]) } }
        .task {
            collect(sugar: [], health: nil)
            let sugar = await GlucoseStore.shared.readHealth(days: 30)
            // Nur lesen, wenn die Erlaubnis schon geklärt ist: Diese Seite soll kein Fenster von Apple öffnen
            var read = false
            if !Screenshots.active, await HealthExporter.shared.permissionSettled { await reader.load(days: 30); read = true }
            collect(sugar: sugar, health: read ? reader : nil)
        }
    }

    private func hint(_ s: String) -> some View { Text(s).font(HUDFont.body(13)).foregroundColor(Palette.dim).fixedSize(horizontal: false, vertical: true) }

    private func collect(sugar: [Glucose], health: HealthReader?) {
        let from = Date().addingTimeInterval(-31 * 86_400)
        parts = DoctorPart.all(meds: Wellness.shared.meds, bp: BPDiary.shared.entries, sugar: GlucoseStore.merged(GlucoseStore.shared.own, sugar, from: from), labs: LabStore.shared.series,
                               watch: InsightEngine.input(history: w.history, live: w.live, health: health), weights: NutritionStore.shared.weights)
    }
}
