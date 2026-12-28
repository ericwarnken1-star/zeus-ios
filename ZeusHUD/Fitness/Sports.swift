import SwiftUI
import HealthKit

/// Alle Sportarten, die Apple Health kennt, mit passenden Kennzahlen.
struct Sport: Identifiable, Hashable {
    enum Speed: Hashable { case pace, kmh, knots, pace100m, none }
    let id: String
    let name: String
    let icon: String
    let group: String
    let hkRaw: UInt
    var gps = false
    var speed: Speed = .none
    var met: Double = 6

    var hk: HKWorkoutActivityType { HKWorkoutActivityType(rawValue: hkRaw) ?? .other }

    /// Welche Distanz-Art Apple Health dafür kennt
    var distanceType: HKQuantityTypeIdentifier? {
        switch hk {
        case .running, .walking, .hiking, .crossCountrySkiing: return .distanceWalkingRunning
        case .cycling, .handCycling: return .distanceCycling
        case .swimming: return .distanceSwimming
        case .downhillSkiing, .snowboarding, .snowSports: return .distanceDownhillSnowSports
        case .wheelchairRunPace, .wheelchairWalkPace: return .distanceWheelchair
        default: return nil
        }
    }
}

enum Sports {
    private static func s(_ id: String, _ name: String, _ icon: String, _ group: String, _ hk: HKWorkoutActivityType,
                          gps: Bool = false, speed: Sport.Speed = .none, met: Double = 6) -> Sport {
        Sport(id: id, name: name, icon: icon, group: group, hkRaw: hk.rawValue, gps: gps, speed: speed, met: met)
    }

    static let all: [Sport] = [
        // Laufen & Gehen
        s("run", "Laufen", "🏃", "Laufen & Gehen", .running, gps: true, speed: .pace, met: 9.8),
        s("walk", "Gehen", "🚶", "Laufen & Gehen", .walking, gps: true, speed: .pace, met: 3.5),
        s("hike", "Wandern", "🥾", "Laufen & Gehen", .hiking, gps: true, speed: .kmh, met: 6),
        s("trail", "Trailrunning", "⛰️", "Laufen & Gehen", .running, gps: true, speed: .pace, met: 10),
        s("climbstairs", "Treppensteigen", "🪜", "Laufen & Gehen", .stairClimbing, met: 8),
        s("wheelchair", "Rollstuhl", "♿", "Laufen & Gehen", .wheelchairRunPace, gps: true, speed: .kmh, met: 5),
        // Rad
        s("cycle", "Radfahren", "🚴", "Rad", .cycling, gps: true, speed: .kmh, met: 7.5),
        s("mtb", "Mountainbike", "🚵", "Rad", .cycling, gps: true, speed: .kmh, met: 8.5),
        s("ebike", "E-Bike", "🔋", "Rad", .cycling, gps: true, speed: .kmh, met: 4.5),
        s("handcycle", "Handbike", "🦾", "Rad", .handCycling, gps: true, speed: .kmh, met: 6),
        s("indoorcycle", "Indoor-Rad / Spinning", "🚲", "Rad", .cycling, met: 8.5),
        // Wasser
        s("sail", "Segeln", "⛵", "Wasser", .sailing, gps: true, speed: .knots, met: 3),
        s("canoe", "Kanu", "🛶", "Wasser", .paddleSports, gps: true, speed: .kmh, met: 5),
        s("kayak", "Kajak", "🛶", "Wasser", .paddleSports, gps: true, speed: .kmh, met: 5),
        s("sup", "Stand-up-Paddling", "🏄", "Wasser", .paddleSports, gps: true, speed: .kmh, met: 6),
        s("rowboat", "Rudern (Boot)", "🚣", "Wasser", .rowing, gps: true, speed: .pace, met: 7),
        s("swimopen", "Schwimmen (Freiwasser)", "🌊", "Wasser", .swimming, gps: true, speed: .pace100m, met: 8),
        s("swimpool", "Schwimmen (Becken)", "🏊", "Wasser", .swimming, speed: .none, met: 7),
        s("surf", "Surfen", "🏄", "Wasser", .surfingSports, gps: true, speed: .kmh, met: 5),
        s("kite", "Kitesurfen / Windsurfen", "🪁", "Wasser", .surfingSports, gps: true, speed: .knots, met: 6),
        s("waterpolo", "Wasserball", "🤽", "Wasser", .waterPolo, met: 10),
        s("waterfit", "Wassergymnastik", "💦", "Wasser", .waterFitness, met: 5.5),
        s("watersports", "Sonstiger Wassersport", "🚤", "Wasser", .waterSports, gps: true, speed: .knots, met: 4),
        s("fishing", "Angeln", "🎣", "Wasser", .fishing, gps: true, speed: .none, met: 2.5),
        // Winter
        s("ski", "Ski alpin", "⛷️", "Winter", .downhillSkiing, gps: true, speed: .kmh, met: 6),
        s("xc", "Langlauf", "🎿", "Winter", .crossCountrySkiing, gps: true, speed: .kmh, met: 9),
        s("snowboard", "Snowboard", "🏂", "Winter", .snowboarding, gps: true, speed: .kmh, met: 5.5),
        s("skate", "Eislaufen", "⛸️", "Winter", .skatingSports, gps: true, speed: .kmh, met: 7),
        s("snowshoe", "Schneeschuh", "❄️", "Winter", .snowSports, gps: true, speed: .kmh, met: 7),
        s("curling", "Curling", "🥌", "Winter", .curling, met: 4),
        // Kraft & Fitness
        s("strength", "Krafttraining", "🏋️", "Kraft & Fitness", .traditionalStrengthTraining, met: 5),
        s("functional", "Funktionelles Training", "💪", "Kraft & Fitness", .functionalStrengthTraining, met: 6),
        s("hiit", "HIIT", "🔥", "Kraft & Fitness", .highIntensityIntervalTraining, met: 8),
        s("crosstraining", "Crosstraining", "🤸", "Kraft & Fitness", .crossTraining, met: 8),
        s("core", "Core-Training", "🧱", "Kraft & Fitness", .coreTraining, met: 4),
        s("elliptical", "Crosstrainer", "〰️", "Kraft & Fitness", .elliptical, met: 5),
        s("rowing", "Rudergerät", "🚣", "Kraft & Fitness", .rowing, met: 7),
        s("stepper", "Stepper", "🪜", "Kraft & Fitness", .stepTraining, met: 8),
        s("jumprope", "Seilspringen", "🪢", "Kraft & Fitness", .jumpRope, met: 11),
        s("mixedcardio", "Cardio gemischt", "❤️", "Kraft & Fitness", .mixedCardio, met: 7),
        s("fitnessgaming", "Fitness-Spiele", "🎮", "Kraft & Fitness", .fitnessGaming, met: 4),
        s("cooldown", "Cooldown", "🧊", "Kraft & Fitness", .cooldown, met: 2.5),
        // Körper & Geist
        s("yoga", "Yoga", "🧘", "Körper & Geist", .yoga, met: 3),
        s("pilates", "Pilates", "🤸", "Körper & Geist", .pilates, met: 3.5),
        s("barre", "Barre", "🩰", "Körper & Geist", .barre, met: 4),
        s("taichi", "Tai Chi", "☯️", "Körper & Geist", .taiChi, met: 3),
        s("flex", "Dehnen / Mobility", "🙆", "Körper & Geist", .flexibility, met: 2.5),
        s("mindbody", "Körper & Geist", "🌿", "Körper & Geist", .mindAndBody, met: 2.5),
        s("dance", "Tanzen", "💃", "Körper & Geist", .socialDance, met: 5),
        s("cardiodance", "Cardio-Tanz / Zumba", "🕺", "Körper & Geist", .cardioDance, met: 6.5),
        // Ballsport
        s("soccer", "Fußball", "⚽", "Ballsport", .soccer, gps: true, speed: .kmh, met: 7),
        s("basketball", "Basketball", "🏀", "Ballsport", .basketball, met: 6.5),
        s("volleyball", "Volleyball", "🏐", "Ballsport", .volleyball, met: 4),
        s("handball", "Handball", "🤾", "Ballsport", .handball, met: 8),
        s("tennis", "Tennis", "🎾", "Ballsport", .tennis, met: 7),
        s("padel", "Padel", "🎾", "Ballsport", .tennis, met: 6),   // Apple kennt kein Padel, .paddleSports ist Paddeln im Boot
        s("squash", "Squash", "🟢", "Ballsport", .squash, met: 9),
        s("badminton", "Badminton", "🏸", "Ballsport", .badminton, met: 5.5),
        s("tabletennis", "Tischtennis", "🏓", "Ballsport", .tableTennis, met: 4),
        s("pickleball", "Pickleball", "🥒", "Ballsport", .pickleball, met: 5),
        s("golf", "Golf", "⛳", "Ballsport", .golf, gps: true, speed: .none, met: 4.5),
        s("hockey", "Hockey", "🏑", "Ballsport", .hockey, met: 8),
        s("rugby", "Rugby", "🏉", "Ballsport", .rugby, met: 8),
        s("americanfootball", "American Football", "🏈", "Ballsport", .americanFootball, met: 8),
        s("baseball", "Baseball", "⚾", "Ballsport", .baseball, met: 5),
        s("softball", "Softball", "🥎", "Ballsport", .softball, met: 5),
        s("cricket", "Cricket", "🏏", "Ballsport", .cricket, met: 5),
        s("lacrosse", "Lacrosse", "🥍", "Ballsport", .lacrosse, met: 8),
        s("racquetball", "Racquetball", "🎾", "Ballsport", .racquetball, met: 7),
        s("discsports", "Frisbee / Disc Golf", "🥏", "Ballsport", .discSports, gps: true, speed: .none, met: 3.5),
        s("bowling", "Bowling", "🎳", "Ballsport", .bowling, met: 3),
        // Kampfsport & mehr
        s("boxing", "Boxen", "🥊", "Kampfsport & mehr", .boxing, met: 9),
        s("kickboxing", "Kickboxen", "🦵", "Kampfsport & mehr", .kickboxing, met: 10),
        s("martialarts", "Kampfsport", "🥋", "Kampfsport & mehr", .martialArts, met: 10),
        s("wrestling", "Ringen", "🤼", "Kampfsport & mehr", .wrestling, met: 6),
        s("fencing", "Fechten", "🤺", "Kampfsport & mehr", .fencing, met: 6),
        s("climbing", "Klettern / Bouldern", "🧗", "Kampfsport & mehr", .climbing, met: 8),
        s("gymnastics", "Turnen", "🤸", "Kampfsport & mehr", .gymnastics, met: 4),
        s("archery", "Bogenschießen", "🏹", "Kampfsport & mehr", .archery, met: 4),
        s("equestrian", "Reiten", "🐎", "Kampfsport & mehr", .equestrianSports, gps: true, speed: .kmh, met: 5.5),
        s("hunting", "Jagd", "🦌", "Kampfsport & mehr", .hunting, gps: true, speed: .none, met: 3),
        s("track", "Leichtathletik", "🏟️", "Kampfsport & mehr", .trackAndField, met: 8),
        s("skateboard", "Skateboard / Inliner", "🛹", "Kampfsport & mehr", .skatingSports, gps: true, speed: .kmh, met: 5),
        s("play", "Spielen / Toben", "🧒", "Kampfsport & mehr", .play, met: 4),
        s("preparation", "Aufwärmen / Erholung", "🌡️", "Kampfsport & mehr", .preparationAndRecovery, met: 2.5),
        s("other", "Sonstiges", "✨", "Kampfsport & mehr", .other, gps: true, speed: .kmh, met: 5),
    ]

    static var groups: [String] { var seen = Set<String>(); return all.map(\.group).filter { seen.insert($0).inserted } }
    static func by(_ id: String) -> Sport { all.first { $0.id == id } ?? all[0] }
    static func from(kind: WorkoutSession.Kind) -> Sport {
        switch kind { case .run: return by("run"); case .walk: return by("walk"); case .cycle: return by("cycle")
        case .strength: return by("strength"); case .hiit: return by("hiit"); case .other: return by("other") }
    }

    static func from(hk: HKWorkoutActivityType) -> Sport { all.first { $0.hk == hk } ?? by("other") }
    /// Sportart aus dem Text einer GPX- oder TCX-Datei („Ride“, „Biking“, „Hiking“ …), wie auf Android
    static func from(text: String) -> Sport {
        let l = text.lowercased()
        func has(_ w: String...) -> Bool { w.contains { l.contains($0) } }
        if l == "other" { return by("other") }
        if has("mountain", "mtb") { return by("mtb") }
        if has("rid", "cycl", "bik") { return by("cycle") }
        if has("hik", "wander") { return by("hike") }
        if has("walk", "geh") { return by("walk") }
        if has("swim") { return by("swimopen") }
        if has("ski") { return by("xc") }
        if has("kayak", "kajak") { return by("kayak") }
        if has("canoe", "kanu") { return by("canoe") }
        if has("row", "rudern") { return by("rowboat") }
        return by("run")
    }

    /// Zuletzt genutzte Sportarten oben anzeigen
    static var recent: [Sport] {
        (UserDefaults.standard.stringArray(forKey: "zeus.sports.recent") ?? ["run", "cycle", "walk"]).map(by)
    }
    static func used(_ s: Sport) {
        var r = UserDefaults.standard.stringArray(forKey: "zeus.sports.recent") ?? []
        r.removeAll { $0 == s.id }; r.insert(s.id, at: 0)
        UserDefaults.standard.set(Array(r.prefix(6)), forKey: "zeus.sports.recent")
    }
}

struct SportPicker: View {
    @Binding var selected: Sport
    var gpsOnly = false
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var query = ""

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Sportart").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    TextField("Suchen, z. B. Kajak", text: $query).textFieldStyle(HUDFieldStyle())
                    if query.isEmpty {
                        SectionTitle(text: "Zuletzt")
                        grid(Sports.recent.filter { !gpsOnly || $0.gps })
                    }
                    ForEach(Sports.groups, id: \.self) { g in
                        let list = Sports.all.filter { $0.group == g && (!gpsOnly || $0.gps) && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)) }
                        if !list.isEmpty {
                            SectionTitle(text: g)
                            grid(list)
                        }
                    }
                }
                .padding(16)
            }
        }
    }

    private var techy: Bool { AppDesign.current.techy }

    private func grid(_ list: [Sport]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(list) { sp in
                Button { selected = sp; Sports.used(sp); dismiss() } label: {
                    HStack(spacing: 8) {
                        if techy { Text(sp.icon) } else { IconChip(symbol: sp.symbol, color: sp.colors[1], size: 28) }
                        Text(sp.name).font(HUDFont.body(14, bold: true)).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        if sp.gps { Text("GPS").font(HUDFont.mono(7)).foregroundColor(Palette.dim) }
                    }
                    .foregroundColor(selected.id == sp.id ? pal.onAccent : Palette.text)
                    .padding(.horizontal, 10).frame(height: techy ? 42 : 48)
                    .background(selected.id == sp.id ? AnyShapeStyle(pal.accent) : techy ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(Palette.card))
                    .overlay(ChamferShape(cut: 12).stroke(pal.accent.opacity(techy ? 0.4 : 0), lineWidth: 1))
                    .clipShape(ChamferShape(cut: 12))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
