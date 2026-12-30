import SwiftUI

// Rekorde: eigene Liste, eintragen, mit Freunden teilen und Rekord-Duelle (Android: ui/RecordScreens.kt, Web: js/ui-rekorde.js)

private func recDay(_ ms: Int64) -> String { Date(ms: ms).formatted(Date.FormatStyle(locale: german).day().month(.abbreviated).year()) }

private struct RecChip: View {
    let key: String
    var size: CGFloat = 36
    @Environment(\.palette) private var pal
    init(_ key: String, size: CGFloat = 36) { self.key = key; self.size = size }
    private var look: (symbol: String, color: Color) {
        let p = RecordRules.parts(key)
        switch p[0] {
        case "sport": let s = Sports.by(p.count > 1 ? p[1] : ""); return (s.symbol, s.colors[1])
        case "lift": return ("dumbbell.fill", Hue.calories)
        case "route": return ("point.topleft.down.curvedto.point.bottomright.up", Hue.distance)
        default: return ("trophy.fill", Hue.level)
        }
    }
    var body: some View { IconChip(symbol: look.symbol, color: Hue.of(look.color, pal), size: size).accessibilityHidden(true) }
}

/// Teilen und Duelle brauchen Konto, Pro und die Einwilligung
@MainActor private func recGate(_ then: @escaping () -> Void) {
    if !Cloud.shared.loggedIn { TopPresenter.present(NavigationStack { AccountView() }) } else if !Pro.shared.isPro { Pro.shared.requirePro() } else { Consent.shared.withHealth(then) }
}

/// Zeile einer Liste, `value` steht rechts
private struct RecLine: View {
    let key: String
    let title: String
    var sub: String?
    var value: String?
    @Environment(\.palette) private var pal
    var body: some View {
        HStack(spacing: 12) {
            RecChip(key)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(HUDFont.body(16)).foregroundColor(Palette.text)
                if let sub { Text(sub).font(HUDFont.body(13)).foregroundColor(Palette.dim) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if let value { Text(value).font(HUDFont.body(15, bold: true)).foregroundColor(pal.accent).multilineTextAlignment(.trailing) }
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(Palette.dim).accessibilityHidden(true)
        }
        .padding(.vertical, 6).frame(minHeight: 48).contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

/// Eine Seite dieser Datei als Blatt, wo es noch keine Kopfleiste zum Zurückgehen gibt
private struct RecSheet<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack { content.toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fertig") { dismiss() } } } }.flashBar()
    }
}
private struct RecKey: Identifiable { let id: String }

/// Rekorde als Zeilen, auf einer Seite zum Weiterblättern, sonst als Blatt
private struct RecRows: View {
    let list: [RecEntry]
    var sheet = false
    @ObservedObject private var rec = Rec.shared
    @State private var open: RecKey?
    @Environment(\.palette) private var pal
    var body: some View {
        Panel {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(list) { e in
                    let isNew = e.steps.count > 1 && Date().timeIntervalSince(Date(ms: e.date)) < 7 * 86400
                    let line = RecLine(key: e.key, title: rec.title(e.key), sub: recDay(e.date) + (isNew ? " · neu" : ""), value: rec.value(e))
                    if sheet { Button { open = RecKey(id: e.key) } label: { line }.buttonStyle(.plain) }
                    else { NavigationLink { RecordView(key: e.key) } label: { line }.buttonStyle(.plain) }
                }
            }
        }
        .sheet(item: $open) { k in RecSheet { RecordView(key: k.id) }.environment(\.palette, pal) }
    }
}

/// Auf der Seite einer Übung: ihre Rekorde und der Weg zum nächsten
struct RecordsOf: View {
    let exercise: String
    @ObservedObject private var rec = Rec.shared
    @State private var ask = false
    @State private var new: RecPick?
    @Environment(\.palette) private var pal
    var body: some View {
        if exercise != "breath" {
            let l = (rec.board ?? []).filter { $0.key.hasPrefix("lift:\(exercise):") }
            if !l.isEmpty { RecRows(list: l, sheet: true) }
            Button { ask = true } label: { Label("Rekord eintragen", systemImage: "trophy.fill") }.buttonStyle(HUDButtonStyle())
                .modifier(AskUnit(exercise: exercise, shown: $ask) { new = $0 })
                .sheet(item: $new) { p in RecSheet { NewRecordView(key: p.key, title: p.title) }.environment(\.palette, pal) }
        }
    }
}

/// Auf der Seite eines Trainings: welche Rekorde es gebracht hat
struct RecordsFrom: View {
    let workout: LoggedWorkout
    @ObservedObject private var rec = Rec.shared
    @State private var list: [RecordRules.Beaten] = []
    @State private var open: RecKey?
    @Environment(\.palette) private var pal
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !list.isEmpty {
                SectionTitle(text: "Deine Rekorde aus diesem Training")
                Panel {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(list) { b in
                            Button { open = RecKey(id: b.entry.key) } label: {
                                RecLine(key: b.entry.key, title: rec.title(b.entry.key), sub: RecordRules.gain(b.entry.unit, b.entry.value, b.old), value: rec.value(b.entry))
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .onAppear { list = rec.beaten(by: workout) }
        .onReceive(rec.$board.receive(on: DispatchQueue.main)) { _ in list = rec.beaten(by: workout) }
        .sheet(item: $open) { k in RecSheet { RecordView(key: k.id) }.environment(\.palette, pal) }
    }
}

/// Die drei neuesten für „Mein Tag“
struct NewestRecords: View {
    @ObservedObject private var rec = Rec.shared
    var body: some View {
        if let b = rec.board, !b.isEmpty { RecRows(list: Array(b.prefix(3)), sheet: true) }
        else { Panel { MealNote(text: "Noch keine Rekorde. Trag deinen ersten ein oder starte ein Training.") } }
        Button { rec.tab = 0; Router.shared.open(.rekorde) } label: { Label("Alle Rekorde", systemImage: "trophy.fill") }.buttonStyle(HUDButtonStyle())
    }
}

// MARK: - Übersicht

struct RecordsView: View {
    @ObservedObject private var rec = Rec.shared
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PhotoSpace(rec.tab == 0 ? .training : .freunde, compact: true)
                    Segmented(options: [(0, "Meine"), (1, "Freunde"), (2, "Duelle")], selection: $rec.tab)
                    switch rec.tab {
                    case 0: MyRecords()
                    case 1: FriendRecords()
                    default: DuelList()
                    }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle("Rekorde").navigationBarTitleDisplayMode(.inline)
    }
}

private struct MyRecords: View {
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var rec = Rec.shared
    @State private var q = ""
    @State private var group = ""
    @State private var shown = 30
    @State private var day: [Records.Item] = []

    var body: some View {
        NavigationLink { NewRecordView() } label: { Label("Rekord eintragen", systemImage: "plus") }.buttonStyle(HUDButtonStyle(filled: true))
        MealNote(text: "Rekorde aus dem Kraft-Logbuch und deinen Trainings stehen von selbst hier. Alles andere trägst du ein.")
        if let all = rec.board {
            if all.isEmpty { MealNote(text: "Noch keine Rekorde. Trag deinen ersten ein oder starte ein Training.", color: Palette.text, size: 16) } else { list(all) }
        } else { MealNote(text: "Lade …") }
        SectionTitle(text: "Im Alltag")
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                if day.isEmpty { MealNote(text: "Schritte, Ruhepuls und Schlaf erscheinen hier, sobald deine Uhr sie gemessen hat.") }
                ForEach(day) { r in
                    HStack {
                        Text(r.title).font(HUDFont.body(15)).foregroundColor(Palette.text)
                        Spacer()
                        Text(r.value).font(HUDFont.body(15, bold: true)).foregroundColor(Palette.text)
                        if let d = r.when { Text(d.formatted(Date.FormatStyle(locale: german).day().month(.twoDigits))).font(HUDFont.mono(12)).foregroundColor(Palette.dim) }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .onAppear { day = Records.shared.day(history: w.history, live: w.live) }
    }

    @ViewBuilder private func list(_ all: [RecEntry]) -> some View {
        let groups = [("lift", "Übungen"), ("sport", "Sportarten"), ("own", "Eigene Rekorde")].filter { g in all.contains { $0.key.hasPrefix(g.0) } }
        let word = ExLib.fold(q.trimmingCharacters(in: .whitespaces))
        let l = all.filter { $0.key.hasPrefix(group) && (word.isEmpty || ExLib.fold(rec.title($0.key)).contains(word)) }
        if all.count > 8 { SearchField("Rekord suchen", text: $q) }
        if groups.count > 1 {
            WrapLayout { ForEach([("", "Alle")] + groups, id: \.0) { g in Chip(text: g.1, on: group == g.0) { group = g.0; shown = 30 } } }
        }
        if l.isEmpty { MealNote(text: "Nichts gefunden.", size: 16) } else { RecRows(list: Array(l.prefix(shown))) }
        if l.count > shown { Button("Mehr anzeigen") { shown += 60 }.buttonStyle(HUDButtonStyle()) }
    }
}

// MARK: - Ein Rekord

/// Verlauf, Teilen und Herausfordern
struct RecordView: View {
    let key: String
    @ObservedObject private var rec = Rec.shared
    @ObservedObject private var cloud = RecordCloud.shared
    @State private var picture: UIImage?
    @State private var sharing = false
    @State private var duel = false
    @Environment(\.palette) private var pal

    private func bold(_ s: String) -> some View { Text(s).font(HUDFont.body(15, bold: true)).foregroundColor(Palette.text) }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let e = rec.board?.first(where: { $0.key == key }) { content(e) }
                    else { MealNote(text: rec.board == nil ? "Lade …" : "Für diesen Rekord gibt es keinen Eintrag mehr.", size: 16) }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
        .navigationTitle(rec.title(key)).navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $sharing) { if let picture { ShareSheet(items: [picture]) } }
        .navigationDestination(isPresented: $duel) { NewDuelView(key: key, title: rec.title(key), unit: RecordRules.unit(key)?.rawValue) }
    }

    @ViewBuilder private func content(_ e: RecEntry) -> some View {
        let p = RecordRules.parts(key), title = rec.title(key)
        Panel {
            HStack(spacing: 14) {
                RecChip(key, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(HUDFont.body(16)).foregroundColor(Palette.dim)
                    Text(rec.value(e)).font(HUDFont.display(26)).foregroundColor(Palette.text)
                    if let s = rec.sub(e) { MealNote(text: s, size: 15) }
                    MealNote(text: recDay(e.date) + (e.steps.count > 1 ? ", \(RecordRules.gain(e.unit, e.value, e.steps[e.steps.count - 2].value)) als davor" : ""), size: 13)
                }
            }
        }
        Button { recGate { duel = true } } label: { Label("Freunde herausfordern", systemImage: "person.2.fill") }.buttonStyle(HUDButtonStyle(filled: true))
        HStack(spacing: 10) {
            Button { share(e, title) } label: { Label("Als Bild teilen", systemImage: "square.and.arrow.up") }.buttonStyle(HUDButtonStyle())
            Button { recGate { Task { Router.shared.flash(await cloud.feed(e) ?? "Deine Freunde sehen den Rekord jetzt im Feed.") } } } label: { Label("In den Feed", systemImage: "bubble.left.fill") }.buttonStyle(HUDButtonStyle())
        }
        Panel {
            if cloud.all { MealNote(text: "Freunde sehen alle deine Rekorde. Ändern kannst du das unter „Freunde“.") }
            else {
                Toggle(isOn: Binding(get: { cloud.keys.contains(key) }, set: { on in if on { recGate { cloud.share(key, true) } } else { cloud.share(key, false) } })) {
                    Text("Freunde sehen diesen Rekord").font(HUDFont.body(16)).foregroundColor(Palette.text)
                }.tint(pal.accent)
            }
        }
        if e.steps.count > 1 {
            SectionTitle(text: "So ist er gewachsen")
            if e.steps.count > 2 { Panel { HRChart(values: e.steps.map(\.value)).frame(height: 90) } }
            Panel {
                VStack(spacing: 8) {
                    ForEach(Array(e.steps.reversed().prefix(12)), id: \.self) { s in
                        HStack { Text(recDay(s.date)).font(HUDFont.body(15)).foregroundColor(Palette.text); Spacer(); bold(rec.value(s)) }.accessibilityElement(children: .combine)
                    }
                }
            }
        }
        if p[0] == "lift" { LogButton(exercise: Catalog.exercise(p[1])) }
        NavigationLink { NewRecordView(key: key, title: title) } label: { Label("Neuen Versuch eintragen", systemImage: "plus") }.buttonStyle(HUDButtonStyle())
        let own = rec.own.filter { $0.key == key }.sorted { $0.date > $1.date }
        if !own.isEmpty {
            SectionTitle(text: "Von Hand eingetragen")
            Panel {
                VStack(spacing: 0) {
                    ForEach(own) { o in
                        HStack {
                            Text(recDay(o.date)).font(HUDFont.body(15)).foregroundColor(Palette.text)
                            Spacer()
                            bold(o.detail ?? RecUnit(rawValue: o.unit).map { RecordRules.fmt($0, o.value) } ?? "")
                            DeleteCross("Eintrag löschen") { rec.remove(o); Router.shared.flash("Eintrag entfernt.") { rec.restore(o) } }
                        }
                    }
                }
            }
        }
    }

    @MainActor private func share(_ e: RecEntry, _ title: String) {
        let r = ImageRenderer(content: RecordCard(title: title, value: rec.value(e), sub: rec.sub(e), day: recDay(e.date)))
        r.scale = 3
        picture = r.uiImage
        sharing = picture != nil
    }
}

/// Bild zum Verschicken, 1080 × 1080
private struct RecordCard: View {
    let title, value: String
    let sub: String?
    let day: String
    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Text("🏆").font(.system(size: 66))
            Text("Neuer persönlicher Rekord").font(.system(size: 14, weight: .bold)).foregroundColor(Color(hex: 0xffc93c)).padding(.top, 8)
            Text(title).font(.system(size: 22, weight: .bold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.5).padding(.top, 10)
            Text(value).font(.system(size: 50, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.3).padding(.vertical, 8)
            Group {
                if let sub { Text(sub) }
                Text(day)
            }.font(.system(size: 13)).foregroundColor(Color(hex: 0xffe9b0))
            Spacer(minLength: 0)
            Text("DigiFit").font(.system(size: 15, weight: .bold)).foregroundColor(Color(hex: 0xffc93c))
        }
        .foregroundColor(.white).padding(24).frame(width: 360, height: 360)
        .background(LinearGradient(colors: [Color(hex: 0x8a5200), Color(hex: 0x1b0e02)], startPoint: .topLeading, endPoint: .bottomTrailing))
    }
}

// MARK: - Eintragen

struct RecPick: Identifiable, Hashable {
    let key, title: String
    let unit: RecUnit
    var id: String { key }
}

/// Fragt, was bei einer Übung zählt
private struct AskUnit: ViewModifier {
    let exercise: String
    @Binding var shown: Bool
    let done: (RecPick) -> Void
    func body(content: Content) -> some View {
        content.confirmationDialog("\(Catalog.exercise(exercise).name): Was zählt?", isPresented: $shown, titleVisibility: .visible) {
            ForEach(RecordRules.units(for: LiftRules.kind(exercise))) { u in
                let key = "lift:\(exercise):\(u.rawValue)"
                Button("\(u.label) · \(u.hint)") { done(RecPick(key: key, title: Rec.shared.title(key), unit: u)) }
            }
            Button("Abbrechen", role: .cancel) {}
        }
    }
}

/// Woran gemessen wird: Übung, Sportart oder ein eigener Name
private struct RecordPicker: View {
    let done: (RecPick) -> Void
    @State private var tab = 0
    @State private var filter = LibFilter()
    @State private var exercise = ""
    @State private var askUnit = false
    @State private var sport = ""
    @State private var askSport = false
    @State private var q = ""
    @State private var name = ""
    @State private var unit = RecUnit.count
    @State private var bad = false
    @Environment(\.palette) private var pal

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Segmented(options: [(0, "Übung"), (1, "Sportart"), (2, "Eigenes")], selection: $tab)
            switch tab {
            case 0:
                ExerciseFinder(filter: $filter, fits: { id, _ in id != "breath" }) { x in LibraryRow(entry: x, hint: "Auswählen") { exercise = x.exercise.id; askUnit = true } }
            case 1: sports
            default: ownName
            }
        }
        .modifier(AskUnit(exercise: exercise.isEmpty ? "squat" : exercise, shown: $askUnit, done: done))
        .confirmationDialog("\(Sports.by(sport).name): Was zählt?", isPresented: $askSport, titleVisibility: .visible) {
            let dist = RecordRules.dist[sport] ?? []
            ForEach(dist, id: \.self) { d in Button(RecordRules.distName(d)) { take(RecordRules.distKey(d), .time) } }
            if !dist.isEmpty || Sports.by(sport).gps { Button("Längste Strecke") { take("far", .m) } }
            Button("Längste Zeit") { take("long", .secs) }
            Button("Abbrechen", role: .cancel) {}
        }
    }
    private func take(_ what: String, _ u: RecUnit) { let key = "sport:\(sport):\(what)"; done(RecPick(key: key, title: Rec.shared.title(key), unit: u)) }

    @ViewBuilder private var sports: some View {
        let word = ExLib.fold(q.trimmingCharacters(in: .whitespaces)), first = Sports.recent
        let list = (first + Sports.all.filter { s in !first.contains { $0.id == s.id } }).filter { $0.id != "other" && (word.isEmpty || ExLib.fold($0.name).contains(word)) }
        SearchField("Sportart suchen", text: $q)
        if list.isEmpty { MealNote(text: "Nichts gefunden.", size: 16) } else {
            Panel {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(list) { s in Button { sport = s.id; askSport = true } label: { RecLine(key: "sport:\(s.id)", title: s.name) }.buttonStyle(.plain) }
                }
            }
        }
    }

    @ViewBuilder private var ownName: some View {
        TextField("Name, z. B. Boxsack, Treffer in 3 Minuten", text: $name).textFieldStyle(HUDFieldStyle()).onChange(of: name) { n in bad = false; if n.count > 40 { name = String(n.prefix(40)) } }
        Label2(text: "Gemessen wird")
        Panel {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(RecUnit.allCases) { u in
                    Button { unit = u } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(u.label).font(HUDFont.body(16)).foregroundColor(Palette.text)
                                Text(u.hint).font(HUDFont.body(13)).foregroundColor(Palette.dim)
                            }
                            Spacer()
                            if unit == u { Image(systemName: "checkmark").font(.system(size: 16, weight: .semibold)).foregroundColor(pal.accent).accessibilityHidden(true) }
                        }
                        .padding(.vertical, 4).frame(minHeight: 48).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(unit == u ? .isSelected : [])
                }
            }
        }
        if bad { MealNote(text: "Gib dem Rekord einen Namen mit Buchstaben oder Zahlen.", color: Palette.amber, size: 15) }
        Button("Weiter") {
            if let k = RecordRules.ownKey(name, unit) { done(RecPick(key: k, title: name.trimmingCharacters(in: .whitespaces), unit: unit)) } else { bad = true }
        }.buttonStyle(HUDButtonStyle(filled: true))
    }
}

private struct PickCard: View {
    let pick: RecPick
    let again: (() -> Void)?
    var body: some View {
        Panel {
            HStack(spacing: 12) {
                RecChip(pick.key, size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(pick.title).font(HUDFont.body(17)).foregroundColor(Palette.text)
                    Text(pick.unit.hint).font(HUDFont.body(13)).foregroundColor(Palette.dim)
                }
                Spacer(minLength: 0)
                if let again { Button("Ändern", action: again).buttonStyle(HUDButtonStyle()).frame(width: 100) }
            }
        }
    }
}

struct NewRecordView: View {
    private let fixed: Bool
    @State private var pick: RecPick?
    init(key: String? = nil, title: String? = nil) {
        let p = key.flatMap { k in RecordRules.unit(k).map { RecPick(key: k, title: title ?? Rec.shared.title(k), unit: $0) } }
        fixed = p != nil
        _pick = State(initialValue: p)
    }
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let p = pick {
                        PickCard(pick: p, again: fixed ? nil : { pick = nil })
                        RecordForm(pick: p).id(p.key)
                    } else { RecordPicker { pick = $0 } }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle("Rekord eintragen").navigationBarTitleDisplayMode(.inline)
    }
}

private struct RecordForm: View {
    let pick: RecPick
    @State private var kg = ""
    @State private var reps = "1"
    @State private var text = ""
    @State private var day = Date()
    @State private var problem = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var pal

    private var parts: [String] { RecordRules.parts(pick.key) }
    private var kind: LiftKind { parts[0] == "lift" ? LiftRules.kind(parts[1]) : .kg }
    private var lift: Bool { parts[0] == "lift" && pick.unit == .kg }
    private var timed: Bool { pick.unit == .secs || pick.unit == .time }
    private var label: String {
        switch pick.unit {
        case .kg: return "Gewicht in kg"
        case .reps: return "Wiederholungen"
        case .secs: return "Dauer, z. B. 1:30 oder 45"
        case .m: return "Strecke in km"
        case .time: return "Zeit, z. B. 25:10 oder 1:02:30"
        case .count: return "Punkte oder Anzahl"
        }
    }

    var body: some View {
        if lift {
            field(kind == .kg ? "Gewicht in kg" : "Zusatzgewicht in kg", $kg, .decimalPad)
            field("Wiederholungen", $reps, .numberPad)
        } else { field(label, $text, timed ? .numbersAndPunctuation : pick.unit == .reps ? .numberPad : .decimalPad) }
        DatePicker("Wann", selection: $day, in: ...Date(), displayedComponents: .date).environment(\.locale, german)
            .font(HUDFont.body(16)).foregroundColor(Palette.text).tint(pal.accent)
        if !problem.isEmpty { MealNote(text: problem, color: Palette.amber, size: 15) }
        Button("Speichern", action: save).buttonStyle(HUDButtonStyle(filled: true))
    }

    @ViewBuilder private func field(_ name: String, _ value: Binding<String>, _ keys: UIKeyboardType) -> some View {
        Label2(text: name)
        TextField(name, text: value).textFieldStyle(HUDFieldStyle()).keyboardType(keys).onChange(of: value.wrappedValue) { _ in problem = "" }
    }
    private func number(_ s: String) -> Double? { Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")).flatMap { $0.isFinite ? $0 : nil } }

    private func save() {
        var value = 0.0, detail: String?
        if lift {
            guard let k = number(kg), k > 0, k <= 1000, let r = Int(reps.trimmingCharacters(in: .whitespaces)), (1...200).contains(r) else { problem = "Gib Gewicht und Wiederholungen ein."; return }
            let s = LiftRules.Work(kg: k, reps: r)
            value = s.rm1; detail = LiftRules.set(kind, s)
        } else {
            let x = timed ? RecordRules.seconds(text).map(Double.init) : number(text).map { pick.unit == .m ? $0 * 1000 : $0 }
            guard let x, x > 0, x < 1e6, pick.unit != .reps || x == x.rounded() else {
                problem = timed ? "Gib die Zeit als Minuten:Sekunden ein, zum Beispiel 25:10. Eine Zahl allein sind Sekunden." : "Gib eine Zahl größer als 0 ein."
                return
            }
            value = x
        }
        let cal = Calendar.current, at = cal.isDateInToday(day) ? Date() : cal.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
        let said = Rec.shared.add(OwnRecord(id: UUID().uuidString.lowercased(), key: pick.key, title: pick.title, unit: pick.unit.rawValue, value: value, date: at.ms, detail: detail))
        dismiss()
        Router.shared.flash(said)
    }
}

// MARK: - Freunde

/// Zeigt den Inhalt nur mit Konto und Pro
private struct RecNeed<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var pro = Pro.shared
    var body: some View {
        if !cloud.loggedIn && !RecordCloud.demo {
            MealNote(text: "Vergleich deine Rekorde mit Freunden und fordere sie heraus. Dafür brauchst du ein DigiFit-Konto.", color: Palette.text, size: 16)
            NavigationLink("Anmelden") { AccountView() }.buttonStyle(HUDButtonStyle(filled: true))
        } else if !pro.isPro {
            MealNote(text: "Rekorde teilen und Duelle gehören zu DigiFit Pro.", color: Palette.text, size: 16)
            Button("Pro ansehen") { pro.requirePro() }.buttonStyle(HUDButtonStyle(filled: true))
        } else { content() }
    }
}

private struct RecNone: View {
    let text: String
    @ObservedObject private var cloud = RecordCloud.shared
    var body: some View {
        if cloud.failed { MealNote(text: "Der Server ist gerade nicht erreichbar. Prüf deine Internetverbindung und öffne die Seite noch einmal.", color: Palette.amber, size: 15) }
        else { MealNote(text: text, size: 15) }
    }
}
private struct InviteLink: View {
    var body: some View { NavigationLink { AccountView() } label: { Label("Freunde hinzufügen", systemImage: "person.badge.plus") }.buttonStyle(HUDButtonStyle()) }
}

private struct RankLine<More: View>: View {
    let rank: Int?
    let name: String
    let value: String?
    var note = ""
    @ViewBuilder var more: More
    @Environment(\.palette) private var pal
    private var medal: String {
        switch rank {
        case nil: return "–"
        case 1: return "🥇"
        case 2: return "🥈"
        case 3: return "🥉"
        case let r?: return "\(r)."
        }
    }
    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Text(medal).font(HUDFont.body(16)).foregroundColor(Palette.text).frame(width: 30, alignment: .leading)
                Text(name).font(HUDFont.body(16)).foregroundColor(Palette.text)
                Spacer(minLength: 0)
                if let value { Text(value).font(HUDFont.body(15, bold: true)).foregroundColor(pal.accent) } else { Text(note).font(HUDFont.body(13)).foregroundColor(Palette.dim) }
            }.accessibilityElement(children: .combine)
            more
        }
    }
}

private struct FriendRecords: View {
    @ObservedObject private var rec = Rec.shared
    @ObservedObject private var cloud = RecordCloud.shared
    @ObservedObject private var mod = Moderation.shared
    @State private var list: [RecordCloud.Shared]?
    @State private var open: String?
    @Environment(\.palette) private var pal

    private struct Row: Identifiable { let id: Int; let user: String?; let name: String; let value: Double; let detail: String? }
    private func rows(_ l: [RecordCloud.Shared], _ unit: RecUnit) -> [Row] {
        var out: [(user: String?, name: String, value: Double, detail: String?)] = l.map { ($0.user_id, $0.name ?? "?", $0.value, $0.detail) }
        if let m = rec.board?.first(where: { $0.key == l[0].key }) { out.append((nil, "Du", m.value, m.detail)) }
        out.sort { unit == .time ? $0.value < $1.value : $0.value > $1.value }
        return out.enumerated().map { Row(id: $0.offset, user: $0.element.user, name: $0.element.name, value: $0.element.value, detail: $0.element.detail) }
    }

    var body: some View {
        RecNeed {
            Panel {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle(isOn: Binding(get: { cloud.all }, set: { on in if on { recGate { cloud.setAll(true) } } else { cloud.setAll(false) } })) {
                        Text("Freunde sehen alle meine Rekorde").font(HUDFont.body(16)).foregroundColor(Palette.text)
                    }.tint(pal.accent)
                    MealNote(text: "Geteilt werden Name, Wert und Datum des Rekords. Ausgeschaltet entscheidest du bei jedem Rekord einzeln.", size: 13)
                }
            }
            Group {
                if let l = list?.filter({ !mod.isBlocked($0.user_id) }) {
                    if l.isEmpty {
                        RecNone(text: "Noch keine Rekorde von Freunden. Sobald jemand einen teilt, steht er hier.")
                        InviteLink()
                    }
                    let groups = Dictionary(grouping: l, by: \.key).values.sorted { $0.count != $1.count ? $0.count > $1.count : $0[0].title < $1[0].title }
                    ForEach(groups, id: \.[0].key) { g in if let u = RecUnit(rawValue: g[0].unit) { card(g, u) } }
                } else { MealNote(text: "Lade …") }
            }
            .task { let l = await cloud.friendRecords(); if list == nil || !cloud.failed { list = l } }
        }
    }

    private func card(_ g: [RecordCloud.Shared], _ unit: RecUnit) -> some View {
        let key = g[0].key, title = g[0].title, all = rows(g, unit)
        return Panel {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) { RecChip(key, size: 34); Text(title).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text) }
                ForEach(all.prefix(open == key ? 99 : 5)) { r in
                    RankLine(rank: (all.firstIndex { $0.value == r.value } ?? 0) + 1, name: r.name, value: r.detail ?? RecordRules.fmt(unit, r.value)) {
                        if let u = r.user { ReportMenu(kind: "user", targetID: u, user: u) }
                    }
                }
                if all.count > 5, open != key { Button("Alle zeigen") { open = key }.buttonStyle(HUDButtonStyle()) }
                HStack(spacing: 10) {
                    NavigationLink { NewDuelView(key: key, title: title, unit: unit.rawValue) } label: { Text("Herausfordern") }.buttonStyle(HUDButtonStyle())
                    NavigationLink { NewRecordView(key: key, title: title) } label: { Text("Eintragen") }.buttonStyle(HUDButtonStyle())
                }
            }
        }
    }
}

// MARK: - Duelle

private struct DuelList: View {
    @ObservedObject private var cloud = RecordCloud.shared
    @ObservedObject private var mod = Moderation.shared
    @State private var busy = ""

    private func go(_ d: RecordCloud.Duel, _ f: @escaping () async -> String?) {
        busy = d.id
        Task { if let e = await f() { Router.shared.flash(e) }; busy = "" }
    }
    private func rank(_ d: RecordCloud.Duel) -> Int { !d.running ? 2 : d.joined ? 1 : 0 }

    var body: some View {
        RecNeed {
            NavigationLink { NewDuelView() } label: { Label("Neues Duell", systemImage: "plus") }.buttonStyle(HUDButtonStyle(filled: true))
            Group {
                if let all = cloud.duels {
                    let l = all.filter { ($0.joined || $0.running) && !mod.isBlocked($0.creator) }.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
                    if l.isEmpty { RecNone(text: "Noch keine Duelle. Such dir etwas aus und fordere Freunde heraus.") }
                    ForEach(l) { d in
                        if d.joined { DuelCard(duel: d, busy: busy == d.id) { go(d) { await cloud.leave(d) } } } else { invite(d) }
                    }
                } else { MealNote(text: "Lade …") }
            }
            .task { if !RecordCloud.demo { await cloud.sync() } }
        }
    }

    private func invite(_ d: RecordCloud.Duel) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                DuelHead(duel: d, sub: "\(d.creator_name ?? "Ein Freund") fordert dich heraus", report: true)
                MealNote(text: "Wenn du mitmachst, sehen die anderen im Duell deinen besten Wert aus diesem Zeitraum.", size: 15)
                HStack(spacing: 10) {
                    Button("Mitmachen") { recGate { go(d) { await cloud.join(d) } } }.buttonStyle(HUDButtonStyle(filled: true))
                    Button("Ablehnen") { go(d) { await cloud.leave(d) } }.buttonStyle(HUDButtonStyle())
                }.disabled(busy == d.id)
            }
        }
    }
}

private struct DuelHead: View {
    let duel: RecordCloud.Duel
    let sub: String
    var report = false
    private var left: String {
        let h = duel.end.timeIntervalSinceNow / 3600
        return h <= 0 ? "Vorbei" : h < 1 ? "Endet gleich" : h < 48 ? "Noch \(Int(h.rounded())) h" : "Noch \(Int(h / 24)) Tage"
    }
    var body: some View {
        HStack(spacing: 12) {
            RecChip(duel.key, size: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(duel.title).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text)
                Text(sub).font(HUDFont.body(13)).foregroundColor(Palette.dim)
            }.multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Text(left).font(HUDFont.body(13)).foregroundColor(duel.running ? Palette.green : Palette.dim).fixedSize()
            if report { ReportMenu(kind: "user", targetID: duel.creator, user: duel.creator) }
        }
    }
}

private struct DuelCard: View {
    let duel: RecordCloud.Duel
    let busy: Bool
    let leave: () -> Void
    @State private var open = false
    @State private var ranks: [RecordCloud.Rank]?
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mod = Moderation.shared

    var body: some View {
        if let unit = RecUnit(rawValue: duel.unit) {
            let mine = duel.creator == cloud.session?.userID
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    Button { open.toggle() } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            DuelHead(duel: duel, sub: unit.hint)
                            if !open { MealNote(text: "Antippen für den Stand", size: 13) }
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityHint(open ? "Zuklappen" : "Stand zeigen")
                    if open {
                        if let r = ranks?.filter({ !mod.isBlocked($0.user_id) }) {
                            if r.isEmpty { RecNone(text: "Dieses Duell gibt es nicht mehr.") }
                            ForEach(r) { x in
                                let me = x.user_id == cloud.session?.userID
                                RankLine(rank: x.rank, name: me ? "Du" : x.name ?? "?", value: x.value.map { x.detail ?? RecordRules.fmt(unit, $0) }, note: x.joined ? "noch kein Versuch" : "eingeladen") {
                                    ReportMenu(kind: "user", targetID: x.user_id, user: x.user_id)
                                }
                            }
                        } else { MealNote(text: "Lade Stand …") }
                        if duel.running {
                            MealNote(text: duel.route ? "Es zählt deine schnellste Zeit auf dieser Route bis zum Ende." : "Dein bester Wert zählt automatisch, sobald du ihn trainierst oder einträgst.", size: 15)
                            if !duel.route { NavigationLink { NewRecordView(key: duel.key, title: duel.title) } label: { Label("Versuch eintragen", systemImage: "plus") }.buttonStyle(HUDButtonStyle()) }
                        }
                        AskButton(title: mine ? "Duell löschen?" : "Aus dem Duell aussteigen?", text: mine ? "Es verschwindet für alle, die mitmachen." : "Dein Wert verschwindet aus der Rangliste.",
                                  yes: mine ? "Löschen" : "Aussteigen", action: leave) { Text(mine ? "Duell löschen" : "Aussteigen") }
                            .buttonStyle(HUDButtonStyle()).disabled(busy)
                    }
                }
            }
            .task(id: open) { if open { ranks = await RecordCloud.shared.standings(duel) } }
        }
    }
}

/// `key`, `title` und `unit` wählen vor, wofür das Duell gilt, auch „route:<id>“ mit „time“
struct NewDuelView: View {
    private let fixed: Bool
    @State private var pick: RecPick?
    @State private var days = 7
    @State private var chosen = Set<String>()
    @State private var problem = ""
    @State private var busy = false
    @ObservedObject private var cloud = Cloud.shared
    @Environment(\.palette) private var pal
    @Environment(\.dismiss) private var dismiss

    init(key: String? = nil, title: String? = nil, unit: String? = nil) {
        let p = key.flatMap { k in (unit.flatMap(RecUnit.init(rawValue:)) ?? RecordRules.unit(k)).map { RecPick(key: k, title: title ?? Rec.shared.title(k), unit: $0) } }
        fixed = p != nil
        _pick = State(initialValue: p)
    }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    RecNeed {
                        if let p = pick { form(p) } else {
                            MealNote(text: "Worum geht es? Jede Übung, jede Sportart oder etwas Eigenes.", size: 16)
                            RecordPicker { pick = $0 }
                        }
                    }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle("Neues Duell").navigationBarTitleDisplayMode(.inline)
        .task { await cloud.loadFriends() }
    }

    @ViewBuilder private func form(_ p: RecPick) -> some View {
        let friends = cloud.friends.filter { !$0.pending }
        PickCard(pick: p, again: fixed ? nil : { pick = nil })
        Label2(text: "Dauer")
        Segmented(options: [3, 7, 14, 30].map { ($0, "\($0) Tage") }, selection: $days)
        Label2(text: "Wen forderst du heraus?")
        if friends.isEmpty { MealNote(text: "Noch keine Freunde.", size: 15); InviteLink() } else {
            Panel {
                VStack(spacing: 10) {
                    ForEach(friends) { f in
                        Toggle(isOn: Binding(get: { chosen.contains(f.id) }, set: { on in problem = ""; if on { chosen.insert(f.id) } else { chosen.remove(f.id) } })) {
                            Text(f.name).font(HUDFont.body(16)).foregroundColor(Palette.text)
                        }.tint(pal.accent)
                    }
                }
            }
        }
        MealNote(text: "Es zählt nur, was ab jetzt bis zum Ende passiert. Alle im Duell sehen deinen besten Wert aus dieser Zeit.")
        if !problem.isEmpty { MealNote(text: problem, color: Palette.amber, size: 15) }
        Button(busy ? "Einen Moment …" : "Duell starten") {
            guard !chosen.isEmpty else { problem = "Wähl mindestens einen Freund aus."; return }
            recGate { start(p) }
        }.buttonStyle(HUDButtonStyle(filled: true)).disabled(busy)
    }

    private func start(_ p: RecPick) {
        busy = true; problem = ""
        Task {
            let e = await RecordCloud.shared.create(key: p.key, title: p.title, unit: p.unit, days: days, friends: chosen.sorted())
            busy = false
            if let e { problem = e } else { dismiss(); Router.shared.flash("Duell gestartet.") }
        }
    }
}
