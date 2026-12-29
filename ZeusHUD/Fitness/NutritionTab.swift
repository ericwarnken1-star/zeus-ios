import SwiftUI

/// Reiter ERNÄHRUNG: Kalorien, Makros, Wasser, Gewicht.
struct NutritionTab: View {
    @ObservedObject var n = NutritionStore.shared
    @ObservedObject var sensors = SensorManager.shared
    @ObservedObject private var tune = TuneStore.shared
    @Environment(\.palette) var pal
    @State private var day = Date()
    @State private var adding: FoodEntry.Meal?
    @State private var editing: FoodEntry?
    @State private var weightText = ""
    @State private var showGoals = false
    @State private var talking = false
    @State private var showDevices = false
    @State private var drinking = false
    @State private var drink = ""

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    PhotoSpace(.essen, bar: false)
                    TabHeader(title: "Ernährung", subtitle: "Kalorien · Nährwerte · Wasser · Gewicht")
                    HStack {
                        dayButton("chevron.left", "Ein Tag zurück", -1)
                        Text(Calendar.current.isDateInToday(day) ? "Heute" : day.formatted(.dateTime.weekday(.wide).day().month())).font(HUDFont.display(16)).foregroundColor(Palette.text).frame(maxWidth: .infinity)
                        dayButton("chevron.right", "Ein Tag weiter", 1).disabled(Calendar.current.isDateInToday(day)).opacity(Calendar.current.isDateInToday(day) ? 0.4 : 1)
                    }
                    summary
                    Button { talking = true } label: { Label("Essen ansagen", systemImage: "mic.fill") }.buttonStyle(HUDButtonStyle(filled: true))
                    if Calendar.current.isDateInToday(day) { KcalCard(); AfterTrainingCard() }
                    ForEach(FoodEntry.Meal.allCases) { m in MealPanel(meal: m, day: day, add: { adding = m }) { editing = $0 } }
                    MealPlanCard()
                    SectionTitle(text: "Wasser")
                    waterPanel
                    SectionTitle(text: "Fasten")
                    FastingPanel()
                    SectionTitle(text: "Gewicht & Waage")
                    weightPanel
                    Button("Ziele einstellen") { showGoals = true }.buttonStyle(HUDButtonStyle())
                    if !n.message.isEmpty { Text(n.message).font(HUDFont.body(13)).foregroundColor(Palette.amber) }
                    Text("Mahlzeiten, Wasser und Gewicht gehen auch in Apple Health (wenn erlaubt). Lebensmittel-Daten: Open Food Facts (frei, ohne Konto).")
                        .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        // Bleibt die App über Nacht offen, landet das Frühstück sonst beim gestrigen Tag
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            if Calendar.current.isDateInYesterday(day) { day = Date() }
        }
        .fullScreenCover(isPresented: $talking) { FoodVoiceView(day: day).clockVeil().environment(\.palette, pal) }
        .sheet(item: $adding) { AddFoodView(meal: $0, day: day).environment(\.palette, pal) }
        .sheet(item: $editing) { EditFoodView(food: $0).environment(\.palette, pal) }
        .sheet(isPresented: $showGoals) { GoalsView().environment(\.palette, pal) }
        .sheet(isPresented: $showDevices) { DevicesView().environment(\.palette, pal) }
    }

    private func dayButton(_ symbol: String, _ label: String, _ step: Int) -> some View {
        Button { day = Calendar.current.date(byAdding: .day, value: step, to: day) ?? day } label: {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundColor(Palette.text).frame(width: 44, height: 44)
                .background(GlassBackground(shape: Circle())).contentShape(Circle())
        }
        .buttonStyle(PressScale()).accessibilityLabel(label)
    }

    private var summary: some View {
        let t = n.totals(on: day), g = tune.goals(on: day), left = Int(g.kcal.rounded()) - Int(t.kcal.rounded()), over = left < 0
        return Panel {
            VStack(spacing: 12) {
                HStack(spacing: 20) {
                    GradientRing(fraction: t.kcal / max(1, g.kcal), color: over ? Palette.red : Hue.of(Hue.food, pal), width: 13) {
                        RingValue(value: abs(left).formatted(), label: over ? "kcal zu viel" : "kcal übrig", size: 32)
                    }
                    .frame(width: 136, height: 136)
                    VStack(spacing: 11) {
                        MacroBar(label: "Eiweiß", value: t.protein, goal: g.protein, color: Hue.protein, showGoal: true)
                        MacroBar(label: "Kohlenhydrate", value: t.carbs, goal: g.carbs, color: Hue.carbs, showGoal: true)
                        MacroBar(label: "Fett", value: t.fat, goal: g.fat, color: Hue.fat, showGoal: true)
                    }
                }
                VStack(spacing: 2) {
                    Text("\(Int(t.kcal.rounded()).formatted()) von \(Int(g.kcal.rounded()).formatted()) kcal gegessen")
                    if let x = g.extra { Text("Ziel: \(Int(g.base).formatted()) + \(x.kcal) fürs Training") }
                }
                .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                MoreRow(day: n.more(on: day))
            }
        }
    }

    private var waterPanel: some View {
        let water = n.waterMl(on: day), f = water / max(1, n.goals.waterMl)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(liters(water)).font(HUDFont.display(36)).foregroundColor(Palette.text).monospacedDigit().contentTransition(.numericText())
                Text("von \(liters(n.goals.waterMl)) l").font(HUDFont.body(16)).foregroundColor(Palette.text.opacity(0.85))
                Spacer()
                Text("\(Int(f * 100)) %").font(HUDFont.display(17)).foregroundColor(Palette.text).monospacedDigit().contentTransition(.numericText())
            }
            Spacer(minLength: 22)
            HStack(spacing: 8) { ForEach(Everyday.glasses, id: \.self) { glass($0) } }
            HStack(spacing: 8) {
                let own = Everyday.ownWater(n.water, now: Date())
                if own > 0 { glass(own) }
                Button { drink = ""; drinking = true } label: { waterLabel("Andere Menge") }.buttonStyle(SoftPress())
            }
            if water > 0 {
                Button("Letzten Eintrag entfernen") { withAnimation { n.undoWater(on: day) } }
                    .font(HUDFont.ui(15, .medium)).foregroundColor(Palette.text).frame(maxWidth: .infinity, minHeight: 36).contentShape(Rectangle())
                    .buttonStyle(SoftPress())
            }
        }
        .padding(16).frame(maxWidth: .infinity, minHeight: 150)
        .background(WaterWaves(fraction: f))
        .background(CardBackground(shape: ChamferShape()))
        .clipShape(ChamferShape())
        .alert("Andere Menge", isPresented: $drinking) {
            TextField("Milliliter, z. B. 750", text: $drink).keyboardType(.numberPad)
            Button("Abbrechen", role: .cancel) {}
            Button("Eintragen") {
                let ml = parseGrams(drink).rounded()
                if (10...3000).contains(ml) { withAnimation { _ = n.addWater(ml, on: day) } } else { Router.shared.flash("Bitte eine Menge zwischen 10 und 3.000 ml eintragen") }
            }
        } message: { Text("Wie viele Milliliter hast du getrunken?") }
    }

    private func waterLabel(_ t: String) -> some View {
        Text(t).font(HUDFont.ui(15, .semibold)).foregroundColor(Palette.text)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(ChamferShape(cut: 12).fill(AppDesign.current.light ? Color.white.opacity(0.75) : Color.white.opacity(0.20))).contentShape(Rectangle())
    }
    private func glass(_ ml: Double) -> some View {
        Button { Haptic.tap(); withAnimation { _ = n.addWater(ml, on: day) } } label: { waterLabel("+\(fmtGrams(ml))") }
            .buttonStyle(SoftPress()).accessibilityLabel("\(fmtGrams(ml)) Milliliter Wasser eintragen")
    }

    private var weightPanel: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(n.latestKg.map { String(format: "%.1f kg", locale: german, $0) } ?? "-- kg").font(HUDFont.display(24)).foregroundColor(Palette.text)
                    if let f = n.weights.last?.fatPercent { Text(String(format: "%.1f %% Fett", locale: german, f)).font(HUDFont.mono(11)).foregroundColor(Palette.dim) }
                    Spacer()
                    if let target = n.goals.targetKg, let kg = n.latestKg {
                        Text(String(format: "Ziel %.1f (%+.1f)", locale: german, target, kg - target)).font(HUDFont.mono(11)).foregroundColor(pal.accent)
                    }
                }
                WeightChart(entries: n.weights)
                HStack {
                    TextField("z. B. 78,4", text: $weightText).keyboardType(.decimalPad).textFieldStyle(HUDFieldStyle())
                    Button("Eintragen") {
                        guard let v = Double(weightText.replacingOccurrences(of: ",", with: ".")), (20...300).contains(v) else {
                            Router.shared.flash("Bitte ein Gewicht zwischen 20 und 300 kg eintragen"); return
                        }
                        let e = n.addWeight(v); weightText = ""; hideKeyboard()
                        Router.shared.flash("\(comma1(v)) kg eingetragen") { n.removeWeight(e) }
                    }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                }
                MeasureLink()
                Button("Bluetooth-Waage / Pulsgurt verbinden") { showDevices = true }.buttonStyle(HUDButtonStyle())
                if !sensors.info.isEmpty { Text(sensors.info).font(HUDFont.body(13)).foregroundColor(Palette.dim) }
            }
        }
    }
}

/// Karte einer Mahlzeit: was eingetragen ist, das geplante Gericht und „Wie gestern“
private struct MealPanel: View {
    let meal: FoodEntry.Meal
    let day: Date
    let add: () -> Void
    let edit: (FoodEntry) -> Void
    @ObservedObject private var n = NutritionStore.shared
    @ObservedObject private var plans = MealPlans.shared
    @Environment(\.palette) private var pal

    /// Geplant und noch nicht gegessen. Für morgen lässt sich nichts eintragen.
    private var planned: [PlanMeal] {
        let cal = Calendar.current
        guard let w = plans.week, cal.startOfDay(for: day) <= Date() else { return [] }
        return w.meals.filter { $0.kind == meal && cal.isDate(MealPlans.date(w, $0.day), inSameDayAs: day) && !plans.isEaten($0) }
    }

    var body: some View {
        let items = n.foods(on: day).filter { $0.meal == meal }, plan = planned, l = mealLook(meal)
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    IconChip(symbol: l.symbol, color: Hue.of(l.color, pal), size: 36)
                    Text(meal.label).font(HUDFont.ui(17, .semibold)).foregroundColor(Palette.text)
                    Spacer()
                    Text("\(Int(items.reduce(0.0) { $0 + $1.kcal }.rounded()).formatted()) kcal").font(HUDFont.mono(12)).foregroundColor(Palette.dim)
                    plus("\(meal.label) hinzufügen", add)
                }
                ForEach(items) { row($0) }
                ForEach(plan) { dish($0) }
                if items.isEmpty, plan.isEmpty, let last = Everyday.lastMeal(n.foods, meal, before: day) {
                    Button(Everyday.like(last.day)) {
                        Haptic.tap()
                        let back = n.again(last.items, on: day)
                        Router.shared.flash("\(FamilyRules.names(last.items.map { FoodSpeech.plain($0.name) })) eingetragen", undo: back)
                    }
                    .buttonStyle(HUDButtonStyle())
                }
            }
        }
    }

    private func plus(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "plus").font(.system(size: 19, weight: .semibold)).foregroundColor(pal.onAccent)
                .frame(width: 44, height: 44).background(Circle().fill(pal.accent)).contentShape(Circle())
        }
        .buttonStyle(PressScale()).accessibilityLabel(label)
    }

    private func row(_ f: FoodEntry) -> some View {
        HStack {
            // Tippen auf Name oder Menge öffnet „Menge ändern“
            Button { edit(f) } label: {
                HStack {
                    Text(f.name).font(HUDFont.body(15)).foregroundColor(Palette.text).lineLimit(1)
                    Spacer()
                    Text("\(fmtGrams(f.grams)) g · \(Int(f.kcal.rounded()).formatted()) kcal").font(HUDFont.body(13)).foregroundColor(Palette.text).lineLimit(1).fixedSize()
                        .padding(.horizontal, 10).padding(.vertical, 5).background(Capsule().fill(Palette.fill))
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(SoftPress()).accessibilityHint("Menge ändern")
            DeleteCross("\(f.name) entfernen") { n.remove(f); Router.shared.flash("\(f.name) entfernt") { n.restore(f) } }
        }
    }

    private func dish(_ p: PlanMeal) -> some View {
        HStack(spacing: 10) {
            Button { Router.shared.open(.essensplan) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Geplant · \(Int(p.kcal.rounded()).formatted()) kcal").font(HUDFont.body(13)).foregroundColor(Palette.green)
                    Text(p.title).font(HUDFont.body(16)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 54, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(SoftPress()).accessibilityHint("Plan ansehen")
            plus("\(p.title) eintragen") {
                Haptic.tap(); plans.toggleEaten(p)
                Router.shared.flash("\(p.title) eingetragen") { if let e = MealPlans.shared.week?.meals.first(where: { $0.slot == p.slot && $0.eaten != nil }) { MealPlans.shared.toggleEaten(e) } }
            }
        }
    }
}

struct WeightChart: View {
    let entries: [WeightEntry]
    var body: some View {
        let pts = entries.sorted { $0.date < $1.date }.suffix(60).map(\.kg)
        return HRChart(values: Array(pts), color: Hue.weight, height: pts.count > 1 ? 90 : 0).opacity(pts.count > 1 ? 1 : 0)
    }
}

// MARK: - Ziele
struct GoalsView: View {
    @ObservedObject var n = NutritionStore.shared
    @Environment(\.dismiss) var dismiss
    @State private var target = ""
    @State private var about = false
    @Environment(\.palette) var pal
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView { VStack(alignment: .leading, spacing: 14) {
                PhotoSpace(.essen)
                HStack { Text("Ziele").font(HUDFont.title); Spacer(); Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100) }
                Stepper(value: Binding(get: { n.goals.kcal }, set: { n.goals.kcal = $0; KcalStore.shared.answered() }), in: 1200...4500, step: 50) { Text("Kalorien: \(Int(n.goals.kcal).formatted()) kcal").font(HUDFont.body(16)) }
                Stepper(value: $n.goals.proteinPerKg, in: 0.8...2.5, step: 0.1) { Text(String(format: "Eiweiß: %.1f g pro kg (%d g)", locale: german, n.goals.proteinPerKg, Int(n.proteinGoal))).font(HUDFont.body(16)) }
                Stepper(value: $n.goals.waterMl, in: 1000...5000, step: 250) { Text("Wasser: \(Int(n.goals.waterMl).formatted()) ml").font(HUDFont.body(16)) }
                Stepper(value: $n.goals.steps, in: 2000...25000, step: 500) { Text("Schritte: \(Int(n.goals.steps).formatted())").font(HUDFont.body(16)) }
                HStack {
                    Text("Wunschgewicht").font(HUDFont.body(16))
                    TextField("kg", text: $target).keyboardType(.decimalPad).textFieldStyle(HUDFieldStyle()).frame(width: 90)
                    Button("OK") { n.goals.targetKg = Double(target.replacingOccurrences(of: ",", with: ".")).flatMap { (20...300).contains($0) ? $0 : nil }; hideKeyboard() }.buttonStyle(HUDButtonStyle()).frame(width: 60)
                }
                KcalStatus()
                Button("Kalorienziel ausrechnen") { about = true }.buttonStyle(HUDButtonStyle(filled: true))
                Text("Tipp: Zum Abnehmen etwa 300–500 kcal unter dem Bedarf bleiben, Eiweiß hoch halten (1,6–2 g/kg).").font(HUDFont.body(14)).foregroundColor(Palette.dim)
            }.padding(16) }
        }
        .sheet(isPresented: $about) { BodyView().environment(\.palette, pal) }
        .onAppear { target = n.goals.targetKg.map { String(format: "%.1f", locale: german, $0) } ?? "" }
    }
}

// MARK: - Weitere Geräte
struct DevicesView: View {
    @ObservedObject var s = SensorManager.shared
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    var body: some View {
        ZStack {
            HUDBackground()
            GuideScroll {
                VStack(alignment: .leading, spacing: 12) {
                    PhotoSpace(.uhr)
                    HStack { Text("Geräte").font(HUDFont.title); Spacer(); Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100) }
                    Text("Hier verbindest du Waagen und Pulsgurte mit Bluetooth. Schalte das Gerät ein und tippe auf „Geräte suchen“.")
                        .font(HUDFont.body(16)).foregroundColor(Palette.text)
                    Button(s.scanning ? "Suche läuft …" : "Geräte suchen") { s.scan() }.buttonStyle(HUDButtonStyle(filled: true)).disabled(s.scanning)
                    if !s.info.isEmpty { Text(s.info).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                    ForEach(s.found) { d in
                        Button { s.connect(d) } label: {
                            HStack { Text(d.name); Spacer(); Text(d.kind).font(HUDFont.mono(10)) }.padding(.horizontal, 8)
                        }.buttonStyle(HUDButtonStyle(active: s.connected[d.id] != nil))
                    }
                    GuideCard("waage", "gurt")
                    if !s.saved.isEmpty {
                        Label2(text: "Deine Geräte")
                        ForEach(s.saved) { d in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(d.name).font(HUDFont.body(16)).foregroundColor(Palette.text)
                                    Text(s.connected[d.id] != nil ? "Verbunden" : "Verbindet sich, sobald das Gerät an ist").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                                }
                                Spacer()
                                Button("Entfernen") { s.forget(d.id) }.buttonStyle(HUDButtonStyle()).frame(width: 120)
                            }
                        }
                    }
                }.padding(16)
            }
        }
    }
}

/// Ballaststoffe, Zucker und Salz des Tages. Was fehlt, steht dabei.
private struct MoreRow: View {
    let day: NutrientDay
    @Environment(\.palette) private var pal

    var body: some View {
        if day.count > 0 {
            VStack(alignment: .leading, spacing: 10) {
                Rectangle().fill(Palette.dim.opacity(0.25)).frame(height: 1)
                HStack(alignment: .top, spacing: 12) { ForEach(Nutrients.Key.allCases, id: \.self) { tile($0) } }
                if !day.gap.isEmpty { MealNote(text: day.gap + " Tippe unten auf das Lebensmittel, um sie nachzutragen.", size: 13) }
            }
        }
    }

    private func color(_ k: Nutrients.Key) -> Color {
        switch k {
        case .fiber: return Hue.of(Hue.food, pal)
        case .sugar: return Hue.carbs
        case .salt: return Hue.water
        }
    }

    private func tile(_ k: Nutrients.Key) -> some View {
        let t = day.tile(k)
        let note: Color = t.level == .good ? Palette.green : t.level == .over ? Palette.red : t.level == .warn ? Palette.amber : Palette.dim
        return VStack(alignment: .leading, spacing: 4) {
            Text(k.label).font(HUDFont.body(13)).foregroundColor(Palette.dim).lineLimit(1).minimumScaleFactor(0.7)
            Text(t.value).font(HUDFont.body(16, bold: true)).foregroundColor(Palette.text).monospacedDigit()
            Capsule().fill(color(k)).frame(height: 4)
            Text(t.note).font(HUDFont.body(13)).foregroundColor(note).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
