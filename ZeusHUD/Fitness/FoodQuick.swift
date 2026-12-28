import SwiftUI

/// Gramm ohne unnötige Nachkommastelle: 80 oder 82,5
func fmtGrams(_ g: Double) -> String {
    let s = String(format: "%.1f", locale: german, g)
    return s.hasSuffix(",0") ? String(s.dropLast(2)) : s
}
func parseGrams(_ s: String) -> Double { Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) ?? 0 }

/// Getippte Werte für Ballaststoffe, Zucker und Salz; leer heißt unbekannt
struct MoreInput {
    var fiber = "", sugar = "", salt = ""
    subscript(_ k: Nutrients.Key) -> String {
        get { k == .fiber ? fiber : k == .sugar ? sugar : salt }
        set { if k == .fiber { fiber = newValue } else if k == .sugar { sugar = newValue } else { salt = newValue } }
    }
    private var texts: [String] { [fiber, sugar, salt].map { $0.trimmingCharacters(in: .whitespaces) } }
    var empty: Bool { texts.allSatisfy(\.isEmpty) }
    var valid: Bool { texts.allSatisfy { $0.isEmpty || Nutrients.value($0) != nil } }
    var values: Nutrients { Nutrients(fiber: Nutrients.value(fiber), sugar: Nutrients.value(sugar), salt: Nutrients.value(salt)) }
}

/// Menge eines Eintrags nachträglich ändern
struct EditFoodView: View {
    let food: FoodEntry
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var text = ""
    @State private var filling = false
    @State private var more = MoreInput()

    private var g: Double { parseGrams(text) }
    private var ok: Bool { g > 0 && g < 10_000 }
    private func set(_ v: Double) { text = fmtGrams(min(9_999, max(1, v))) }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Menge ändern").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Abbrechen") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                    }
                    Text(food.name).font(HUDFont.body(18, bold: true)).foregroundColor(pal.accent)
                    Text("Pro 100 g: \(Int(food.kcal100.rounded())) kcal").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    MealNote(text: "In \(fmtGrams(min(g, 9_999))) g: \(food.more.text(min(g, 9_999) / 100))", size: 13)
                    if !food.more.all { missing }
                    HStack {
                        TextField("Gramm", text: $text).keyboardType(.decimalPad).textFieldStyle(HUDFieldStyle()).frame(width: 110)
                        Text("g  =  \(Int((food.kcal100 * min(g, 9_999) / 100).rounded()).formatted()) kcal").font(HUDFont.display(17)).foregroundColor(Palette.text)
                    }
                    HStack(spacing: 8) {
                        Button("−10 g") { set(g - 10) }.disabled(g <= 10)
                        Button("+10 g") { set(g + 10) }
                        Button("Hälfte") { set(g / 2) }.disabled(g <= 1)
                        Button("Doppelt") { set(g * 2) }.disabled(!ok)
                    }
                    .buttonStyle(HUDButtonStyle())
                    Button("Speichern") { NutritionStore.shared.setGrams(food, g); dismiss() }.buttonStyle(HUDButtonStyle(filled: true)).disabled(!ok)
                }
                .padding(16)
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { if text.isEmpty { text = fmtGrams(food.grams) } }
    }

    /// Ballaststoffe, Zucker und Salz von der Packung nachtragen
    @ViewBuilder private var missing: some View {
        if filling {
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    MealNote(text: "Die Werte je 100 g stehen in der Nährwert-Tabelle auf der Packung. Was du nicht weißt, bleibt leer.", color: Palette.text, size: 15)
                    ForEach(Nutrients.Key.allCases.filter { food.more[$0] == nil }, id: \.self) { k in
                        HStack {
                            Text(k.label).font(HUDFont.body(16)).foregroundColor(Palette.text)
                            Spacer()
                            TextField("Gramm", text: $more[k]).keyboardType(.decimalPad).textFieldStyle(HUDFieldStyle()).frame(width: 130).accessibilityLabel("\(k.label) in Gramm")
                        }
                    }
                    Button("Angaben speichern", action: fill).buttonStyle(HUDButtonStyle(filled: true)).disabled(more.empty)
                }
            }
        } else {
            Button("Fehlende Angaben nachtragen") { filling = true }.buttonStyle(HUDButtonStyle())
        }
    }

    private func fill() {
        guard more.valid else { Router.shared.flash("Bitte Werte zwischen 0 und 100 g eintragen"); return }
        let back = NutritionStore.shared.setMore(food, more.values)
        dismiss()
        Router.shared.flash("Angaben gespeichert", undo: back)
    }
}
