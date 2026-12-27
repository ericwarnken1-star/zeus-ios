import SwiftUI

// Essens-Wochenplan, Vorlieben und Einkaufsliste (Android: ui/MealPlanScreens.kt)

private func look(_ m: FoodEntry.Meal) -> (symbol: String, color: Color) {
    switch m {
    case .breakfast: return ("sun.max.fill", Hue.day)
    case .lunch: return ("fork.knife", Hue.food)
    case .dinner: return ("moon.fill", Hue.sleep)
    case .snack: return ("carrot.fill", Hue.pulse)
    }
}
private let longDay = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide).locale(german)
private let shortDay = Date.FormatStyle.dateTime.day().month(.wide).locale(german)

/// Umbrechende Reihe für Auswahl-Knöpfe
struct WrapLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let p = place(width, subviews)
        return CGSize(width: width.isFinite ? width : p.width, height: p.height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (i, o) in place(bounds.width, subviews).points.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + o.x, y: bounds.minY + o.y), proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
    private func place(_ width: CGFloat, _ subviews: Subviews) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0, points: [CGPoint] = []
        for s in subviews {
            let z = s.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0 && x + z.width > width { x = 0; y += row + spacing; row = 0 }
            points.append(CGPoint(x: x, y: y))
            x += z.width + spacing; row = max(row, z.height); widest = max(widest, x - spacing)
        }
        return (points, widest, y + row)
    }
}

/// Einstieg auf der Essen-Seite: heutige Gerichte oder Einladung zum Planen
struct MealPlanCard: View {
    @ObservedObject private var plans = MealPlans.shared
    @ObservedObject private var family = FamilyList.shared
    var body: some View {
        HeroCard(colors: [Color(hex: 0x5fd068), Color(hex: 0x16805a)], symbol: "fork.knife") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Essensplan").font(HUDFont.ui(22, .bold)).foregroundColor(.white)
                if plans.busy == "week" { line("Die KI plant gerade deine Woche …") }
                else if let w = plans.week {
                    if let today = MealPlans.todayIndex(w) {
                        ForEach(w.meals.filter { $0.day == today }) { m in
                            HStack(alignment: .firstTextBaseline) {
                                Text(m.kind.label).font(HUDFont.ui(15)).foregroundColor(.white.opacity(0.85)).frame(width: TextScale.f * 78, alignment: .leading)
                                line(m.title)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    } else if w.start > Date() { line("Dein Plan startet am \(w.start.formatted(longDay)).") }
                    else { line("Dein letzter Plan ist vorbei. Zeit für eine neue Woche.") }
                } else { line("Sag, was du magst und was nicht. Die KI plant deine Woche und schreibt die Einkaufsliste.") }
                Button(plans.week == nil ? "Woche planen" : "Plan ansehen") { Router.shared.open(.essensplan) }.buttonStyle(HeroButtonStyle())
                if family.open > 0 { Button("Einkaufsliste (\(family.open) offen)") { Router.shared.open(.einkauf) }.buttonStyle(HeroButtonStyle(quiet: true)) }
                Button("Rezepte") { Router.shared.open(.rezepte) }.buttonStyle(HeroButtonStyle(quiet: true))
            }
        }
    }
    private func line(_ t: String) -> some View {
        Text(t).font(HUDFont.ui(15, .medium)).foregroundColor(.white).fixedSize(horizontal: false, vertical: true)
    }
}

/// Seite mit Hintergrund und Titel
struct MealPage<C: View>: View {
    let title: String
    @ViewBuilder var content: C
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) { TabHeader(title: title); content }
                    .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }
}

struct MealNote: View {
    let text: String
    var color: Color = Palette.dim
    var size: CGFloat = 14
    var body: some View { Text(text).font(HUDFont.body(size)).foregroundColor(color).fixedSize(horizontal: false, vertical: true) }
}

/// KI erst mit Anmeldung. Die Zustimmung fragt Cloud selbst ab.
@MainActor func needLogin(_ then: () -> Void) { if Cloud.shared.loggedIn { then() } else { Router.shared.open(.konto) } }

func persons(_ n: Int) -> String { n == 1 ? "1 Person" : "\(n) Personen" }

struct IngredientList: View {
    let list: [Ingredient]
    var body: some View {
        VStack(spacing: 4) {
            ForEach(Array(list.enumerated()), id: \.offset) { _, i in
                HStack(alignment: .firstTextBaseline) {
                    MealNote(text: i.name, color: Palette.text, size: 16); Spacer(); MealNote(text: MealPlans.amount(i.amount, i.unit), size: 16)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: Plan

struct MealPlanView: View {
    @ObservedObject private var plans = MealPlans.shared
    @ObservedObject private var family = FamilyList.shared
    @Environment(\.palette) private var pal
    @State private var picked: Int?

    var body: some View {
        // Ohne Plan gleich zu den Vorlieben: dort steht auch der Knopf zum Planen
        if let w = plans.week { page(w) } else { MealPrefsView() }
    }

    private func page(_ w: MealWeek) -> some View {
        let day = picked ?? MealPlans.todayIndex(w) ?? 0
        let meals = w.meals.filter { $0.day == day }
        return MealPage(title: "Essensplan") {
            if plans.busy == "week" { PlanningNote() }
            if !plans.error.isEmpty { MealNote(text: plans.error, color: Palette.amber, size: 15) }
            strip(w, day)
            HStack(alignment: .firstTextBaseline) {
                Text(glued(MealPlans.date(w, day).formatted(longDay))).font(HUDFont.display(17)).foregroundColor(Palette.text)
                Spacer()
                MealNote(text: "etwa \(Int(meals.reduce(0) { $0 + $1.kcal }).formatted(.number.locale(german))) kcal")
            }
            if Calendar.current.isDateInToday(MealPlans.date(w, day)) { AfterTrainingCard() }
            ForEach(meals) { MealCard(week: w, meal: $0) }
            ForEach(plans.prefs.meals.filter { k in !meals.contains { $0.kind == k } }) { k in
                Button(plans.busy == "\(day).\(k.rawValue)" ? "Sucht …" : "\(k.label): Vorschlag holen") { needLogin { plans.swap(day: day, meal: k) } }
                    .buttonStyle(HUDButtonStyle()).disabled(!plans.busy.isEmpty)
            }
            Button(family.open > 0 ? "Einkaufsliste (\(family.open) offen)" : "Einkaufsliste") { Router.shared.open(.einkauf) }.buttonStyle(HUDButtonStyle(filled: true))
            Button("Vorlieben und neue Woche") { Router.shared.open(.essensVorlieben) }.buttonStyle(HUDButtonStyle())
            if !w.note.isEmpty { MealNote(text: w.note) }
            MealNote(text: "Von der KI erstellt, Nährwerte geschätzt und je Person. Bei Allergien bitte immer selbst auf die Packung schauen.", size: 13)
        }
        .onChange(of: w.start) { _ in picked = nil }
    }

    private func strip(_ w: MealWeek, _ day: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { i in
                let d = MealPlans.date(w, i), on = i == day, shape = ChamferShape(cut: 9)
                Button { picked = i } label: {
                    VStack(spacing: 2) {
                        Text(String(d.formatted(.dateTime.weekday(.abbreviated).locale(german)).prefix(2))).font(HUDFont.body(13)).foregroundColor(on ? pal.onAccent : Palette.dim)
                        Text(d.formatted(.dateTime.day().locale(german)).filter(\.isNumber)).font(HUDFont.body(18, bold: true)).foregroundColor(on ? pal.onAccent : Palette.text)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(shape.fill(on ? pal.accent : Palette.card))
                    .overlay(shape.stroke(pal.accent, lineWidth: Calendar.current.isDateInToday(d) && !on ? 1.5 : 0))
                }
                .buttonStyle(SoftPress()).accessibilityLabel(d.formatted(longDay)).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

private struct PlanningNote: View {
    @Environment(\.palette) private var pal
    var body: some View {
        Panel {
            HStack(spacing: 14) {
                ProgressView().tint(pal.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Die KI plant deine Woche …").font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text)
                    MealNote(text: "Das dauert ein bis zwei Minuten. Lass DigiFit solange offen, du kannst die App weiter benutzen.")
                }
            }
        }
    }
}

private struct MealCard: View {
    let week: MealWeek
    let meal: PlanMeal
    @ObservedObject private var plans = MealPlans.shared
    @ObservedObject private var food = NutritionStore.shared
    @Environment(\.palette) private var pal
    @State private var more = false

    var body: some View {
        let l = look(meal.kind), eaten = plans.isEaten(meal)
        Panel {
            VStack(alignment: .leading, spacing: 11) {
                Button { withAnimation(.easeOut(duration: 0.2)) { more.toggle() } } label: {
                    HStack(spacing: 12) {
                        IconChip(symbol: l.symbol, color: Hue.of(l.color, pal), size: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(meal.kind.label) · \(meal.minutes) min · \(Int(meal.kcal).formatted()) kcal").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                            Text(meal.title).font(HUDFont.body(18, bold: true)).foregroundColor(Palette.text).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim).rotationEffect(.degrees(more ? 90 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint(more ? "Rezept schließen" : "Rezept öffnen")
                if more { recipe }
                HStack(spacing: 10) {
                    if MealPlans.date(week, meal.day) <= Date() {
                        Button { Haptic.tap(); plans.toggleEaten(meal) } label: { CheckLabel(eaten ? "Im Tagebuch" : "Gegessen", eaten) }.buttonStyle(HUDButtonStyle(active: eaten))
                    }
                    if !eaten {
                        Button(plans.busy == meal.slot ? "Sucht …" : "Anderer Vorschlag") { needLogin { plans.swap(day: meal.day, meal: meal.kind, kcal: meal.kcal) } }
                            .buttonStyle(HUDButtonStyle()).disabled(!plans.busy.isEmpty)
                    }
                }
            }
        }
    }

    @ViewBuilder private var recipe: some View {
        HStack(spacing: 14) {
            value("Eiweiß", meal.protein, Hue.protein); value("Kohlenhydrate", meal.carbs, Hue.carbs); value("Fett", meal.fat, Hue.fat)
        }
        Label2(text: "Zutaten für \(persons(week.people))")
        IngredientList(list: meal.ingredients)
        Label2(text: "So geht’s")
        MealNote(text: meal.steps, color: Palette.text, size: 16)
        let kept = plans.recipes.contains { $0.title == meal.title }
        Button {
            if kept { Router.shared.open(.rezepte) } else { plans.keep(meal, people: week.people); Router.shared.flash("Rezept gemerkt") }
        } label: { CheckLabel(kept ? "Bei deinen Rezepten" : "Rezept merken", kept) }
        .buttonStyle(HUDButtonStyle(active: kept))
    }

    private func value(_ label: String, _ v: Double, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(HUDFont.body(13)).foregroundColor(Palette.dim).lineLimit(1).minimumScaleFactor(0.7)
            Text("\(Int(v)) g").font(HUDFont.body(16, bold: true)).foregroundColor(Palette.text)
            Capsule().fill(c).frame(height: 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

// MARK: Vorlieben

struct MealPrefsView: View {
    @ObservedObject private var plans = MealPlans.shared
    @ObservedObject private var food = NutritionStore.shared
    @ObservedObject private var cloud = Cloud.shared
    @Environment(\.palette) private var pal
    @State private var own = ""
    @State private var startIn = 0

    var body: some View {
        MealPage(title: plans.week == nil ? "Essensplan" : "Vorlieben") {
            SectionTitle(text: "Was magst du?")
            MealNote(text: "Einmal tippen: mag ich. Zweimal: mag ich nicht. Dreimal: egal.", size: 15)
            ForEach(MealPlans.foods, id: \.0) { group($0.0, $0.1) }
            if !plans.ownFoods.isEmpty { group("Von dir ergänzt", plans.ownFoods) }
            TextField("Etwas anderes, z. B. Rosenkohl", text: $own).textFieldStyle(HUDFieldStyle())
            HStack(spacing: 10) {
                Button("Mag ich") { plans.addFood(own, 1); own = "" }.buttonStyle(HUDButtonStyle())
                Button("Mag ich nicht") { plans.addFood(own, -1); own = "" }.buttonStyle(HUDButtonStyle())
            }
            .disabled(own.trimmingCharacters(in: .whitespaces).count < 2)
            diet
            weekPanel
            planning
        }
    }

    private func group(_ name: String, _ list: [String]) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: name)
                WrapLayout { ForEach(list, id: \.self) { f in TasteChip(text: f, taste: plans.taste(f)) { plans.nextTaste(f) } } }
            }
        }
    }

    @ViewBuilder private var diet: some View {
        SectionTitle(text: "Ernährung")
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                WrapLayout { ForEach(MealPlans.diets, id: \.0) { d in Chip(text: d.1, on: plans.prefs.diet == d.0) { plans.prefs.diet = d.0 } } }
                Label2(text: "Vertrage ich nicht")
                WrapLayout {
                    ForEach(MealPlans.allergies, id: \.0) { a in
                        Chip(text: a.1, on: plans.prefs.allergies.contains(a.0), color: Palette.red) {
                            if plans.prefs.allergies.contains(a.0) { plans.prefs.allergies.removeAll { $0 == a.0 } } else { plans.prefs.allergies.append(a.0) }
                        }
                    }
                }
                MealNote(text: "Davor warnt DigiFit auch, wenn du Produkte scannst oder suchst.", size: 13)
            }
        }
    }

    @ViewBuilder private var weekPanel: some View {
        SectionTitle(text: "Deine Woche")
        Panel {
            VStack(alignment: .leading, spacing: 13) {
                Label2(text: "Welche Mahlzeiten?")
                WrapLayout {
                    ForEach(FoodEntry.Meal.allCases) { m in
                        Chip(text: m.label, on: plans.prefs.meals.contains(m)) {
                            let l = FoodEntry.Meal.allCases.filter { ($0 == m) != plans.prefs.meals.contains($0) }
                            if !l.isEmpty { plans.prefs.meals = l }
                        }
                    }
                }
                Stepper(value: $plans.prefs.people, in: 1...8) { Text("Personen: \(plans.prefs.people)").font(HUDFont.body(16)).foregroundColor(Palette.text) }
                Label2(text: "Zeit zum Kochen höchstens")
                Segmented(options: [15, 30, 45, 60].map { ($0, "\($0) min") }, selection: $plans.prefs.minutes)
                Toggle(isOn: $plans.prefs.cheap) { Text("Günstig einkaufen").font(HUDFont.body(16)).foregroundColor(Palette.text) }.tint(pal.accent)
                Toggle(isOn: $plans.prefs.repeat) { Text("Vorkochen für zwei Tage").font(HUDFont.body(16)).foregroundColor(Palette.text) }.tint(pal.accent)
                TextField("Noch ein Wunsch? Z. B. freitags Pizza", text: Binding(get: { plans.prefs.note }, set: { plans.prefs.note = String($0.prefix(200)) })).textFieldStyle(HUDFieldStyle())
                Label2(text: "Start")
                Segmented(options: [(0, "Heute"), (1, "Morgen"), (2, "Montag")], selection: $startIn)
            }
        }
    }

    @ViewBuilder private var planning: some View {
        MealNote(text: "Geplant wird mit deinen Zielen: \(Int(food.goals.kcal).formatted()) kcal und \(Int(food.proteinGoal)) g Eiweiß am Tag.")
        if !plans.error.isEmpty { MealNote(text: plans.error, color: Palette.amber, size: 15) }
        if plans.busy == "week" { PlanningNote() } else {
            Button(!cloud.loggedIn ? "Anmelden und Woche planen" : plans.week == nil ? "Woche planen" : "Neue Woche planen") {
                needLogin { plans.planWeek(from: start) { Router.shared.leave(.essensVorlieben) } }
            }
            .buttonStyle(HUDButtonStyle(filled: true)).disabled(!plans.busy.isEmpty)
        }
        if plans.week != nil { MealNote(text: "Der neue Plan ersetzt den jetzigen. Eigene Einträge auf der Einkaufsliste bleiben.") }
        MealNote(text: "Beim Planen gehen diese Angaben, auch Unverträglichkeiten, und deine Ziele über den DigiFit-Server an Claude (Anthropic, USA). Gespeichert sind sie bei DigiFit nur auf deinem iPhone. Die Zutaten kannst du auf der Einkaufsliste für die Zentrale freigeben.", size: 13)
    }

    private var start: Date {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        // weekday: 1 = Sonntag, 2 = Montag. Heute Montag bedeutet den nächsten.
        let days = startIn == 2 ? 7 - (cal.component(.weekday, from: today) + 5) % 7 : startIn
        return cal.date(byAdding: .day, value: days, to: today) ?? today
    }
}

struct ChipSurface: ViewModifier {
    let color: Color?
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppDesign.current.techy ? 6 : 22, style: .continuous)
        content.font(HUDFont.body(16, bold: color != nil)).foregroundColor(Palette.text)
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(shape.fill(color?.opacity(0.22) ?? Palette.fill))
            .overlay(shape.strokeBorder(color ?? Palette.text.opacity(TextScale.contrast ? 0.45 : 0), lineWidth: 1.5))
            .contentShape(shape)
    }
}

/// Lebensmittel mit drei Stufen: egal, mag ich (grün, Herz), mag ich nicht (rot, durchgestrichen)
private struct TasteChip: View {
    let text: String
    let taste: Int
    let action: () -> Void
    var body: some View {
        let c: Color? = taste > 0 ? Palette.green : taste < 0 ? Palette.red : nil
        Button(action: action) {
            HStack(spacing: 6) {
                if let c { Image(systemName: taste > 0 ? "heart.fill" : "xmark").font(.system(size: 13, weight: .bold)).foregroundColor(c) }
                Text(text).strikethrough(taste < 0)
            }
            .modifier(ChipSurface(color: c))
        }
        .buttonStyle(SoftPress()).accessibilityLabel(text).accessibilityValue(taste > 0 ? "mag ich" : taste < 0 ? "mag ich nicht" : "egal")
    }
}

struct Chip: View {
    let text: String
    let on: Bool
    var color: Color?
    let action: () -> Void
    @Environment(\.palette) private var pal
    var body: some View {
        Button(action: action) { Text(text).modifier(ChipSurface(color: on ? color ?? pal.accent : nil)) }
            .buttonStyle(SoftPress()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: Einkaufsliste

/// Schalter: Zutaten des Wochenplans für die Einkaufsliste der Zentrale hochladen
private struct ShareToZentrale: View {
    @ObservedObject private var share = MealShare.shared
    @ObservedObject private var cloud = Cloud.shared
    @Environment(\.palette) private var pal
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: $share.on) { Text("Zutaten an die Einkaufsliste der Zentrale geben").font(HUDFont.body(16)).foregroundColor(Palette.text) }
                    .tint(pal.accent).disabled(!cloud.loggedIn)
                MealNote(text: "Zutat, Menge und Tag liegen dann auf dem DigiFit-Server. Wer deinen Verknüpfungs-Code hat, kann sie lesen. Rezepte und eigene Einträge gehen nicht mit.", size: 13)
                if !cloud.loggedIn { Button("Anmelden") { Router.shared.open(.konto) }.buttonStyle(HUDButtonStyle()) }
                else if share.on { Button("Verknüpfungs-Code") { Router.shared.open(.wusel) }.buttonStyle(HUDButtonStyle()) }
            }
        }
    }
}

struct ShoppingView: View {
    @ObservedObject private var plans = MealPlans.shared
    @ObservedObject private var family = FamilyList.shared
    @ObservedObject private var offers = Offers.shared
    @ObservedObject private var pantry = Pantry.shared
    @State private var onlyMine = false

    var body: some View {
        let shared = family.state.on, mine = family.state.mine
        MealPage(title: "Einkaufsliste") {
            // Liegt die eigene Liste dabei, reicht die gemeinsame. Sonst lässt sich umschalten.
            if shared && !mine { Segmented(options: [(false, "Gemeinsam"), (true, "Nur meine")], selection: $onlyMine) }
            if shared && (mine || !onlyMine) {
                FamilyShopping()
                if mine { RecipesOnList() }
            } else { OwnShopping() }
            let fresh = Pantry.fresh(plans.items, plans.shop, pantry.state).count
            if fresh > 0 { Button("Eingekauftes in den Vorrat (\(fresh))") { Router.shared.open(.vorrat) }.buttonStyle(HUDButtonStyle(filled: true)) }
            Button(offers.list.isEmpty ? "Angebote aus deinen Märkten" : "Wo was kaufen") { Router.shared.open(.angebote) }.buttonStyle(HUDButtonStyle())
            Button("Rezepte") { Router.shared.open(.rezepte) }.buttonStyle(HUDButtonStyle())
            if plans.week == nil { Button("Woche planen") { Router.shared.open(.essensplan) }.buttonStyle(HUDButtonStyle()) }
            ShareToZentrale()
        }
        .onAppear { family.probe() }
    }
}

/// Rezepte, deren Zutaten auf der Liste stehen
private struct RecipesOnList: View {
    @ObservedObject private var plans = MealPlans.shared
    var body: some View {
        let cooking = plans.recipes.filter(\.onList)
        if !cooking.isEmpty {
            Panel {
                VStack(alignment: .leading, spacing: 0) {
                    Label2(text: "Rezepte auf der Liste")
                    ForEach(cooking) { r in
                        HStack {
                            Text(r.title).font(HUDFont.body(17)).foregroundColor(Palette.text)
                            Spacer(minLength: 8)
                            Text(persons(r.serves)).font(HUDFont.body(16)).foregroundColor(Palette.dim)
                            DeleteCross("\(r.title) von der Liste nehmen") {
                                var off = r; off.onList = false
                                plans.setRecipe(off)
                                Router.shared.flash("Von der Liste genommen") { MealPlans.shared.setRecipe(r) }
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Die eigene Einkaufsliste
private struct OwnShopping: View {
    @ObservedObject private var plans = MealPlans.shared
    @ObservedObject private var family = FamilyList.shared
    @ObservedObject private var offers = Offers.shared
    @ObservedObject private var pantry = Pantry.shared
    @Environment(\.palette) private var pal

    var body: some View {
        let items = plans.items, all = items.count + plans.shop.own.count, open = plans.open
        if all > 0 {
            Panel {
                VStack(alignment: .leading, spacing: 8) {
                    Text(open == 0 ? "Alles erledigt" : "Noch \(open) von \(all)").font(HUDFont.display(19)).foregroundColor(Palette.text)
                    ValueBar(fraction: Double(all - open) / Double(all), color: Hue.of(Hue.food, pal), height: 8)
                    if let w = plans.week {
                        MealNote(text: "Wochenplan für \(persons(w.people)), \(w.start.formatted(shortDay)) bis \(MealPlans.date(w, 6).formatted(shortDay)). Hake auch ab, was du schon zu Hause hast.")
                    }
                }
            }
        } else { MealNote(text: "Noch nichts auf der Liste. Plane eine Woche, hol dir ein Rezept oder schreib selbst etwas dazu.", size: 15) }
        AddField(hint: "Selbst etwas hinzufügen") { plans.addOwn($0) }
        RecipesOnList()
        if !plans.shop.own.isEmpty {
            Panel {
                VStack(alignment: .leading, spacing: 0) {
                    Label2(text: "Von dir")
                    ForEach(plans.shop.own) { o in
                        HStack {
                            CheckRow(name: o.name, done: o.done, note: o.done ? "" : shopHint(RecipeText.ingredient(o.name)?.name ?? o.name)) { plans.check(o) }
                            DeleteCross("\(o.name) entfernen") {
                                let before = plans.shop.own
                                plans.shop.own.removeAll { $0.id == o.id }
                                Router.shared.flash("\(o.name) entfernt") { MealPlans.shared.shop.own = before }
                            }
                        }
                    }
                }
            }
        }
        ForEach(MealPlans.cats, id: \.0) { c in
            let l = items.filter { $0.cat == c.0 }
            if !l.isEmpty {
                Panel {
                    VStack(alignment: .leading, spacing: 0) {
                        Label2(text: c.1)
                        ForEach(l) { i in
                            let done = plans.shop.checked.contains(i.id)
                            CheckRow(name: i.name, amount: i.amount, done: done, note: done ? "" : shopHint(i.name)) { plans.check(i) }
                        }
                    }
                }
            }
        }
        if !family.state.on && family.ready == true { Button("Mit der Familie teilen") { Router.shared.open(.familie) }.buttonStyle(HUDButtonStyle(filled: true)) }
        if open > 0 { ShareLink(item: plans.shareText) { Text("Als Text verschicken") }.buttonStyle(HUDButtonStyle()) }
    }
}

/// Zeile zum Abhaken. `note`: zweite, kleinere Zeile. `strike`: Erledigtes durchstreichen, bei einer Auswahl nicht.
struct CheckRow: View {
    let name: String
    var amount = ""
    let done: Bool
    var note = ""
    var strike = true
    let action: () -> Void
    @Environment(\.palette) private var pal
    var body: some View {
        Button { Haptic.tap(); withAnimation(.easeOut(duration: 0.2)) { action() } } label: {
            HStack(spacing: 12) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: 23)).foregroundColor(done ? Hue.of(Hue.food, pal) : Palette.dim)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(HUDFont.body(17)).foregroundColor(Palette.text).strikethrough(done && strike).multilineTextAlignment(.leading)
                    if !note.isEmpty { Text(note).font(HUDFont.body(13)).foregroundColor(Palette.dim).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                }
                .padding(.vertical, note.isEmpty ? 0 : 6)
                Spacer(minLength: 8)
                if !amount.isEmpty { Text(amount).font(HUDFont.body(16)).foregroundColor(Palette.dim) }
            }
            .frame(minHeight: 48).opacity(done && strike ? 0.5 : 1).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(done ? .isSelected : [])
    }
}
