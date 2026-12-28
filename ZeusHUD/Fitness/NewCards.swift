import SwiftUI

// Drei Ergänzungen vom 27.12.: „Was tut mir gut?“, Allergie-Warnung beim Scannen und das Kalorienziel, das mitdenkt.
// Android: ui/NewCards.kt, Web: ui-neues.js

// MARK: Was tut mir gut?

/// Auf der Seite Stimmung: antippen, was am Tag war, darunter die Ergebnisse
struct GoodPanel: View {
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var good = GoodStore.shared
    @ObservedObject private var well = Wellness.shared
    @StateObject private var reader = HealthReader()
    @State private var back = 0
    @State private var found: [Good.Finding] = []

    /// Rechnet nur neu, wenn etwas dazukommt, nicht bei jedem Pulswert
    private struct Key: Equatable { let log: [Good.Evening], moods: [MoodEntry], sleep: Int, resting: Int, health: Bool, day: Int }

    var body: some View {
        let day = GoodStore.tonight() - back, tags = good.tags(day)
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Was tut mir gut?")
                Segmented(options: [(0, "Heute"), (1, "Gestern")], selection: $back)
                MealNote(text: back == 0 ? "Was war heute?" : "Was war gestern?", color: Palette.text, size: 16)
                WrapLayout {
                    ForEach(Good.tags) { t in Chip(text: t.name, on: tags?.contains(t.id) == true) { Haptic.tap(); good.toggle(day, t.id) } }
                    Chip(text: "Nichts davon", on: tags?.isEmpty == true) { Haptic.tap(); good.put(day, tags?.isEmpty == true ? nil : []) }
                }
                if found.isEmpty { MealNote(text: Good.status(good.log), size: 15) }
            }
        }
        // Apple Health nur, wenn die Frage schon beantwortet ist: Hier soll kein Fenster von Apple aufgehen
        .task { if !Screenshots.active, !reader.complete, await HealthExporter.shared.permissionSettled { await reader.load(days: 90) } }
        .task(id: Key(log: good.log, moods: well.moods, sleep: w.history.sleep.count, resting: w.live.restingHR.count, health: reader.complete && !reader.loading, day: GoodStore.number(Date()))) {
            #if targetEnvironment(simulator)
            if GoodStore.demo { found = GoodStore.demoFindings(); return }
            #endif
            found = Good.findings(good.log, GoodStore.next(history: w.history, live: w.live, health: reader.complete ? reader : nil, moods: well.moods))
        }
        if !found.isEmpty {
            Panel {
                VStack(alignment: .leading, spacing: 12) {
                    results("Das tut dir gut", good: true)
                    results("Das tut dir eher nicht gut", good: false)
                    MealNote(text: "Hinweise aus deinen Einträgen, kein Beweis und keine Diagnose. Alles bleibt auf deinem iPhone.", size: 13)
                }
            }
        }
    }

    @ViewBuilder private func results(_ title: String, good: Bool) -> some View {
        let list = found.filter { $0.good == good }
        if !list.isEmpty {
            Label2(text: title)
            ForEach(list) { f in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: good ? "hand.thumbsup.fill" : "hand.thumbsdown.fill").font(.system(size: 17)).foregroundColor(good ? Palette.green : Palette.amber).frame(width: 22).padding(.top, 2).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) { MealNote(text: f.text, color: Palette.text, size: 16); MealNote(text: f.days, size: 13) }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: Allergie-Warnung

/// Unter dem Namen eines gescannten oder gesuchten Produkts. `facts` nil: kein Produkt aus Open Food Facts, dann steht hier nichts.
struct AllergyNote: View {
    let facts: Allergy.Facts?
    @ObservedObject private var plans = MealPlans.shared
    @State private var prefs = false
    @Environment(\.palette) private var pal

    var body: some View {
        if let facts {
            if let x = Allergy.check(facts, mine: plans.prefs.allergies) { hint(x) } else {
                Button { prefs = true } label: { Text("Allergien eintragen und gewarnt werden").font(HUDFont.body(16)).foregroundColor(pal.accent).multilineTextAlignment(.leading).frame(minHeight: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .sheet(isPresented: $prefs) {
                        NavigationStack { MealPrefsView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { prefs = false } } } }.environment(\.palette, pal)
                    }
            }
        }
    }

    private func hint(_ x: Allergy.Hint) -> some View {
        let color = x.level == .has ? Palette.red : x.level == .none ? Palette.dim : Palette.amber
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: x.level == .has ? "exclamationmark.octagon.fill" : x.level == .none ? "checkmark" : "questionmark.circle.fill").font(.system(size: 18, weight: .semibold)).foregroundColor(color).frame(width: 24).padding(.top, 2).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(x.title).font(HUDFont.body(17, bold: true)).foregroundColor(x.level == .none ? Palette.text : color).fixedSize(horizontal: false, vertical: true)
                MealNote(text: x.text, size: 15)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Kalorienziel, das mitdenkt

/// Bei Ernährung: höchstens einmal in der Woche und nur, wenn sich das Ziel ändern sollte
struct KcalCard: View {
    @ObservedObject private var store = KcalStore.shared
    @ObservedObject private var n = NutritionStore.shared
    @ObservedObject private var info = BodyStore.shared
    @ObservedObject private var tune = TuneStore.shared
    var body: some View {
        if store.on, store.pause == nil {
            let r = store.result()
            if r.kind == .new { Panel { KcalOffer(r: r) } }
        }
    }
}

private struct KcalOffer: View {
    let r: KcalCheck.Result
    @ObservedObject private var n = NutritionStore.shared
    @Environment(\.palette) private var pal

    private func whole(_ v: Double) -> String { Int(v.rounded()).formatted(.number.locale(german)) }

    var body: some View {
        if let kcal = r.kcal {
            let old = n.goals.kcal
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    IconChip(symbol: "target", color: Hue.of(Hue.food, pal), size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.title ?? "").font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
                        MealNote(text: "Bisher \(whole(old)) kcal am Tag", size: 15)
                    }
                }
                MealNote(text: r.text, color: Palette.text, size: 15)
                HStack(spacing: 10) {
                    Button("Übernehmen") {
                        let s = KcalStore.shared, before = s.state
                        s.accept(kcal); Router.shared.flash("Neues Ziel: \(whole(Double(kcal))) kcal") { s.undo(old, before) }
                    }.buttonStyle(HUDButtonStyle(filled: true))
                    Button("So lassen") {
                        let s = KcalStore.shared, before = s.state
                        s.answered(); Router.shared.flash("Dein Ziel bleibt bei \(whole(old)) kcal") { s.undo(old, before) }
                    }.buttonStyle(HUDButtonStyle())
                }
                MealNote(text: "Schätzung aus deinen Einträgen, kein ärztlicher Rat.", size: 13)
            }
        }
    }
}

/// Bei den Zielen: Schalter und wie es gerade steht
struct KcalStatus: View {
    @ObservedObject private var store = KcalStore.shared
    @ObservedObject private var n = NutritionStore.shared
    @ObservedObject private var info = BodyStore.shared
    @Environment(\.palette) private var pal

    var body: some View {
        let r = store.result()
        if r.kind != .young {
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(isOn: Binding(get: { store.on }, set: { store.on = $0 })) { Text("Kalorienziel jede Woche prüfen").font(HUDFont.body(17)).foregroundColor(Palette.text) }.tint(pal.accent)
                    if !store.on { MealNote(text: "DigiFit schlägt dann kein neues Ziel vor.", size: 15) }
                    else if r.kind == .new, store.pause == nil { KcalOffer(r: r) }
                    else if r.kind == .new { MealNote(text: store.pause ?? "", size: 15) }
                    else if r.kind == .wait { MealNote(text: "DigiFit rechnet aus Essen und Gewicht nach, ob dein Ziel noch passt. \(r.text)", size: 15) }
                    else { MealNote(text: r.text, size: 15) }
                }
            }
        }
    }
}
