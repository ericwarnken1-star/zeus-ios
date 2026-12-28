import SwiftUI

// Rezepte: von der KI oder selbst eingetragen, die Zutaten stehen gleich auf der Einkaufsliste (Android: ui/RecipeScreens.kt)

struct RecipesView: View {
    @ObservedObject private var plans = MealPlans.shared
    @ObservedObject private var family = FamilyList.shared
    @State private var own = false
    @State private var fresh: UUID?

    var body: some View {
        MealPage(title: "Rezepte") {
            Segmented(options: [(false, "Von der KI"), (true, "Selbst eintragen")], selection: $own)
            if own { OwnRecipe(done: added) } else { AskRecipe(done: added) }
            if family.open > 0 { Button("Einkaufsliste (\(family.open) offen)") { Router.shared.open(.einkauf) }.buttonStyle(HUDButtonStyle()) }
            SectionTitle(text: "Deine Rezepte")
            if plans.recipes.isEmpty {
                MealNote(text: "Noch keine Rezepte. Gerichte aus dem Essensplan kannst du dort mit „Rezept merken“ behalten.", size: 15)
            } else {
                ForEach(plans.recipes) { RecipeCard(recipe: $0, more: $0.id == fresh || Screenshots.active && $0.id == plans.recipes.first?.id) }
                MealNote(text: "Rezepte liegen nur auf diesem iPhone. Nährwerte und Vorschläge der KI sind geschätzt, bei Allergien bitte immer selbst auf die Packung schauen.", size: 13)
            }
        }
    }

    private func added(_ r: Recipe) {
        fresh = r.id
        hideKeyboard()
        Router.shared.flash("Zutaten stehen auf der Einkaufsliste")
    }
}

private struct PeopleStepper: View {
    let label: String
    @Binding var value: Int
    let most: Int
    var body: some View {
        Stepper(value: $value, in: 1...most) { Text("\(label): \(value)").font(HUDFont.body(16)).foregroundColor(Palette.text) }
    }
}

private struct AskRecipe: View {
    let done: (Recipe) -> Void
    @ObservedObject private var plans = MealPlans.shared
    @ObservedObject private var cloud = Cloud.shared
    @State private var wish = ""
    @State private var kind = FoodEntry.Meal.dinner
    @State private var people = MealPlans.shared.prefs.people

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 13) {
                TextField("Worauf hast du Lust? Z. B. Lasagne", text: $wish).textFieldStyle(HUDFieldStyle()).submitLabel(.done)
                Segmented(options: FoodEntry.Meal.allCases.map { ($0, $0.label) }, selection: $kind)
                PeopleStepper(label: "Personen", value: $people, most: 8)
                if !plans.error.isEmpty { MealNote(text: plans.error, color: Palette.amber, size: 15) }
                Button(!cloud.loggedIn ? "Anmelden und Rezept holen" : plans.busy == "recipe" ? "Die KI sucht ein Rezept …" : "Rezept vorschlagen") {
                    needLogin { plans.askRecipe(wish, kind, people: people) { wish = ""; done($0) } }
                }
                .buttonStyle(HUDButtonStyle(filled: true)).disabled(!plans.busy.isEmpty)
                MealNote(text: "Die KI beachtet deine Vorlieben und Unverträglichkeiten aus dem Essensplan.", size: 13)
            }
        }
    }
}

private struct OwnRecipe: View {
    let done: (Recipe) -> Void
    @State private var title = ""
    @State private var text = ""
    @State private var steps = ""
    @State private var kcal = ""
    @State private var people = MealPlans.shared.prefs.people

    var body: some View {
        let list = RecipeText.ingredients(text), name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let ready = !name.isEmpty && !list.isEmpty
        Panel {
            VStack(alignment: .leading, spacing: 13) {
                TextField("Name, z. B. Omas Lasagne", text: $title).textFieldStyle(HUDFieldStyle())
                Label2(text: "Zutaten, eine je Zeile")
                TextField("500 g Hackfleisch\n2 Zwiebeln\n1 EL Öl", text: $text, axis: .vertical).lineLimit(5...14).textFieldStyle(HUDFieldStyle())
                    .accessibilityLabel("Zutaten, eine je Zeile")
                PeopleStepper(label: "Personen", value: $people, most: 12)
                TextField("Zubereitung (freiwillig)", text: $steps, axis: .vertical).lineLimit(2...10).textFieldStyle(HUDFieldStyle())
                TextField("kcal je Person (freiwillig)", text: $kcal).keyboardType(.numberPad).textFieldStyle(HUDFieldStyle())
                Button("Speichern und auf die Einkaufsliste") {
                    let r = Recipe(title: String(name.prefix(80)), people: people, ingredients: list, steps: String(steps.trimmingCharacters(in: .whitespacesAndNewlines).prefix(3000)), kcal: min(5000, max(0, parseGrams(kcal).rounded())))
                    MealPlans.shared.addRecipe(r)
                    title = ""; text = ""; steps = ""; kcal = ""
                    done(r)
                }
                .buttonStyle(HUDButtonStyle(filled: true)).disabled(!ready)
            }
        }
    }
}

private struct RecipeCard: View {
    let recipe: Recipe
    @State var more: Bool
    @State private var asking = false
    @State private var kcal = ""
    @ObservedObject private var plans = MealPlans.shared
    @Environment(\.palette) private var pal

    private var info: String {
        [persons(recipe.serves), recipe.minutes > 0 ? "\(recipe.minutes) min" : nil, recipe.kcal > 0 ? "\(Int(recipe.kcal.rounded()).formatted()) kcal je Person" : nil].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 11) {
                Button { withAnimation(.easeOut(duration: 0.2)) { more.toggle() } } label: {
                    HStack(spacing: 12) {
                        IconChip(symbol: "book.fill", color: Hue.of(Hue.food, pal), size: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(recipe.title).font(HUDFont.body(18, bold: true)).foregroundColor(Palette.text).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            Text(info).font(HUDFont.body(14)).foregroundColor(Palette.dim).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim).rotationEffect(.degrees(more ? 90 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint(more ? "Rezept schließen" : "Rezept öffnen")
                if more { details }
                HStack(spacing: 10) {
                    Button("Gegessen") { if recipe.kcal > 0 { eat(recipe) } else { kcal = ""; asking = true } }.buttonStyle(HUDButtonStyle())
                    Button { Haptic.tap(); change { $0.onList.toggle() } } label: { CheckLabel(recipe.onList ? "Auf der Liste" : "Auf die Einkaufsliste", recipe.onList) }.buttonStyle(HUDButtonStyle(active: recipe.onList))
                }
            }
        }
        .alert(recipe.title, isPresented: $asking) {
            TextField("z. B. 600", text: $kcal).keyboardType(.numberPad)
            Button("Abbrechen", role: .cancel) {}
            Button("Eintragen") {
                let v = parseGrams(kcal).rounded()
                guard (10...5000).contains(v) else { Router.shared.flash("Bitte eine Zahl zwischen 10 und 5.000 kcal eintragen"); return }
                var r = recipe; r.kcal = v
                plans.setRecipe(r); eat(r)
            }
        } message: { Text("Wie viele Kalorien hat eine Portion ungefähr? DigiFit merkt sich die Zahl für dieses Rezept.") }
    }

    /// Eine Portion ins Tagebuch
    private func eat(_ r: Recipe) {
        let n = NutritionStore.shared, meal = FoodEntry.Meal.now(), e = n.enter(Everyday.portion(r), meal: meal, day: Date())
        Router.shared.flash("\(r.title) eingetragen: \(meal.label), \(Int(r.kcal.rounded()).formatted()) kcal") { n.remove(e) }
    }

    @ViewBuilder private var details: some View {
        PeopleStepper(label: "Personen", value: Binding(get: { recipe.serves }, set: { n in change { $0.serves = n } }), most: 12)
        Label2(text: "Zutaten")
        IngredientList(list: recipe.scaled).cookingLight()
        if !recipe.steps.isEmpty {
            Label2(text: "So geht’s")
            MealNote(text: recipe.steps, color: Palette.text, size: 16)
        }
        Button("Rezept löschen") {
            let before = plans.recipes
            plans.recipes.removeAll { $0.id == recipe.id }
            Router.shared.flash("Rezept gelöscht") { MealPlans.shared.recipes = before }
        }
        .buttonStyle(HUDButtonStyle())
    }

    private func change(_ f: (inout Recipe) -> Void) { var r = recipe; f(&r); plans.setRecipe(r) }
}
