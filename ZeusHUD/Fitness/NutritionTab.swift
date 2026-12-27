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

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    TabHeader(title: "Ernährung", subtitle: "Kalorien · Nährwerte · Wasser · Gewicht")
                    HStack {
                        dayButton("chevron.left", "Ein Tag zurück", -1)
                        Text(Calendar.current.isDateInToday(day) ? "Heute" : day.formatted(.dateTime.weekday(.wide).day().month())).font(HUDFont.display(16)).foregroundColor(Palette.text).frame(maxWidth: .infinity)
                        dayButton("chevron.right", "Ein Tag weiter", 1).disabled(Calendar.current.isDateInToday(day)).opacity(Calendar.current.isDateInToday(day) ? 0.4 : 1)
                    }
                    summary
                    Button { talking = true } label: { Label("Essen ansagen", systemImage: "mic.fill") }.buttonStyle(HUDButtonStyle(filled: true))
                    if Calendar.current.isDateInToday(day) { KcalCard(); AfterTrainingCard() }
                    MealPlanCard()
                    meals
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
        let t = n.totals(on: day), g = tune.goals(on: day), left = Int(g.kcal) - Int(t.kcal), over = left < 0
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
                    Text("\(Int(t.kcal).formatted()) von \(Int(g.kcal).formatted()) kcal gegessen")
                    if let x = g.extra { Text("Ziel: \(Int(g.base).formatted()) + \(x.kcal) fürs Training") }
                }
                .font(HUDFont.body(14)).foregroundColor(Palette.dim)
            }
        }
    }

    private func mealLook(_ m: FoodEntry.Meal) -> (symbol: String, color: Color) {
        switch m {
        case .breakfast: return ("sun.max.fill", Hue.day)
        case .lunch: return ("fork.knife", Hue.food)
        case .dinner: return ("moon.fill", Hue.sleep)
        case .snack: return ("carrot.fill", Hue.pulse)
        }
    }

    private var meals: some View {
        VStack(spacing: 14) {
            ForEach(FoodEntry.Meal.allCases) { m in
                let items = n.foods(on: day).filter { $0.meal == m }
                Panel {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 12) {
                            IconChip(symbol: mealLook(m).symbol, color: Hue.of(mealLook(m).color, pal), size: 36)
                            Text(m.label).font(HUDFont.ui(17, .semibold)).foregroundColor(Palette.text)
                            Spacer()
                            Text("\(Int(items.reduce(0) { $0 + $1.kcal }).formatted()) kcal").font(HUDFont.mono(12)).foregroundColor(Palette.dim)
                            Button { adding = m } label: {
                                Image(systemName: "plus").font(.system(size: 19, weight: .semibold)).foregroundColor(pal.onAccent)
                                    .frame(width: 44, height: 44).background(Circle().fill(pal.accent)).contentShape(Circle())
                            }
                            .buttonStyle(PressScale()).accessibilityLabel("\(m.label) hinzufügen")
                        }
                        if items.isEmpty, hasYesterday(m) {
                            Button("Wie gestern") { n.repeatMeal(m, to: day) }.buttonStyle(HUDButtonStyle())
                        }
                        ForEach(items) { f in
                            HStack {
                                // Tippen auf Name oder Menge öffnet „Menge ändern“
                                Button { editing = f } label: {
                                    HStack {
                                        Text(f.name).font(HUDFont.body(15)).foregroundColor(Palette.text).lineLimit(1)
                                        Spacer()
                                        Text("\(fmtGrams(f.grams)) g · \(Int(f.kcal)) kcal").font(HUDFont.body(13)).foregroundColor(Palette.text).lineLimit(1).fixedSize()
                                            .padding(.horizontal, 10).padding(.vertical, 5).background(Capsule().fill(Palette.fill))
                                    }
                                    .frame(minHeight: 44).contentShape(Rectangle())
                                }
                                .buttonStyle(SoftPress()).accessibilityHint("Menge ändern")
                                DeleteCross("\(f.name) entfernen") { n.remove(f); Router.shared.flash("\(f.name) entfernt") { n.restore(f) } }
                            }
                        }
                    }
                }
            }
        }
    }

    private func hasYesterday(_ m: FoodEntry.Meal) -> Bool {
        guard let prev = Calendar.current.date(byAdding: .day, value: -1, to: day) else { return false }
        return n.foods(on: prev).contains { $0.meal == m }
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
            HStack(spacing: 8) {
                ForEach([150, 250, 330, 500], id: \.self) { ml in
                    Button { Haptic.tap(); withAnimation { n.addWater(Double(ml), on: day) } } label: {
                        Text("+\(ml)").font(HUDFont.ui(15, .semibold)).foregroundColor(Palette.text)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(ChamferShape(cut: 12).fill(AppDesign.current.light ? Color.white.opacity(0.75) : Color.white.opacity(0.20))).contentShape(Rectangle())
                    }
                    .buttonStyle(SoftPress()).accessibilityLabel("\(ml) Milliliter Wasser eintragen")
                }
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
                Button("Bluetooth-Waage / Pulsgurt verbinden") { showDevices = true }.buttonStyle(HUDButtonStyle())
                if !sensors.info.isEmpty { Text(sensors.info).font(HUDFont.body(13)).foregroundColor(Palette.dim) }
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

// MARK: - Lebensmittel hinzufügen
struct AddFoodView: View {
    let meal: FoodEntry.Meal
    let day: Date
    @ObservedObject var n = NutritionStore.shared
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var query = ""
    @State private var results: [NutritionStore.Product] = []
    @State private var picked: NutritionStore.Product?
    @State private var grams = "100"
    @State private var scanning = false
    @State private var busy = false
    @State private var note = ""
    @State private var code = ""
    // manuell
    @State private var mName = ""
    @State private var mKcal = ""
    @State private var mP = ""
    @State private var mC = ""
    @State private var mF = ""
    @State private var photo = false
    @State private var talking = false
    // Reihenfolge beim Öffnen festhalten, sonst springen die Zeilen nach jedem Eintragen
    @State private var recents: [FoodEntry] = []
    @State private var added: [UUID: FoodEntry] = [:]

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(meal.label).font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button(added.isEmpty ? "Schließen" : "Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                    }
                    if let p = picked { amount(p) } else { chooser }
                }
                .padding(16)
            }
        }
        .onAppear {
            if recents.isEmpty { recents = n.recents(for: meal) }
            #if targetEnvironment(simulator)
            if GoodStore.demo { picked = .init(name: "Nuss-Nougat-Creme · Beispiel", kcal: 539, protein: 6.3, carbs: 57.5, fat: 30.9, barcode: nil, allergy: .init(has: ["lactose", "nuts", "soy"], traces: ["peanuts"], known: true)) }
            #endif
        }
        .fullScreenCover(isPresented: $photo) { MealPhotoView(meal: meal, day: day) { dismiss() }.clockVeil().environment(\.palette, pal) }
        .fullScreenCover(isPresented: $talking) { FoodVoiceView(meal: meal, day: day) { dismiss() }.clockVeil().environment(\.palette, pal) }
        .sheet(isPresented: $scanning) {
            ZStack(alignment: .top) {
                BarcodeScanner { code in scanning = false; lookup(code) }.ignoresSafeArea()
                Text("Barcode ins Bild halten").font(HUDFont.body(16)).foregroundColor(.white).padding(.horizontal, 14).padding(.vertical, 8).background(Capsule().fill(.black.opacity(0.6))).padding(.top, 20)
            }
        }
    }

    private var chooser: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { talking = true } label: { Label("Essen ansagen", systemImage: "mic.fill") }.buttonStyle(HUDButtonStyle())
            if results.isEmpty, !recents.isEmpty {
                RecentFoods(meal: meal, day: day, added: $added, list: recents) { f in
                    picked = .init(name: f.name, kcal: f.kcal100, protein: f.protein100, carbs: f.carbs100, fat: f.fat100, barcode: f.barcode)
                    grams = fmtGrams(f.grams)
                }
            }
            if BarcodeScanner.isAvailable {
                Button { scanning = true } label: { Label("Barcode scannen", systemImage: "barcode.viewfinder") }.buttonStyle(HUDButtonStyle(filled: true))
            }
            HStack {
                TextField("Barcode-Nummer eintippen", text: $code).keyboardType(.numberPad).textFieldStyle(HUDFieldStyle())
                Button("OK") { let c = code.filter(\.isNumber); if c.count >= 6 { hideKeyboard(); lookup(c) } }.buttonStyle(HUDButtonStyle()).frame(width: 70)
            }
            Button { photo = true } label: { Label("Foto: Kalorien schätzen (KI)", systemImage: "camera.fill") }.buttonStyle(HUDButtonStyle(filled: true))
            HStack {
                TextField("Lebensmittel suchen …", text: $query).textFieldStyle(HUDFieldStyle()).onSubmit(search)
                Button("Suchen", action: search).buttonStyle(HUDButtonStyle()).frame(width: 110)
            }
            if busy { ProgressView().tint(pal.accent) }
            if !note.isEmpty { Text(note).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
            if !results.isEmpty { foods("Gefunden", results) }
            foods("Grundnahrungsmittel", NutritionStore.basics)
            DisclosureGroup {
                VStack(spacing: 6) {
                    TextField("Name", text: $mName).textFieldStyle(HUDFieldStyle())
                    Group {
                        HStack { TextField("kcal/100 g", text: $mKcal); TextField("Eiweiß g", text: $mP) }
                        HStack { TextField("Kohlenh. g", text: $mC); TextField("Fett g", text: $mF) }
                    }.keyboardType(.decimalPad).textFieldStyle(HUDFieldStyle())
                    Button("Weiter") {
                        let d = { (s: String) in Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
                        picked = .init(name: mName.isEmpty ? "Eigenes Lebensmittel" : mName, kcal: d(mKcal), protein: d(mP), carbs: d(mC), fat: d(mF), barcode: code.isEmpty ? nil : code)
                    }.buttonStyle(HUDButtonStyle())
                }
            } label: { Text("Selbst eingeben").font(HUDFont.mono(11)).foregroundColor(Palette.dim) }
        }
    }

    private func foods(_ title: String, _ list: [NutritionStore.Product]) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 4) {
                Label2(text: title)
                ForEach(Array(list.enumerated()), id: \.offset) { i, p in
                    if i > 0 { Divider().opacity(0.5) }
                    row(p)
                }
            }
        }
    }

    private func row(_ p: NutritionStore.Product) -> some View {
        Button { picked = p } label: {
            HStack {
                Text(p.name).font(HUDFont.body(15)).foregroundColor(Palette.text).lineLimit(1)
                Spacer()
                Text("\(Int(p.kcal)) kcal/100 g").font(HUDFont.mono(10)).foregroundColor(Palette.dim)
            }.padding(.vertical, 8).contentShape(Rectangle())
        }
    }

    private func amount(_ p: NutritionStore.Product) -> some View {
        let g = Double(grams.replacingOccurrences(of: ",", with: ".")) ?? 0
        return Panel {
            VStack(alignment: .leading, spacing: 10) {
                Text(p.name).font(HUDFont.body(18, bold: true)).foregroundColor(pal.accent)
                Text("Pro 100 g: \(Int(p.kcal)) kcal · E \(fmt(p.protein)) g · K \(fmt(p.carbs)) g · F \(fmt(p.fat)) g").font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                AllergyNote(facts: p.allergy)
                HStack {
                    TextField("Gramm", text: $grams).keyboardType(.decimalPad).textFieldStyle(HUDFieldStyle()).frame(width: 100)
                    Text("g  =  \(Int(p.kcal * g / 100).formatted()) kcal").font(HUDFont.display(16)).foregroundColor(Palette.text)
                }
                HStack(spacing: 6) {
                    ForEach([50, 100, 150, 250], id: \.self) { v in Button("\(v) g") { grams = "\(v)" }.buttonStyle(HUDButtonStyle()) }
                }
                HStack(spacing: 10) {
                    Button("Zurück") { picked = nil }.buttonStyle(HUDButtonStyle())
                    Button("Hinzufügen") {
                        let date = Calendar.current.isDateInToday(day) ? Date() : Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: day)!
                        n.add(FoodEntry(date: date, meal: meal, name: p.name, grams: g, kcal100: p.kcal, protein100: p.protein, carbs100: p.carbs, fat100: p.fat, barcode: p.barcode))
                        Haptic.success(); dismiss()
                    }.buttonStyle(HUDButtonStyle(filled: true)).disabled(g <= 0)
                }
            }
        }
    }
    private func fmt(_ v: Double) -> String { String(format: "%.1f", locale: german, v) }

    private func search() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { return }
        hideKeyboard(); busy = true; note = ""
        Task { @MainActor in
            results = await n.search(q)
            busy = false
            if results.isEmpty { note = "Nichts gefunden (oder keine Internetverbindung)." }
        }
    }
    private func lookup(_ c: String) {
        code = c; busy = true; note = ""
        Task { @MainActor in
            if let p = await n.lookup(barcode: c) { picked = p } else { note = "Barcode \(c) nicht in Open Food Facts (oder kein Internet). Bitte selbst eingeben." }
            busy = false
        }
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
