import SwiftUI

// Übungs-Bibliothek mit Suche und Filter, eigene Änderungen am Trainingsplan (Android: ui/ExerciseLibraryScreens.kt, Web: js/ui-uebungen.js)

struct LibFilter: Equatable {
    static let page = 30
    var q = "" { didSet { shown = Self.page } }
    var group = "" { didSet { shown = Self.page } }
    var place = "" { didSet { shown = Self.page } }
    var shown = LibFilter.page
    var active: Bool { !q.trimmingCharacters(in: .whitespaces).isEmpty || !group.isEmpty || !place.isEmpty }
}

/// Kopf eines Blattes mit „Fertig“
struct LibraryHead: View {
    let title: String
    var close = "Fertig"
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        HStack {
            Text(title).font(HUDFont.title).foregroundColor(Palette.text).lineLimit(2).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Spacer()
            Button(close) { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 110)
        }
    }
}

/// Liste zum Suchen und Filtern. `fits` (Übung, Ort) sagt, was hineindarf.
struct ExerciseFinder<Row: View>: View {
    @Binding var filter: LibFilter
    var fits: (String, String) -> Bool = { _, _ in true }
    @ViewBuilder let row: (ExLib.Entry) -> Row
    private let anyPlace = "Mit und ohne Geräte"

    var body: some View {
        let list = ExLib.find(filter.q, group: filter.group, place: filter.place, fits: fits)
        let used = Set(ExLib.all.filter { fits($0.id, $0.place) }.map(\.place))
        VStack(alignment: .leading, spacing: 14) {
            SearchField("Übung, Muskel oder Gerät suchen", text: $filter.q)
            WrapLayout {
                ForEach([(id: "", name: "Alle")] + ExerciseData.groups, id: \.id) { g in
                    Chip(text: g.name, on: filter.group == g.id) { filter.group = filter.group == g.id ? "" : g.id }
                }
            }
            Menu {
                Picker("Gerät", selection: $filter.place) {
                    Text(anyPlace).tag("")
                    ForEach(ExLib.places.filter { used.contains($0.id) }, id: \.id) { Text($0.name).tag($0.id) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(filter.place.isEmpty ? anyPlace : ExLib.place(filter.place))
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
                }
            }
            .menuStyle(.button).buttonStyle(HUDButtonStyle(active: !filter.place.isEmpty))
            if list.isEmpty {
                MealNote(text: "Nichts gefunden. Nimm weniger Wörter oder einen anderen Filter.", size: 16)
            } else {
                MealNote(text: list.count == 1 ? "1 Übung" : "\(list.count) Übungen", size: 13)
                Panel { LazyVStack(alignment: .leading, spacing: 0) { ForEach(list.prefix(filter.shown)) { row($0) } } }
                if list.count > filter.shown { Button("Mehr anzeigen") { filter.shown += 60 }.buttonStyle(HUDButtonStyle()) }
            }
        }
    }
}

/// Beim Atmen arbeitet kein bestimmter Muskel, dort steht der Zweck
private func use(_ e: Exercise) -> String { e.muscles.count > 1 ? e.muscles : e.purpose }

struct LibraryRow: View {
    let entry: ExLib.Entry
    var hint = "Übung ansehen"
    /// Kurze Angabe rechts statt des Pfeils, z. B. der Bestwert
    var value: String?
    let action: () -> Void
    @Environment(\.palette) private var pal
    var body: some View {
        let e = entry.exercise
        Button(action: action) {
            HStack(spacing: 12) {
                ExerciseStill(id: e.id).frame(width: 64)
                VStack(alignment: .leading, spacing: 1) {
                    Text(e.name).font(HUDFont.body(16)).foregroundColor(Palette.text)
                    Text(use(e)).font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    if entry.place != "body" && entry.place != "mob" { Text(ExLib.place(entry.place)).font(HUDFont.body(13)).foregroundColor(Palette.dim) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let value { Text(value).font(HUDFont.mono(11)).foregroundColor(pal.accent).lineLimit(1).fixedSize() }
                else { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(Palette.dim).accessibilityHidden(true) }
            }
            .padding(.vertical, 6).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityHint(hint)
    }
}

struct ExercisesView: View {
    @State private var filter = LibFilter()
    @State private var picked: Exercise?
    @Environment(\.palette) private var pal
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    LibraryHead(title: "Übungen")
                    MealNote(text: "\(ExLib.all.count) Übungen, jede mit Bildern, Film und Anleitung.", size: 16)
                    ExerciseFinder(filter: $filter) { x in LibraryRow(entry: x) { picked = x.exercise } }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .sheet(item: $picked) { TrainExerciseView(exercise: $0, log: true).environment(\.palette, pal) }
    }
}

/// Von der Bibliothek ins Kraft-Logbuch; Dehnen, Atmen und Ausdauer haben dort nichts verloren
struct LogButton: View {
    let exercise: Exercise
    @State private var open = false
    @ObservedObject private var pro = Pro.shared
    @Environment(\.palette) private var pal
    var body: some View {
        if ExInfo.kind(exercise.id) != .cardio, exercise.id != "breath", !Catalog.mobility.contains(where: { $0.id == exercise.id }),
           ExInfo.groups(exercise.id).allSatisfy({ $0 != "kampf" && $0 != "dehnen" }) {
            Button { open = true } label: {
                HStack(spacing: 6) {
                    if !pro.isPro { Image(systemName: "lock.fill").accessibilityLabel("Pro") }
                    Text("Sätze eintragen")
                }
            }
            .buttonStyle(HUDButtonStyle(active: true))
            .sheet(isPresented: $open) { ProGate("Kraft-Logbuch") { LiftLogger(exercise: exercise) }.environment(\.palette, pal) }
        }
    }
}

// MARK: - Einheit anpassen

/// Welcher Platz im Plan eine Übung bekommt. Ohne `item` kommt sie dazu.
private struct TrainSlot: Identifiable { let block: Int; let item: Int?; var id: String { "\(block).\(item ?? -1)" } }

/// Änderungen gelten sofort und in allen Wochen mit demselben Buchstaben
struct TrainEditView: View {
    let ref: TrainDay
    @ObservedObject private var train = TrainPlans.shared
    @Environment(\.palette) private var pal
    @State private var open = ""
    @State private var slot: TrainSlot?
    @State private var exercise: Exercise?

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    LibraryHead(title: "Einheit anpassen")
                    if let p = train.plan, let s = TrainRules.session(p, ref.week, ref.day) { content(p, s) }
                    else { MealNote(text: "Diese Einheit gibt es im neuen Plan nicht mehr.", size: 16) }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .flashBar()
        .sheet(item: $slot) { TrainPickView(ref: ref, block: $0.block, item: $0.item).environment(\.palette, pal) }
        .sheet(item: $exercise) { TrainExerciseView(exercise: $0).environment(\.palette, pal) }
    }

    @ViewBuilder private func content(_ p: TrainPlan, _ s: TrainSession) -> some View {
        Text(s.title).font(HUDFont.ui(20, .semibold)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
        MealNote(text: "Deine Änderungen gelten sofort" + (p.weeks > 1 ? " und in allen Wochen mit dieser Einheit. Die Zahlen sind der Ausgangswert, die App steigert sie von Woche zu Woche." : "."), size: 16)
        ForEach(Array(s.blocks.enumerated()), id: \.offset) { bi, b in
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    Label2(text: TrainPlans.methodName(b))
                    if let r = TrainEdit.rounds(b) { EditStep(name: r.name, value: "\(b.rounds)") { d in edit(s) { TrainEdit.setRounds($0, bi, b.rounds + d) } } }
                    if TrainEdit.hasRest(b) { EditStep(name: "Pause", value: "\(b.rest) s") { d in edit(s) { TrainEdit.setRest($0, bi, b.rest + d * 15) } } }
                    ForEach(Array(b.items.enumerated()), id: \.offset) { ii, i in item(s, b, i, bi, ii) }
                    if b.items.count < TrainEdit.most {
                        Button { slot = TrainSlot(block: bi, item: nil) } label: { Label("Übung hinzufügen", systemImage: "plus") }.buttonStyle(HUDButtonStyle())
                    }
                }
            }
        }
    }

    private func edit(_ s: TrainSession, _ f: (TrainSession) -> TrainSession) { train.edit(ab: s.ab, day: s.day, f) }

    @ViewBuilder private func item(_ s: TrainSession, _ b: TrainBlock, _ i: TrainItem, _ bi: Int, _ ii: Int) -> some View {
        let e = Catalog.exercise(i.ex), kind = TrainEdit.amount(b, i), key = "\(bi).\(ii)", on = open == key
        Button { withAnimation(.easeOut(duration: 0.2)) { open = on ? "" : key } } label: {
            HStack(spacing: 12) {
                ExerciseStill(id: i.ex).frame(width: 56)
                VStack(alignment: .leading, spacing: 1) {
                    Text(e.name).font(HUDFont.body(16)).foregroundColor(Palette.text)
                    Text(use(e)).font(HUDFont.body(13)).foregroundColor(Palette.dim)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text(kind == .reps ? "\(i.reps) ×" : kind == .fixed && b.method == "pyramid" ? "12, 10, 8, 6" : "\(i.secs) s").font(HUDFont.body(15)).foregroundColor(Palette.text)
                Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundColor(Palette.dim).rotationEffect(.degrees(on ? 180 : 0)).accessibilityHidden(true)
            }
            .padding(.vertical, 4).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityHint(on ? "Zuklappen" : "Übung ändern")
        if on {
            if kind == .reps { EditStep(name: "Wiederholungen", value: "\(i.reps)") { d in edit(s) { TrainEdit.setAmount($0, bi, ii, i.reps + d) } } }
            if kind == .secs { EditStep(name: "Dauer", value: "\(i.secs) s") { d in edit(s) { TrainEdit.setAmount($0, bi, ii, i.secs + d * 5) } } }
            HStack(spacing: 10) {
                Button("Tauschen") { slot = TrainSlot(block: bi, item: ii) }.buttonStyle(HUDButtonStyle())
                Button("So geht’s") { exercise = e }.buttonStyle(HUDButtonStyle())
            }
            if ii > 0 || TrainEdit.canRemove(s) {
                HStack(spacing: 10) {
                    if ii > 0 { Button("Nach oben") { open = "\(bi).\(ii - 1)"; edit(s) { TrainEdit.up($0, bi, ii) } }.buttonStyle(HUDButtonStyle()) }
                    if TrainEdit.canRemove(s) {
                        Button("Entfernen") {
                            open = ""; edit(s) { TrainEdit.remove($0, bi, ii) }
                            Router.shared.flash("\(e.name) entfernt.") { edit(s) { _ in s } }
                        }
                        .buttonStyle(HUDButtonStyle())
                    }
                }
            }
        }
    }
}

/// Zeile mit Minus und Plus
private struct EditStep: View {
    let name: String
    let value: String
    let change: (Int) -> Void
    var body: some View {
        HStack {
            Label2(text: name).lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            Button { change(-1) } label: { Image(systemName: "minus") }.buttonStyle(HUDButtonStyle()).frame(width: 50).accessibilityLabel("\(name) weniger")
            Text(value).font(HUDFont.display(18)).foregroundColor(Palette.text).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(width: 74)
            Button { change(1) } label: { Image(systemName: "plus") }.buttonStyle(HUDButtonStyle()).frame(width: 50).accessibilityLabel("\(name) mehr")
        }
    }
}

/// Übung für den Plan aussuchen. Beim Tauschen sind Übungen für dieselben Muskeln vorgewählt.
private struct TrainPickView: View {
    let ref: TrainDay
    let block: Int
    let item: Int?
    @ObservedObject private var train = TrainPlans.shared
    @Environment(\.dismiss) private var dismiss
    @State private var filter = LibFilter()
    @State private var ready = false

    private var session: TrainSession? { train.plan.flatMap { TrainRules.session($0, ref.week, ref.day) } }
    private var target: TrainBlock? { session.flatMap { $0.blocks.indices.contains(block) ? $0.blocks[block] : nil } }
    private var old: String? { item.flatMap { i in target.flatMap { $0.items.indices.contains(i) ? $0.items[i].ex : nil } } }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    LibraryHead(title: item == nil ? "Übung hinzufügen" : "Übung tauschen", close: "Abbrechen")
                    if let s = session, let b = target, item == nil || old != nil {
                        if let old { MealNote(text: "Statt \(Catalog.exercise(old).name). Vorgewählt sind Übungen für dieselben Muskeln.", size: 16) }
                        let have = Set(b.items.map(\.ex))
                        ExerciseFinder(filter: $filter, fits: { id, _ in TrainEdit.fits(b, id) && !have.contains(id) }) { x in
                            LibraryRow(entry: x, hint: item == nil ? "Übung hinzufügen" : "Diese Übung nehmen") { take(s, x.id) }
                        }
                    } else { MealNote(text: "Diese Einheit gibt es im neuen Plan nicht mehr.", size: 16) }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            guard !ready else { return }
            ready = true
            if let g = old.flatMap({ ExInfo.groups($0).first }) { filter.group = g }
        }
    }

    private func take(_ s: TrainSession, _ id: String) {
        train.edit(ab: s.ab, day: s.day) { n in item.map { TrainEdit.replace(n, block, $0, id) } ?? TrainEdit.add(n, block, id) }
        dismiss()
        Router.shared.flash(item == nil ? "Übung hinzugefügt." : "Übung getauscht.")
    }
}
