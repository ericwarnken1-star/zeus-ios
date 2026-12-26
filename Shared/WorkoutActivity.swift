import SwiftUI
import ActivityKit

/// Zahlen und Daten stehen überall in deutscher Schreibweise, egal wie das iPhone eingestellt ist
let german = Locale(identifier: "de_DE")

/// Laufendes Training auf dem Sperrbildschirm und in der Dynamic Island (App und Widget benutzen dieselbe Datei)
struct WorkoutAttributes: Codable {
    struct ContentState: Codable, Hashable {
        /// Gedachter Start ohne Pausen: daraus zählt iOS die Zeit selbst weiter
        var timerStart: Date
        var elapsed: TimeInterval
        var paused = false
        var finished = false
        var bpm: Int?
        var zone = 0
        var meters: Double?
        var speed: String?
        var kcal = 0
    }
    var sport: String
    var icon: String
    var gps: Bool

    var url: URL { URL(string: gps ? "digifit://gps" : "digifit://training")! }
}

@available(iOS 16.1, *)
extension WorkoutAttributes: ActivityAttributes {}

extension WorkoutAttributes.ContentState {
    static let zoneColors: [Color] = [Color(red: 0.50, green: 0.65, blue: 0.74), Color(red: 0.16, green: 0.85, blue: 1), Color(red: 0.24, green: 1, blue: 0.64),
                                      Color(red: 1, green: 0.70, blue: 0.24), Color(red: 1, green: 0.30, blue: 0.40)]
    var zoneColor: Color { (1...5).contains(zone) ? Self.zoneColors[zone - 1] : .white }
    var km: String? { meters.map { String(format: "%.2f", locale: german, $0 / 1000) } }
    var clock: String {
        let s = Int(elapsed)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// Zählt ohne Zutun der App weiter, steht in der Pause und am Ende
struct WorkoutClock: View {
    let s: WorkoutAttributes.ContentState
    var body: some View {
        if s.paused || s.finished { Text(s.clock).monospacedDigit() }
        else { Text(timerInterval: s.timerStart...s.timerStart.addingTimeInterval(24 * 3600), countsDown: false).monospacedDigit() }
    }
}

struct WorkoutLockView: View {
    let a: WorkoutAttributes
    let s: WorkoutAttributes.ContentState
    /// Seit zwei Minuten keine neuen Werte von der App
    var stale = false

    private var note: String? {
        if s.finished { return "Gespeichert" }
        if stale { return "Keine neuen Werte, bitte DigiFit öffnen" }
        return s.paused ? "Pause" : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(a.icon)
                Text(a.sport).fontWeight(.semibold)
                Spacer(minLength: 8)
                Text(note ?? "DigiFit").foregroundColor(note == nil ? .white.opacity(0.6) : s.finished ? .green : .orange)
            }
            .font(.system(size: 14)).lineLimit(1).minimumScaleFactor(0.8)
            HStack(alignment: .top, spacing: 12) {
                cell("Zeit") { WorkoutClock(s: s) }
                cell(s.zone > 0 && !stale ? "Puls · Zone \(s.zone)" : "Puls") {
                    HStack(spacing: 4) {
                        Image(systemName: "heart.fill").font(.system(size: 16))
                        Text(stale ? "--" : s.bpm.map(String.init) ?? "--")
                    }
                    .foregroundColor(stale ? .white : s.zoneColor)
                }
                if let km = s.km { cell(s.speed ?? "Strecke") { Text(km + " km") } } else { cell("Verbrauch") { Text("\(s.kcal) kcal") } }
            }
            HStack(spacing: 4) {
                ForEach(1...5, id: \.self) { z in
                    Capsule().fill(WorkoutAttributes.ContentState.zoneColors[z - 1].opacity(z == s.zone && !stale ? 1 : 0.22)).frame(height: 5)
                }
            }
            .accessibilityHidden(true)
        }
        .foregroundColor(.white)
        .padding(16)
    }

    private func cell<V: View>(_ title: String, @ViewBuilder _ v: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            v().font(.system(size: 26, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.55)
            Text(title).font(.system(size: 12)).foregroundColor(.white.opacity(0.7)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
