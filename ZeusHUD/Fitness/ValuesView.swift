import Charts
import PDFKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

// „Meine Werte“: Laborbefunde (Foto, PDF), Blutzucker vom Sensor und die Werte der Uhr an einem Ort.
// DigiFit bewertet nicht selbst: „außerhalb“ heißt immer außerhalb des Bereichs, der auf dem Befund steht
// oder den der Nutzer selbst eingetragen hat. Keine eigenen Grenzwerte, keine Alarme, keine Diagnosen.
// Gegenstück auf Android: ui/ValuesScreen.kt

private let labColor = Color(hex: 0x8e6bff)
private let sugarColor = Color(hex: 0x1db8a0)

private func dayText(_ d: Date) -> String { d.formatted(Date.FormatStyle(locale: german).day().month(.abbreviated).year()) }
private func shortDay(_ d: Date) -> String { d.formatted(Date.FormatStyle(locale: german).day(.twoDigits).month(.twoDigits).year(.twoDigits)) }
private func stamp(_ d: Date) -> String { d.formatted(Date.FormatStyle(locale: german).weekday(.abbreviated).day().month(.abbreviated).hour().minute()) + " Uhr" }
private func count(_ n: Int) -> String { n.formatted(.number.locale(german)) + (n == 1 ? " Wert" : " Werte") }

struct ValuesView: View {
    @State var tab = 0
    var body: some View {
        ZStack {
            HUDBackground()
            GuideScroll {
                VStack(alignment: .leading, spacing: 12) {
                    PhotoSpace(.wohl)
                    Segmented(options: [(0, "Übersicht"), (1, "Labor"), (2, "Zucker")], selection: $tab)
                    switch tab {
                    case 0: ValuesOverview(tab: $tab)
                    case 1: LabTab()
                    default: SugarTab()
                    }
                }.padding(16).padding(.bottom, 40)
            }
        }
        .onAppear { if ["zucker", "zuckerdatei"].contains(Guides.shared.jump ?? "") { tab = 2 } }
        .environment(\.locale, german)
        .navigationTitle("Meine Werte")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Text im Fließtext-Stil
private struct Note: View {
    let text: String
    var size: CGFloat = 13
    var color = Palette.dim
    init(_ text: String, _ size: CGFloat = 13, _ color: Color = Palette.dim) { self.text = text; self.size = size; self.color = color }
    var body: some View { Text(text).font(HUDFont.body(size)).foregroundColor(color).fixedSize(horizontal: false, vertical: true) }
}

private struct Privacy: View {
    var body: some View {
        Note("DigiFit lädt Labor- und Zuckerwerte nie hoch, auch nicht in die DigiFit-Sicherung. DigiFit bewertet sie nicht, gibt keine Alarme und ersetzt keine ärztliche Beratung.", 12)
    }
}

private struct BigNumber: View {
    let value: String
    let unit: String
    var size: CGFloat = 34
    var color = Palette.text
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(value).font(HUDFont.display(size, black: true)).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.6)
            Text(unit).font(HUDFont.mono(12)).foregroundColor(Palette.dim)
        }
    }
}

/// Kleine Kurve ohne Beschriftung
private struct Spark: View {
    let values: [Double]
    let color: Color
    var body: some View {
        // Höchstens 80 Punkte, mehr sieht man so klein nicht
        let v = values.count <= 80 ? values : (0..<80).map { values[$0 * (values.count - 1) / 79] }
        let lo = v.min() ?? 0, hi = v.max() ?? 1, span = max(hi - lo, abs(hi) * 0.02, 0.001)
        GeometryReader { g in
            let w = g.size.width - 8, h = g.size.height - 8
            let pts = v.enumerated().map { i, x in CGPoint(x: 4 + w * CGFloat(i) / CGFloat(max(1, v.count - 1)), y: 4 + h * CGFloat(hi == lo ? 0.5 : (hi - x) / span)) }
            Path { p in p.addLines(pts) }.stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            if let l = pts.last { Circle().fill(color).frame(width: 6, height: 6).position(l) }
        }.accessibilityHidden(true)
    }
}

// MARK: - Übersicht

private struct ValuesOverview: View {
    @Binding var tab: Int
    @EnvironmentObject var w: WatchManager
    @ObservedObject private var labs = LabStore.shared
    @ObservedObject private var sugar = GlucoseStore.shared
    @ObservedObject private var bp = BPDiary.shared
    @ObservedObject private var food = NutritionStore.shared
    @Environment(\.palette) private var pal
    @State private var doctor = false
    @StateObject private var reader = HealthReader()
    @State private var health: [Glucose] = []
    @State private var watch = DailyInput()

    var body: some View {
        let series = labs.series, out = series.map(\.last).filter(\.v.outside), all = tiles, full = all.filter { $0.value != nil }
        VStack(alignment: .leading, spacing: 12) {
            if !labs.reports.isEmpty {
                Panel {
                    VStack(alignment: .leading, spacing: 4) {
                        Label2(text: out.isEmpty ? "Letzte Laborwerte" : "Außerhalb des Bereichs auf dem Befund")
                        if out.isEmpty {
                            Note(series.contains { $0.last.v.place == .inside } ? "Kein Wert liegt außerhalb der Bereiche, die auf deinen Befunden stehen." : "Auf deinen Befunden stehen keine Bereiche.", 16, Palette.text)
                        }
                        ForEach(out) { p in Button { tab = 1 } label: { ValueRow(p: p) }.buttonStyle(.plain) }
                        Note("Die Bereiche stammen von deinem Befund. Was ein Wert für dich bedeutet, klärt deine Arztpraxis.", 12).padding(.top, 4)
                    }
                }
            } else if full.isEmpty { first }
            // Was Werte hat, steht oben. Die Reihenfolge bleibt sonst gleich.
            ForEach(full) { view($0) }
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) { IconChip(symbol: "square.and.pencil", color: labColor, size: 36); Text("Für den Arzttermin").font(HUDFont.display(18)).foregroundColor(Palette.text) }
                    Note("Deine Fragen, Medikamente und die wichtigsten Werte auf einem Blatt, als PDF zum Zeigen oder Ausdrucken.", 16, Palette.text)
                    Button("Blatt vorbereiten") { doctor = true }.buttonStyle(HUDButtonStyle())
                }
            }
            if labs.reports.isEmpty && !full.isEmpty { first }
            ForEach(all.filter { $0.value == nil }) { view($0) }
            Privacy()
        }
        .sheet(isPresented: $doctor) { DoctorView().environmentObject(w).environment(\.palette, pal) }
        .task {
            watch = InsightEngine.input(history: w.history, live: w.live, health: nil)
            health = await sugar.readHealth(days: 7)
            // Nur lesen, wenn die Erlaubnis schon geklärt ist: Diese Seite soll kein Fenster von Apple öffnen
            if !Screenshots.active, await HealthExporter.shared.permissionSettled {
                await reader.load(days: 7)
                watch = InsightEngine.input(history: w.history, live: w.live, health: reader)
            }
        }
    }

    private var first: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Text("Alle Werte an einem Ort").font(HUDFont.display(19)).foregroundColor(Palette.text)
                Note("Fotografiere deinen Laborbefund. DigiFit liest Werte und Referenzbereiche und zeigt dir den Verlauf.", 16, Palette.text)
                Button("Ersten Befund erfassen") { tab = 1 }.buttonStyle(HUDButtonStyle(filled: true))
            }
        }
    }

    /// `value` nil = noch keine Werte
    private struct Tile: Identifiable {
        let id: String, symbol: String, color: Color, value: String?, unit: String, sub: String, curve: [Double], go: () -> Void
    }

    private var tiles: [Tile] {
        let list = GlucoseStore.merged(sugar.own, health, from: Date().addingTimeInterval(-7 * 86_400)), s = GlucoseStore.Stats(list, nil), b = bp.entries.last
        let rest = week(watch.resting), sleep = week(watch.sleepHours), steps = week(watch.steps), weights = food.weights.sorted { $0.date < $1.date }, w = weights.last, none = "Noch keine Werte von der Uhr"
        func stats(_ card: String) { StatsStart.card = card; Router.shared.open(.statistik) }
        var out: [Tile] = []
        out.append(Tile(id: "Blutzucker", symbol: "drop.fill", color: sugarColor, value: s.map { sugar.show($0.avg) }, unit: sugar.unit,
                        sub: s == nil ? "Sensor verbinden oder Datei öffnen" : "Durchschnitt in 7 Tagen", curve: list.map(\.mg)) { tab = 2 })
        out.append(Tile(id: "Blutdruck", symbol: "heart.fill", color: Hue.pressure, value: b.map { "\($0.sys)/\($0.dia)" }, unit: "mmHg",
                        sub: b.map { "Gemessen am \(near($0.date))" } ?? "Messgerät fotografieren", curve: bp.entries.suffix(20).map { Double($0.sys) }) { Router.shared.open(.blutdruck) })
        out.append(Tile(id: "Ruhepuls", symbol: "waveform.path.ecg", color: Hue.pulse, value: avg(rest).map { "\(Int($0.rounded()))" }, unit: "BPM",
                        sub: rest.isEmpty ? none : "Durchschnitt in 7 Tagen", curve: rest) { stats("Ruhepuls") })
        out.append(Tile(id: "Schlaf", symbol: "moon.fill", color: Hue.sleep, value: avg(sleep).map { sleepTime($0 * 60) }, unit: "",
                        sub: sleep.isEmpty ? none : "Durchschnitt pro Nacht in 7 Tagen", curve: sleep) { stats("Schlaf") })
        out.append(Tile(id: "Schritte", symbol: "figure.walk", color: Hue.steps, value: avg(steps).map { Int($0.rounded()).formatted(.number.locale(german)) }, unit: "",
                        sub: steps.isEmpty ? none : "Durchschnitt pro Tag in 7 Tagen", curve: steps) { stats("Schritte") })
        out.append(Tile(id: "Gewicht", symbol: "scalemass.fill", color: Hue.weight, value: w.map { comma1($0.kg) }, unit: "kg",
                        sub: w.map { "Gewogen am \(near($0.date))" } ?? "Unter Ernährung eintragen", curve: weights.suffix(20).map(\.kg)) { Router.shared.open(.ernaehrung) })
        return out
    }

    /// Das Jahr nur, wenn es nicht das laufende ist
    private func near(_ d: Date) -> String {
        Calendar.current.isDate(d, equalTo: Date(), toGranularity: .year) ? d.formatted(Date.FormatStyle(locale: german).day().month(.abbreviated)) : dayText(d)
    }

    private func week(_ m: [Date: Double]) -> [Double] {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        return (0..<7).reversed().compactMap { m[cal.date(byAdding: .day, value: -$0, to: today)!] }
    }
    private func avg(_ l: [Double]) -> Double? { l.isEmpty ? nil : l.reduce(0, +) / Double(l.count) }

    private func view(_ t: Tile) -> some View {
        Button(action: t.go) {
            Panel {
                HStack(spacing: 12) {
                    IconChip(symbol: t.symbol, color: t.color, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Label2(text: t.id)
                        if let v = t.value { BigNumber(value: v, unit: t.unit, size: 22) }
                        Note(t.sub, 12)
                    }
                    Spacer(minLength: 0)
                    if t.curve.count > 1 { Spark(values: t.curve, color: t.color).frame(width: 92, height: 46) }
                }
            }
        }.buttonStyle(SoftPress())
    }
}

extension HealthExporter {
    /// true, wenn Apple Health beim Lesen kein Fenster mehr öffnen würde
    var permissionSettled: Bool {
        get async {
            guard isAvailable else { return false }
            return (try? await store.statusForAuthorizationRequest(toShare: writeTypes, read: HealthReader.readTypes)) == .unnecessary
        }
    }
}

/// Ein Laborwert als Zeile, mit kleinem Verlauf
private struct ValueRow: View {
    let p: LabStore.Point
    var curve: [Double] = []
    var body: some View {
        let v = p.v, r = LabStore.rangeText(v), c = v.outside ? Palette.amber : Palette.text
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(v.name).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text).lineLimit(1)
                Note((r.isEmpty ? "" : "Bereich \(r) · ") + shortDay(p.date), 12).lineLimit(1)
            }
            Spacer(minLength: 0)
            if curve.count > 1 { Spark(values: curve, color: labColor).frame(width: 44, height: 30) }
            VStack(alignment: .trailing, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(LabStore.text(v)).font(HUDFont.display(17)).foregroundColor(c)
                    Text(v.unit).font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                }
                // Mit Pfeil, damit die Lage nicht nur an der Farbe hängt
                if v.outside { Text((v.place == .low ? "↓ " : v.place == .high ? "↑ " : "! ") + LabStore.placeText(v)).font(HUDFont.body(12)).foregroundColor(c) }
            }.fixedSize()
        }
        .frame(minHeight: 50).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Labor

/// Ein Wert in der Kontrolle. Alles ist Text, bis gespeichert wird.
struct LabEdit: Identifiable {
    let id = UUID()
    var name = "", value = "", unit = "", lo = "", hi = ""
    var unsure = false
    private var from: LabValue?
    private var original = ""

    init() {}
    init(_ v: LabValue, unsure: Bool) {
        name = v.name; value = LabStore.text(v, grouping: false); unit = v.unit
        lo = v.lo.map { LabStore.num($0, grouping: false) } ?? ""; hi = v.hi.map { LabStore.num($0, grouping: false) } ?? ""
        self.unsure = unsure; from = v; original = value
    }

    /// nil = so lässt es sich nicht speichern
    func build() -> LabValue? {
        func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }
        func num(_ s: String) -> Double? { Double(clean(s).replacingOccurrences(of: ",", with: ".")) }
        var t = clean(value), sign = ""
        if let c = t.first, c == "<" || c == ">" { sign = String(c); t = String(t.dropFirst()) }
        let nm = clean(name)
        guard let n = num(t), n.isFinite, !nm.isEmpty else { return nil }
        let l = num(lo), h = num(hi)
        if (!clean(lo).isEmpty && l == nil) || (!clean(hi).isEmpty && h == nil) { return nil }
        if let l, let h, l > h { return nil }
        let mark = value == original ? from?.mark ?? "" : ""
        if let from, from.name == nm { return LabValue(id: from.id, name: nm, value: n, sign: sign, unit: clean(unit), lo: l, hi: h, mark: mark) }
        let item = LabCatalog.find(nm)
        return LabValue(id: item?.id ?? "x:" + LabCatalog.norm(nm), name: item?.name ?? nm, value: n, sign: sign, unit: clean(unit), lo: l, hi: h, mark: mark)
    }
}

@MainActor
final class LabDraft: ObservableObject, Identifiable {
    let report: LabReport?
    @Published var rows: [LabEdit]
    @Published var photo: UIImage?
    @Published var date: Date
    @Published var dateKnown: Bool
    @Published var title: String
    @Published var busy = 0
    @Published var info = ""

    init(_ r: LabReport? = nil) {
        report = r
        rows = r?.values.map { LabEdit($0, unsure: false) } ?? []
        date = r?.date ?? Calendar.current.startOfDay(for: Date())
        dateKnown = r != nil
        title = r?.title ?? ""
    }

    /// Nur für Bildschirmfotos: liest das Bild aus „lab.photo“. Bei einer .tsv kommen die Wörter fertig aus der Datei
    /// (Foto mit gleichem Namen daneben), weil die Texterkennung im Simulator über eine Minute braucht.
    static let sample: LabDraft = {
        let d = LabDraft()
        guard Screenshots.active, let path = UserDefaults.standard.string(forKey: "lab.photo") else { return d }
        if path.hasSuffix(".tsv") {
            d.photo = UIImage(contentsOfFile: path.replacingOccurrences(of: ".tsv", with: ".jpg"))
            let text = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
            var words: [OcrWord] = []
            for line in text.components(separatedBy: "\n").dropFirst() {
                let c = line.components(separatedBy: "\t")
                guard c.count == 12, c[0] == "5", let x = Double(c[6]), let y = Double(c[7]), let w = Double(c[8]), let h = Double(c[9]) else { continue }
                words.append(OcrWord(text: c[11], cx: x + w / 2, cy: y + h / 2, w: w, h: h))
            }
            d.add(LabParser.parse(words))
        } else if let i = UIImage(contentsOfFile: path) { d.read(i) }
        return d
    }()

    private func add(_ p: LabPage?) {
        guard let p else { info = "Die Texterkennung hat nicht geklappt. Versuch es bitte noch einmal."; return }
        if !dateKnown, let d = p.date { date = d; dateKnown = true }
        let have = Set(rows.compactMap { $0.build()?.series }), new = p.values.filter { !have.contains($0.value.series) }
        rows += new.map { LabEdit($0.value, unsure: $0.unsure) }
        info = !new.isEmpty ? "" : rows.isEmpty
            ? "Ich habe keine Laborwerte gefunden. Fotografiere die Seite gerade von oben, bei gutem Licht und so, dass die Tabelle das Bild ausfüllt."
            : "Auf dieser Seite waren keine weiteren Werte."
    }

    func read(_ image: UIImage) {
        busy += 1; info = ""
        if photo == nil { photo = LabPhoto.upright(image, 1200) }
        Task { add(await LabPhoto.read(image)); busy -= 1 }
    }

    func read(pdfs: [URL]) {
        busy += 1; info = ""
        Task {
            var failed = false
            for u in pdfs {
                let open = u.startAccessingSecurityScopedResource()
                let data = try? Data(contentsOf: u)
                if open { u.stopAccessingSecurityScopedResource() }
                guard let data, let doc = PDFDocument(data: data), !doc.isLocked, doc.pageCount > 0 else { failed = true; continue }
                for i in 0..<min(LabPhoto.maxPages, doc.pageCount) {
                    guard let img = await LabPhoto.page(doc, i) else { continue }
                    if photo == nil { photo = LabPhoto.upright(img, 1200) }
                    add(await LabPhoto.read(img))
                }
            }
            busy -= 1
            if failed { info = "Das PDF ließ sich nicht öffnen. Mit Passwort geht es nicht, dann hilft ein Foto oder Bildschirmfoto." }
        }
    }
}

private struct LabTab: View {
    @ObservedObject private var store = LabStore.shared
    @Environment(\.palette) var pal
    @State private var camera = false
    @State private var pending: UIImage?
    @State private var picked: PhotosPickerItem?
    @State private var files = false
    @State private var draft: LabDraft?
    @State private var detail: LabStore.Series?
    @State private var toDelete: LabReport?
    @State private var loadError = false

    private func start(_ i: UIImage) { let d = LabDraft(); d.read(i); draft = d }

    var body: some View {
        let series = store.series
        VStack(alignment: .leading, spacing: 12) {
            Button { camera = true } label: { Label("Befund fotografieren", systemImage: "camera.fill") }.buttonStyle(HUDButtonStyle(filled: true))
            HStack(spacing: 8) {
                PhotosPicker(selection: $picked, matching: .images) { Text("Aus Fotos") }.buttonStyle(HUDButtonStyle())
                Button("PDF") { files = true }.buttonStyle(HUDButtonStyle())
                Button("Von Hand") { let d = LabDraft(); d.rows = [LabEdit()]; draft = d }.buttonStyle(HUDButtonStyle())
            }
            Note("Der Text wird nur auf deinem iPhone gelesen. Foto und PDF werden nicht gespeichert, nur die Werte.")
            if series.isEmpty {
                Panel { Note("Noch kein Befund. Fotografiere die Tabelle mit den Werten, bei mehreren Seiten eine nach der anderen.", 16, Palette.text) }
            }
            ForEach(LabCatalog.groups, id: \.self) { g in
                let l = series.filter { LabCatalog.group($0.last.v.id) == g }
                if !l.isEmpty {
                    Panel {
                        VStack(alignment: .leading, spacing: 4) {
                            Label2(text: g)
                            ForEach(l) { s in
                                Button { detail = s } label: { ValueRow(p: s.last, curve: s.points.map(\.v.value)) }.buttonStyle(.plain).accessibilityHint("Verlauf zeigen")
                            }
                        }
                    }
                }
            }
            if !store.reports.isEmpty { reports }
            Privacy()
        }
        // Erst wenn die Kamera ganz zu ist, das nächste Fenster öffnen
        .sheet(isPresented: $camera, onDismiss: { if let p = pending { pending = nil; start(p) } }) { CameraPicker { pending = $0 }.ignoresSafeArea() }
        .sheet(item: $draft) { LabReviewView(d: $0).environment(\.palette, pal) }
        .sheet(item: $detail) { LabDetailView(s: $0).environment(\.palette, pal) }
        .fileImporter(isPresented: $files, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { r in
            if case .success(let u) = r, !u.isEmpty { let d = LabDraft(); d.read(pdfs: u); draft = d }
        }
        .onChange(of: picked) { item in
            guard let item else { return }
            Task { @MainActor in
                if let d = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: d) { start(img) } else { loadError = true }
                picked = nil
            }
        }
        .alert("Das Foto konnte nicht geladen werden.", isPresented: $loadError) { Button("OK", role: .cancel) {} }
        .confirmationDialog("Diesen Befund löschen?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }), titleVisibility: .visible, presenting: toDelete) { r in
            Button("Löschen", role: .destructive) { store.delete(r) }
        } message: { r in Text("\(dayText(r.date)), \(count(r.values.count))") }
    }

    private var reports: some View {
        Panel {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Label2(text: "Befunde")
                    Spacer()
                    if let u = store.csv() { ShareLink(item: u) { Label("Tabelle", systemImage: "square.and.arrow.up").font(HUDFont.mono(11)) } }
                }.padding(.bottom, 6)
                ForEach(store.reports.reversed()) { r in
                    HStack {
                        Button { draft = LabDraft(r) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(dayText(r.date)).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text)
                                Note((r.title.isEmpty ? "" : r.title + " · ") + count(r.values.count), 12)
                            }.frame(maxWidth: .infinity, minHeight: 50, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityHint("Befund ändern")
                        Button { toDelete = r } label: { Image(systemName: "trash").foregroundColor(Palette.dim).frame(width: 40, height: 44) }
                            .buttonStyle(.plain).accessibilityLabel("Befund löschen")
                    }.overlay(alignment: .top) { Rectangle().fill(Palette.dim.opacity(0.2)).frame(height: 1) }
                }
            }
        }
    }
}

private struct SheetHead: View {
    let title: String
    let button: String
    @Environment(\.dismiss) var dismiss
    var body: some View {
        HStack {
            Text(title).font(HUDFont.title).tracking(HUDFont.wide(2)).textCase(HUDFont.textCase).foregroundColor(Palette.text).lineLimit(2).minimumScaleFactor(0.7)
            Spacer()
            Button(button) { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 120)
        }
    }
}

/// Kontrolle: jeder gelesene Wert ist änderbar, unsichere müssen bestätigt, geändert oder entfernt werden
struct LabReviewView: View {
    @ObservedObject var d: LabDraft
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var camera = false

    var body: some View {
        let built = d.rows.map { $0.build() }, unsure = d.rows.filter(\.unsure).count
        let doubles = Set(Dictionary(grouping: built.compactMap { $0?.series }) { $0 }.filter { $0.value.count > 1 }.keys)
        let ok = !d.rows.isEmpty && unsure == 0 && !built.contains { $0 == nil } && doubles.isEmpty && d.busy == 0
        ZStack {
            HUDBackground()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    SheetHead(title: d.report == nil ? "Werte prüfen" : "Befund ändern", button: "Abbrechen")
                    if let p = d.photo {
                        Image(uiImage: p).resizable().scaledToFit().frame(maxHeight: 300).clipShape(ChamferShape()).frame(maxWidth: .infinity).accessibilityLabel("Foto vom Befund")
                    }
                    if d.busy > 0 { HStack { ProgressView().tint(pal.accent); Note("Lese den Befund …", 15) } }
                    if !d.info.isEmpty { Note(d.info, 15, Palette.amber) }
                    if !d.rows.isEmpty, d.busy == 0, d.photo != nil {
                        Note(count(d.rows.count) + " gelesen" + (unsure == 0 ? ". Vergleiche sie bitte mit dem Befund." : ", \(unsure) davon unsicher. Vergleiche die markierten bitte genau."), 16, Palette.text)
                    }
                    DatePicker("Blutabnahme", selection: Binding(get: { d.date }, set: { d.date = Calendar.current.startOfDay(for: $0); d.dateKnown = true }), in: ...Date(), displayedComponents: .date)
                        .font(HUDFont.body(16)).foregroundColor(Palette.text)
                    if !d.dateKnown, d.busy == 0 { Note("Das Datum stand nicht lesbar auf dem Befund. Stimmt der Tag?", 13, Palette.amber) }
                    TextField("Notiz, z. B. Hausarzt", text: $d.title).textFieldStyle(HUDFieldStyle())
                    ForEach($d.rows) { $e in
                        let v = e.build(), id = e.id
                        LabEditRow(e: $e, bad: v == nil, twice: v.map { doubles.contains($0.series) } ?? false) { d.rows.removeAll { $0.id == id } }
                    }
                    HStack(spacing: 10) {
                        Button { d.rows.append(LabEdit()) } label: { Label("Wert", systemImage: "plus") }.buttonStyle(HUDButtonStyle())
                        Button { camera = true } label: { Label("Weitere Seite", systemImage: "camera.fill") }.buttonStyle(HUDButtonStyle())
                    }
                    if !ok, d.busy == 0, !d.rows.isEmpty {
                        Note(unsure > 0 ? "Zum Speichern bitte die markierten Werte bestätigen, ändern oder entfernen." : !doubles.isEmpty ? "Ein Wert steht doppelt da. Bitte einen davon entfernen." : "Bei einem Wert fehlt noch etwas.", 13, Palette.amber)
                    }
                    Button("Speichern") { save(built.compactMap { $0 }) }.buttonStyle(HUDButtonStyle(filled: true)).disabled(!ok)
                }.padding(16)
            }
        }
        .interactiveDismissDisabled(!d.rows.isEmpty)   // nicht aus Versehen wegwischen
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fertig") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) } } }
        .environment(\.locale, german)
        .sheet(isPresented: $camera) { CameraPicker { d.read($0) }.ignoresSafeArea() }
    }

    private func save(_ v: [LabValue]) {
        var r = d.report ?? LabReport(date: d.date, values: v)
        r.date = d.date; r.title = String(d.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)); r.values = v
        LabStore.shared.save(r)
        dismiss()
        Router.shared.flash(count(v.count) + " gespeichert")
    }
}

private struct LabEditRow: View {
    @Binding var e: LabEdit
    let bad: Bool
    let twice: Bool
    let onDelete: () -> Void

    var body: some View {
        let warn = e.unsure || twice
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                TextField("Name, z. B. Ferritin", text: $e.name).textFieldStyle(HUDFieldStyle()).accessibilityLabel("Name")
                Button(action: onDelete) { Image(systemName: "xmark").foregroundColor(Palette.red).frame(width: 40, height: 44) }
                    .buttonStyle(.plain).accessibilityLabel("\(e.name.isEmpty ? "Wert" : e.name) entfernen")
            }
            // Vorschläge beim Eintippen von Hand
            let hits = suggestions
            if !hits.isEmpty {
                HStack(spacing: 8) { ForEach(hits, id: \.id) { h in
                    Button(h.name) { e.name = h.name; if e.unit.isEmpty, let u = LabCatalog.usualUnits(h.id), u.count == 1 { e.unit = u[0] } }.buttonStyle(HUDButtonStyle())
                } }
            }
            // „mmol/mol“ braucht mehr Platz als eine Zahl
            GeometryReader { g in
                let w = max(0, g.size.width - 18)
                HStack(spacing: 6) {
                    cell("Wert", $e.value, "0123456789<>,. ", w * 0.24)
                    cell("Einheit", $e.unit, nil, w * 0.32)
                    cell("von", $e.lo, "0123456789,.", w * 0.22)
                    cell("bis", $e.hi, "0123456789,.", w * 0.22)
                }
            }.frame(height: 48 + 16 * TextScale.f)
            if e.unsure {
                HStack {
                    Note("Bitte mit dem Befund vergleichen", 13, Palette.amber)
                    Spacer()
                    Button("Stimmt") { e.unsure = false }.buttonStyle(HUDButtonStyle()).frame(width: 110).disabled(bad)
                }
            }
        }
        .padding(10)
        .overlay(ChamferShape(cut: 9.7).stroke(warn ? Palette.amber : Palette.dim.opacity(0.25), lineWidth: warn ? 2 : 1))
    }

    private var suggestions: [LabCatalog.Item] {
        let q = LabCatalog.norm(e.name)
        guard q.count >= 2, !LabCatalog.items.contains(where: { $0.name == e.name }), LabCatalog.find(e.name) == nil else { return [] }
        return Array(LabCatalog.items.filter { $0.words.contains { $0.hasPrefix(q) } }.prefix(3))
    }

    private func cell(_ label: String, _ v: Binding<String>, _ allowed: String?, _ width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Note(label, 11)
            TextField("–", text: Binding(get: { v.wrappedValue }, set: { s in
                let c = String(allowed.map { a in s.filter { a.contains($0) } } ?? s).prefix(12)
                if c != v.wrappedValue { v.wrappedValue = String(c); e.unsure = false }   // von Hand geändert = geprüft
            }))
            .keyboardType(allowed == nil ? .default : label == "Wert" ? .numbersAndPunctuation : .decimalPad)
            .autocorrectionDisabled().textInputAutocapitalization(.never)
            .font(HUDFont.body(16)).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 8).frame(height: 44)
            .background(ChamferShape(cut: 6.5).fill(Palette.fill))
            .accessibilityLabel(label)
        }
        .frame(width: width)
    }
}

/// Verlauf eines Laborwerts mit dem Bereich vom letzten Befund
struct LabDetailView: View {
    let s: LabStore.Series
    var body: some View {
        let v = s.last.v, place = LabStore.placeText(v), range = LabStore.rangeText(v)
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    SheetHead(title: v.name, button: "Fertig")
                    BigNumber(value: LabStore.text(v), unit: v.unit, color: v.outside ? Palette.amber : Palette.text)
                    Note(place.isEmpty ? "Befund vom \(dayText(s.last.date))" : "\(place.prefix(1).uppercased())\(place.dropFirst()), laut Befund vom \(dayText(s.last.date))", 15)
                    if s.points.count > 1 {
                        Panel {
                            VStack(alignment: .leading, spacing: 8) {
                                Trend(dots: s.points.map { .init(t: $0.date, v: $0.v.value, out: $0.v.outside, part: 0) }, lo: v.lo, hi: v.hi, color: labColor)
                                if !range.isEmpty { Note("Grüne Fläche: Bereich vom letzten Befund (\(range) \(v.unit))", 12) }
                            }
                        }
                    } else { Note("Mit dem nächsten Befund siehst du hier den Verlauf.", 15) }
                    Panel {
                        VStack(spacing: 8) {
                            ForEach(s.points.reversed()) { p in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(dayText(p.date)).font(HUDFont.body(16)).foregroundColor(Palette.text)
                                        let r = LabStore.rangeText(p.v)
                                        if !r.isEmpty { Note("Bereich \(r)", 12) }
                                    }
                                    Spacer()
                                    Text(LabStore.text(p.v) + (p.v.place == .low ? " ↓" : p.v.place == .high ? " ↑" : p.v.outside ? " !" : ""))
                                        .font(HUDFont.display(17)).foregroundColor(p.v.outside ? Palette.amber : Palette.text)
                                }.frame(minHeight: 40).accessibilityElement(children: .combine)
                            }
                        }
                    }
                    Note("Labore messen verschieden. Vergleiche Werte am besten aus demselben Labor und frag deine Arztpraxis, was sie für dich bedeuten.", 12)
                }.padding(16)
            }
        }
        .environment(\.locale, german)
    }
}

// MARK: - Diagramme

/// Zeitachse ohne Beschriftung kurz vor dem rechten Rand, dort würde sie abgeschnitten
private func timeAxis(until last: Date) -> some AxisContent {
    AxisMarks { v in
        AxisGridLine()
        AxisTick()
        if let t = v.as(Date.self), t < last { AxisValueLabel() }
    }
}

/// Bereich als grüne Fläche, Punkte außerhalb als Raute in Bernstein
private struct Trend: View {
    /// `part`: Zwischen verschiedenen Teilen (Messlücken) wird keine Linie gezogen
    struct Dot { let t: Date, v: Double, out: Bool, part: Int }
    let dots: [Dot]
    let lo: Double?
    let hi: Double?
    let color: Color
    var showDots = true
    var span: ClosedRange<Date>?

    var body: some View {
        let all = dots.map(\.v) + [lo, hi].compactMap { $0 }
        let a = all.min() ?? 0, b = all.max() ?? 1, pad = max(b - a, abs(b) * 0.05, 0.01) * 0.12
        let bottom = max(0, a - pad), top = b + pad
        let x = span ?? dots[0].t...max(dots[dots.count - 1].t, dots[0].t.addingTimeInterval(1))
        Chart {
            if lo != nil || hi != nil {
                RectangleMark(xStart: .value("Von", x.lowerBound), xEnd: .value("Bis", x.upperBound), yStart: .value("Ab", lo ?? bottom), yEnd: .value("Bis zu", hi ?? top))
                    .foregroundStyle(Palette.green.opacity(0.16))
            }
            ForEach(Array(dots.enumerated()), id: \.offset) { _, d in
                LineMark(x: .value("Zeit", d.t), y: .value("Wert", d.v), series: .value("Teil", d.part)).foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            if showDots {
                ForEach(Array(dots.enumerated()), id: \.offset) { _, d in
                    PointMark(x: .value("Zeit", d.t), y: .value("Wert", d.v)).foregroundStyle(d.out ? Palette.amber : color).symbol(d.out ? BasicChartSymbolShape.diamond : BasicChartSymbolShape.circle).symbolSize(d.out ? 80 : 40)
                }
            }
        }
        .chartXScale(domain: x).chartYScale(domain: bottom...top).chartLegend(.hidden)
        .chartXAxis { timeAxis(until: x.lowerBound.addingTimeInterval(x.upperBound.timeIntervalSince(x.lowerBound) * 0.92)) }
        .chartYAxis { AxisMarks(position: .leading) }
        .frame(height: 190)
    }
}

// MARK: - Blutzucker

private struct SugarTab: View {
    @ObservedObject private var store = GlucoseStore.shared
    @Environment(\.palette) var pal
    @State private var days = Screenshots.active ? max(1, UserDefaults.standard.integer(forKey: "sugar.days")) : 1
    @State private var health: [Glucose] = []
    @State private var now = Date()
    @State private var info = ""
    @State private var files = false
    @State private var add = false
    @State private var edit = false
    @State private var clear = false

    var body: some View {
        let cal = Calendar.current
        let from = days == 1 ? now.addingTimeInterval(-86_400) : cal.date(byAdding: .day, value: 1 - days, to: cal.startOfDay(for: now))!
        let list = GlucoseStore.merged(store.own, health, from: from)
        VStack(alignment: .leading, spacing: 12) {
            Segmented(options: [(1, "24 Std."), (7, "7 Tage"), (30, "30 Tage"), (90, "90 Tage")], selection: $days)
            if let s = GlucoseStore.Stats(list, store.range), let last = list.last {
                Panel {
                    VStack(alignment: .leading, spacing: 8) {
                        Label2(text: "Letzter Wert")
                        BigNumber(value: store.show(last.mg), unit: store.unit)
                        Note(stamp(last.t))
                        if days > 1 {
                            bars(list, from)
                            Note("Balken: niedrigster bis höchster Wert am Tag, Strich: Durchschnitt", 12)
                        } else if list.count > 1 {
                            Trend(dots: dots(list), lo: store.range.map { conv($0.lowerBound) }, hi: store.range.map { conv($0.upperBound) }, color: sugarColor, showDots: list.count < 30, span: from...max(now, last.t))
                        }
                    }
                }
                stats(s)
            } else {
                Panel {
                    Note(store.own.isEmpty && health.isEmpty ? "Noch keine Werte. Verbinde deinen Sensor über Apple Health, öffne eine Sensor-Datei oder trag einen Wert ein." : "In diesem Zeitraum gibt es keine Werte.", 16, Palette.text)
                }
            }
            if health.isEmpty { connect }
            HStack(spacing: 10) {
                Button("Sensor-Datei öffnen") { files = true }.buttonStyle(HUDButtonStyle())
                Button("Von Hand") { add = true }.buttonStyle(HUDButtonStyle())
            }
            if !info.isEmpty { Note(info, 15, Palette.text) }
            GuideCard("zucker", "zuckerdatei")
            settings
            saved
            Note("Nicht für Entscheidungen über Insulin oder Essen gedacht. Dafür gilt die App deines Sensors.", 13, Palette.text)
            Privacy()
        }
        .task(id: days) { await reload() }
        .fileImporter(isPresented: $files, allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText], allowsMultipleSelection: true) { r in
            if case .success(let u) = r { open(u) }
        }
        .sheet(isPresented: $add) { SugarEntry().environment(\.palette, pal) }
        .sheet(isPresented: $edit) { SugarRange().environment(\.palette, pal) }
        .confirmationDialog("Alle Werte aus Sensor-Dateien löschen?", isPresented: $clear, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) { store.deleteFiles() }
        } message: { Text("Von Hand eingetragene bleiben.") }
    }

    private func conv(_ mg: Double) -> Double { store.mmol ? mg / Glucose.mmolFactor : mg }
    private func reload() async { health = await store.readHealth(days: days == 1 ? 2 : days); now = Date() }

    /// Bei mehr als 45 Minuten ohne Wert beginnt ein neuer Teil der Linie
    private func dots(_ l: [Glucose]) -> [Trend.Dot] {
        var part = 0, before = l[0].t
        return l.map { g in
            if g.t.timeIntervalSince(before) > 45 * 60 { part += 1 }
            before = g.t
            return Trend.Dot(t: g.t, v: conv(g.mg), out: false, part: part)
        }
    }

    private func bars(_ l: [Glucose], _ from: Date) -> some View {
        struct Day: Identifiable { let id: Date, lo: Double, hi: Double, avg: Double }
        let cal = Calendar.current, end = cal.date(byAdding: .day, value: days, to: from)!
        // In Schritten mit festen Typen, sonst bricht der Swift-Compiler auf langsamen Macs ab
        let groups: [Date: [Glucose]] = Dictionary(grouping: l) { cal.startOfDay(for: $0.t) }
        var d: [Day] = groups.map { (k: Date, v: [Glucose]) -> Day in
            let mg: [Double] = v.map { $0.mg }
            let mean: Double = mg.reduce(0, +) / Double(mg.count)
            return Day(id: k, lo: conv(mg.min()!), hi: conv(mg.max()!), avg: conv(mean))
        }
        d.sort { $0.id < $1.id }
        let r = store.range
        let lows: [Double] = d.map { $0.lo }, highs: [Double] = d.map { $0.hi }
        let rLow: Double = r.map { conv($0.lowerBound) } ?? .infinity, rHigh: Double = r.map { conv($0.upperBound) } ?? 0
        let a: Double = min(lows.min() ?? 0, rLow) * 0.9
        let b: Double = max(highs.max() ?? 1, rHigh) * 1.06
        let w: CGFloat = days == 7 ? 14 : days == 30 ? 6 : 2.5
        return Chart {
            if let r {
                RectangleMark(xStart: .value("Von", from), xEnd: .value("Bis", end), yStart: .value("Ab", conv(r.lowerBound)), yEnd: .value("Bis zu", conv(r.upperBound))).foregroundStyle(Palette.green.opacity(0.16))
            }
            ForEach(d) { x in
                let mid = x.id.addingTimeInterval(43_200)
                BarMark(x: .value("Tag", mid), yStart: .value("Niedrigster", x.lo), yEnd: .value("Höchster", max(x.hi, x.lo + (b - a) * 0.015)), width: .fixed(w)).foregroundStyle(sugarColor.opacity(0.75)).cornerRadius(w / 2)
                RectangleMark(x: .value("Tag", mid), y: .value("Durchschnitt", x.avg), width: .fixed(w), height: .fixed(2)).foregroundStyle(Palette.text)
            }
        }
        .chartXScale(domain: from...end).chartYScale(domain: a...b)
        .chartXAxis { timeAxis(until: from.addingTimeInterval(end.timeIntervalSince(from) * 0.85)) }
        .chartYAxis { AxisMarks(position: .leading) }
        .frame(height: 190)
    }

    private func stats(_ s: GlucoseStore.Stats) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                Label2(text: s.count == 1 ? "1 Messwert" : s.count.formatted(.number.locale(german)) + " Messwerte")
                HStack {
                    ForEach([("Durchschnitt", s.avg), ("Niedrigster", s.lo), ("Höchster", s.hi)], id: \.0) { t, v in
                        VStack(alignment: .leading, spacing: 2) {
                            Note(t, 13)
                            Text(store.show(v)).font(HUDFont.display(22)).foregroundColor(Palette.text)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if let r = store.range {
                    let outside = s.below + s.above
                    Note("Dein Bereich \(store.show(r.lowerBound))–\(store.show(r.upperBound)): \(outsideText(s))", 15, outside == 0 ? Palette.text : Palette.amber)
                }
            }
        }
    }

    private func outsideText(_ s: GlucoseStore.Stats) -> String {
        let n = s.below + s.above, p = Double(n) * 100 / Double(s.count)
        if n == 0 { return "alle Werte darin" }
        let share = p < 1 ? "unter 1" : "\(Int(p.rounded()))"
        return "\(count(s.below)) darunter, \(s.above) darüber (\(share)\u{00A0}%\u{00A0}außerhalb)"
    }

    private var connect: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                Text("Sensor verbinden").font(HUDFont.display(17)).foregroundColor(Palette.text)
                if store.asked {
                    Note("In Apple Health liegen für diesen Zeitraum keine Zuckerwerte, die DigiFit lesen darf. Prüf in der App Health unter deinem Profil bei „Apps“, ob DigiFit den Blutzucker lesen darf und ob deine Sensor-App ihn dort speichert.", 14)
                    Button("Noch einmal nachsehen") { Task { await reload() } }.buttonStyle(HUDButtonStyle())
                } else {
                    Note("Schreibt deine Sensor-App in Apple Health, liest DigiFit die Werte dort mit. Bei Dexcom kommen sie mit 3 Stunden Verzögerung an.", 14)
                    Button("Mit Apple Health verbinden") { Task { if let e = await store.askHealth() { info = e } else { await reload() } } }.buttonStyle(HUDButtonStyle(filled: true))
                }
            }
        }
    }

    private var settings: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Einheit und Bereich")
                Segmented(options: [(false, "mg/dl"), (true, "mmol/l")], selection: $store.mmol)
                Note(store.range.map { "Dein Bereich: \(store.show($0.lowerBound)) bis \(store.show($0.upperBound)) \(store.unit)" }
                     ?? "Hast du mit deiner Arztpraxis einen Zielbereich vereinbart? Trag ihn ein, dann siehst du ihn im Diagramm.", 14)
                Button(store.range == nil ? "Bereich eintragen" : "Bereich ändern") { edit = true }.buttonStyle(HUDButtonStyle())
            }
        }
    }

    @ViewBuilder private var saved: some View {
        let hand = Array(store.own.filter { $0.src == .hand }.suffix(20).reversed()), n = store.own.filter { $0.src == .file }.count
        if !hand.isEmpty || n > 0 {
            Panel {
                VStack(alignment: .leading, spacing: 4) {
                    if !hand.isEmpty { Label2(text: "Von Hand eingetragen") }
                    ForEach(Array(hand.enumerated()), id: \.offset) { _, g in
                        HStack {
                            Note(stamp(g.t), 14)
                            Spacer()
                            Text(store.show(g.mg)).font(HUDFont.display(17)).foregroundColor(Palette.text)
                            Button { store.delete(g); Router.shared.flash("Wert entfernt") { store.restore(g) } } label: { Image(systemName: "trash").foregroundColor(Palette.dim).frame(width: 40, height: 44) }.buttonStyle(.plain).accessibilityLabel("Wert löschen")
                        }
                    }
                    if n > 0 {
                        HStack {
                            Note(count(n) + " aus Dateien", 14)
                            Spacer()
                            Button("Löschen") { clear = true }.buttonStyle(HUDButtonStyle()).frame(width: 110)
                        }
                    }
                }
            }
        }
    }

    private func open(_ urls: [URL]) {
        Task { @MainActor in
            var new = 0, bad = 0, skipped = 0
            for u in urls {
                let access = u.startAccessingSecurityScopedResource()
                let size = (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                let data = size > 30_000_000 ? nil : try? Data(contentsOf: u)
                if access { u.stopAccessingSecurityScopedResource() }
                let r = await Task.detached(priority: .userInitiated) { data.flatMap { GlucoseFile.text($0) }.flatMap { GlucoseFile.parse($0) } }.value
                if let r { new += store.addFile(r.values); skipped += r.skipped } else { bad += 1 }
            }
            var t: [String] = []
            if bad < urls.count { t.append(new == 0 ? "Keine neuen Werte in der Datei." : new == 1 ? "1 neuer Wert übernommen." : "\(new.formatted(.number.locale(german))) neue Werte übernommen.") }
            if skipped > 0 { t.append(skipped == 1 ? "1 Zeile ohne lesbaren Wert ausgelassen." : "\(skipped) Zeilen ohne lesbaren Wert ausgelassen.") }
            if bad > 0 { t.append("In \(bad == 1 ? "einer Datei" : "\(bad) Dateien") habe ich keine Glukosewerte gefunden. Es muss eine CSV-Tabelle sein, z. B. aus LibreView oder Dexcom Clarity.") }
            info = t.joined(separator: " ")
            now = Date()
        }
    }
}

private struct SugarEntry: View {
    @ObservedObject private var store = GlucoseStore.shared
    @Environment(\.dismiss) var dismiss
    @State private var text = ""
    @State private var date = Date()
    var body: some View {
        let mg = store.parse(text, in: 10...1000)
        ZStack {
            HUDBackground()
            VStack(alignment: .leading, spacing: 14) {
                SheetHead(title: "Blutzucker eintragen", button: "Abbrechen")
                HStack {
                    TextField(store.mmol ? "z. B. 5,4" : "z. B. 98", text: $text).keyboardType(.decimalPad).textFieldStyle(HUDFieldStyle())
                    Text(store.unit).font(HUDFont.mono(13)).foregroundColor(Palette.dim)
                }
                DatePicker("Gemessen", selection: $date, in: ...Date().addingTimeInterval(60)).font(HUDFont.body(16)).foregroundColor(Palette.text)
                if !text.isEmpty, mg == nil { Note("Bitte prüf den Wert und die Einheit (\(store.unit)).", 14, Palette.amber) }
                Button("Speichern") { if let mg { store.add(Glucose(t: date, mg: mg)); dismiss() } }.buttonStyle(HUDButtonStyle(filled: true)).disabled(mg == nil)
                Spacer()
            }.padding(16)
        }.environment(\.locale, german).presentationDetents([.medium, .large])
    }
}

private struct SugarRange: View {
    @ObservedObject private var store = GlucoseStore.shared
    @Environment(\.dismiss) var dismiss
    @State private var lo = ""
    @State private var hi = ""
    var body: some View {
        let a = store.parse(lo, in: 20...600), b = store.parse(hi, in: 20...600), ok = a != nil && b != nil && a! < b!
        ZStack {
            HUDBackground()
            VStack(alignment: .leading, spacing: 14) {
                SheetHead(title: "Dein Bereich", button: "Abbrechen")
                Note("Trag den Bereich ein, den du mit deiner Arztpraxis vereinbart hast. DigiFit gibt keinen vor.", 15)
                HStack(spacing: 10) {
                    TextField("von", text: $lo).keyboardType(.decimalPad).textFieldStyle(HUDFieldStyle())
                    TextField("bis", text: $hi).keyboardType(.decimalPad).textFieldStyle(HUDFieldStyle())
                    Text(store.unit).font(HUDFont.mono(13)).foregroundColor(Palette.dim)
                }
                if !lo.isEmpty, !hi.isEmpty, !ok { Note("Bitte prüf beide Zahlen und die Einheit.", 14, Palette.amber) }
                Button("Speichern") { if let a, let b, a < b { store.setRange(a...b); dismiss() } }.buttonStyle(HUDButtonStyle(filled: true)).disabled(!ok)
                if store.range != nil { Button("Bereich entfernen") { store.setRange(nil); dismiss() }.buttonStyle(HUDButtonStyle()) }
                Spacer()
            }.padding(16)
        }
        .environment(\.locale, german).presentationDetents([.medium, .large])
        .onAppear { if let r = store.range { lo = store.show(r.lowerBound); hi = store.show(r.upperBound) } }
    }
}
