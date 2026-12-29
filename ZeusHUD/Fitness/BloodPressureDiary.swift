import Charts
import HealthKit
import PhotosUI
import SwiftUI

// Blutdruck-Tagebuch: Werte vom Messgerät per Foto oder von Hand, mit Übersicht.
// Bewusst ohne Einordnung („zu hoch“, Ampelfarben): DigiFit ist kein Medizinprodukt.
// Die Einträge bleiben auf dem iPhone (nicht in Sync oder Sicherung), auf Wunsch gehen sie nach Apple Health.

struct BPEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var sys: Int
    var dia: Int
    var pulse: Int?
    var note: String = ""
    /// In Apple Health gespeichert
    var health = false
}

@MainActor
final class BPDiary: ObservableObject {
    static let shared = BPDiary()
    static let file = "bp-diary.json"
    @Published private(set) var entries: [BPEntry] = Screenshots.active ? BPDiary.demo : Storage.load(BPDiary.file, as: [BPEntry].self) ?? []

    /// Beispielwerte nur für Bildschirmfotos im Simulator
    private static var demo: [BPEntry] {
        (0..<14).map { i in
            let day = Calendar.current.date(byAdding: .day, value: i / 2 - 7, to: Calendar.current.startOfDay(for: Date()))!
            return BPEntry(date: day.addingTimeInterval(i % 2 == 0 ? 7.5 * 3600 : 20 * 3600), sys: 122 + (i * 5) % 13, dia: 76 + (i * 3) % 9, pulse: 62 + (i * 7) % 12)
        }
    }

    func save(_ e: BPEntry) {
        entries.removeAll { $0.id == e.id }
        entries.append(e)
        entries.sort { $0.date < $1.date }
        Storage.save(entries, BPDiary.file)
    }

    func delete(_ e: BPEntry) {
        entries.removeAll { $0.id == e.id }
        Storage.save(entries, BPDiary.file)
        if e.health { Task { await HealthExporter.shared.deleteBloodPressure(e.id) } }
    }

    /// Einträge der letzten `days` Tage (0 = alle)
    func last(_ days: Int) -> [BPEntry] {
        guard days > 0 else { return entries }
        let from = Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: Date()))!
        return entries.filter { $0.date >= from }
    }

    /// Tabelle zum Weitergeben, z. B. für die Arztpraxis
    func csv(_ list: [BPEntry]) -> URL? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE"); f.dateFormat = "dd.MM.yyyy;HH:mm"
        var rows = ["Datum;Uhrzeit;Systolisch (mmHg);Diastolisch (mmHg);Puls (/min);Notiz"]
        for e in list {
            var note = e.note.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\"", with: "\"\"")
            // Beginnt die Notiz mit einem Formelzeichen, würde eine Tabellen-App sie ausführen
            if let c = note.first, "=+-@".contains(c) { note = "'" + note }
            rows.append("\(f.string(from: e.date));\(e.sys);\(e.dia);\(e.pulse.map(String.init) ?? "");\"\(note)\"")
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("DigiFit-Blutdruck.csv")
        guard let d = ("\u{FEFF}" + rows.joined(separator: "\r\n")).data(using: .utf8),
              (try? d.write(to: url, options: [.atomic, .completeFileProtection])) != nil else { return nil }
        return url
    }
}

/// Zusammenfassung ohne Bewertung
struct BPStats {
    let count: Int, sys: Int, dia: Int, pulse: Int?
    let sysRange: ClosedRange<Int>, diaRange: ClosedRange<Int>
    init?(_ l: [BPEntry]) {
        guard !l.isEmpty else { return nil }
        func avg(_ v: [Int]) -> Int { Int((Double(v.reduce(0, +)) / Double(v.count)).rounded()) }
        let s = l.map(\.sys), d = l.map(\.dia), p = l.compactMap(\.pulse)
        count = l.count; sys = avg(s); dia = avg(d); pulse = p.isEmpty ? nil : avg(p)
        sysRange = s.min()!...s.max()!; diaRange = d.min()!...d.max()!
    }
}

// MARK: Apple Health

extension HealthExporter {
    private func bpMeta(_ id: UUID, _ part: String) -> [String: Any] {
        [HKMetadataKeySyncIdentifier: "digifit.bpdiary.\(id.uuidString).\(part)", HKMetadataKeySyncVersion: Int(Date().timeIntervalSince1970),
         HKMetadataKeyWasUserEntered: true]
    }

    func saveBloodPressure(_ e: BPEntry) async throws {
        guard isAvailable else { throw NSError(domain: "Zeus", code: 1, userInfo: [NSLocalizedDescriptionKey: "Apple Health ist auf diesem Gerät nicht verfügbar"]) }
        let st = HKQuantityType(.bloodPressureSystolic), dt = HKQuantityType(.bloodPressureDiastolic), ht = HKQuantityType(.heartRate)
        try await store.requestAuthorization(toShare: [st, dt, ht], read: [])
        let mmHg = HKUnit.millimeterOfMercury()
        let s = HKQuantitySample(type: st, quantity: HKQuantity(unit: mmHg, doubleValue: Double(e.sys)), start: e.date, end: e.date, metadata: bpMeta(e.id, "sys"))
        let d = HKQuantitySample(type: dt, quantity: HKQuantity(unit: mmHg, doubleValue: Double(e.dia)), start: e.date, end: e.date, metadata: bpMeta(e.id, "dia"))
        try await store.save(HKCorrelation(type: HKCorrelationType(.bloodPressure), start: e.date, end: e.date, objects: [s, d], metadata: bpMeta(e.id, "bp")))
        // Der Puls ist eine Zugabe: Ohne Erlaubnis dafür bleibt der Blutdruck trotzdem gespeichert
        if let p = e.pulse, store.authorizationStatus(for: ht) == .sharingAuthorized {
            let bpm = HKUnit.count().unitDivided(by: .minute())
            try? await store.save(HKQuantitySample(type: ht, quantity: HKQuantity(unit: bpm, doubleValue: Double(p)), start: e.date, end: e.date, metadata: bpMeta(e.id, "puls")))
        }
    }

    func deleteBloodPressure(_ id: UUID) async {
        guard isAvailable else { return }
        let parts: [(HKObjectType, String)] = [(HKCorrelationType(.bloodPressure), "bp"), (HKQuantityType(.bloodPressureSystolic), "sys"),
                                               (HKQuantityType(.bloodPressureDiastolic), "dia"), (HKQuantityType(.heartRate), "puls")]
        for (t, part) in parts {
            _ = try? await store.deleteObjects(of: t, predicate: HKQuery.predicateForObjects(
                withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: ["digifit.bpdiary.\(id.uuidString).\(part)"]))
        }
    }
}

// MARK: Foto → Werte (auf dem iPhone)

enum BPPhoto {
    private static let reader: BPReader? = Bundle.main.url(forResource: "bp-reader", withExtension: "bin")
        .flatMap { try? Data(contentsOf: $0) }.flatMap { BPReader(data: $0) }

    static func read(_ image: UIImage) async -> BPReading? {
        await Task.detached(priority: .userInitiated) {
            guard let r = reader, let g = gray(image) else { return nil }
            return r.read(g)
        }.value
    }

    /// Aufrecht gedrehtes Graubild, längste Seite höchstens 1600 Pixel
    static func gray(_ image: UIImage) -> GrayImage? {
        let pw = image.size.width * image.scale, ph = image.size.height * image.scale
        guard pw >= 1, ph >= 1 else { return nil }
        let f = min(1, 1600 / max(pw, ph)), w = max(1, Int(pw * f)), h = max(1, Int(ph * f))
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1; fmt.opaque = true
        let up = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: fmt).image { _ in image.draw(in: CGRect(x: 0, y: 0, width: w, height: h)) }
        guard let cg = up.cgImage else { return nil }
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        let ok = rgba.withUnsafeMutableBytes { b -> Bool in
            guard let c = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        var px = [Float](repeating: 0, count: w * h)
        for i in 0..<(w * h) { px[i] = 0.299 * Float(rgba[i * 4]) + 0.587 * Float(rgba[i * 4 + 1]) + 0.114 * Float(rgba[i * 4 + 2]) }
        return GrayImage(w: w, h: h, px: px)
    }
}

// MARK: Ansichten

struct BPDiaryView: View {
    @ObservedObject private var diary = BPDiary.shared
    @Environment(\.palette) var pal
    @State private var camera = false
    @State private var picked: PhotosPickerItem?
    @State private var draft: BPDraft?
    @State private var pending: UIImage?
    @State private var loadError = false
    @State private var days = 30
    @State private var toDelete: BPEntry?
    @State private var pdf = false

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PhotoSpace(.wohl)
                    Button { camera = true } label: { Label("Messgerät fotografieren", systemImage: "camera.fill") }.buttonStyle(HUDButtonStyle(filled: true))
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $picked, matching: .images) { Text("Aus Fotos") }.buttonStyle(HUDButtonStyle())
                        Button("Von Hand") { draft = BPDraft(photo: nil) }.buttonStyle(HUDButtonStyle())
                    }
                    if diary.entries.isEmpty {
                        Text("Am besten klappt es, wenn die Anzeige das Bild gut ausfüllt und nichts spiegelt. Das Foto wird nur auf deinem iPhone ausgewertet und nicht gespeichert.")
                            .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                        Panel { Text("Noch keine Messung. Mach ein Foto von der Anzeige, dann übernimmt DigiFit die Werte.").font(HUDFont.body(16)).foregroundColor(Palette.text) }
                    } else { overview }
                    BPReminderPanel()
                    Text("Tagebuch deiner eigenen Messungen. DigiFit bewertet die Werte nicht und ersetzt keine ärztliche Beratung.")
                        .font(HUDFont.body(12)).foregroundColor(Palette.dim)
                    Text("Ziffernerkennung trainiert mit Bildern aus „blood_pressure_monitors“ von lixiaoqing (Roboflow Universe, CC BY 4.0).")
                        .font(HUDFont.body(11)).foregroundColor(Palette.dim)
                }.padding(16).padding(.bottom, 40)
            }
        }
        .environment(\.locale, Locale(identifier: "de_DE"))
        .navigationTitle("Blutdruck")
        .navigationBarTitleDisplayMode(.inline)
        // Erst wenn die Kamera ganz zu ist, das nächste Fenster öffnen
        .sheet(isPresented: $camera, onDismiss: { if let p = pending { pending = nil; draft = BPDraft(photo: p) } }) {
            CameraPicker { pending = $0 }.ignoresSafeArea()
        }
        .sheet(isPresented: $pdf) { BPPDFView(list: diary.last(days)).environment(\.palette, pal) }
        .sheet(item: $draft) { BPReviewView(draft: $0).environment(\.palette, pal) }
        .onChange(of: picked) { item in
            guard let item else { return }
            Task { @MainActor in
                if let d = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: d) { draft = BPDraft(photo: img) } else { loadError = true }
                picked = nil
            }
        }
        .alert("Das Foto konnte nicht geladen werden.", isPresented: $loadError) { Button("OK", role: .cancel) {} }
        .confirmationDialog("Diese Messung löschen?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }), titleVisibility: .visible, presenting: toDelete) { e in
            Button("Löschen", role: .destructive) { diary.delete(e) }
        } message: { e in Text(e.health ? "Sie wird auch aus Apple Health entfernt." : "\(e.sys)/\(e.dia) mmHg") }
    }

    @ViewBuilder private var overview: some View {
        let list = diary.last(days)
        if let l = diary.entries.last {
            Panel {
                VStack(alignment: .leading, spacing: 4) {
                    Label2(text: "Letzte Messung")
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(l.sys)/\(l.dia)").font(HUDFont.display(34, black: true)).foregroundColor(Palette.text)
                        Text("mmHg").font(HUDFont.display(13)).foregroundColor(Palette.dim)
                        Spacer()
                        if let p = l.pulse { Text("♥ \(p)").font(HUDFont.display(20)).foregroundColor(pal.accent).accessibilityLabel("Puls \(p)") }
                    }
                    Text(Self.when(l.date)).font(HUDFont.mono(11)).foregroundColor(Palette.dim)
                }
            }
        }
        Segmented(options: [(7, "7 Tage"), (30, "30 Tage"), (90, "90 Tage"), (0, "Alle")], selection: $days)
        if let s = BPStats(list) {
            Panel {
                VStack(alignment: .leading, spacing: 8) {
                    Label2(text: "Durchschnitt aus \(s.count) \(s.count == 1 ? "Messung" : "Messungen")")
                    HStack {
                        value("Systolisch", "\(s.sys)", "\(s.sysRange.lowerBound)–\(s.sysRange.upperBound)")
                        value("Diastolisch", "\(s.dia)", "\(s.diaRange.lowerBound)–\(s.diaRange.upperBound)")
                        value("Puls", s.pulse.map(String.init) ?? "–", "")
                    }
                    let h = Calendar.current
                    let am = BPStats(list.filter { h.component(.hour, from: $0.date) < 12 }), pm = BPStats(list.filter { h.component(.hour, from: $0.date) >= 12 })
                    if let am, let pm {
                        Text("Vormittags Ø \(am.sys)/\(am.dia) · nachmittags und abends Ø \(pm.sys)/\(pm.dia)").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                    }
                }
            }
            if list.count > 1 { Panel { VStack(alignment: .leading, spacing: 8) { Label2(text: "Verlauf (mmHg)"); chart(list) } } }
            Button("PDF für die Arztpraxis") { pdf = true }.buttonStyle(HUDButtonStyle())
            Panel {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Label2(text: "Messungen")
                        Spacer()
                        if let u = diary.csv(list) { ShareLink(item: u) { Label("Tabelle", systemImage: "square.and.arrow.up").font(HUDFont.mono(11)) } }
                    }.padding(.bottom, 6)
                    LazyVStack(spacing: 0) { ForEach(list.reversed()) { row($0) } }
                }
            }
        } else {
            Panel { Text("In diesem Zeitraum gibt es keine Messung.").font(HUDFont.body(15)).foregroundColor(Palette.dim) }
        }
    }

    private func value(_ t: String, _ v: String, _ range: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(HUDFont.body(13)).foregroundColor(Palette.dim)
            Text(v).font(HUDFont.display(24)).foregroundColor(Palette.text)
            Text(range).font(HUDFont.mono(10)).foregroundColor(Palette.dim)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chart(_ list: [BPEntry]) -> some View {
        Chart {
            ForEach(list) { e in
                LineMark(x: .value("Zeit", e.date), y: .value("mmHg", e.sys), series: .value("Wert", "Systolisch")).foregroundStyle(by: .value("Wert", "Systolisch"))
                PointMark(x: .value("Zeit", e.date), y: .value("mmHg", e.sys)).foregroundStyle(by: .value("Wert", "Systolisch")).symbolSize(24)
                LineMark(x: .value("Zeit", e.date), y: .value("mmHg", e.dia), series: .value("Wert", "Diastolisch")).foregroundStyle(by: .value("Wert", "Diastolisch"))
                PointMark(x: .value("Zeit", e.date), y: .value("mmHg", e.dia)).foregroundStyle(by: .value("Wert", "Diastolisch")).symbolSize(24)
            }
        }
        .chartForegroundStyleScale(["Systolisch": pal.accent, "Diastolisch": pal.hot])
        .chartYScale(domain: .automatic(includesZero: false))
        .frame(height: 190)
    }

    private func row(_ e: BPEntry) -> some View {
        HStack(spacing: 10) {
            Button { draft = BPDraft(photo: nil, entry: e) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.when(e.date)).font(HUDFont.mono(11)).foregroundColor(Palette.dim)
                        if !e.note.isEmpty { Text(e.note).font(HUDFont.body(13)).foregroundColor(Palette.dim).lineLimit(2) }
                    }
                    Spacer()
                    Text("\(e.sys)/\(e.dia)").font(HUDFont.display(18)).foregroundColor(Palette.text)
                    Text(e.pulse.map { "♥ \($0)" } ?? "").font(HUDFont.mono(12)).foregroundColor(Palette.dim).lineLimit(1).minimumScaleFactor(0.8).frame(width: 52, alignment: .trailing)
                        .accessibilityLabel(e.pulse.map { "Puls \($0)" } ?? "")
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint("Messung ändern")
            Button { toDelete = e } label: { Image(systemName: "trash").foregroundColor(Palette.dim).frame(width: 40, height: 44) }
                .buttonStyle(.plain).accessibilityLabel("Messung löschen")
        }
        .overlay(alignment: .top) { Rectangle().fill(Palette.dim.opacity(0.2)).frame(height: 1) }
    }

    static func when(_ d: Date) -> String {
        d.formatted(Date.FormatStyle(locale: Locale(identifier: "de_DE")).weekday(.abbreviated).day().month(.abbreviated).year().hour().minute())
    }
}

struct BPDraft: Identifiable {
    let id = UUID()
    var photo: UIImage?
    var entry: BPEntry?
}

/// Kontrolle vor dem Speichern: erkannte Werte neben dem Foto, alles änderbar
struct BPReviewView: View {
    let draft: BPDraft
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @AppStorage("bp.toHealth") private var toHealth = true
    @State private var sys = ""
    @State private var dia = ""
    @State private var pulse = ""
    @State private var date = Date()
    @State private var note = ""
    @State private var busy = false
    @State private var saving = false
    @State private var unsure: Set<String> = []
    @State private var info = ""
    @State private var error = ""
    @FocusState private var focus: String?

    private var values: (sys: Int, dia: Int, pulse: Int?)? {
        guard let s = Int(sys), let d = Int(dia), BPReader.ranges[0].contains(s), BPReader.ranges[1].contains(d), s > d else { return nil }
        if pulse.isEmpty { return (s, d, nil) }
        guard let p = Int(pulse), BPReader.ranges[2].contains(p) else { return nil }
        return (s, d, p)
    }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(draft.entry == nil ? "Werte prüfen" : "Messung ändern").font(HUDFont.title).tracking(HUDFont.wide(3)).textCase(HUDFont.textCase).foregroundColor(Palette.text)
                        Spacer()
                        Button("Abbrechen") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                    }
                    if let p = draft.photo {
                        Image(uiImage: p).resizable().scaledToFit().frame(maxHeight: 260).clipShape(ChamferShape()).frame(maxWidth: .infinity)
                    }
                    if busy { HStack { ProgressView().tint(pal.accent); Text("Lese die Anzeige …").font(HUDFont.body(15)).foregroundColor(Palette.dim) } }
                    if !info.isEmpty { Text(info).font(HUDFont.body(16)).foregroundColor(unsure.isEmpty ? Palette.text : Palette.amber) }
                    Panel {
                        VStack(spacing: 12) {
                            field("SYS", "Systolisch, der obere Wert", $sys, "mmHg", key: "sys")
                            field("DIA", "Diastolisch, der untere Wert", $dia, "mmHg", key: "dia")
                            field("Puls", "Darf leer bleiben", $pulse, "/min", key: "pulse")
                        }
                    }
                    DatePicker("Gemessen", selection: $date, in: ...Date().addingTimeInterval(60)).font(HUDFont.body(16)).foregroundColor(Palette.text)
                    TextField("Notiz (optional), z. B. linker Arm", text: $note).textFieldStyle(HUDFieldStyle())
                    Toggle("Auch in Apple Health speichern", isOn: $toHealth).tint(pal.accent).font(HUDFont.body(16)).foregroundColor(Palette.text)
                    if !error.isEmpty { Text(error).font(HUDFont.body(15)).foregroundColor(Palette.red) }
                    if values == nil && !busy && !(sys.isEmpty && dia.isEmpty) {
                        Text("Bitte trag beide Werte ein. SYS liegt zwischen 50 und 280 und ist größer als DIA (25 bis 180), der Puls zwischen 25 und 240.")
                            .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                    }
                    Button("Speichern") { save() }.buttonStyle(HUDButtonStyle(filled: true))
                        .disabled(values == nil || busy || saving)
                }.padding(16)
            }
        }
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fertig") { focus = nil } } }
        .environment(\.locale, Locale(identifier: "de_DE"))
        .task { await start() }
    }

    private func field(_ t: String, _ hint: String, _ v: Binding<String>, _ unit: String, key: String) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(HUDFont.display(16)).foregroundColor(Palette.text)
                Text(unsure.contains(key) ? "Bitte prüfen" : hint).font(HUDFont.body(12)).foregroundColor(unsure.contains(key) ? Palette.amber : Palette.dim)
            }
            Spacer()
            TextField("–", text: v).keyboardType(.numberPad).multilineTextAlignment(.center).focused($focus, equals: key)
                .font(HUDFont.display(26, black: true)).foregroundColor(Palette.text)
                .frame(width: 96, height: 50)
                .background(RoundedRectangle(cornerRadius: 12).fill(Palette.dim.opacity(0.15)))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(unsure.contains(key) ? Palette.amber : .clear, lineWidth: 2))
                .accessibilityLabel(t)
                .onChange(of: v.wrappedValue) { s in
                    let c = String(s.filter { ("0"..."9").contains($0) }.prefix(3))
                    if c != s { v.wrappedValue = c }
                    if focus == key { unsure.remove(key) }   // von Hand geändert = geprüft
                }
            Text(unit).font(HUDFont.mono(11)).foregroundColor(Palette.dim).frame(width: 42, alignment: .leading)
        }
    }

    private func start() async {
        if let e = draft.entry {
            sys = "\(e.sys)"; dia = "\(e.dia)"; pulse = e.pulse.map(String.init) ?? ""; date = e.date; note = e.note
            return
        }
        guard let img = draft.photo, sys.isEmpty, dia.isEmpty else { return }
        busy = true
        let began = Date()
        let r = await BPPhoto.read(img)
        busy = false
        if Screenshots.active, let out = UserDefaults.standard.string(forKey: "bp.out") {   // Prüf-Build: Ergebnis und Lesezeit
            let v = [r?.sys.value, r?.dia.value, r?.pulse.value].map { $0.map(String.init) ?? "-" }.joined(separator: "/")
            try? "\(v) \(Int(Date().timeIntervalSince(began) * 1000)) ms".write(toFile: out, atomically: true, encoding: .utf8)
        }
        guard let r, !r.isEmpty else {
            info = "Ich konnte die Werte auf dem Foto nicht lesen. Trag sie bitte ein oder mach ein neues Foto, näher dran und ohne Spiegelung."
            return
        }
        sys = r.sys.value.map(String.init) ?? ""; dia = r.dia.value.map(String.init) ?? ""; pulse = r.pulse.value.map(String.init) ?? ""
        for (k, f) in [("sys", r.sys), ("dia", r.dia), ("pulse", r.pulse)] where !f.isSure { unsure.insert(k) }
        info = unsure.isEmpty ? "Stimmen die Werte mit der Anzeige überein?" : "Nicht alles war gut lesbar. Vergleiche bitte die markierten Werte mit der Anzeige."
    }

    private func save() {
        guard let v = values, !saving else { return }
        saving = true; error = ""
        var e = draft.entry ?? BPEntry(date: date, sys: v.sys, dia: v.dia)
        e.date = date; e.sys = v.sys; e.dia = v.dia; e.pulse = v.pulse; e.note = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        let old = draft.entry
        Task { @MainActor in
            if old?.health == true { await HealthExporter.shared.deleteBloodPressure(e.id) }
            e.health = false
            var failed = false
            if toHealth {
                do { try await HealthExporter.shared.saveBloodPressure(e); e.health = true } catch { failed = true }
            }
            BPDiary.shared.save(e)
            saving = false
            dismiss()
            Router.shared.flash(failed ? "Im Tagebuch gespeichert, aber nicht in Apple Health (Erlaubnis fehlt)" : "\(e.sys)/\(e.dia) gespeichert")
        }
    }
}
