#if targetEnvironment(simulator)
import Foundation

/// Beispieldaten für die Bildschirmfotos der Trainings-Seiten, nur in den Prüf-Abläufen
enum WorkoutDemo {
    static func seed() {
        guard Screenshots.active else { return }
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        func at(_ back: Int, _ hour: Int, _ minute: Int = 0) -> Date { (cal.date(byAdding: .day, value: -back, to: today) ?? today).addingTimeInterval(Double(hour * 3600 + minute * 60)) }
        func done(_ kind: String, _ start: Date, _ minutes: Double, _ km: Double, _ kcal: Double, _ avg: Double?, _ top: Double?) {
            WorkoutLog.add(kind: kind, start: start, end: start.addingTimeInterval(minutes * 60), kcal: kcal, meters: km > 0 ? km * 1000 : nil, avgHR: avg, maxHR: top)
        }
        done("cycle", at(24, 17), 78, 24.6, 610, 131, 158)
        done("run", at(16, 18, 5), 31.5, 5.1, 372, 149, 170)
        done("run", at(12, 18, 10), 30.8, 5.0, 366, 148, 169)
        done("strength", at(9, 19), 48, 0, 290, 118, 151)
        done("run", at(6, 18, 20), 30.4, 5.05, 365, 147, 171)
        done("strength", at(4, 19, 10), 52, 0, 312, 121, 149)
        done("walk", at(2, 12, 30), 41, 3.4, 168, 98, 117)
        // Der gezeigte Lauf: 5,2 km mit Karte und Puls
        let start = at(1, 18, 2), secs = 1780.0, total = 5200.0
        done("run", start, secs / 60, total / 1000, 381, 150, 174)
        var route: [TrackPoint] = [], hr: [Sample] = []
        for i in 0...600 {
            let f = Double(i) / 600, s = secs * (f + 0.012 * sin(f * 9)), a = f * 2 * Double.pi
            let lat = 52.5145 + 0.0062 * sin(a), lon = 13.3501 + 0.0112 * cos(a) + 0.0011 * sin(3 * a)
            route.append(TrackPoint(lat: lat, lon: lon, t: Int64((start.timeIntervalSince1970 + s) * 1000), alt: 38 + 14 * sin(a * 2), s: s))
            hr.append(Sample(t: start.addingTimeInterval(s), v: 118 + 44 * (1 - exp(-f * 7)) + 9 * sin(f * 21)))
        }
        WorkoutTraces.keep(kind: "run", start: start, hr: hr, route: route)
        if ShoeRack.shared.state.shoes.isEmpty {
            func ms(_ d: Date) -> Int64 { Int64(d.timeIntervalSince1970 * 1000) }
            ShoeRack.shared.set(ShoeState(shoes: [
                Shoe(id: "demo-a", name: "Pegasus 40", kind: "run", start: 548, limit: 700, uses: [ms(at(40, 8))], gone: nil),
                Shoe(id: "demo-b", name: "Wanderschuhe Renegade", kind: "walk", start: 212, limit: 900, uses: [ms(at(40, 8))], gone: nil),
                Shoe(id: "demo-c", name: "Ghost 13", kind: "run", start: 640, limit: 700, uses: [ms(at(200, 8))], gone: ms(at(41, 8)))]))
        }
        if StrengthLog.shared.sets.isEmpty {
            for (back, kg) in [(9, 57.5), (4, 60.0)] {
                for n in 0..<3 { StrengthLog.shared.restore(LiftSet(date: at(back, 19, 5 + n * 4), exercise: "bb_bench", kg: kg, reps: 10 + n % 2)) }
                for n in 0..<3 { StrengthLog.shared.restore(LiftSet(date: at(back, 19, 25 + n * 4), exercise: "plank", kg: 0, reps: 45 - back + n * 5)) }
                for n in 0..<3 { StrengthLog.shared.restore(LiftSet(date: at(back, 19, 40 + n * 4), exercise: "pushup", kg: 0, reps: 16 - back / 3 + n)) }
            }
        }
    }
    static var run: LoggedWorkout? { WorkoutLog.all().last { $0.kind == "run" && ($0.meters ?? 0) > 5100 } }
}
#endif
