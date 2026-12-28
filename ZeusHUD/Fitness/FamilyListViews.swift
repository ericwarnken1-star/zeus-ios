import SwiftUI

// Gemeinsame Einkaufsliste: Ansicht beim Einkaufen und die Seite zum Einladen (Android: ui/FamilyListScreens.kt, Web: js/ui-familie.js)

private let mineText = "Meine Einkaufsliste dazulegen"

/// Vorrat und Angebot als Hinweis unter einer Zutat
@MainActor func shopHint(_ name: String) -> String {
    let have = Pantry.has(name, Pantry.shared.state).map { $0.amount.isEmpty ? "Noch im Vorrat" : "Noch im Vorrat: \($0.amount)" }
    return [have, Offers.best(name, Offers.shared.list).map { Offers.line($0) }].compactMap { $0 }.joined(separator: "\n")
}

private extension View {
    /// Fragt regelmäßig nach Neuem, solange die Seite zu sehen ist
    @MainActor func followFamily(every seconds: Double) -> some View {
        task {
            while !Task.isCancelled && !Screenshots.active {
                if FamilyList.shared.state.on { await FamilyList.shared.sync().value }
                try? await Task.sleep(nanoseconds: UInt64((FamilyList.shared.failed ? 10 : seconds) * 1_000_000_000))
            }
        }
    }
}

private struct FamilyOffline: View {
    @ObservedObject private var family = FamilyList.shared
    var body: some View {
        if family.failed { MealNote(text: "Gerade keine Verbindung zum Server. Du kannst weiter abhaken, die anderen sehen es, sobald die Verbindung wieder da ist.", color: Palette.amber, size: 15) }
    }
}

/// Die gemeinsame Liste beim Einkaufen
struct FamilyShopping: View {
    @ObservedObject private var family = FamilyList.shared
    @ObservedObject private var offers = Offers.shared
    @ObservedObject private var pantry = Pantry.shared
    @Environment(\.palette) private var pal

    var body: some View {
        let s = family.state, rows = family.rows, open = rows.filter { !$0.done }.count, others = s.others.map(\.name)
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                Text(rows.isEmpty ? "Noch nichts auf der Liste" : open == 0 ? "Alles erledigt" : "Noch \(open) von \(rows.count)").font(HUDFont.display(19)).foregroundColor(Palette.text)
                if !rows.isEmpty { ValueBar(fraction: Double(rows.count - open) / Double(rows.count), color: Hue.of(Hue.food, pal), height: 8) }
                MealNote(text: others.isEmpty ? "Noch ist niemand dabei. Schick deiner Familie den Code." : "Gemeinsam mit \(FamilyRules.names(others))", size: 15)
                FamilyOffline()
                Button(others.isEmpty ? "Familie einladen" : "Liste verwalten") { Router.shared.open(.familie) }.buttonStyle(HUDButtonStyle(filled: others.isEmpty))
            }
        }
        .followFamily(every: 3)
        ShopAdd(hint: "Für alle: Milch, Brot …", names: rows.filter { !$0.done }.map(\.name)) { family.add($0) }
        ShopShelves(rows: rows, note: { r in item(r).map { note($0, s) } ?? "" }, check: { r in if let x = item(r) { family.check(x); AutoStock.tick(family.stockKey(x.id), r) } }, remove: { r in { remove(r) } }) { done in
            Button("Erledigtes entfernen (\(done.count))") { Router.shared.flash("Erledigtes entfernt", undo: family.remove(done.compactMap { item($0) })) }.buttonStyle(HUDButtonStyle()).padding(.top, 8)
        }
    }

    private func item(_ r: ShopRow) -> FamilyItem? { family.state.view.first { $0.id == r.id } }

    private func remove(_ r: ShopRow) {
        guard let x = item(r) else { return }
        let often = MealPlans.shared.often, back = family.remove([x])
        if !x.done, x.by == family.state.uid, x.amount.isEmpty { MealPlans.shared.often = Everyday.unbought(often, x.name) }
        Router.shared.flash("\(x.name) entfernt") { back(); MealPlans.shared.often = often }
    }

    private func note(_ x: FamilyItem, _ s: FamilyState) -> String {
        func who(_ id: String?) -> String? { s.others.first { $0.id == id }?.name }
        if x.done { return who(x.done_by).map { "Abgehakt von \($0)" } ?? "" }
        return [who(x.by).map { "Von \($0)" } ?? "", shopHint(Everyday.entry(x.name).name)].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

/// Seite „Gemeinsame Liste“: anlegen, einladen, beitreten, wer dabei ist
struct FamilyView: View {
    @ObservedObject private var family = FamilyList.shared
    var body: some View {
        MealPage(title: "Gemeinsame Liste") {
            if family.state.on { FamilyInside() } else { FamilyOutside() }
            MealNote(text: "Zutat, Menge und dein Name liegen dann auf dem DigiFit-Server. Sehen kann sie nur, wer in der Liste ist. Warum etwas daraufsteht, zum Beispiel ein Rezept oder eine Unverträglichkeit, geht nicht mit.", size: 13)
        }
        .followFamily(every: 5)
        .onAppear { family.msg = ""; family.probe() }
    }
}

private struct MineToggle: View {
    @Binding var on: Bool
    @Environment(\.palette) private var pal
    var body: some View { Toggle(isOn: $on) { Text(mineText).font(HUDFont.body(16)).foregroundColor(Palette.text) }.tint(pal.accent) }
}

private struct FamilyOutside: View {
    @ObservedObject private var family = FamilyList.shared
    @ObservedObject private var cloud = Cloud.shared
    @State private var typed: String?
    @State private var input = ""
    @State private var found: [String]?
    @State private var withMine = true
    @State private var joinMine = false

    private var name: String { typed ?? cloud.profile?.display_name ?? cloud.profile?.username ?? "" }
    private var code: String { FamilyRules.code(input) }

    var body: some View {
        MealNote(text: "Eine Liste für alle: Jeder schreibt dazu, jeder hakt ab, und die anderen sehen es nach wenigen Sekunden. Das ist kostenlos. Jeder braucht nur ein DigiFit-Konto.", size: 15)
        if family.ready == false {
            MealNote(text: "Gemeinsame Listen sind auf dem Server gerade noch nicht freigeschaltet. Bitte versuch es später noch einmal.", color: Palette.amber, size: 15)
        } else if !cloud.loggedIn && !Screenshots.active {
            Button("Anmelden oder Konto erstellen") { Router.shared.open(.konto) }.buttonStyle(HUDButtonStyle(filled: true))
        } else {
            TextField("Dein Name für die anderen", text: Binding(get: { name }, set: { typed = String($0.prefix(24)) })).textFieldStyle(HUDFieldStyle()).textContentType(.givenName).submitLabel(.done)
            if !family.msg.isEmpty { MealNote(text: family.msg, color: Palette.amber, size: 15) }
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Neue Liste anlegen").font(HUDFont.display(18)).foregroundColor(Palette.text)
                    MineToggle(on: $withMine)
                    MealNote(text: "Wochenplan, Rezepte und deine eigenen Einträge stehen dann mit auf der gemeinsamen Liste.")
                    Button("Liste anlegen und einladen") { named { family.start(name: $0, mine: withMine) } }.buttonStyle(HUDButtonStyle(filled: true)).disabled(family.busy)
                }
            }
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Du hast einen Code?").font(HUDFont.display(18)).foregroundColor(Palette.text)
                    TextField("Code, zum Beispiel ABCD-EFGH", text: $input).textFieldStyle(HUDFieldStyle()).textInputAutocapitalization(.characters).autocorrectionDisabled().submitLabel(.done).onSubmit(look)
                        .onChange(of: input) { _ in found = nil }
                    if let found {
                        MealNote(text: "Das ist die Liste von \(FamilyRules.names(found)).", color: Palette.text, size: 15)
                        MineToggle(on: $joinMine)
                        Button("Beitreten") { named { family.join(code, name: $0, mine: joinMine) } }.buttonStyle(HUDButtonStyle(filled: true)).disabled(family.busy)
                    } else {
                        Button("Code prüfen", action: look).buttonStyle(HUDButtonStyle()).disabled(code.isEmpty || family.busy)
                    }
                }
            }
        }
    }

    private func look() { if !code.isEmpty { family.look(code) { found = $0 } } }
    private func named(_ then: (String) -> Void) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { family.msg = "Schreib zuerst deinen Namen dazu, damit die anderen wissen, wer du bist." } else { then(n) }
    }
}

private struct FamilyInside: View {
    @ObservedObject private var family = FamilyList.shared

    var body: some View {
        let s = family.state, owner = s.me?.owner == true
        if !family.msg.isEmpty { MealNote(text: family.msg, color: Palette.amber, size: 15) }
        FamilyOffline()
        Panel {
            VStack(alignment: .leading, spacing: 0) {
                Label2(text: "Wer dabei ist")
                ForEach(s.members) { m in
                    HStack(spacing: 4) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.id == s.uid ? "\(m.name) (du)" : m.name).font(HUDFont.body(17)).foregroundColor(Palette.text)
                            if m.owner { Text("Hat die Liste angelegt").font(HUDFont.body(13)).foregroundColor(Palette.dim) }
                        }
                        Spacer(minLength: 8)
                        if m.id != s.uid {
                            ReportMenu(kind: "user", targetID: m.id, user: m.id).frame(width: 44, height: 44)
                            if owner {
                                AskButton(title: "\(m.name) entfernen?", text: "\(m.name) sieht die Liste dann nicht mehr. Die Einträge von \(m.name) verschwinden mit.", yes: "Entfernen") { family.kick(m.id) } label: {
                                    Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim).frame(width: 44, height: 44).contentShape(Rectangle())
                                }
                                .buttonStyle(PressScale()).accessibilityLabel("\(m.name) entfernen")
                            }
                        }
                    }
                    .frame(minHeight: 48)
                }
            }
        }
        if !owner {
            if let boss = s.members.first(where: \.owner) { MealNote(text: "Neue Leute einladen kann nur \(boss.name).", size: 15) }
        } else if s.members.count >= 8 {
            MealNote(text: "Mehr als 8 Personen passen nicht in eine Liste.", size: 15)
        } else {
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    Label2(text: "Einladen")
                    if let code = s.code {
                        Text(FamilyRules.show(code)).font(HUDFont.display(30)).tracking(2).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.6).textSelection(.enabled)
                        MealNote(text: "Gilt bis \(family.untilText). Wer den Code hat, kann beitreten.", size: 15)
                        ShareLink(item: family.inviteText) { Text("Einladung verschicken") }.buttonStyle(HUDButtonStyle(filled: true))
                        Button("Neuer Code") { family.newCode(true) }.buttonStyle(HUDButtonStyle()).disabled(family.busy)
                    } else {
                        Button("Jemanden einladen") { family.newCode(false) }.buttonStyle(HUDButtonStyle(filled: true)).disabled(family.busy)
                    }
                }
            }
        }
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                MineToggle(on: $family.mine)
                MealNote(text: "Wochenplan, Rezepte und deine eigenen Einträge stehen dann mit auf der gemeinsamen Liste. Hakt jemand etwas davon ab, ist es auch bei dir abgehakt.")
            }
        }
        Button("Zur Einkaufsliste") { Router.shared.open(.einkauf) }.buttonStyle(HUDButtonStyle())
        AskButton(title: "Liste verlassen?",
                  text: (s.members.count < 2 ? "Außer dir ist niemand dabei. Die gemeinsame Liste wird gelöscht. " : "Deine Einträge verschwinden bei den anderen. ") + "Was du dort selbst eingetragen hast und noch fehlt, kommt auf deine eigene Liste.",
                  yes: "Verlassen") { family.leave() } label: { Text("Liste verlassen") }
            .buttonStyle(HUDButtonStyle()).disabled(family.busy)
    }
}
