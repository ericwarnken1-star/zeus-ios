import SwiftUI

/// Reiter ERNÄHRUNG: Kalorien, Makros, Wasser, Gewicht.
struct NutritionTab: View {
    @ObservedObject var n = NutritionStore.shared
    @ObservedObject var sensors = SensorManager.shared
    @Environment(\.palette) var pal
    @State private var day = Date()
    @State private var adding: FoodEntry.Meal?
    @State private var weightText = ""
    @State private var showGoals = false
    @State private var showDevices = false

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    TabHeader(title: "ERNÄHRUNG", subtitle: "KALORIEN · NÄHRWERTE · WASSER · GEWICHT")
                    HStack {
                        Button("◀") { day = Calendar.current.date(byAdding: .day, value: -1, to: day)! }.buttonStyle(HUDButtonStyle()).frame(width: 56)
                        Text(Calendar.current.isDateInToday(day) ? "HEUTE" : day.formatted(.dateTime.weekday(.abbreviated).day().month())).font(HUDFont.display(14)).frame(maxWidth: .infinity)
                        Button("▶") { day = Calendar.current.date(byAdding: .day, value: 1, to: day)! }.buttonStyle(HUDButtonStyle()).frame(width: 56)
                            .disabled(Calendar.current.isDateInToday(day))
                    }
                    summary
                    meals
                    SectionTitle(text: "WASSER")
                    waterPanel
                    SectionTitle(text: "FASTEN")
                    FastingPanel()
                    SectionTitle(text: "GEWICHT & WAAGE")
                    weightPanel
                    Button("ZIELE EINSTELLEN") { showGoals = true }.buttonStyle(HUDButtonStyle())
                    if !n.message.isEmpty { Text(n.message).font(HUDFont.body(13)).foregroundColor(Palette.amber) }
                    Text("Alles geht automatisch in Apple Health (Ernährung, Wasser, Gewicht). Lebensmittel-Daten: Open Food Facts (frei, ohne Konto).")
                        .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .sheet(item: $adding) { AddFoodView(meal: $0, day: day).environment(\.palette, pal) }
        .sheet(isPresented: $showGoals) { GoalsView().environment(\.palette, pal) }
        .sheet(isPresented: $showDevices) { DevicesView().environment(\.palette, pal) }
    }

    private var summary: some View {
        let t = n.totals(on: day)
        return Panel {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(Int(t.kcal))").font(HUDFont.display(40, black: true)).foregroundColor(Palette.text)
                Text("/ \(Int(n.goals.kcal)) KCAL").font(HUDFont.mono(12)).foregroundColor(Palette.dim)
                Spacer()
                Text("\(Int(max(0, n.goals.kcal - t.kcal))) ÜBRIG").font(HUDFont.mono(12)).foregroundColor(t.kcal > n.goals.kcal ? Palette.red : Palette.green)
            }
            bar(t.kcal / n.goals.kcal, pal.accent)
            HStack(spacing: 12) {
                macro("PROTEIN", t.protein, n.proteinGoal, Color(hex: 0xff2bd6))
                macro("KOHLENH.", t.carbs, n.goals.kcal * 0.45 / 4, Palette.amber)
                macro("FETT", t.fat, n.goals.kcal * 0.3 / 9, Color(hex: 0x5b3cff))
            }
        }
    }
    }

    private var meals: some View {
        VStack(spacing: 14) {
            ForEach(FoodEntry.Meal.allCases) { m in
                let items = n.foods(on: day).filter { $0.meal == m }
                Panel {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label2(text: m.label)
                            Spacer()
                            Text("\(Int(items.reduce(0) { $0 + $1.kcal })) kcal").font(HUDFont.mono(11)).foregroundColor(Palette.text)
                            Button("+") { adding = m }.buttonStyle(HUDButtonStyle(active: true)).frame(width: 46)
                        }
                        if items.isEmpty, hasYesterday(m) {
                            Button("WIE GESTERN") { n.repeatMeal(m, to: day) }.buttonStyle(HUDButtonStyle())
                        }
                        ForEach(items) { f in
                            HStack {
                                Text(f.name).font(HUDFont.body(15)).lineLimit(1)
                                Spacer()
                                Text("\(Int(f.grams)) g · \(Int(f.kcal)) kcal").font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                                Button("✕") { n.remove(f) }.foregroundColor(Palette.red)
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
        let water = n.waterMl(on: day)
        return Panel {
        VStack(spacing: 8) {
            HStack {
                Text("\(Int(water)) / \(Int(n.goals.waterMl)) ML").font(HUDFont.display(20)).foregroundColor(Palette.text)
                Spacer()
                Text("💧").font(.system(size: TextScale.f * 24))
            }
            bar(water / n.goals.waterMl, Color(hex: 0x29d9ff))
            HStack(spacing: 8) {
                ForEach([150, 250, 330, 500], id: \.self) { ml in Button("+\(ml)") { n.addWater(Double(ml), on: day) }.buttonStyle(HUDButtonStyle()) }
            }
        }
    }
    }

    private var weightPanel: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(n.latestKg.map { String(format: "%.1f KG", $0) } ?? "-- KG").font(HUDFont.display(24)).foregroundColor(Palette.text)
                    if let f = n.weights.last?.fatPercent { Text(String(format: "%.1f %% FETT", f)).font(HUDFont.mono(11)).foregroundColor(Palette.dim) }
                    Spacer()
                    if let target = n.goals.targetKg, let kg = n.latestKg {
                        Text(String(format: "ZIEL %.1f (%+.1f)", target, kg - target)).font(HUDFont.mono(11)).foregroundColor(pal.accent)
                    }
                }
                WeightChart(entries: n.weights)
                HStack {
                    TextField("z. B. 78,4", text: $weightText).keyboardType(.decimalPad).textFieldStyle(.roundedBorder)
                    Button("EINTRAGEN") {
                        if let v = Double(weightText.replacingOccurrences(of: ",", with: ".")), v > 20 { n.addWeight(v); weightText = "" }
                    }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                }
                Button("BLUETOOTH-WAAGE / PULSGURT VERBINDEN") { showDevices = true }.buttonStyle(HUDButtonStyle())
                if !sensors.info.isEmpty { Text(sensors.info).font(HUDFont.body(13)).foregroundColor(Palette.dim) }
            }
        }
    }

    private func bar(_ f: Double, _ c: Color) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Rectangle().fill(c.opacity(0.15))
                Rectangle().fill(f > 1 ? Palette.red : c).frame(width: g.size.width * min(1, max(0, f))).shadow(color: c, radius: 4)
            }
        }.frame(height: 4)
    }
    private func macro(_ l: String, _ v: Double, _ goal: Double, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(l).font(HUDFont.mono(9)).foregroundColor(Palette.dim)
            Text("\(Int(v)) / \(Int(goal)) g").font(HUDFont.mono(11)).foregroundColor(Palette.text)
            bar(v / max(1, goal), c)
        }.frame(maxWidth: .infinity)
    }
}

struct WeightChart: View {
    @Environment(\.palette) var pal
    let entries: [WeightEntry]
    var body: some View {
        let pts = entries.sorted { $0.date < $1.date }.suffix(60).map(\.kg)
        return HRChart(values: Array(pts)).frame(height: pts.count > 1 ? 90 : 0).opacity(pts.count > 1 ? 1 : 0)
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
    // manuell
    @State private var mName = ""
    @State private var mKcal = ""
    @State private var mP = ""
    @State private var mC = ""
    @State private var mF = ""
    @State private var photo = false

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(meal.label).font(HUDFont.display(18, black: true)).foregroundColor(Palette.text)
                        Spacer()
                        Button("SCHLIESSEN") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                    }
                    if let p = picked { amount(p) } else { chooser }
                }
                .padding(16)
            }
        }
        .fullScreenCover(isPresented: $photo) { MealPhotoView(meal: meal, day: day) { dismiss() }.environment(\.palette, pal) }
        .sheet(isPresented: $scanning) {
            ZStack(alignment: .top) {
                BarcodeScanner { code in scanning = false; lookup(code) }.ignoresSafeArea()
                Text("BARCODE INS BILD HALTEN").font(HUDFont.mono(12)).padding(8).background(.black.opacity(0.6)).padding(.top, 20)
            }
        }
    }

    private var chooser: some View {
        VStack(alignment: .leading, spacing: 12) {
            if BarcodeScanner.isAvailable {
                Button("▦ BARCODE SCANNEN") { scanning = true }.buttonStyle(HUDButtonStyle(filled: true))
            }
            Button("📸 FOTO: KALORIEN SCHÄTZEN (KI)") { photo = true }.buttonStyle(HUDButtonStyle(filled: true))
            HStack {
                TextField("Lebensmittel suchen …", text: $query).textFieldStyle(.roundedBorder).onSubmit(search)
                Button("SUCHEN", action: search).buttonStyle(HUDButtonStyle()).frame(width: 110)
            }
            if busy { ProgressView().tint(pal.accent) }
            if !note.isEmpty { Text(note).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
            ForEach(Array(results.enumerated()), id: \.offset) { _, p in row(p) }
            if !n.recents.isEmpty {
                Label2(text: "ZULETZT")
                ForEach(n.recents) { f in
                    row(NutritionStore.Product(name: f.name, kcal: f.kcal100, protein: f.protein100, carbs: f.carbs100, fat: f.fat100, barcode: f.barcode), grams: f.grams)
                }
            }
            Label2(text: "GRUNDNAHRUNGSMITTEL")
            ForEach(Array(NutritionStore.basics.enumerated()), id: \.offset) { _, p in row(p) }
            DisclosureGroup {
                VStack(spacing: 6) {
                    TextField("Name", text: $mName).textFieldStyle(.roundedBorder)
                    HStack {
                        TextField("kcal/100 g", text: $mKcal); TextField("Eiweiß", text: $mP); TextField("Kohlenh.", text: $mC); TextField("Fett", text: $mF)
                    }.keyboardType(.decimalPad).textFieldStyle(.roundedBorder)
                    Button("WEITER") {
                        let d = { (s: String) in Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
                        picked = .init(name: mName.isEmpty ? "Eigenes Lebensmittel" : mName, kcal: d(mKcal), protein: d(mP), carbs: d(mC), fat: d(mF), barcode: nil)
                    }.buttonStyle(HUDButtonStyle())
                }
            } label: { Text("SELBST EINGEBEN").font(HUDFont.mono(11)).foregroundColor(Palette.dim) }
        }
    }

    private func row(_ p: NutritionStore.Product, grams g: Double? = nil) -> some View {
        Button {
            picked = p; if let g { grams = String(Int(g)) }
        } label: {
            HStack {
                Text(p.name).font(HUDFont.body(15)).foregroundColor(Palette.text).lineLimit(1)
                Spacer()
                Text("\(Int(p.kcal)) kcal/100 g").font(HUDFont.mono(10)).foregroundColor(Palette.dim)
            }.padding(.vertical, 6)
        }
    }

    private func amount(_ p: NutritionStore.Product) -> some View {
        let g = Double(grams.replacingOccurrences(of: ",", with: ".")) ?? 0
        return Panel {
            VStack(alignment: .leading, spacing: 10) {
                Text(p.name).font(HUDFont.body(18, bold: true)).foregroundColor(pal.accent)
                Text("Pro 100 g: \(Int(p.kcal)) kcal · E \(fmt(p.protein)) g · K \(fmt(p.carbs)) g · F \(fmt(p.fat)) g").font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                HStack {
                    TextField("Gramm", text: $grams).keyboardType(.decimalPad).textFieldStyle(.roundedBorder).frame(width: 100)
                    Text("g  →  \(Int(p.kcal * g / 100)) kcal").font(HUDFont.display(16)).foregroundColor(Palette.text)
                }
                HStack(spacing: 6) {
                    ForEach([50, 100, 150, 250], id: \.self) { v in Button("\(v) g") { grams = "\(v)" }.buttonStyle(HUDButtonStyle()) }
                }
                HStack(spacing: 10) {
                    Button("ZURÜCK") { picked = nil }.buttonStyle(HUDButtonStyle())
                    Button("HINZUFÜGEN") {
                        let date = Calendar.current.isDateInToday(day) ? Date() : Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: day)!
                        n.add(FoodEntry(date: date, meal: meal, name: p.name, grams: g, kcal100: p.kcal, protein100: p.protein, carbs100: p.carbs, fat100: p.fat, barcode: p.barcode))
                        dismiss()
                    }.buttonStyle(HUDButtonStyle(filled: true)).disabled(g <= 0)
                }
            }
        }
    }
    private func fmt(_ v: Double) -> String { String(format: "%.1f", v) }

    private func search() {
        guard query.count >= 2 else { return }
        busy = true; note = ""
        Task { @MainActor in
            results = await n.search(query)
            busy = false
            if results.isEmpty { note = "Nichts gefunden (oder keine Internetverbindung)." }
        }
    }
    private func lookup(_ code: String) {
        busy = true; note = ""
        Task { @MainActor in
            if let p = await n.lookup(barcode: code) { picked = p } else { note = "Barcode \(code) nicht in Open Food Facts. Bitte selbst eingeben." }
            busy = false
        }
    }
}

// MARK: - Ziele
struct GoalsView: View {
    @ObservedObject var n = NutritionStore.shared
    @Environment(\.dismiss) var dismiss
    @State private var target = ""
    var body: some View {
        ZStack {
            HUDBackground()
            VStack(alignment: .leading, spacing: 14) {
                HStack { Text("ZIELE").font(HUDFont.display(18, black: true)); Spacer(); Button("FERTIG") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100) }
                Stepper(value: $n.goals.kcal, in: 1200...4500, step: 50) { Text("Kalorien: \(Int(n.goals.kcal)) kcal").font(HUDFont.body(16)) }
                Stepper(value: $n.goals.proteinPerKg, in: 0.8...2.5, step: 0.1) { Text(String(format: "Eiweiß: %.1f g pro kg (%d g)", n.goals.proteinPerKg, Int(n.proteinGoal))).font(HUDFont.body(16)) }
                Stepper(value: $n.goals.waterMl, in: 1000...5000, step: 250) { Text("Wasser: \(Int(n.goals.waterMl)) ml").font(HUDFont.body(16)) }
                Stepper(value: $n.goals.steps, in: 2000...25000, step: 500) { Text("Schritte: \(Int(n.goals.steps))").font(HUDFont.body(16)) }
                HStack {
                    Text("Wunschgewicht").font(HUDFont.body(16))
                    TextField("kg", text: $target).keyboardType(.decimalPad).textFieldStyle(.roundedBorder).frame(width: 90)
                    Button("OK") { n.goals.targetKg = Double(target.replacingOccurrences(of: ",", with: ".")) }.buttonStyle(HUDButtonStyle()).frame(width: 60)
                }
                Text("Tipp: Zum Abnehmen etwa 300–500 kcal unter dem Bedarf bleiben, Eiweiß hoch halten (1,6–2 g/kg).").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                Spacer()
            }.padding(16)
        }
        .onAppear { target = n.goals.targetKg.map { String(format: "%.1f", $0) } ?? "" }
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
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack { Text("GERÄTE").font(HUDFont.display(18, black: true)); Spacer(); Button("FERTIG") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100) }
                    Text("Direkt verbindbar: Waagen und Pulsgurte/Uhren mit Bluetooth-Standard (z. B. viele Waagen, Polar, Wahoo, Garmin mit „Puls übertragen“). Alle anderen (Withings, Garmin, Oura, Whoop, Fitbit, Xiaomi …): in deren App Apple Health einschalten, dann liest DigiFit die Werte automatisch.")
                        .font(HUDFont.body(14)).foregroundColor(Palette.dim)
                    Button(s.scanning ? "SUCHE LÄUFT…" : "GERÄTE SUCHEN") { s.scan() }.buttonStyle(HUDButtonStyle(filled: true)).disabled(s.scanning)
                    if !s.info.isEmpty { Text(s.info).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                    ForEach(s.found) { d in
                        Button { s.connect(d) } label: {
                            HStack { Text(d.name); Spacer(); Text(d.kind).font(HUDFont.mono(10)) }.padding(.horizontal, 8)
                        }.buttonStyle(HUDButtonStyle(active: s.connected[d.id] != nil))
                    }
                    if !s.connected.isEmpty {
                        Label2(text: "VERBUNDEN")
                        ForEach(Array(s.connected.keys), id: \.self) { id in
                            HStack {
                                Text(s.connected[id] ?? "").font(HUDFont.body(16))
                                Spacer()
                                Button("ENTFERNEN") { s.forget(id) }.buttonStyle(HUDButtonStyle()).frame(width: 120)
                            }
                        }
                    }
                }.padding(16)
            }
        }
    }
}
