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

final class StrengthLog: ObservableObject {
    static let shared = StrengthLog()
    @Published private(set) var sets: [LiftSet] = Storage.load("lifts.json", as: [LiftSet].self) ?? []

    func add(_ s: LiftSet) {
        let before = best(s.exercise)
        sets.append(s); Storage.save(sets, "lifts.json")
        if let b = before, s.oneRM > b + 0.01 {
            Notifier.shared.post("🏆 Neuer Rekord: \(Catalog.exercise(s.exercise).name)",
                                 String(format: "%.1f kg × %d (geschätztes Maximum %.1f kg)", locale: german, s.kg, s.reps, s.oneRM), id: "pr")
        }
        Badges.shared.record(.workout)
    }
    func remove(_ s: LiftSet) { sets.removeAll { $0.id == s.id }; Storage.save(sets, "lifts.json") }
    func restore(_ s: LiftSet) { if !sets.contains(where: { $0.id == s.id }) { sets.append(s); Storage.save(sets, "lifts.json") } }

    func history(_ ex: String) -> [LiftSet] { sets.filter { $0.exercise == ex }.sorted { $0.date < $1.date } }
    func best(_ ex: String) -> Double? { history(ex).map(\.oneRM).max() }
    func today(_ ex: String) -> [LiftSet] { history(ex).filter { Calendar.current.isDateInToday($0.date) } }

    /// Letzte Einheit (anderer Tag als heute)
    func lastSession(_ ex: String) -> [LiftSet] {
        let old = history(ex).filter { !Calendar.current.isDateInToday($0.date) }
        guard let last = old.last else { return [] }
        return old.filter { Calendar.current.isDate($0.date, inSameDayAs: last.date) }
    }

    /// Doppelte Progression: 8–12 Wiederholungen. Alle Sätze ≥ 12 → +2,5 kg. Sonst gleiches Gewicht, mehr Wiederholungen.
    func suggestion(_ ex: String) -> String {
        let last = lastSession(ex)
        guard let top = last.map(\.kg).max() else { return "Erstes Mal: wähle ein Gewicht, mit dem du 10 saubere Wiederholungen schaffst." }
        let atTop = last.filter { $0.kg == top }
        if atTop.count >= 2, atTop.allSatisfy({ $0.reps >= 12 }) {
            return String(format: "Steigern: %.1f kg × 8–10 (letztes Mal %.1f kg × 12+)", locale: german, top + 2.5, top)
        }
        let minReps = atTop.map(\.reps).min() ?? 8
        return String(format: "Heute: %.1f kg, versuche %d+ Wiederholungen pro Satz", locale: german, top, min(12, minReps + 1))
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
                    if let b = log.best(exercise.id) {
                        Text(String(format: "Rekord (geschätztes Maximum): %.1f kg", locale: german, b)).font(HUDFont.mono(11)).foregroundColor(pal.accent)
                    }
                    inputPanel
                    SectionTitle(text: "Heute")
                    ForEach(log.today(exercise.id)) { s in row(s) }
                    let last = log.lastSession(exercise.id)
                    if !last.isEmpty {
                        SectionTitle(text: "Letztes Mal")
                        ForEach(last) { s in row(s, delete: false) }
                    }
                    let pts: [Double] = Self.dailyBest(log.history(exercise.id))
                    if pts.count > 1 {
                        SectionTitle(text: "Verlauf (Maximum)")
                        HRChart(values: pts).frame(height: 90)
                    }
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
            if let s = log.history(exercise.id).last { kg = s.kg; reps = s.reps }
        }
    }

    static func dailyBest(_ sets: [LiftSet]) -> [Double] {
        var byDay: [Date: Double] = [:]
        for s in sets {
            let d = Calendar.current.startOfDay(for: s.date)
            byDay[d] = max(byDay[d] ?? 0, s.oneRM)
        }
        return byDay.keys.sorted().map { byDay[$0]! }
    }

    private var inputPanel: some View {
        Panel {
            VStack(spacing: 10) {
                HStack {
                    Label2(text: "Gewicht")
                    Spacer()
                    Button { kg = max(0, kg - 2.5) } label: { Image(systemName: "minus") }.buttonStyle(HUDButtonStyle()).frame(width: 50).accessibilityLabel("2,5 Kilo weniger")
                    Text(String(format: "%.1f kg", locale: german, kg)).font(HUDFont.display(18)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(width: 110)
                    Button { kg += 2.5 } label: { Image(systemName: "plus") }.buttonStyle(HUDButtonStyle()).frame(width: 50).accessibilityLabel("2,5 Kilo mehr")
                }
                HStack {
                    Label2(text: "Wiederh.")
                    Spacer()
                    Button { reps = max(1, reps - 1) } label: { Image(systemName: "minus") }.buttonStyle(HUDButtonStyle()).frame(width: 50).accessibilityLabel("Eine Wiederholung weniger")
                    Text("\(reps)").font(HUDFont.display(18)).frame(width: 110)
                    Button { reps += 1 } label: { Image(systemName: "plus") }.buttonStyle(HUDButtonStyle()).frame(width: 50).accessibilityLabel("Eine Wiederholung mehr")
                }
                Button("Satz speichern") { Haptic.success(); log.add(LiftSet(date: Date(), exercise: exercise.id, kg: kg, reps: reps)) }
                    .buttonStyle(HUDButtonStyle(filled: true))
            }
        }
    }

    private func row(_ s: LiftSet, delete: Bool = true) -> some View {
        HStack {
            Text(String(format: "%.1f kg × %d", locale: german, s.kg, s.reps)).font(HUDFont.mono(13)).foregroundColor(Palette.text)
            Spacer()
            Text(s.date.formatted(date: .omitted, time: .shortened)).font(HUDFont.mono(10)).foregroundColor(Palette.dim)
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
                    recoveryPanel
                    ForEach(Catalog.equipment) { eq in
                        SectionTitle(text: eq.name)
                        ForEach(eq.exercises) { ex in exerciseRow(ex) }
                    }
                    SectionTitle(text: "Körpergewicht")
                    ForEach(Catalog.bodyweight.filter { $0.id != "rest" && $0.id != "breath" }) { ex in exerciseRow(ex) }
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
                if let b = log.best(ex.id) { Text(String(format: "%.0f kg", locale: german, b)).font(HUDFont.mono(11)).foregroundColor(pal.accent) }
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}
