import SwiftUI

/// Kraft-Logbuch: Sätze mit Gewicht und Wiederholungen, automatische Steigerung,
/// persönliche Rekorde (geschätztes 1RM) und Muskel-Erholung.
struct LiftSet: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var exercise: String   // Exercise.id aus dem Katalog
    var kg: Double
    var reps: Int
    /// Geschätztes Maximalgewicht für eine Wiederholung (Epley)
    var oneRM: Double { reps <= 1 ? kg : kg * (1 + Double(reps) / 30) }
}

extension LiftSet {
    var work: LiftRules.Work { LiftRules.Work(kg: kg, reps: reps) }
}

final class StrengthLog: ObservableObject {
    static let shared = StrengthLog()
    @Published private(set) var sets: [LiftSet] = Storage.load("lifts.json", as: [LiftSet].self) ?? []

    func add(_ s: LiftSet) {
        let old = history(s.exercise).map(\.work), kind = LiftRules.kind(s.exercise)
        sets.append(s); Storage.save(sets, "lifts.json")
        if LiftRules.beats(kind, old, s.work) {
            Notifier.shared.post("🏆 Neuer Rekord: \(Catalog.exercise(s.exercise).name)",
                                 LiftRules.set(kind, s.work) + (s.kg > 0 ? " (geschätztes Maximum \(LiftRules.kg(s.oneRM)))" : ""), id: "pr")
        }
        Badges.shared.record(.workout)
    }
    func remove(_ s: LiftSet) { sets.removeAll { $0.id == s.id }; Storage.save(sets, "lifts.json") }
    func restore(_ s: LiftSet) { if !sets.contains(where: { $0.id == s.id }) { sets.append(s); Storage.save(sets, "lifts.json") } }

    func history(_ ex: String) -> [LiftSet] { sets.filter { $0.exercise == ex }.sorted { $0.date < $1.date } }
    func best(_ ex: String) -> Double? { history(ex).map(\.oneRM).max() }
    /// „62 kg“, „22 Wdh.“ oder „45 s“, nil ohne Sätze
    func short(_ ex: String) -> String? { LiftRules.short(LiftRules.kind(ex), history(ex).map(\.work)) }
    func record(_ ex: String) -> String? { LiftRules.record(LiftRules.kind(ex), history(ex).map(\.work)) }
    func today(_ ex: String) -> [LiftSet] { history(ex).filter { Calendar.current.isDateInToday($0.date) } }

    /// Letzte Einheit (anderer Tag als heute)
    func lastSession(_ ex: String) -> [LiftSet] {
        let old = history(ex).filter { !Calendar.current.isDateInToday($0.date) }
        guard let last = old.last else { return [] }
        return old.filter { Calendar.current.isDate($0.date, inSameDayAs: last.date) }
    }

    func suggestion(_ ex: String) -> String { LiftRules.suggestion(LiftRules.kind(ex), lastSession(ex).map(\.work)) }

    /// Bestwert je Tag: Wiederholungen oder Sekunden, wenn es ohne Gewicht zählt, sonst das geschätzte Maximum
    func dailyBest(_ ex: String) -> [Double] {
        let l = history(ex), reps = LiftRules.byReps(LiftRules.kind(ex), l.map(\.work))
        var byDay: [Date: Double] = [:]
        for s in l where !reps || s.kg <= 0 {
            let d = Calendar.current.startOfDay(for: s.date)
            byDay[d] = max(byDay[d] ?? 0, reps ? Double(s.reps) : s.oneRM)
        }
        return byDay.keys.sorted().map { byDay[$0]! }
    }

    /// Muskelgruppen und Stunden seit dem letzten Training
    func recovery() -> [(muscle: String, hours: Double)] {
        var last: [String: Date] = [:]
        for s in sets {
            for m in Catalog.exercise(s.exercise).muscles.components(separatedBy: ", ") {
                let key = m.trimmingCharacters(in: .whitespaces)
                if (last[key] ?? .distantPast) < s.date { last[key] = s.date }
            }
        }
        return last.map { (muscle: $0.key, hours: Date().timeIntervalSince($0.value) / 3600) }
            .filter { $0.hours < 24 * 7 }.sorted { $0.hours < $1.hours }
    }
}

/// Satz-Logger für eine Übung
struct LiftLogger: View {
    let exercise: Exercise
    @ObservedObject private var log = StrengthLog.shared
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var kg = 20.0
    @State private var reps = 10
    private var kind: LiftKind { LiftRules.kind(exercise.id) }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(exercise.name).font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    Text(log.suggestion(exercise.id)).font(HUDFont.body(16)).foregroundColor(Palette.green)
                    if let r = log.record(exercise.id) { Text(r).font(HUDFont.mono(11)).foregroundColor(pal.accent) }
                    RestCard()
                    inputPanel
                    SectionTitle(text: "Heute")
                    let today = log.today(exercise.id)
                    if today.isEmpty { Text("Noch kein Satz.").font(HUDFont.body(14)).foregroundColor(Palette.dim) }
                    ForEach(today) { s in row(s) }
                    let last = log.lastSession(exercise.id)
                    if !last.isEmpty {
                        SectionTitle(text: "Letztes Mal")
                        ForEach(last) { s in row(s, delete: false) }
                    }
                    let pts = log.dailyBest(exercise.id)
                    if pts.count > 1 {
                        SectionTitle(text: "Verlauf")
                        HRChart(values: pts).frame(height: 90)
                    }
                    RestSetup()
                    SectionTitle(text: "So geht’s")
                    Panel {
                        VStack(alignment: .leading, spacing: 6) {
                            ExercisePicture(exercise: exercise)
                            Text("Wofür: \(exercise.purpose)").font(HUDFont.body(15)).foregroundColor(Palette.green)
                            ForEach(Array(exercise.how.enumerated()), id: \.offset) { i, s in Text("\(i + 1). \(s)").font(HUDFont.body(15)) }
                            if !exercise.tip.isEmpty { Text(exercise.tip).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                        }
                    }
                }
                .padding(16)
            }
        }
        .flashBar()
        .onAppear {
            let s = LiftRules.start(kind, log.history(exercise.id).last?.work)
            kg = s.kg; reps = s.reps
        }
    }

    private var inputPanel: some View {
        Panel {
            VStack(spacing: 10) {
                if kind == .time {
                    step("Gehalten", LiftRules.secs(reps), "5 Sekunden") { reps = min(900, max(5, reps + 5 * $0)) }
                } else {
                    step(kind == .body ? "Zusatzgewicht" : "Gewicht", LiftRules.kg(kg), "2,5 Kilo") { kg = min(500, max(0, kg + 2.5 * Double($0))) }
                    step("Wiederholungen", "\(reps)", "Eine Wiederholung") { reps = min(200, max(1, reps + $0)) }
                }
                Button("Satz speichern") {
                    Haptic.success()
                    log.add(LiftSet(date: Date(), exercise: exercise.id, kg: kind == .time ? 0 : kg, reps: reps))
                    RestTimer.shared.start()
                }
                .buttonStyle(HUDButtonStyle(filled: true))
            }
        }
    }

    private func step(_ name: String, _ value: String, _ by: String, _ change: @escaping (Int) -> Void) -> some View {
        HStack {
            Label2(text: name).lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            Button { change(-1) } label: { Image(systemName: "minus") }.buttonStyle(HUDButtonStyle()).frame(width: 50).accessibilityLabel("\(by) weniger")
            Text(value).font(HUDFont.display(18)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(width: 100)
            Button { change(1) } label: { Image(systemName: "plus") }.buttonStyle(HUDButtonStyle()).frame(width: 50).accessibilityLabel("\(by) mehr")
        }
    }

    private func row(_ s: LiftSet, delete: Bool = true) -> some View {
        HStack {
            Text(LiftRules.set(kind, s.work)).font(HUDFont.mono(13)).foregroundColor(Palette.text)
            Spacer()
            Text(delete ? s.date.formatted(date: .omitted, time: .shortened) : s.date.formatted(Date.FormatStyle(locale: german).weekday(.abbreviated).day().month(.abbreviated)))
                .font(HUDFont.mono(10)).foregroundColor(Palette.dim)
            if delete { DeleteCross("Satz entfernen") { log.remove(s); Router.shared.flash("Satz entfernt") { log.restore(s) } } }
        }
    }
}

/// Übersicht: alle Gym-Übungen, Muskel-Erholung
struct StrengthView: View {
    @ObservedObject private var log = StrengthLog.shared
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var picked: Exercise?
    @State private var query = ""

    private struct Block: Identifiable { let id: String; let list: [Exercise] }
    private var needle: String { query.trimmingCharacters(in: .whitespaces) }
    /// Ausdauergeräte haben keine Sätze, dafür gibt es das Training mit Puls. Alte Einträge bleiben erreichbar.
    private var groups: [Block] {
        let used = Set(log.sets.map(\.exercise)), find = needle
        func fit(_ l: [Exercise]) -> [Exercise] {
            l.filter { (LiftRules.kind($0.id) != .cardio || used.contains($0.id)) && (find.isEmpty || "\($0.name) \($0.muscles)".localizedCaseInsensitiveContains(find)) }
        }
        let all = Catalog.equipment.map { Block(id: $0.name, list: fit($0.exercises)) } + [Block(id: "Körpergewicht", list: fit(Catalog.bodyweight.filter { $0.id != "rest" && $0.id != "breath" }))]
        return all.filter { !$0.list.isEmpty }
    }
    /// Übungen, die heute im Trainingsplan stehen
    private var planned: [Exercise] {
        if case .gym(let ids)? = Plans.shared.next?.kind { return ids.map(Catalog.exercise) }
        return []
    }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Kraft-Logbuch").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    RestCard()
                    recoveryPanel
                    SearchField("Übung oder Muskel suchen", text: $query)
                    if needle.isEmpty {
                        let plan = planned, last = LiftRules.recent(log.sets.map { (exercise: $0.exercise, t: $0.date.timeIntervalSince1970) }).map(Catalog.exercise)
                        if !plan.isEmpty {
                            SectionTitle(text: "Heute im Plan")
                            ForEach(plan) { ex in exerciseRow(ex) }
                        }
                        if !last.isEmpty {
                            SectionTitle(text: "Zuletzt")
                            ForEach(last) { ex in exerciseRow(ex) }
                        }
                    }
                    let list = groups
                    if list.isEmpty { Text("Keine Übung gefunden.").font(HUDFont.body(15)).foregroundColor(Palette.dim) }
                    ForEach(list) { g in
                        SectionTitle(text: g.id)
                        ForEach(g.list) { ex in exerciseRow(ex) }
                    }
                }
                .padding(16)
            }
        }
        .sheet(item: $picked) { LiftLogger(exercise: $0).environment(\.palette, pal) }
    }

    private var recoveryPanel: some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                Label2(text: "Muskel-Erholung")
                let r = log.recovery()
                if r.isEmpty {
                    Text("Noch keine Sätze in den letzten 7 Tagen.").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
                ForEach(r, id: \.muscle) { m in
                    HStack {
                        Text(m.muscle).font(HUDFont.body(15))
                        Spacer()
                        Text(m.hours < 48 ? "erholt sich (\(Int(m.hours)) h)" : "bereit")
                            .font(HUDFont.mono(11)).foregroundColor(m.hours < 48 ? Palette.amber : Palette.green)
                    }
                }
            }
        }
    }

    private func exerciseRow(_ ex: Exercise) -> some View {
        Button { picked = ex } label: {
            HStack(spacing: 12) {
                ExerciseStill(id: ex.id).frame(width: 64)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ex.name).font(HUDFont.body(16, bold: true)).foregroundColor(Palette.text)
                    Text(ex.muscles).font(HUDFont.body(13)).foregroundColor(Palette.dim)
                }
                Spacer()
                if let b = log.short(ex.id) { Text(b).font(HUDFont.mono(11)).foregroundColor(pal.accent).lineLimit(1).fixedSize() }
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}
