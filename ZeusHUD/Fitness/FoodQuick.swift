import SwiftUI

/// Gramm ohne unnötige Nachkommastelle: 80 oder 82,5
func fmtGrams(_ g: Double) -> String {
    let s = String(format: "%.1f", locale: german, g)
    return s.hasSuffix(",0") ? String(s.dropLast(2)) : s
}
func parseGrams(_ s: String) -> Double { Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) ?? 0 }

/// Menge eines Eintrags nachträglich ändern
struct EditFoodView: View {
    let food: FoodEntry
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var text = ""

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
}
