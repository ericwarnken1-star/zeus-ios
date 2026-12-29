import SwiftUI
import UniformTypeIdentifiers

// Rezepte: von der KI oder selbst eingetragen, die Zutaten stehen gleich auf der Einkaufsliste (Android: ui/RecipeScreens.kt)

struct RecipesView: View {
    @ObservedObject private var plans = MealPlans.shared
    @ObservedObject private var family = FamilyList.shared
    private enum Way { case ask, link, own }
    @State private var way = Way.ask
    @State private var fresh: UUID?

    /// `link`: gleich mit „Per Link“ öffnen
    init(link: Bool = false) { _way = State(initialValue: link ? .link : .ask) }

    var body: some View {
        MealPage(title: "Rezepte", photo: .essen) {
            Segmented(options: [(Way.ask, "Von der KI"), (.link, "Per Link"), (.own, "Selbst")], selection: $way)
            switch way {
            case .ask: AskRecipe(done: added)
            case .link: LinkRecipe(done: added)
            case .own: OwnRecipe(done: added)
            }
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
        Router.shared.flash(r.onList ? "Zutaten stehen auf der Einkaufsliste" : "Rezept gespeichert")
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

/// Rezept von einer Internetseite: Link einfügen, prüfen, speichern
private struct LinkRecipe: View {
    let done: (Recipe) -> Void
    private struct Found: Identifiable { let id = UUID(); let recipe: LinkedRecipe; let source: String }
    @State private var text = ""
    @State private var busy = false
    @State private var note = ""
    @State private var found: Found?

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 13) {
                TextField("Link zum Rezept", text: $text).keyboardType(.URL).textContentType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.go).onSubmit(load).textFieldStyle(HUDFieldStyle())
                HStack(spacing: 10) {
                    PasteButton(supportedContentTypes: [.url, .plainText], payloadAction: paste).labelStyle(.titleAndIcon).tint(Hue.food)
                    Button(busy ? "Wird gelesen …" : "Rezept holen", action: load).buttonStyle(HUDButtonStyle(filled: found == nil)).disabled(busy || RecipeLink.url(text).isEmpty)
                }
                if !note.isEmpty { MealNote(text: note, color: Palette.amber, size: 15) }
                MealNote(text: "Dein iPhone ruft die Seite direkt auf, wie ein Browser. Das Rezept liegt danach nur auf diesem iPhone.", size: 13)
            }
        }
        #if targetEnvironment(simulator)
        Color.clear.frame(height: 0).onAppear {
            guard Screenshots.active, found == nil else { return }
            text = "https://www.beispiel-kueche.de/apfelkuchen"
            let r = LinkedRecipe(title: "Omas Apfelkuchen", people: 12, minutes: 75, ingredients: ["200 g Mehl", "3 Äpfel", "2 Eier", "1 Prise Salz"], steps: "Teig kneten.\nÄpfel darauf verteilen.\n45 Minuten backen.", kcal: 285)
            found = Found(recipe: r, source: text)
        }
        #endif
        if let f = found {
            OwnRecipe(done: { text = ""; note = ""; found = nil; done($0) }, from: f.recipe, source: f.source).id(f.id)
        }
    }

    /// Safari legt beim Kopieren eine Adresse ab, andere Apps einen Text mit Link
    private func paste(_ items: [NSItemProvider]) {
        guard let p = items.first else { return }
        if p.canLoadObject(ofClass: URL.self) {
            _ = p.loadObject(ofClass: URL.self) { u, _ in Task { @MainActor in use(u?.absoluteString ?? "") } }
        } else {
            _ = p.loadObject(ofClass: String.self) { s, _ in Task { @MainActor in use(s ?? "") } }
        }
    }

    @MainActor private func use(_ s: String) {
        let u = RecipeLink.url(s)
        guard !u.isEmpty else { Router.shared.flash("In der Zwischenablage ist kein Link"); return }
        text = u
        load()
    }

    private func load() {
        let link = RecipeLink.url(text)
        guard !link.isEmpty, !busy else { return }
        hideKeyboard(); busy = true; note = ""; found = nil
        Task { @MainActor in
            var r: LinkedRecipe?
            do {
                r = try await RecipeLink.load(link)
                if r == nil { note = "Auf dieser Seite habe ich kein lesbares Rezept gefunden. Kopiere die Zutaten und füge sie unten ein." }
            } catch { note = (error as? RecipeLink.Problem)?.text ?? "Die Seite ist gerade nicht erreichbar." }
            busy = false
            found = Found(recipe: r ?? LinkedRecipe(), source: link)
        }
    }
}

/// Eigenes Rezept. `from`: von einer Internetseite übernommen, zum Prüfen schon ausgefüllt
private struct OwnRecipe: View {
    let done: (Recipe) -> Void
    var from: LinkedRecipe?
    var source: String?
    @State private var title = ""
    @State private var text = ""
    @State private var steps = ""
    @State private var kcal = ""
    @State private var people = MealPlans.shared.prefs.people

    init(done: @escaping (Recipe) -> Void, from: LinkedRecipe? = nil, source: String? = nil) {
        self.done = done; self.from = from; self.source = source
        guard let r = from else { return }
        _title = State(initialValue: r.title); _text = State(initialValue: r.ingredients.joined(separator: "\n")); _steps = State(initialValue: r.steps)
        _kcal = State(initialValue: r.kcal > 0 ? String(Int(r.kcal)) : "")
        if r.people > 0 { _people = State(initialValue: r.people) }
    }

    var body: some View {
        let list = RecipeText.ingredients(text), name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let ready = !name.isEmpty && !list.isEmpty
        Panel {
            VStack(alignment: .leading, spacing: 13) {
                if let s = source, !(from?.title ?? "").isEmpty { Text("Von \(RecipeLink.site(s)) übernommen, bitte kurz prüfen").font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text) }
                TextField("Name, z. B. Omas Lasagne", text: $title).textFieldStyle(HUDFieldStyle())
                Label2(text: "Zutaten, eine je Zeile")
                TextField("500 g Hackfleisch\n2 Zwiebeln\n1 EL Öl", text: $text, axis: .vertical).lineLimit(5...14).textFieldStyle(HUDFieldStyle())
                    .accessibilityLabel("Zutaten, eine je Zeile")
                PeopleStepper(label: "Personen", value: $people, most: max(12, from?.people ?? 0))
                if let r = from, !r.title.isEmpty, r.people == 0 { MealNote(text: "Die Personenzahl steht nicht auf der Seite.", color: Palette.amber) }
                TextField("Zubereitung (freiwillig)", text: $steps, axis: .vertical).lineLimit(2...10).textFieldStyle(HUDFieldStyle())
                HStack {
                    if from != nil { Text("kcal je Person").font(HUDFont.body(16)).foregroundColor(Palette.text) }
                    TextField(from == nil ? "kcal je Person (freiwillig)" : "freiwillig", text: $kcal).keyboardType(.numberPad).textFieldStyle(HUDFieldStyle())
                }
                Button("Speichern und auf die Einkaufsliste") { save(name, list, onList: true) }.buttonStyle(HUDButtonStyle(filled: true)).disabled(!ready)
                if from != nil { Button("Nur speichern") { save(name, list, onList: false) }.buttonStyle(HUDButtonStyle()).disabled(!ready) }
            }
        }
    }

    private func save(_ name: String, _ list: [Ingredient], onList: Bool) {
        let k = min(5000, max(0, parseGrams(kcal).rounded())), what = String(steps.trimmingCharacters(in: .whitespacesAndNewlines).prefix(6000))
        var r = Recipe(title: String(name.prefix(80)), people: people, ingredients: list, steps: what, minutes: from?.minutes ?? 0, kcal: k, onList: onList)
        r.source = source
        // Andere Kalorien heißen: Die übrigen Nährwerte der Seite stimmen auch nicht
        if let f = from, k > 0, k == f.kcal { r.protein = f.protein; r.carbs = f.carbs; r.fat = f.fat; r.more = f.more }
        MealPlans.shared.addRecipe(r)
        title = ""; text = ""; steps = ""; kcal = ""
        done(r)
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
        PeopleStepper(label: "Personen", value: Binding(get: { recipe.serves }, set: { n in change { $0.serves = n } }), most: max(12, recipe.people))
        if recipe.kcal > 0 { MealNote(text: "Eine Portion: \(Int(recipe.kcal.rounded()).formatted()) kcal · \(recipe.more.text())", size: 13) }
        Label2(text: "Zutaten")
        IngredientList(list: recipe.scaled).cookingLight()
        if !recipe.steps.isEmpty {
            Label2(text: "So geht’s")
            MealNote(text: recipe.steps, color: Palette.text, size: 16)
        }
        if let s = recipe.source, let u = URL(string: RecipeLink.url(s)) {
            Link("Auf \(RecipeLink.site(s)) ansehen", destination: u).buttonStyle(HUDButtonStyle())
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
