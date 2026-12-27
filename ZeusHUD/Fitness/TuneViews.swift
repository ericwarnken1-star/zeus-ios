import SwiftUI

/// Hält fest, ob das Training heute leichter sein soll. Rechnet neu, sobald die Nacht von der Uhr oder Werte aus Apple Health da sind.
private struct TuneHinting: ViewModifier {
    @Binding var hint: Tune.Hint?
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var tune = TuneStore.shared
    func body(content: Content) -> some View {
        content
            .onAppear(perform: load)
            .onReceive(RecoveryHealth.shared.$loaded.dropFirst()) { _ in load() }
            .onChange(of: w.history.sleep.count) { _ in load() }
            .onChange(of: tune.trainingOn) { _ in load() }
    }
    private func load() { hint = tune.training(w) }
}
extension View { func tuneHint(_ hint: Binding<Tune.Hint?>) -> some View { modifier(TuneHinting(hint: hint)) } }

/// Hinweis über einer Einheit, warum sie heute leichter ist
struct TuneNote: View {
    let title: String
    let text: String
    var body: some View { Panel { TuneLine(title: title, text: text) } }
}

/// Derselbe Hinweis in einer Karte, die schon da ist
struct TuneLine: View {
    let title: String
    let text: String
    @Environment(\.palette) private var pal
    var body: some View {
        HStack(spacing: 12) {
            IconChip(symbol: "moon.zzz.fill", color: Hue.of(Hue.sleep, pal), size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text)
                MealNote(text: text, size: 15)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Im Training-Reiter: kurzer Weg zum Vorschlag
struct AfterTrainingLink: View {
    @ObservedObject private var tune = TuneStore.shared
    var body: some View {
        if let x = tune.food() {
            AskCard(symbol: "fork.knife", color: Hue.food, text: "Nach deinem Training: heute etwa \(x.kcal) kcal mehr, mit Vorschlag fürs Essen") { Router.shared.open(.ernaehrung) }
        }
    }
}

/// Bei Ernährung und im Essensplan, wenn heute hart trainiert wurde
struct AfterTrainingCard: View {
    @ObservedObject private var tune = TuneStore.shared
    @ObservedObject private var plans = MealPlans.shared
    @ObservedObject private var food = NutritionStore.shared
    @ObservedObject private var fast = Fasting.shared
    @Environment(\.palette) private var pal
    @State private var more = false

    var body: some View {
        if let x = tune.food() {
            Panel {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 12) {
                        IconChip(symbol: "fork.knife", color: Hue.of(Hue.food, pal), size: 38)
                        Text("Nach deinem Training").font(HUDFont.body(18, bold: true)).foregroundColor(Palette.text)
                        Spacer(minLength: 0)
                        Text("+\(x.kcal) kcal").font(HUDFont.mono(14)).foregroundColor(Hue.of(Palette.green, pal))
                    }
                    MealNote(text: Tune.foodText(x), color: Palette.text, size: 15)
                    if fast.start != nil { MealNote(text: "Du fastest gerade. Iss danach in Ruhe.", color: Palette.amber, size: 15) }
                    let n = tune.snack(x)
                    if let e = tune.eaten {
                        MealNote(text: "Gegessen: \(e.name), \(Int(e.kcal.rounded())) kcal", color: Palette.green, size: 15)
                        if let n { Button { Haptic.tap(); tune.toggleEaten(n) } label: { CheckLabel("Im Tagebuch", true) }.buttonStyle(HUDButtonStyle(active: true)) }
                    } else if let n { suggestion(n) } else {
                        MealNote(text: "Zu deinen Vorlieben passt keiner unserer Vorschläge. Iss einfach etwas mehr von dem, was du magst.", size: 15)
                    }
                    MealNote(text: "Richtwerte, auf dem iPhone berechnet. Bei Allergien bitte immer selbst auf die Packung schauen.", size: 13)
                }
            }
        }
    }

    @ViewBuilder private func suggestion(_ n: Tune.Snack) -> some View {
        Button { withAnimation(.easeOut(duration: 0.2)) { more.toggle() } } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    MealNote(text: "Vorschlag · \(n.kcal) kcal · \(n.protein) g Eiweiß")
                    Text(n.title).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim).rotationEffect(.degrees(more ? 90 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityHint(more ? "Rezept schließen" : "Rezept öffnen")
        if more {
            Label2(text: "Zutaten für \(persons(1))")
            IngredientList(list: n.items)
            Label2(text: "So geht’s")
            MealNote(text: n.steps, color: Palette.text, size: 16)
            Button("Auf die Einkaufsliste") {
                let before = plans.shop.own
                if tune.shop(n) > 0 { Router.shared.flash("Steht auf der Einkaufsliste") { plans.shop.own = before } } else { Router.shared.flash("Steht schon alles auf der Einkaufsliste") }
            }
            .buttonStyle(HUDButtonStyle())
        }
        HStack(spacing: 10) {
            Button("Gegessen") { tune.toggleEaten(n) }.buttonStyle(HUDButtonStyle(filled: true))
            Button("Anderer Vorschlag") { tune.next() }.buttonStyle(HUDButtonStyle())
        }
    }
}
