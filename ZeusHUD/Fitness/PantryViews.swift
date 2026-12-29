import SwiftUI

// Vorrat mit Mindesthaltbarkeit (Android: ui/PantryScreens.kt)

struct PantryView: View {
    @ObservedObject private var pantry = Pantry.shared
    @ObservedObject private var plans = MealPlans.shared
    @Environment(\.palette) private var pal
    @State private var text = ""
    @State private var edit: PantryItem?
    @State private var scanning = false
    @State private var code: String?
    /// Was gerade weg ist, bleibt bis zum Verlassen der Seite stehen: zum Nachkaufen oder Zurückholen
    @State private var gone: [PantryItem] = []

    private var lost: [PantryItem] { gone.filter { g in !pantry.state.items.contains { $0.id == g.id } } }

    var body: some View {
        let items = pantry.state.items + lost, soon = Pantry.soon(items)
        MealPage(title: "Vorrat", photo: .essen) {
            BoughtPanel()
            input
            if items.isEmpty {
                MealNote(text: "Noch nichts im Vorrat. Hake auf der Einkaufsliste ab, was du gekauft hast, dann steht es hier mit geschätzter Haltbarkeit.", size: 15)
            }
            if !soon.isEmpty {
                SectionTitle(text: "Zuerst essen")
                rows(soon)
                cook
            }
            ForEach(Pantry.places, id: \.0) { p in
                let l = items.filter { i in i.place == p.0 && !soon.contains { $0.id == i.id } }.sorted { $0.until < $1.until }
                if !l.isEmpty { SectionTitle(text: p.1); rows(l) }
            }
            AutoStockPanel()
            PantryReminder()
            MealNote(text: "Geschätzte Daten sind nur ein grober Richtwert. Es zählt, was auf der Packung steht. Nach dem Mindesthaltbarkeitsdatum ist vieles noch gut, nach dem Verbrauchsdatum bitte nicht mehr essen. Dein Vorrat bleibt auf diesem iPhone.", size: 13)
        }
        .sheet(item: $edit) { PantryItemView(item: $0).environment(\.palette, pal).environment(\.pageTab, nil) }
        // Erst wenn der Scanner ganz zu ist, das nächste Fenster öffnen
        .sheet(isPresented: $scanning, onDismiss: lookup) {
            ZStack(alignment: .top) {
                BarcodeScanner { code = $0; scanning = false }.ignoresSafeArea()
                Text("Barcode ins Bild halten").font(HUDFont.body(14)).foregroundColor(.white).padding(8).background(.black.opacity(0.6)).padding(.top, 20)
            }
        }
    }

    private var input: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    TextField("Z. B. 1 l Milch", text: $text).textFieldStyle(HUDFieldStyle()).submitLabel(.done).onSubmit { add(text) }
                    Button { add(text) } label: {
                        Image(systemName: "plus").font(.system(size: 19, weight: .semibold)).foregroundColor(pal.onAccent).frame(width: 46, height: 46).background(Circle().fill(pal.accent))
                    }
                    .buttonStyle(SoftPress()).accessibilityLabel("Lebensmittel hinzufügen")
                }
                if BarcodeScanner.isAvailable { Button("Barcode scannen") { scanning = true }.buttonStyle(HUDButtonStyle()) }
            }
        }
    }

    @ViewBuilder private var cook: some View {
        let use = Pantry.useUp(pantry.state.items).map(\.name).once().prefix(6)
        if !use.isEmpty {
            if !plans.error.isEmpty { MealNote(text: plans.error, color: Palette.amber, size: 15) }
            Button(plans.busy == "recipe" ? "Die KI sucht ein Rezept …" : "Rezept damit vorschlagen") {
                needAI {
                    plans.askRecipe("Bitte aufbrauchen: \(use.joined(separator: ", "))", .dinner, people: plans.prefs.people) { _ in
                        Router.shared.open(.rezepte)
                        Router.shared.flash("Rezept ist da, was fehlt, steht auf der Einkaufsliste")
                    }
                }
            }
            .buttonStyle(HUDButtonStyle(filled: true)).disabled(!plans.busy.isEmpty)
        }
    }

    private func rows(_ l: [PantryItem]) -> some View {
        let away = Set(lost.map(\.id))
        return Panel {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(l) { i in
                    if away.contains(i.id) { goneRow(i) } else { ItemRow(i: i, open: { edit = i }) { gone.append(i); pantry.remove(i) } }
                }
            }
        }
    }

    private func goneRow(_ i: PantryItem) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(i.name).strikethrough().font(HUDFont.body(16)).foregroundColor(Palette.dim)
                MealNote(text: "Ist weg")
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            Button("Zurück") { pantry.put(i); gone.removeAll { $0.id == i.id } }.buttonStyle(HUDButtonStyle()).frame(width: 84 * TextScale.f).accessibilityLabel("\(i.name) zurück in den Vorrat")
            Button("Nachkaufen") { gone.removeAll { $0.id == i.id }; shopFor(i.name) }.buttonStyle(HUDButtonStyle(active: true)).frame(width: 116 * TextScale.f).accessibilityLabel("\(i.name) nachkaufen")
        }
    }

    private func add(_ name: String) {
        let s = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return }
        let i = RecipeText.ingredient(s)
        text = ""
        hideKeyboard()
        edit = Pantry.suggest(String((i?.name ?? s).prefix(60)), i.map { MealPlans.amount($0.amount, $0.unit) } ?? "", RecipeText.shelf(s))
    }

    private func lookup() {
        guard let c = code else { return }
        code = nil
        Task {
            if let p = await NutritionStore.shared.lookup(barcode: c) {
                add(p.name)
                if let x = Allergy.check(p.allergy, mine: MealPlans.shared.prefs.allergies), x.level == .has || x.level == .traces {
                    Router.shared.flash("\(p.name.components(separatedBy: " · ").first ?? p.name): \(x.title)")
                }
            } else { Router.shared.flash("Barcode nicht gefunden. Bitte den Namen eintippen.") }
        }
    }
}

private struct ItemRow: View {
    let i: PantryItem
    let open: () -> Void
    let gone: () -> Void
    var body: some View {
        let n = Pantry.left(i)
        HStack(spacing: 10) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    MealNote(text: i.amount.isEmpty ? i.name : "\(i.name), \(i.amount)", color: Palette.text, size: 16)
                    MealNote(text: Pantry.dueText(i), color: n < 0 ? Palette.red : n <= 1 ? Palette.amber : Palette.dim)
                }
                .multilineTextAlignment(.leading).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityHint("Ändern")
            Button("Ist weg") { Haptic.tap(); gone() }.buttonStyle(HUDButtonStyle()).frame(width: 92 * TextScale.f).accessibilityLabel("\(i.name) ist weg")
        }
    }
}

/// Abgehakt auf der Einkaufsliste: mit geschätzter Haltbarkeit übernehmen
private struct BoughtPanel: View {
    @ObservedObject private var pantry = Pantry.shared
    @ObservedObject private var plans = MealPlans.shared
    /// Was man selbst an- oder abgewählt hat. Gewürze und Öl stehen meist schon da und sind erst einmal aus.
    @State private var turned: Set<String> = []

    private func on(_ b: Pantry.Bought) -> Bool { (b.item.cat != "gewuerz") != turned.contains(b.id) }

    var body: some View {
        let fresh = Pantry.fresh(plans.items, plans.shop, pantry.state), take = fresh.filter(on).map(\.item)
        if !fresh.isEmpty {
            Panel {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Frisch eingekauft").font(HUDFont.display(20)).foregroundColor(Palette.text)
                    MealNote(text: "Das hast du auf der Einkaufsliste abgehakt. Was davon soll in den Vorrat? Das Datum von der Packung kannst du danach eintragen.")
                    ForEach(fresh) { b in
                        CheckRow(name: b.item.name, amount: b.item.amount, done: on(b), note: Pantry.dueText(b.item), strike: false) {
                            if turned.contains(b.id) { turned.remove(b.id) } else { turned.insert(b.id) }
                        }
                    }
                    Button(take.isEmpty ? "Nichts davon übernehmen" : "\(take.count) in den Vorrat") {
                        let before = pantry.state
                        pantry.stock(take, all: fresh.map(\.id))
                        turned = []
                        Router.shared.flash(take.isEmpty ? "Erledigt" : "In den Vorrat gelegt") { Pantry.shared.restore(before) }
                    }
                    .buttonStyle(HUDButtonStyle(filled: true)).padding(.top, 6)
                }
            }
        }
    }
}

private struct PantryReminder: View {
    @ObservedObject private var pantry = Pantry.shared
    @Environment(\.palette) private var pal

    private var time: Binding<Date> {
        Binding(get: { Calendar.current.date(bySettingHour: pantry.remindMinute / 60, minute: pantry.remindMinute % 60, second: 0, of: Date()) ?? Date() },
                set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); pantry.setRemind(true, minute: (c.hour ?? 17) * 60 + (c.minute ?? 0)) })
    }

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Erinnern, bevor etwas abläuft", isOn: Binding(get: { pantry.remindOn }, set: { pantry.setRemind($0) })).tint(pal.accent)
                MealNote(text: "Du bekommst nur eine Mitteilung, wenn heute oder morgen etwas weg muss.", size: 13)
                if pantry.remindOn {
                    DatePicker("Uhrzeit", selection: time, displayedComponents: .hourAndMinute).environment(\.locale, german)
                    if pantry.denied {
                        MealNote(text: "Mitteilungen sind für DigiFit ausgeschaltet, deshalb kommt keine Erinnerung an.", color: Palette.amber)
                        Button("Mitteilungen erlauben") { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) } }.buttonStyle(HUDButtonStyle())
                    }
                }
            }
            .font(HUDFont.body(16)).foregroundColor(Palette.text)
        }
        .task { await pantry.check() }
    }
}

/// Ein Lebensmittel eintragen oder ändern: Datum fotografieren oder wählen, Ort, einfrieren
struct PantryItemView: View {
    private let old: PantryItem
    @State private var i: PantryItem
    @State private var note = ""
    @State private var camera = false
    @State private var pending: UIImage?
    @Environment(\.palette) private var pal
    @Environment(\.dismiss) private var dismiss

    init(item: PantryItem) { old = item; _i = State(initialValue: item) }

    private var until: Binding<String> { Binding(get: { i.until }, set: { i.until = $0; i.guessed = false; note = "" }) }

    var body: some View {
        let known = Pantry.shared.state.items.contains { $0.id == old.id }, name = i.name.trimmingCharacters(in: .whitespacesAndNewlines)
        MealPage(title: known ? old.name : "In den Vorrat") {
            Panel {
                VStack(alignment: .leading, spacing: 12) {
                    TextField("Name", text: Binding(get: { i.name }, set: { i.name = String($0.prefix(60)) })).textFieldStyle(HUDFieldStyle()).submitLabel(.done)
                    MealNote(text: Pantry.dueText(i), color: Palette.text, size: 16)
                    Button { camera = true } label: { Label("Datum fotografieren", systemImage: "camera.fill") }.buttonStyle(HUDButtonStyle(filled: true))
                    DatePicker("Datum wählen", selection: until.asDate, displayedComponents: .date).environment(\.locale, german)
                    if !note.isEmpty { MealNote(text: note, color: pal.accent, size: 15) }
                    Label2(text: "Auf der Packung steht")
                    Segmented(options: [(false, "Mindestens haltbar"), (true, "Zu verbrauchen")], selection: $i.useBy)
                    Label2(text: "Wo liegt es?")
                    Segmented(options: [("kuehl", "Kühl"), ("vorrat", "Schrank"), ("tk", "Gefroren")], selection: $i.place)
                    if known && i.place != "tk" && Pantry.left(i) >= 0 {
                        Button("Einfrieren, dann etwa 3 Monate haltbar") {
                            let before = old
                            Pantry.shared.freeze(i)
                            Router.shared.flash("\(i.name) eingefroren") { Pantry.shared.put(before) }
                            dismiss()
                        }
                        .buttonStyle(HUDButtonStyle())
                    }
                }
                .font(HUDFont.body(16)).foregroundColor(Palette.text)
            }
            HStack(spacing: 10) {
                Button("Abbrechen") { dismiss() }.buttonStyle(HUDButtonStyle())
                Button("Speichern") { var n = i; n.name = name; Pantry.shared.put(n); dismiss() }.buttonStyle(HUDButtonStyle(filled: true)).disabled(name.isEmpty)
            }
        }
        // Erst wenn die Kamera ganz zu ist, weitermachen
        .sheet(isPresented: $camera, onDismiss: { if let p = pending { pending = nil; read(p) } }) { CameraPicker { pending = $0 }.ignoresSafeArea() }
    }

    private func read(_ image: UIImage) {
        note = "Ich lese das Datum …"
        Task {
            guard let d = BestBefore.find(await LabPhoto.text(image)), let p = IsoDay.parts(d) else { note = "Kein Datum erkannt. Bitte wähle es im Kalender."; return }
            i.until = d; i.guessed = false
            note = "Gelesen: \(p.d).\(p.m).\(p.y). Stimmt das?"
        }
    }
}
