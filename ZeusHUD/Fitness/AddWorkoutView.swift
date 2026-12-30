import SwiftUI

@MainActor
extension LateWorkout {
    /// Eintragen wie ein beendetes Training. Es zählt für den Tag, an dem trainiert wurde; ältere kommen nicht mehr in den Feed.
    static func add(_ sport: Sport, start: Date, minutes: Int, kcal: Double, meters: Double?, pulse: Int?) {
        let end = start.addingTimeInterval(Double(minutes) * 60), secs = Double(minutes) * 60
        WorkoutLog.add(kind: sport.id, start: start, end: end, kcal: kcal, meters: meters, avgHR: pulse.map { Double($0) }, maxHR: nil, manual: true)
        Rec.shared.saved(kind: sport.id, start: start)
        Badges.shared.record(.workout, on: start)
        XP.shared.workout(minutes: Double(minutes), meters: meters ?? 0)
        Cloud.shared.uploadWorkout(kind: sport.id, start: start, end: end, kcal: kcal, avgHR: pulse, maxHR: nil, meters: meters, seconds: secs)
        if Date().timeIntervalSince(end) < feedAge {
            Cloud.shared.postToFeed(sport: sport.id, title: sport.name, start: start, seconds: Int(secs), meters: meters, kcal: kcal, avgHR: pulse.map { Double($0) })
        }
        Task { try? await HealthExporter.shared.saveWorkout(kind: sport.hk, start: start, end: end, kcal: kcal, meters: meters, hr: [], distanceType: sport.distanceType, manual: true) }
    }

    /// Von Hand Eingetragenes ist oft ein Tippfehler, deshalb überall entfernen
    static func remove(_ w: LoggedWorkout) {
        WorkoutLog.remove(w)
        Cloud.shared.deleteWorkout(kind: w.kind, start: w.start)
        Task { await HealthExporter.shared.deleteManual(start: w.start, distanceType: Sports.by(w.kind).distanceType) }
    }
}

/// Vergessenes Training von Hand eintragen: Sportart, Tag und Dauer reichen
struct AddWorkoutView: View {
    /// Als Blatt geöffnet (aus dem Reiter „Training“): dann mit eigenem Knopf zum Schließen
    var asSheet = false
    @EnvironmentObject private var w: WatchManager
    @Environment(\.palette) private var pal
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var me = BodyStore.shared
    @State private var sport = Sports.recent.first ?? Sports.by("run")
    @State private var recent = Array(Sports.recent.prefix(4))
    /// 0 = heute, 1 = gestern, 2 = anderer Tag
    @State private var which = 0
    @State private var other = Calendar.current.date(byAdding: .day, value: -2, to: Date()) ?? Date()
    /// Beginn in Minuten seit Mitternacht, nil = Vorschlag
    @State private var clock: Int?
    @State private var length = "45"
    @State private var km = ""
    @State private var kcal = ""
    @State private var pulse = ""
    @State private var picking = false
    @State private var twin: LoggedWorkout?
    @State private var ask = false
    @State private var list: [LoggedWorkout] = []

    init(asSheet: Bool = false) { self.asSheet = asSheet }

    private var day: Date { which == 0 ? Date() : which == 1 ? Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date() : other }
    private var minutes: Int? { Int(length.trimmingCharacters(in: .whitespaces)) }
    private var start: Date {
        clock.map { LateWorkout.at(day, $0) } ?? LateWorkout.start(day: day, minutes: min(1440, max(1, minutes ?? 45)), now: Date())
    }
    private var bpm: Int? { Int(pulse.trimmingCharacters(in: .whitespaces)) }
    private var hasDistance: Bool { sport.gps || LateWorkout.distanceIndoors.contains(sport.id) }
    private var distance: Double? { hasDistance ? Double(km.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) : nil }
    private var ownKcal: Int? { Int(kcal.trimmingCharacters(in: .whitespaces)) }
    private var guess: Int {
        LateWorkout.burned(met: sport.met, minutes: min(1440, max(0, minutes ?? 0)), kg: Double(w.workout.weight), age: w.workout.age, male: me.info.male,
                           pulse: bpm.flatMap { LateWorkout.pulse.contains($0) ? $0 : nil })
    }
    private var problem: String? {
        if let p = LateWorkout.problem(start: start, minutes: minutes, now: Date()) { return p }
        if hasDistance, !km.isEmpty, !(distance.map { LateWorkout.km.contains($0) } ?? false) { return "Die Strecke passt nicht. Beispiel: 7,5" }
        if !kcal.isEmpty, !(ownKcal.map { LateWorkout.kcal.contains($0) } ?? false) { return "Die Kalorien passen nicht. Beispiel: 320" }
        if !pulse.isEmpty, !(bpm.map { LateWorkout.pulse.contains($0) } ?? false) {
            return "Der Puls passt nicht. Er liegt zwischen \(LateWorkout.pulse.lowerBound) und \(LateWorkout.pulse.upperBound)."
        }
        return nil
    }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PhotoSpace(.training)
                    Text("Uhr vergessen oder ohne Handy trainiert? Sportart, Tag und Dauer reichen, dann zählt das Training überall mit.")
                        .font(HUDFont.body(16)).foregroundColor(Palette.dim).padding(.horizontal, 4)
                    what
                    when
                    SectionTitle(text: "Wie lange?")
                    duration
                    SectionTitle(text: "Weißt du noch mehr?")
                    more
                    result
                    late
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear { list = WorkoutLog.all() }
        .navigationTitle("Training nachtragen")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { if asSheet { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } } }
        .sheet(isPresented: $picking) { SportPicker(selected: $sport).environment(\.palette, pal) }
        .alert("Hier steht schon ein Training", isPresented: $ask, presenting: twin) { _ in
            Button("Abbrechen", role: .cancel) {}
            Button("Trotzdem eintragen") { save() }
        } message: { t in
            Text("\(Sports.by(t.kind).name), \(LateWorkout.dayWords(t.start, now: Date())) um \(hhmm(t.start)) Uhr, \(LateWorkout.length(max(1, Int(t.seconds / 60)))). Soll das neue trotzdem dazu?")
        }
    }

    // MARK: Abschnitte

    @ViewBuilder private var what: some View {
        SectionTitle(text: "Was hast du gemacht?")
        let tiles = recent.contains { $0.id == sport.id } ? recent : [sport] + recent.dropLast(recent.count > 3 ? 1 : 0)
        HStack(spacing: 10) { ForEach(tiles) { s in SportIconTile(sport: s, active: s.id == sport.id) { sport = s } } }
        Button { picking = true } label: { Label("Alle \(Sports.all.count) Sportarten", systemImage: "square.grid.2x2.fill") }.buttonStyle(HUDButtonStyle())
    }

    @ViewBuilder private var when: some View {
        SectionTitle(text: "Wann?")
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                Segmented(options: [(0, "Heute"), (1, "Gestern"), (2, "Anderer Tag")], selection: $which)
                if which == 2 {
                    DatePicker("Tag", selection: $other, in: ...Date(), displayedComponents: .date).environment(\.locale, german)
                }
                DatePicker(selection: Binding(get: { start }, set: { d in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                    clock = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                }), displayedComponents: .hourAndMinute) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Beginn").font(HUDFont.body(17)).foregroundColor(Palette.text)
                        Text("Ungefähr reicht").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                    }
                }
                .environment(\.locale, german)
            }
            .font(HUDFont.body(17)).foregroundColor(Palette.text).tint(pal.accent)
        }
    }

    private var duration: some View {
        Panel {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Button { step(-5) } label: { Image(systemName: "minus") }.buttonStyle(HUDButtonStyle()).frame(width: 52).accessibilityLabel("5 Minuten weniger")
                    TextField("45", text: $length).keyboardType(.numberPad).textFieldStyle(HUDFieldStyle()).accessibilityLabel("Dauer in Minuten")
                    Text("Minuten").font(HUDFont.body(17)).foregroundColor(Palette.dim)
                    Button { step(5) } label: { Image(systemName: "plus") }.buttonStyle(HUDButtonStyle()).frame(width: 52).accessibilityLabel("5 Minuten mehr")
                }
                HStack(spacing: 8) {
                    ForEach([20, 30, 45, 60, 90], id: \.self) { m in
                        Button("\(m)") { hideKeyboard(); length = "\(m)" }.buttonStyle(HUDButtonStyle(active: minutes == m)).accessibilityLabel("\(m) Minuten")
                    }
                }
            }
        }
    }

    private var more: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Text("Alles freiwillig. Ohne Angabe schätzt die App die Kalorien.").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                if hasDistance { extra("Strecke", $km, "km", "–", .decimalPad) }
                extra("Ø Puls", $pulse, "BPM", "–", .numberPad)
                extra("Kalorien", $kcal, "kcal", "\(guess)", .numberPad)
            }
        }
    }

    private func extra(_ title: String, _ value: Binding<String>, _ unit: String, _ hint: String, _ keys: UIKeyboardType) -> some View {
        HStack(spacing: 8) {
            Text(title).font(HUDFont.body(17)).foregroundColor(Palette.text)
            Spacer()
            TextField(hint, text: value).keyboardType(keys).textFieldStyle(HUDFieldStyle()).frame(width: 104).accessibilityLabel(title)
            Text(unit).font(HUDFont.body(15)).foregroundColor(Palette.dim).frame(width: 44, alignment: .leading)
        }
    }

    @ViewBuilder private var result: some View {
        if let problem {
            Text(problem).font(HUDFont.body(16)).foregroundColor(Palette.amber).padding(.horizontal, 4)
        } else if let m = minutes {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(sport.name), \(LateWorkout.dayWords(day, now: Date())) von \(hhmm(start)) bis \(hhmm(start.addingTimeInterval(Double(m) * 60))) Uhr")
                    .font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text)
                Text("\(LateWorkout.length(m)), \(kcal.isEmpty ? "etwa " : "")\((ownKcal ?? guess).formatted(.number.locale(german))) kcal").font(HUDFont.body(16)).foregroundColor(Palette.dim)
            }
            .padding(.horizontal, 4)
        }
        Button("Eintragen") {
            hideKeyboard()
            list = WorkoutLog.all()
            let end = start.addingTimeInterval(Double(minutes ?? 0) * 60)
            if let i = LateWorkout.overlap(list.map { (start: $0.start, end: $0.end) }, start, end) { twin = list[i]; ask = true } else { save() }
        }
        .buttonStyle(HUDButtonStyle(filled: true)).disabled(problem != nil)
    }

    /// Das iPhone hat keine Trainings-Liste, deshalb stehen die von Hand eingetragenen hier und lassen sich löschen
    @ViewBuilder private var late: some View {
        let mine = Array(list.filter { $0.manual == true }.sorted { $0.start > $1.start }.prefix(5))
        if !mine.isEmpty {
            SectionTitle(text: "Zuletzt nachgetragen")
            Panel {
                VStack(spacing: 10) {
                    ForEach(mine) { t in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Sports.by(t.kind).name).font(HUDFont.body(17)).foregroundColor(Palette.text)
                                Text("\(LateWorkout.dayWords(t.start, now: Date())), \(hhmm(t.start)) Uhr, \(LateWorkout.length(max(1, Int(t.seconds / 60))))").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                            }
                            Spacer()
                            AskButton(title: "Training löschen?", text: "Es verschwindet auch vom Server und aus Apple Health.", yes: "Löschen") {
                                LateWorkout.remove(t); list = WorkoutLog.all()
                            } label: { Text("Löschen") }
                                .buttonStyle(HUDButtonStyle()).frame(width: 104).accessibilityLabel("\(Sports.by(t.kind).name) löschen")
                        }
                    }
                }
            }
        }
    }

    // MARK: Eintragen

    private func hhmm(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
    private func step(_ d: Int) { hideKeyboard(); length = "\(min(1440, max(5, (minutes ?? 0) + d)))" }

    private func save() {
        guard let m = minutes else { return }
        let at = LateWorkout.freeStart(list.map(\.start), start)
        LateWorkout.add(sport, start: at, minutes: m, kcal: Double(ownKcal ?? guess), meters: distance.flatMap { $0 > 0 ? $0 * 1000 : nil }, pulse: bpm)
        Sports.used(sport)
        let text = "Eingetragen: \(sport.name), \(LateWorkout.dayWords(day, now: Date())), \(LateWorkout.length(m))", id = "\(sport.id)-\(Int(at.timeIntervalSince1970))"
        dismiss()
        Router.shared.flash(text) { if let e = WorkoutLog.all().first(where: { $0.id == id }) { LateWorkout.remove(e) } }
    }
}
