import SwiftUI

/// Sammelt, was heute noch offen ist, aus Medikamenten, Blutdruck, Trainingsplan, Essensplan und Vorrat. Die Regeln stehen in `Today`.
@MainActor
enum TodayList {
    static func items(_ now: Date = Date()) -> [Today.Item] {
        if Screenshots.active { return demo }
        // Medikamente und Blutdruck stehen immer da, auch wenn ihr Bereich ausgeblendet ist
        let cal = Calendar.current, wellness = Wellness.shared, bp = BPReminder.shared, plans = MealPlans.shared, areas = Areas.shared
        func minute(_ d: Date) -> Int { cal.component(.hour, from: d) * 60 + cal.component(.minute, from: d) }
        let meds = wellness.meds.filter(\.on).flatMap { m in m.minutes.map { Today.Dose(name: m.name, dose: m.dose, minute: $0, taken: wellness.isTaken(m, $0)) } }
        let measured = BPDiary.shared.entries.filter { cal.isDateInToday($0.date) }.map { minute($0.date) }
        var unit: Today.Unit?
        if let n = Plans.shared.next, let d = n.date, d <= now, !areas.hidden(.kiplan) {
            unit = Today.Unit(title: n.title, late: cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day ?? 0)
        }
        var dishes: [Today.Dish] = []
        if let w = plans.week, let i = MealPlans.todayIndex(w), !areas.hidden(.essensplan) {
            dishes = w.meals.filter { $0.day == i }.map { Today.Dish(meal: $0.kind.rawValue, title: $0.title, eaten: plans.isEaten($0)) }
        }
        return Today.items(now: minute(now), meds: meds, bp: bp.on ? Today.Pressure(minutes: bp.minutes, done: measured) : nil, train: unit, meals: dishes,
                           pantry: areas.hidden(.vorrat) ? [] : Pantry.shared.state.items.map { Today.Stock(name: $0.name, left: Pantry.left($0)) })
    }

    /// Beispiel nur für Bildschirmfotos im Simulator
    private static var demo: [Today.Item] {
        Today.items(now: 1130, meds: [Today.Dose(name: "Ramipril", dose: "5 mg", minute: 1080, taken: false)], bp: Today.Pressure(minutes: [1140], done: []),
                    train: Today.Unit(title: "Kraft für den ganzen Körper", late: 0), meals: [Today.Dish(meal: "dinner", title: "Rührei mit Brokkoli", eaten: false)],
                    pantry: [Today.Stock(name: "Hähnchenbrust", left: 0), Today.Stock(name: "Joghurt", left: 1)])
    }

    /// Alle Medikamente dieser Uhrzeit als genommen eintragen
    static func take(_ i: Today.Item) {
        let w = Wellness.shared, l = w.meds.filter { $0.on && $0.minutes.contains(i.minute) && !w.isTaken($0, i.minute) }
        l.forEach { w.setTaken($0, i.minute, true) }
        Router.shared.flash("\(i.title): genommen") { l.forEach { w.setTaken($0, i.minute, false) } }
    }

    /// Die geplante Mahlzeit ins Tagebuch. Das gleiche Gericht kann am selben Tag zweimal im Plan stehen, deshalb zählt die Mahlzeit.
    static func eat(_ i: Today.Item) {
        let p = MealPlans.shared
        guard let w = p.week, let d = MealPlans.todayIndex(w), let m = w.meals.first(where: { $0.day == d && $0.title == i.title && $0.kind.rawValue == Today.meal(i) && !p.isEaten($0) }) else { return }
        p.toggleEaten(m)
        Router.shared.flash("\(m.title) steht im Tagebuch") { if let m = p.week?.meals.first(where: { $0.slot == m.slot }), p.isEaten(m) { p.toggleEaten(m) } }
    }
}

/// Liest neu, sobald sich etwas davon ändert oder eine Uhrzeit erreicht ist
private struct TodayReader<Content: View>: View {
    @ObservedObject private var wellness = Wellness.shared
    @ObservedObject private var bp = BPReminder.shared
    @ObservedObject private var diary = BPDiary.shared
    @ObservedObject private var plans = Plans.shared
    @ObservedObject private var meals = MealPlans.shared
    @ObservedObject private var food = NutritionStore.shared
    @ObservedObject private var pantry = Pantry.shared
    @ObservedObject private var areas = Areas.shared
    private let content: ([Today.Item]) -> Content
    init(@ViewBuilder _ content: @escaping ([Today.Item]) -> Content) { self.content = content }
    var body: some View {
        TimelineView(.everyMinute) { t in content(TodayList.items(t.date)) }
    }
}

/// „Heute steht an“: nur was wirklich offen ist. Ist nichts offen, fehlt die Karte.
struct TodayCard: View {
    @EnvironmentObject private var w: WatchManager
    @Environment(\.palette) private var pal
    @State private var day: TrainDay?

    var body: some View {
        TodayReader { items in
            if !items.isEmpty {
                VStack(spacing: 14) {
                    SectionTitle(text: "Heute steht an")
                    Panel { VStack(spacing: 6) { ForEach(items, id: \.self) { row($0) } } }
                }
            }
        }
        .sheet(item: $day) { TrainDayView(ref: $0).environmentObject(w).environment(\.palette, pal) }
    }

    private func open(_ i: Today.Item) {
        switch i.kind {
        case .med: Router.shared.open(.medis)
        case .bp: Router.shared.open(.blutdruck)
        case .train: if case .guided(let week, let d)? = Plans.shared.next?.kind { day = TrainDay(week: week, day: d) } else { Router.shared.open(.kiplan) }
        case .meal: Router.shared.open(.essensplan)
        case .pantry: Router.shared.open(.vorrat)
        }
    }

    private static func look(_ k: Today.Kind) -> (symbol: String, color: Color) {
        switch k {
        case .med: return ("pills.fill", Hue.training)
        case .bp: return ("heart.text.square.fill", Hue.pressure)
        case .train: return ("dumbbell.fill", Hue.steps)
        case .meal: return ("fork.knife", Hue.food)
        case .pantry: return ("refrigerator.fill", Hue.food)
        }
    }

    private func row(_ i: Today.Item) -> some View {
        let look = Self.look(i.kind)
        return HStack(spacing: 8) {
            Button { open(i) } label: {
                HStack(spacing: 12) {
                    IconChip(symbol: look.symbol, color: look.color, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(i.title).font(HUDFont.ui(16, .semibold)).foregroundColor(Palette.text)
                        Text(i.sub).font(HUDFont.ui(13)).foregroundColor(i.due ? Palette.amber : Palette.dim)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 52).contentShape(Rectangle())
            }
            .buttonStyle(SoftPress()).accessibilityElement(children: .combine)
            switch i.kind {
            case .med: check("\(i.title) als genommen eintragen") { TodayList.take(i) }
            case .meal: check("\(i.title) als gegessen eintragen") { TodayList.eat(i) }
            default: Image(systemName: "chevron.right").foregroundColor(Palette.dim).frame(width: 44).accessibilityHidden(true)
            }
        }
    }

    private func check(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button { withAnimation(.spring(response: 0.35)) { action() } } label: {
            Image(systemName: "checkmark").font(.system(size: 17, weight: .bold)).foregroundColor(Palette.text)
                .frame(width: 44, height: 44).background(GlassBackground(shape: Circle())).contentShape(Circle())
        }
        .buttonStyle(PressScale()).accessibilityLabel(label)
    }
}

/// Rote Zahl am Symbol „Mein Tag“: Medikamente und Blutdruck, die jetzt dran sind
struct DueBadge: View {
    var body: some View {
        TodayReader { items in
            let n = items.filter(\.due).count
            if n > 0 {
                Text("\(n)").font(.system(size: 13, weight: .bold)).foregroundColor(.white).padding(.horizontal, 5).frame(minWidth: 22, minHeight: 22)
                    .background(Capsule().fill(Color(hex: 0xe5342b))).offset(x: 7, y: -6)
                    .accessibilityLabel(n == 1 ? "1 Sache ist jetzt dran" : "\(n) Sachen sind jetzt dran")
            }
        }
    }
}
