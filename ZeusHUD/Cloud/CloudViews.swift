import SwiftUI

/// Konto, Sync, Freunde und Rangliste
struct AccountView: View {
    @EnvironmentObject var w: WatchManager
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mod = Moderation.shared
    @ObservedObject private var xp = XP.shared
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var username = ""
    @State private var displayName = ""
    @State private var friendName = ""
    @State private var metric = "steps"
    @State private var range = 7
    @State private var ranks: [Cloud.Rank] = []

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PhotoSpace(.mehr)
                    HStack {
                        Text("Konto & Freunde").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    if cloud.loggedIn { loggedInContent } else { LoginPanel(done: afterLogin) }
                    if cloud.busy { ProgressView().tint(pal.accent) }
                    // Beim Anmelden stehen die Meldungen direkt am Knopf (LoginPanel)
                    if cloud.loggedIn && !cloud.status.isEmpty { Text(cloud.status).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                    Text("Deine Daten liegen auf dem DigiFit-Server in der EU und werden verschlüsselt übertragen. Freunde sehen nur Summen für die Rangliste, Fluselo nur eine Tageszusammenfassung, nie deine einzelnen Messwerte.")
                        .font(HUDFont.body(12)).foregroundColor(Palette.dim)
                }
                .padding(16)
            }
        }
        .alert("Anderes Konto", isPresented: $cloud.accountSwitch) {
            Button("Nur neue") { cloud.takeOldData(false); Task { await secure() } }
            Button("Alles übernehmen") { cloud.takeOldData(true); Task { await secure() } }
        } message: {
            Text("Auf diesem iPhone war zuletzt ein anderes Konto angemeldet. Die Messwerte, Trainings und Mahlzeiten hier können von dieser Person stammen. Sollen sie auch in dieses Konto gesichert werden? Mit „Nur neue“ sichert die App nur, was ab jetzt dazukommt.")
        }
        .task {
            if cloud.loggedIn {
                await cloud.loadProfile()
                username = cloud.profile?.username ?? ""
                displayName = cloud.profile?.display_name ?? ""
                await cloud.loadFriends()
                await loadRanks()
            }
        }
    }

    private func afterLogin() async {
        guard cloud.loggedIn else { return }
        await Pro.shared.refresh()
        await Moderation.shared.load()
        await Consent.shared.syncWithServer()
        username = cloud.profile?.username ?? ""
        displayName = cloud.profile?.display_name ?? ""
        await cloud.loadFriends()
        await loadRanks()
        // Nach einem Kontowechsel erst fragen, wem die Daten auf diesem iPhone gehören
        if !cloud.accountSwitch { await secure() }
    }

    /// Nach dem Anmelden: Einwilligung klären, dann alles sichern
    private func secure() async {
        let w = w
        if Consent.shared.health { await cloud.sync(history: w.history, live: w.live, full: true) }
        else if !Consent.shared.healthAsked {
            Consent.shared.withHealth { Task { await Cloud.shared.sync(history: w.history, live: w.live, full: true) } }
        }
    }

    @ViewBuilder private var loggedInContent: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                Label2(text: "Angemeldet als")
                Text(cloud.session?.email ?? "").font(HUDFont.body(16, bold: true))
                TextField("Benutzername (für Freunde)", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(HUDFieldStyle())
                TextField("Anzeigename", text: $displayName).textFieldStyle(HUDFieldStyle())
                Button("Profil speichern") { Task { await cloud.saveProfile(username: username, displayName: displayName); Router.shared.flash(cloud.status) } }.buttonStyle(HUDButtonStyle())
                HStack {
                    Text(cloud.lastSync.map { "Zuletzt gesichert: \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "Noch nicht gesichert")
                        .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    Spacer()
                }
                HStack(spacing: 10) {
                    Button("Jetzt sichern") { Task { await cloud.sync(history: w.history, live: w.live) } }.buttonStyle(HUDButtonStyle(filled: true))
                    Button("Abmelden") { cloud.signOut() }.buttonStyle(HUDButtonStyle())
                }
                if xp.boss { Button("Backoffice öffnen") { UIApplication.shared.open(Legal.backoffice) }.buttonStyle(HUDButtonStyle()) }
                Text("Blutdruck-Tagebuch, Laborwerte, Medikamente, Stimmung und Rezepte sind dort nicht dabei. Die nimmst du mit „Umzug aufs neue iPhone“ mit.")
                    .font(HUDFont.body(13)).foregroundColor(Palette.dim)
                page("Mit Fluselo verbinden", "link", .wusel)
                page("Umzug aufs neue iPhone", "iphone.and.arrow.forward", .umzug)
                page("Datensicherung", "externaldrive.fill", .backup)
                page("Datenschutz & Konto löschen", "hand.raised.fill", .datenschutz)
            }
        }
        if cloud.profile?.username == nil {
            Text("Leg einen Benutzernamen fest, damit Freunde dich finden.").font(HUDFont.body(14)).foregroundColor(Palette.amber)
        }
        if Pro.shared.isPro {
            SectionTitle(text: "Rangliste")
            leaderboard
            SectionTitle(text: "Freunde")
            friendsPanel
        } else {
            Button { Pro.shared.requirePro() } label: {
                Panel {
                    HStack {
                        Image(systemName: "lock.fill").foregroundColor(pal.accent)
                        Text("Freunde und Ranglisten gibt es mit DigiFit Pro.").font(HUDFont.body(15)).foregroundColor(Palette.text)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundColor(Palette.dim)
                    }
                }
            }.buttonStyle(.plain)
        }
        LegalLinks()
    }

    /// Zeile, die eine andere Seite öffnet. Liegt das Konto als Fenster vorn, geht es vorher zu.
    private func page(_ title: String, _ symbol: String, _ d: Dest) -> some View {
        Button {
            let r = Router.shared
            if r.homePath.last != .konto && r.morePath.last != .konto { dismiss() }
            r.open(d)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundColor(pal.accent).frame(width: 26)
                Text(title).font(HUDFont.body(16)).foregroundColor(Palette.text)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(Palette.dim)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(SoftPress())
    }

    private var leaderboard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                Segmented(options: [("steps", "Schritte"), ("kcal", "Kalorien"), ("workout_minutes", "Training")],
                          selection: Binding(get: { metric }, set: { metric = $0; Task { await loadRanks() } }))
                Segmented(options: [(1, "Heute"), (7, "7 Tage"), (30, "30 Tage")], selection: Binding(get: { range }, set: { range = $0; Task { await loadRanks() } }))
                if ranks.isEmpty { EmptyNote("Noch keine Werte. Sichere deine Daten und lade Freunde ein.") }
                ForEach(ranks.filter { !Moderation.shared.isBlocked($0.user_id) }) { r in
                    HStack {
                        Text(r.rank == 1 ? "🥇" : r.rank == 2 ? "🥈" : r.rank == 3 ? "🥉" : "\(r.rank).").frame(width: 30, alignment: .leading)
                        Text(r.name).font(HUDFont.body(16, bold: r.user_id == cloud.session?.userID))
                            .foregroundColor(r.user_id == cloud.session?.userID ? pal.accent : Palette.text)
                        Spacer()
                        Text(format(r.total)).font(HUDFont.mono(12))
                    }
                }
            }
        }
    }

    private func format(_ v: Double) -> String {
        switch metric {
        case "workout_minutes": return "\(Int(v)) min"
        case "kcal": return "\(Int(v).formatted(.number.locale(german))) kcal"
        default: return Int(v).formatted(.number.locale(german))
        }
    }

    private func loadRanks() async {
        let cal = Calendar.current
        let to = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date()))!
        let from = cal.date(byAdding: .day, value: -range, to: to)!
        ranks = await cloud.leaderboard(metric: metric, from: from, to: to)
    }

    private var friendsPanel: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TextField("Benutzername oder Link", text: $friendName).textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(HUDFieldStyle())
                    Button("Hinzufügen") {
                        // Bei einem Tippfehler bleibt der Name stehen
                        Task { let before = cloud.friends.count; await cloud.addFriend(username: friendName); if cloud.friends.count > before { friendName = "" }; Router.shared.flash(cloud.status) }
                    }
                        .buttonStyle(HUDButtonStyle()).frame(width: 130).disabled(friendName.count < 3)
                }
                if let me = cloud.profile?.username {
                    ShareLink(item: AccountRules.inviteText(me)) { Label("Freund einladen", systemImage: "square.and.arrow.up") }.buttonStyle(HUDButtonStyle())
                }
                if cloud.friends.isEmpty { EmptyNote("Noch keine Freunde. Schick eine Einladung, dann findet ihr euch über deinen Benutzernamen.") }
                ForEach(cloud.friends.filter { !mod.isBlocked($0.id) }) { f in
                    HStack {
                        Text(f.name).font(HUDFont.body(16))
                        if f.pending { Text(f.incoming ? "möchte dein Freund sein" : "wartet").font(HUDFont.body(13)).foregroundColor(Palette.amber) }
                        Spacer()
                        if f.pending && f.incoming {
                            Button("Annehmen") { Task { await cloud.accept(f); await loadRanks() } }.buttonStyle(HUDButtonStyle(active: true)).frame(width: 110)
                        }
                        AskButton(title: "\(f.name) entfernen?", text: f.pending ? "Die Anfrage wird gelöscht." : "Ihr seht euch dann nicht mehr in Feed und Rangliste.", yes: "Entfernen") {
                            Task { await cloud.remove(f) }
                        } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim).frame(width: 44, height: 44).contentShape(Rectangle()) }
                            .buttonStyle(PressScale()).accessibilityLabel("\(f.name) entfernen")
                        ReportMenu(kind: "user", targetID: f.id, user: f.id)
                    }
                }
            }
        }
    }
}

// MARK: - KI-Coach

struct CoachMessage: Codable, Identifiable, Hashable {
    var id = UUID()
    var role: String   // user / assistant
    var text: String
}

struct CoachTab: View {
    @EnvironmentObject var w: WatchManager
    @ObservedObject private var cloud = Cloud.shared
    @ObservedObject private var mod = Moderation.shared
    @Environment(\.palette) var pal
    @ObservedObject private var store = CoachStore.shared
    private var messages: [CoachMessage] { store.messages }
    private var sending: Bool { store.sending }
    private var error: String { store.error }
    @AppStorage("coach.draft") private var input = ""
    @AppStorage("coach.autosend") private var autosend = false
    @State private var showAccount = false

    private let quick: [(symbol: String, color: Color, text: String)] = [
        ("chart.line.uptrend.xyaxis", Hue.day, "Wie geht es mir diese Woche?"),
        ("flame.fill", Hue.calories, "Was soll ich heute trainieren?"),
        ("moon.fill", Hue.sleep, "Wie kann ich besser schlafen?"),
        ("fork.knife", Hue.food, "Gib mir Ernährungstipps für mein Ziel"),
        ("calendar", Hue.training, "Mach mir einen Trainingsplan für die nächsten 7 Tage"),
    ]

    var body: some View {
        ZStack {
            HUDBackground()
            VStack(spacing: 10) {
                // Im Gespräch zählt der Text, das Foto steht nur über der Begrüßung
                if messages.isEmpty { PhotoSpace(.coach, bar: false) }
                HStack {
                    TabHeader(title: "Coach", subtitle: "Dein KI-Trainer · Claude")
                    if !messages.isEmpty {
                        Button("Neu") {
                            let old = store.messages
                            store.messages = []; store.save()
                            Router.shared.flash("Neues Gespräch begonnen") { store.messages = old + store.messages; store.save() }
                        }.buttonStyle(HUDButtonStyle()).frame(width: 70).accessibilityLabel("Neues Gespräch")
                            .disabled(sending)   // sonst landet die Antwort im leeren Gespräch
                    }
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            if messages.isEmpty { intro }
                            ForEach(messages) { m in bubble(m).id(m.id) }
                            if sending { HStack { ProgressView().tint(pal.accent); Text("Coach denkt nach …").font(HUDFont.body(14)).foregroundColor(Palette.dim) }.id("typing") }
                            if !error.isEmpty { Text(error).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                        }
                        .padding(.bottom, 16)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    // Läuft unten weich aus, statt am Knopf hart abzubrechen
                    .mask(VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 20) })
                    .onChange(of: messages.count) { _ in
                        if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .top) } }
                    }
                }
                if !cloud.loggedIn {
                    Button("Anmelden, um den Coach zu nutzen") { showAccount = true }.buttonStyle(HUDButtonStyle(filled: true))
                } else {
                    HStack {
                        TextField("Frag deinen Coach …", text: $input, axis: .vertical).lineLimit(1...4).textFieldStyle(HUDFieldStyle())
                        Button("Senden") { send(input) }.buttonStyle(HUDButtonStyle(filled: true)).frame(width: 100)
                            .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || sending)
                    }
                }
            }
            .padding(16).frame(maxWidth: 520).frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $showAccount) { AccountView().environmentObject(w).environment(\.palette, pal) }
        .onAppear { if autosend { autosend = false; if cloud.loggedIn && !input.isEmpty { send(input) } } }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 6) {
                if !PagePhoto.on { CoachOrb() }
                Text(greeting).font(HUDFont.display(26)).foregroundColor(Palette.text)
                Text("Dein Coach kennt deine Werte von Uhr, Apple Health, Training, Ernährung und Tagesform und schreibt dir Pläne und Tipps.")
                    .font(HUDFont.body(16)).foregroundColor(Palette.dim).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).padding(.bottom, 8)
            ForEach(quick, id: \.text) { q in
                AskCard(symbol: q.symbol, color: q.color, text: q.text) { if cloud.loggedIn { send(q.text) } else { showAccount = true } }.disabled(sending)
            }
            AskCard(symbol: "dumbbell.fill", color: Hue.training, text: "KI-Trainingsplan für dein Ziel erstellen") { Router.shared.open(.kiplan) }
            Text("Hinweise des Coaches ersetzen keine ärztliche Beratung. Für die Antwort werden deine zusammengefassten Werte an Claude (Anthropic, USA) geschickt. Anthropic nutzt sie nicht zum Training; sie können dort bis zu 30 Tage gespeichert werden.")
                .font(HUDFont.body(12)).foregroundColor(Palette.dim)
        }
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case ..<5: return "Noch wach?"
        case ..<11: return "Guten Morgen!"
        case ..<18: return "Hallo!"
        default: return "Guten Abend!"
        }
    }

    private func bubble(_ m: CoachMessage) -> some View {
        let mine = m.role == "user"
        return HStack {
            if mine { Spacer(minLength: 40) }
            Group { if mine { Text(m.text).font(HUDFont.body(15)).foregroundColor(Palette.text) } else { CoachText(text: m.text) } }
                .padding(10)
                .background(mine ? pal.accent.opacity(0.22) : Palette.panel)
                .overlay(ChamferShape(cut: 8).stroke(pal.accent.opacity(mine ? 0.6 : 0.3), lineWidth: 1))
                .clipShape(ChamferShape(cut: 8))
                .textSelection(.enabled)
            if !mine { Spacer(minLength: 20) }
        }
    }

    private func send(_ q: String) {
        guard !q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !store.sending else { return }
        // Fragt beim ersten Mal nach der Einwilligung und schickt die Frage danach gleich los
        Consent.shared.withAI {
            input = ""
            store.send(q, context: CoachContext.build(w))
        }
    }
}

/// Fasst die Daten des Nutzers kurz als Text für den Coach zusammen (nur Summen und Durchschnitte)
enum CoachContext {
    @MainActor static func build(_ w: WatchManager) -> String {
        let cal = Calendar.current
        var out: [String] = []
        let age = w.workout.age
        out.append("Alter: \(age)")
        let n = NutritionStore.shared
        if let kg = n.latestKg { out.append(String(format: "Gewicht: %.1f kg", kg) + (n.goals.targetKg.map { String(format: ", Zielgewicht %.1f kg", $0) } ?? "")) }
        out.append("Kalorienziel: \(Int(n.goals.kcal)) kcal")
        let d = Recovery.today(w)
        if let r = d.readiness { out.append("Tagesform heute: \(r)/100") }
        out.append(String(format: "Belastung heute: %.1f/21, Ziel %d–%d", d.strain, Int(d.strainTarget.lowerBound), Int(d.strainTarget.upperBound)))
        if let s = d.sleepScore { out.append("Schlaf-Score letzte Nacht: \(s)" + (d.sleepHours.map { String(format: " (%.1f h)", $0) } ?? "")) }
        out.append(String(format: "Schlafschuld 7 Tage: %.1f h", d.sleepDebt))
        if let r = d.restingHR { out.append("Ruhepuls: \(Int(r))" + (d.restingBase.map { " (Schnitt \(Int($0)))" } ?? "")) }
        if d.sick { out.append("Warnzeichen: Ruhepuls deutlich erhöht und HRV/Atmung auffällig") }
        if let b = w.bpm { out.append("Puls gerade: \(b)") }
        if let s = w.stepsToday { out.append("Schritte heute: \(s)") }
        // 7 Tage
        var lines: [String] = []
        let nights = w.history.sleepHours(from: Date().addingTimeInterval(-9 * 86_400))
        for i in (0..<7).reversed() {
            let day = cal.date(byAdding: .day, value: -i, to: cal.startOfDay(for: Date()))!
            let steps = w.history.steps(on: day)
            // Fehlt etwas, soll der Coach nicht „0 Stunden geschlafen“ daraus machen
            let sleep = nights[day].map { String(format: "%.1f h Schlaf", $0) } ?? "Schlaf nicht gemessen"
            let kcal = n.totals(on: day).kcal
            lines.append("\(day.formatted(.dateTime.weekday(.abbreviated).day().month())): \(steps) Schritte, \(sleep), " + (kcal > 0 ? "\(Int(kcal.rounded())) kcal gegessen" : "kein Essen eingetragen"))
        }
        out.append("Letzte 7 Tage:\n" + lines.joined(separator: "\n"))
        let recent = WorkoutLog.all().filter { $0.start > cal.startOfDay(for: Date()).addingTimeInterval(-14 * 86_400) }
        if !recent.isEmpty {
            out.append("Trainings letzte 14 Tage: " + recent.suffix(20).map { "\($0.start.formatted(.dateTime.day().month().locale(german))) \(Sports.by($0.kind).name) \(Int($0.seconds / 60)) min" }.joined(separator: "; "))
        }
        let t = n.totals(on: Date())
        out.append(String(format: "Heute gegessen: %.0f kcal, Protein %.0f g (Ziel %.0f g), KH %.0f g, Fett %.0f g, Wasser %.0f ml", t.kcal, t.protein, n.proteinGoal, t.carbs, t.fat, n.waterMl(on: Date())))
        let b = Badges.shared
        out.append("Serien: Training \(b.streak(.workout)) Tage, Schrittziel \(b.streak(.steps)), Wasser \(b.streak(.water)), Schlaf 7h+ \(b.streak(.sleep))")
        if let p = Plans.shared.active {
            out.append("Trainingsplan: \(p.name), \(Int(Plans.shared.progress(p) * 100)) % erledigt" + (Plans.shared.next.map { ", nächste Einheit: \($0.title) – \($0.detail)" } ?? ""))
        }
        let lifts = StrengthLog.shared.sets.filter { $0.date > Date().addingTimeInterval(-14 * 86_400) }
        if !lifts.isEmpty {
            let byEx = Dictionary(grouping: lifts, by: \.exercise).map { ex, s -> String in
                let kg = s.map(\.kg).max() ?? 0, best = kg > 0 ? String(format: "%.1f kg", kg) : LiftRules.short(LiftRules.kind(ex), s.map(\.work)) ?? "0"
                return "\(Catalog.exercise(ex).name): bestes \(best), \(s.count) Sätze"
            }
            out.append("Krafttraining letzte 14 Tage: " + byEx.joined(separator: "; "))
        }
        if let f = Fasting.shared.start { out.append("Fastet gerade seit \(Int(Date().timeIntervalSince(f) / 3600)) h (Plan \(Fasting.shared.hours) h)") }
        return out.joined(separator: "\n")
    }
}


/// Coach-Verlauf außerhalb der Ansicht: eine Antwort geht nicht verloren, wenn man die Seite wechselt
@MainActor
final class CoachStore: ObservableObject {
    static let shared = CoachStore()
    @Published var messages: [CoachMessage] = Storage.load("coach.json", as: [CoachMessage].self) ?? []
    @Published var sending = false
    @Published var error = ""

    func save() { Storage.save(Array(messages.suffix(60)), "coach.json") }

    func send(_ q: String, context: String) {
        let text = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        error = ""
        messages.append(CoachMessage(role: "user", text: text)); save()
        sending = true
        let history = messages.suffix(12).map { (role: $0.role, text: $0.text) }
        Task {
            defer { sending = false }
            do {
                let reply = try await Cloud.shared.coach(messages: history, context: context)
                messages.append(CoachMessage(role: "assistant", text: reply)); save()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
