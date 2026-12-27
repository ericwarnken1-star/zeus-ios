import SwiftUI

/// Gramm ohne unnötige Nachkommastelle: 80 oder 82,5
func fmtGrams(_ g: Double) -> String {
    let s = String(format: "%.1f", locale: german, g)
    return s.hasSuffix(",0") ? String(s.dropLast(2)) : s
}
func parseGrams(_ s: String) -> Double { Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) ?? 0 }

/// „Zuletzt gegessen“ oben beim Hinzufügen: Plus trägt sofort mit der letzten Menge ein, ein Tipp auf den Namen öffnet die Mengen-Auswahl.
struct RecentFoods: View {
    let meal: FoodEntry.Meal
    let day: Date
    /// Was hier schon eingetragen wurde (Zeile → neuer Eintrag). Liegt außen, damit es beim Wechsel zur Mengen-Auswahl erhalten bleibt.
    @Binding var added: [UUID: FoodEntry]
    let list: [FoodEntry]
    let pick: (FoodEntry) -> Void
    @Environment(\.palette) var pal
    @State private var all = false

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 2) {
                Text("Zuletzt gegessen").font(.system(size: TextScale.f * 17, weight: .semibold)).foregroundColor(Palette.text)
                Text("Plus trägt die gleiche Menge noch einmal ein.").font(HUDFont.body(13)).foregroundColor(Palette.dim).padding(.bottom, 4)
                ForEach(all ? list : Array(list.prefix(5))) { row($0) }
                if list.count > 5 {
                    Button(all ? "Weniger anzeigen" : "Mehr anzeigen") { withAnimation { all.toggle() } }.buttonStyle(HUDButtonStyle()).padding(.top, 6)
                }
            }
        }
    }

    private func row(_ f: FoodEntry) -> some View {
        let e = added[f.id], n = NutritionStore.shared
        return HStack(spacing: 10) {
            Button { pick(f) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.name).font(HUDFont.body(16)).foregroundColor(Palette.text).lineLimit(1)
                    Text((e != nil ? "Eingetragen · " : "") + "\(fmtGrams(f.grams)) g · \(Int(f.kcal).formatted()) kcal").font(HUDFont.body(13)).foregroundColor(e != nil ? Palette.green : Palette.dim)
                }
                .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(SoftPress()).accessibilityHint("Menge wählen")
            Button {
                if let e { n.remove(e); added[f.id] = nil } else { added[f.id] = n.addAgain(f, meal: meal, day: day) }
            } label: {
                Image(systemName: e != nil ? "checkmark" : "plus").font(.system(size: 19, weight: .semibold)).foregroundColor(e != nil ? .white : pal.onAccent)
                    .frame(width: 44, height: 44).background(Circle().fill(e != nil ? Palette.green : pal.accent)).contentShape(Circle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(e != nil ? "\(f.name) ist eingetragen, wieder entfernen" : "\(f.name), \(fmtGrams(f.grams)) Gramm hinzufügen")
        }
    }
}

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
                    Text("Pro 100 g: \(Int(food.kcal100)) kcal").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    HStack {
                        TextField("Gramm", text: $text).keyboardType(.decimalPad).textFieldStyle(HUDFieldStyle()).frame(width: 110)
                        Text("g  =  \(Int(food.kcal100 * min(g, 9_999) / 100).formatted()) kcal").font(HUDFont.display(17)).foregroundColor(Palette.text)
                    }
                    HStack(spacing: 8) {
                        Button("−10 g") { set(g - 10) }.disabled(g <= 10)
                        Button("+10 g") { set(g + 10) }
                        Button("Hälfte") { set(g / 2) }.disabled(g <= 1)
                        Button("Doppelt") { set(g * 2) }.disabled(!ok)
                    }
                    .buttonStyle(HUDButtonStyle())
                    Button("Speichern") { NutritionStore.shared.setGrams(food, g); dismiss() }.buttonStyle(HUDButtonStyle(filled: true)).disabled(!ok).opacity(ok ? 1 : 0.4)
                }
                .padding(16)
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { if text.isEmpty { text = fmtGrams(food.grams) } }
    }
}
