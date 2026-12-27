import Foundation

/// Erstellt eine verständliche Zusammenfassung aus den Trends der letzten Tage.
/// Alles wird auf dem iPhone berechnet, es werden keine Daten verschickt.
/// Das sind Hinweise, keine Diagnose.
struct Insight: Identifiable {
    enum Level { case good, info, warn, alert }
    let id = UUID()
    let level: Level
    let area: String
    let title: String
    let text: String
}

struct DailyInput {
    var steps: [Date: Double] = [:]          // Tag -> Schritte
    var sleepHours: [Date: Double] = [:]     // Nacht (Morgen) -> Stunden Schlaf ohne Wach
    var deepHours: [Date: Double] = [:]
    var remHours: [Date: Double] = [:]
    var awakeHours: [Date: Double] = [:]
    var bedtimes: [Date: Date] = [:]         // Nacht -> Einschlafzeit
    var resting: [Date: Double] = [:]
    var spo2: [(Date, Double)] = []          // Einzelwerte
    var stress: [Double] = []
    var hrMaxRest: [Double] = []
}

enum InsightEngine {
    static func input(history h: HistoryData, live: LiveLog, health: HealthReader?) -> DailyInput {
        let cal = Calendar.current
        var d = DailyInput()
        for b in h.steps { d.steps[cal.startOfDay(for: b.t), default: 0] += Double(b.steps) }
        for s in h.sleep {
            let night = s.night, hrs = s.end.timeIntervalSince(s.start) / 3600
            switch s.stage {
            case .awake: d.awakeHours[night, default: 0] += hrs
            default:
                d.sleepHours[night, default: 0] += hrs
                if s.stage == .deep { d.deepHours[night, default: 0] += hrs }
                if s.stage == .rem { d.remHours[night, default: 0] += hrs }
                if let b = d.bedtimes[night] { if s.start < b { d.bedtimes[night] = s.start } } else { d.bedtimes[night] = s.start }
            }
        }
        for r in live.restingHR { d.resting[cal.startOfDay(for: r.t)] = r.v }
        d.spo2 = h.spo2.map { ($0.t, $0.v) }
        let weekAgo = Date().addingTimeInterval(-7 * 86_400)
        d.stress = h.stress.filter { $0.t > weekAgo }.map(\.v)

        // Apple Health ergänzt, wo die Uhr nichts hat (z. B. Schritte vom iPhone, ältere Nächte)
        if let health {
            for s in health.steps { d.steps[s.day] = max(d.steps[s.day] ?? 0, s.value) }
            for r in health.resting where d.resting[r.day] == nil { d.resting[r.day] = r.value }
            var hs: [Date: [SleepStage: Double]] = [:]
            for s in health.sleep { hs[s.day, default: [:]][s.stage] = s.hours }
            for (night, m) in hs where d.sleepHours[night] == nil {
                d.sleepHours[night] = (m[.deep] ?? 0) + (m[.light] ?? 0) + (m[.rem] ?? 0)
                d.deepHours[night] = m[.deep]; d.remHours[night] = m[.rem]; d.awakeHours[night] = m[.awake]
            }
            if d.spo2.isEmpty { d.spo2 = health.spo2.map { ($0.day, $0.value) } }
        }
        return d
    }

    private static func lastDays(_ m: [Date: Double], _ n: Int, offset: Int = 0) -> [Double] {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        return (offset..<(offset + n)).compactMap { m[cal.date(byAdding: .day, value: -$0, to: today)!] }
    }
    private static func mean(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }
    private static func hm(_ h: Double) -> String { "\(Int(h))h \(String(format: "%02d", Int((h - Double(Int(h))) * 60)))m" }

    static func build(_ d: DailyInput) -> [Insight] {
        var out: [Insight] = []

        // MARK: Schlaf
        let nights = lastDays(d.sleepHours, 7)
        if let avg = mean(nights), nights.count >= 2 {
            if avg < 6 {
                out.append(Insight(level: .warn, area: "Schlaf", title: "Zu wenig Schlaf: Ø \(hm(avg))",
                    text: "Erwachsene brauchen meist 7–9 Stunden. Versuch, 30 Minuten früher ins Bett zu gehen, und lass das Handy ab einer Stunde vorher weg."))
            } else if avg < 7 {
                out.append(Insight(level: .info, area: "Schlaf", title: "Schlaf knapp: Ø \(hm(avg))",
                    text: "Etwas unter den empfohlenen 7 Stunden. Feste Schlafenszeiten helfen am meisten, auch am Wochenende."))
            } else {
                out.append(Insight(level: .good, area: "Schlaf", title: "Gute Schlafdauer: Ø \(hm(avg))", text: "Weiter so."))
            }
            let deep = lastDays(d.deepHours, 7), total = nights.reduce(0, +)
            if total > 0, !deep.isEmpty {
                let share = deep.reduce(0, +) / total
                if share < 0.12 {
                    out.append(Insight(level: .info, area: "Schlaf", title: "Wenig Tiefschlaf (\(Int(share * 100)) %)",
                        text: "Üblich sind etwa 13–23 %. Alkohol, spätes Essen, Koffein nach 14 Uhr und ein warmes Schlafzimmer verkürzen den Tiefschlaf. Bewegung am Tag verlängert ihn."))
                }
            }
            if let aw = mean(lastDays(d.awakeHours, 7)), aw > 0.75 {
                out.append(Insight(level: .info, area: "Schlaf", title: "Oft wach in der Nacht (Ø \(hm(aw)))",
                    text: "Häufiges Aufwachen kann an Lärm, Licht, Stress oder spätem Trinken liegen. Ein dunkler, kühler Raum hilft."))
            }
            let cal = Calendar.current
            let beds = d.bedtimes.filter { $0.key > Date().addingTimeInterval(-8 * 86_400) }.values.map { t -> Double in
                var m = Double(cal.component(.hour, from: t) * 60 + cal.component(.minute, from: t))
                if m < 12 * 60 { m += 24 * 60 } // nach Mitternacht
                return m
            }
            if beds.count >= 4, let bm = mean(beds) {
                let sd = sqrt(beds.map { ($0 - bm) * ($0 - bm) }.reduce(0, +) / Double(beds.count))
                if sd > 60 {
                    out.append(Insight(level: .info, area: "Schlaf", title: "Unregelmäßige Schlafenszeiten (±\(Int(sd)) min)",
                        text: "Dein Einschlafzeitpunkt schwankt stark. Ein fester Rhythmus verbessert die Schlafqualität oft mehr als zusätzliche Stunden."))
                }
            }
        } else {
            out.append(Insight(level: .info, area: "Schlaf", title: "Noch zu wenige Schlafdaten",
                text: "Trag die Uhr nachts und tippe morgens auf „Verlauf holen“."))
        }

        // MARK: Ruhepuls
        let recent = lastDays(d.resting, 3), base = lastDays(d.resting, 14, offset: 3)
        if let r = mean(recent) {
            if r > 100 || r < 40 {
                out.append(Insight(level: .alert, area: "Herz", title: "Ruhepuls außerhalb des Normalbereichs (\(Int(r)))",
                    text: "Normal sind etwa 50–90 Schläge pro Minute in Ruhe. Bleibt der Wert so, lass das bitte ärztlich abklären."))
            } else if let b = mean(base), base.count >= 4, r > b + 5 {
                out.append(Insight(level: .warn, area: "Herz", title: "Ruhepuls erhöht: \(Int(r)) statt Ø \(Int(b))",
                    text: "Ein steigender Ruhepuls zeigt oft Stress, Schlafmangel, Übertraining, Alkohol oder einen beginnenden Infekt. Gönn dir Erholung und trink genug."))
            } else if let b = mean(base), base.count >= 4, r < b - 3 {
                out.append(Insight(level: .good, area: "Herz", title: "Ruhepuls sinkt: \(Int(r)) statt Ø \(Int(b))",
                    text: "Ein sinkender Ruhepuls ist meist ein Zeichen für bessere Fitness und Erholung."))
            } else {
                out.append(Insight(level: .good, area: "Herz", title: "Ruhepuls stabil bei \(Int(r))", text: "Keine Auffälligkeiten."))
            }
        }

        // MARK: Aktivität
        let week = lastDays(d.steps, 7, offset: 1), prev = lastDays(d.steps, 7, offset: 8)
        if let s = mean(week), week.count >= 3 {
            var t = ""
            if let p = mean(prev), prev.count >= 3, p > 0 {
                let ch = (s - p) / p * 100
                t = ch >= 0 ? " (+\(Int(ch)) % zur Vorwoche)" : " (\(Int(ch)) % zur Vorwoche)"
            }
            let n = Int(s).formatted(.number.locale(german))
            if s < 5000 {
                out.append(Insight(level: .warn, area: "Aktivität", title: "Wenig Bewegung: Ø \(n) Schritte\(t)",
                    text: "Ziel sind etwa 7.000–10.000 Schritte. Schon 2 kurze Spaziergänge von 15 Minuten bringen dich deutlich näher."))
            } else if s < 8000 {
                out.append(Insight(level: .info, area: "Aktivität", title: "Ø \(n) Schritte\(t)",
                    text: "Solide. Mit Treppe statt Aufzug und einem Spaziergang nach dem Essen schaffst du die 8.000."))
            } else {
                out.append(Insight(level: .good, area: "Aktivität", title: "Sehr aktiv: Ø \(n) Schritte\(t)", text: "Stark, weiter so."))
            }
        }

        // MARK: Sauerstoff
        let twoWeeks = Date().addingTimeInterval(-14 * 86_400)
        let ox = d.spo2.filter { $0.0 > twoWeeks }.map(\.1).filter { $0 >= 70 }
        if !ox.isEmpty, let m = mean(ox) {
            let low = ox.filter { $0 < 90 }.count
            if m < 94 || Double(low) / Double(ox.count) > 0.05 {
                out.append(Insight(level: .alert, area: "Sauerstoff", title: "SpO₂ öfter niedrig (Ø \(Int(m)) %, \(low)× unter 90 %)",
                    text: "Uhren messen ungenauer als medizinische Geräte, besonders bei lockerem Sitz. Wiederholt niedrige Nachtwerte können aber auf Atemaussetzer hindeuten. Sprich das bei einem Arzt an, vor allem bei Schnarchen oder Tagesmüdigkeit."))
            } else {
                out.append(Insight(level: .good, area: "Sauerstoff", title: "SpO₂ im Normalbereich (Ø \(Int(m)) %)", text: "Keine Auffälligkeiten."))
            }
        }

        // MARK: Stress
        if let st = mean(d.stress), d.stress.count >= 10 {
            if st > 60 {
                out.append(Insight(level: .warn, area: "Stress", title: "Hohes Stresslevel (Ø \(Int(st)))",
                    text: "Probier täglich 5 Minuten langsames Atmen (4 s ein, 6 s aus), Pausen ohne Bildschirm und Bewegung an der frischen Luft."))
            } else if st > 40 {
                out.append(Insight(level: .info, area: "Stress", title: "Mittleres Stresslevel (Ø \(Int(st)))",
                    text: "Achte auf kurze Pausen im Alltag und genug Schlaf."))
            } else {
                out.append(Insight(level: .good, area: "Stress", title: "Entspannt (Ø \(Int(st)))", text: "Dein Stresslevel ist niedrig."))
            }
        }
        return out
    }

    /// Kurzfassung für eine Mitteilung
    static func headline(_ list: [Insight]) -> String {
        let important = list.filter { $0.level == .alert || $0.level == .warn }
        if important.isEmpty { return "Alles im grünen Bereich. Details in der App unter „Bericht“." }
        return important.prefix(3).map(\.title).joined(separator: " · ")
    }
}
