import SwiftUI

// Entdecken: Suche in der Nähe, Ideen und Merkliste (Android: ui/DiscoverScreens.kt)

private func groupSymbol(_ id: String) -> String {
    switch id {
    case "arzt": return "stethoscope"
    case "physio": return "figure.flexibility"
    case "fitness": return "dumbbell.fill"
    case "sport": return "sportscourt.fill"
    case "ausflug": return "map.fill"
    default: return "paintpalette.fill"
    }
}
private func groupColor(_ id: String) -> Color {
    switch id {
    case "arzt": return Hue.pulse
    case "physio": return Hue.breath
    case "fitness": return Hue.training
    case "sport": return Hue.steps
    case "ausflug": return Hue.distance
    default: return Hue.stress
    }
}
private func count(_ n: Int) -> String { n.formatted(.number.locale(german)) }

struct DiscoverView: View {
    @State private var tab = Screenshots.active ? UserDefaults.standard.integer(forKey: "entdecken.tab") : 0
    @State private var query = Screenshots.active ? UserDefaults.standard.string(forKey: "entdecken.suche") ?? "" : ""
    @State private var group = Screenshots.active ? UserDefaults.standard.string(forKey: "entdecken.gruppe") ?? "" : ""
    @State private var place: Place?
    @State private var edit: Wish?
    @ObservedObject private var wishes = Wishes.shared
    @Environment(\.palette) private var pal

    var body: some View {
        let open = wishes.list.filter { !$0.done }.count
        MealPage(title: "Entdecken", photo: .entdecken) {
            Segmented(options: [(0, "Suchen"), (1, "Ideen"), (2, open == 0 ? "Merkliste" : "Merkliste (\(open))")], selection: $tab)
            switch tab {
            case 0: SearchTab(query: $query, group: $group) { place = $0 }
            case 1: IdeasTab(search: search)
            default: WishTab(tab: $tab, open: { place = $0 }, edit: { edit = $0 })
            }
        }
        .sheet(item: $place) { PlaceView(place: $0).environment(\.palette, pal) }
        .sheet(item: $edit) { WishEditor(wish: $0, search: search).environment(\.palette, pal) }
    }

    private func search(_ q: String) { query = q; group = ""; tab = 0 }
}

// MARK: - Suchen

private struct SearchTab: View {
    @Binding var query: String
    @Binding var group: String
    let open: (Place) -> Void
    @ObservedObject private var nearby = Nearby.shared
    @StateObject private var loc = OneShotLocation()
    @State private var kind: Int?
    /// Nur was gerade geöffnet hat
    @State private var now = false
    @State private var shown = 20
    @State private var found = Found()
    /// Wartet noch auf den Standort
    @State private var asked = false

    /// Treffer und die Arten, die es hier gibt, die häufigsten zuerst
    private struct Found { var ask: Ask?; var hits: [Spot] = []; var kinds: [Int] = []; var timed = false }
    private struct Ask: Hashable { let query: String; let group: String; let kind: Int?; let now: Bool; let loaded: Nearby.Search? }
    private var start: Bool { group.isEmpty && query.trimmingCharacters(in: .whitespaces).isEmpty }
    private var ask: Ask { Ask(query: query, group: group, kind: kind, now: now, loaded: nearby.loaded) }

    var body: some View {
        input
            .task(id: "\(nearby.place.plz) \(nearby.gps)") { await nearby.look() }
            .task(id: nearby.search) { await nearby.load() }
            .task(id: ask) { await find() }
            .onChange(of: group) { _ in kind = nil; shown = 20 }
            .onChange(of: query) { _ in shown = 20 }
            .onChange(of: kind) { _ in shown = 20 }
            .onChange(of: now) { _ in shown = 20 }
            .onReceive(loc.$coord) { c in if asked, let c { asked = false; nearby.located(.init(lat: c.latitude, lon: c.longitude)) } }
            .onReceive(loc.$failed) { f in if asked, f { asked = false; nearby.note = "Kein Standort. Erlaube ihn in den iPhone-Einstellungen oder gib deine PLZ ein." } }
        if start { groups } else { results }
    }

    private var input: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                TextField("Was suchst du? Z. B. Zahnarzt", text: Binding(get: { query }, set: { query = String($0.prefix(60)) }))
                    .textFieldStyle(HUDFieldStyle()).submitLabel(.search).autocorrectionDisabled()
                HStack(spacing: 10) {
                    TextField(nearby.gps ? "Dein Standort" : "Deine PLZ", text: Binding(get: { nearby.gps ? "" : nearby.place.plz }, set: { typed($0) }))
                        .textFieldStyle(HUDFieldStyle()).keyboardType(.numberPad)
                    Button("Standort") {
                        hideKeyboard()
                        asked = true; nearby.note = "Ich suche deinen Standort …"
                        loc.fresh()
                    }
                    .buttonStyle(HUDButtonStyle(active: nearby.gps))
                }
                Segmented(options: [5, 10, 25, 50].map { ($0, "\($0) km") }, selection: $nearby.place.km)
                if nearby.note.isEmpty { MealNote(text: "Deine Suche und dein Standort bleiben auf dem iPhone.", size: 13) }
                else { MealNote(text: nearby.note, color: Palette.amber, size: 15) }
            }
        }
        .onAppear {
            if Screenshots.active, let p = UserDefaults.standard.string(forKey: "entdecken.plz") { nearby.typed(p) }
            else if nearby.place.plz.isEmpty { nearby.place.plz = Offers.shared.prefs.plz }
        }
    }

    private func typed(_ s: String) {
        let p = String(s.filter { $0.isASCII && $0.isNumber }.prefix(5))
        // Das leere Feld beim Standort meldet sich auch ohne Eingabe
        if nearby.gps && p.isEmpty { return }
        asked = false
        if p != nearby.place.plz || nearby.gps { nearby.typed(p) }
        if p.count == 5 { hideKeyboard() }
    }

    @ViewBuilder private var groups: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
            ForEach(Discover.catalogue.gruppen, id: \.id) { g in ToolTile(symbol: groupSymbol(g.id), color: groupColor(g.id), text: g.titel) { group = g.id } }
        }
        if nearby.center == nil {
            if nearby.note.isEmpty { MealNote(text: "Gib deine PLZ ein oder tippe auf „Standort“, dann zeige ich dir, was es in der Nähe gibt.", size: 15) }
        } else {
            if !nearby.busy { MealNote(text: "\(count(nearby.spots.count)) Orte im Umkreis von \(nearby.place.km) km") }
            SourceNote()
        }
    }

    @ViewBuilder private var results: some View {
        chips {
            Chip(text: "Alles", on: group.isEmpty) { group = "" }
            ForEach(Discover.catalogue.gruppen, id: \.id) { g in Chip(text: g.titel, on: g.id == group, color: groupColor(g.id)) { group = g.id == group ? "" : g.id } }
        }
        if group == "arzt" { MealNote(text: "Im Notfall wähle die 112. Praxis zu? Dann hilft die 116117.", color: Palette.text, size: 15) }
        if nearby.center == nil {
            if nearby.note.isEmpty { MealNote(text: "Gib oben deine PLZ ein oder tippe auf „Standort“.", color: Palette.amber, size: 15) }
        } else {
            if found.kinds.count > 1 || found.timed || now {
                chips {
                    if found.timed || now { Chip(text: "Jetzt geöffnet", on: now, color: Palette.green) { now.toggle() } }
                    ForEach(found.kinds.count > 1 ? found.kinds : [], id: \.self) { k in Chip(text: Discover.catalogue.arten[k].titel, on: k == kind, color: groupColor(group)) { kind = k == kind ? nil : k } }
                }
            }
            if nearby.busy || found.ask?.loaded != nearby.loaded { MealNote(text: "Ich suche …", size: 15) } else { list }
            if group == "arzt" { DoctorHelp() }
            SourceNote()
        }
    }

    @ViewBuilder private var list: some View {
        let n = found.hits.count
        if n == 0 {
            MealNote(text: "Im Umkreis von \(nearby.place.km) km " + (now ? "hat dazu gerade nichts geöffnet, soweit Zeiten eingetragen sind." : "ist dazu nichts eingetragen."), size: 15)
            if now { Button("Auch geschlossene zeigen") { now = false }.buttonStyle(HUDButtonStyle()) }
            if nearby.place.km < 50 { Button("Bis 50 km suchen") { nearby.place.km = 50 }.buttonStyle(HUDButtonStyle()) }
        } else {
            MealNote(text: (n == 1 ? "1 Treffer" : "\(count(n)) Treffer, der nächste zuerst") + (nearby.gps ? "" : ". Gemessen ab der Mitte von \(nearby.place.plz)."))
            if now { MealNote(text: "Orte ohne eingetragene Zeiten sind ausgeblendet.") }
            Panel { VStack(alignment: .leading, spacing: 0) { ForEach(found.hits.prefix(shown)) { s in SpotRow(spot: s, group: group, kind: kind) { open(s.place) } } } }
            if n > shown { Button("Mehr zeigen") { shown += 20 }.buttonStyle(HUDButtonStyle()) }
        }
    }

    private func chips<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { c() } }
    }

    private func find() async {
        let a = ask, spots = nearby.spots
        guard a.loaded != nil, !start else { return }
        let f = await Task.detached(priority: .userInitiated) { () -> Found in
            let all = Discover.find(spots, a.query, group: a.group)
            var n: [Int: Int] = [:]
            if !a.group.isEmpty { for s in all { for k in s.kinds where Discover.catalogue.arten[k].gruppe == a.group { n[k, default: 0] += 1 } } }
            var hits = a.kind == nil ? all : all.filter { $0.kinds.contains(a.kind!) }
            if a.now { let t = Date(); hits = hits.filter { OpenHours.status($0.place.hours, now: t)?.open == true } }
            return Found(ask: a, hits: hits, kinds: n.keys.sorted { (n[$1]!, $0) < (n[$0]!, $1) }, timed: all.contains { !$0.place.hours.isEmpty })
        }.value
        if !Task.isCancelled { found = f }
    }
}

private struct DoctorHelp: View {
    @Environment(\.openURL) private var openURL
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                MealNote(text: "Abends, nachts und am Wochenende hilft der ärztliche Bereitschaftsdienst unter 116117. Dort gibt es auch Termine bei Fachärzten.", color: Palette.text, size: 15)
                HStack(spacing: 10) {
                    Button("116117 anrufen") { openURL(URL(string: "tel:116117")!) }.buttonStyle(HUDButtonStyle())
                    Button("Termin online") { openURL(URL(string: "https://www.116117.de")!) }.buttonStyle(HUDButtonStyle())
                }
            }
        }
    }
}

private struct SourceNote: View {
    @Environment(\.openURL) private var openURL
    var body: some View {
        let day = IsoDay.noon(Discover.catalogue.stand).formatted(.dateTime.day().month(.defaultDigits).year().locale(german))
        VStack(alignment: .leading, spacing: 0) {
            MealNote(text: "Freiwillige tragen diese Orte ein, manches fehlt oder ist veraltet. Ruf am besten vorher an.", size: 13)
            Button { openURL(URL(string: "https://www.openstreetmap.org/copyright")!) } label: { MealNote(text: "Stand \(day), © OpenStreetMap-Mitwirkende", size: 13).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
        }
    }
}

private struct SpotRow: View {
    let spot: Spot
    let group: String
    let kind: Int?
    let open: () -> Void
    var body: some View {
        let p = spot.place, arten = Discover.catalogue.arten
        // Zuerst die Art nennen, nach der gerade gesucht wird
        let first = spot.kinds.filter { $0 == kind || (kind == nil && arten[$0].gruppe == group) }
        let names = (first + spot.kinds.filter { !first.contains($0) }).map { arten[$0].titel }
        HStack(spacing: 4) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.title).font(HUDFont.body(16, bold: true)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
                    MealNote(text: ([Discover.kmText(spot.km)] + names.prefix(2).filter { $0 != p.title }).joined(separator: " · "))
                    if !p.address.isEmpty { MealNote(text: p.address, size: 13) }
                    if let s = OpenHours.status(p.hours) { MealNote(text: s.text, color: s.open ? Palette.green : Palette.dim, size: 13) }
                }
                .multilineTextAlignment(.leading).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityHint("Öffnen")
            PlaceMark(place: p)
        }
    }
}

/// Lesezeichen: merken oder wieder von der Liste nehmen
private struct PlaceMark: View {
    let place: Place
    @ObservedObject private var wishes = Wishes.shared
    var body: some View {
        let w = wishes.of(place)
        Mark(on: w != nil, what: place.title) {
            if let w { drop(w) } else { wishes.add(Wish(title: place.title, text: place.kind, place: place)); Router.shared.flash("Steht auf deiner Merkliste") }
        }
    }
}

private struct Mark: View {
    let on: Bool
    let what: String
    let action: () -> Void
    @Environment(\.palette) private var pal
    var body: some View {
        Button(action: action) {
            Image(systemName: on ? "bookmark.fill" : "bookmark").font(.system(size: 20, weight: .semibold)).foregroundColor(on ? pal.accent : Palette.dim).frame(width: 48, height: 48).contentShape(Rectangle())
        }
        .buttonStyle(SoftPress()).accessibilityLabel("\(what) merken").accessibilityAddTraits(on ? .isSelected : [])
    }
}

@MainActor private func drop(_ w: Wish) {
    let before = Wishes.shared.list
    Wishes.shared.remove(w)
    Router.shared.flash("Von der Merkliste genommen") { Wishes.shared.set(before) }
}

// MARK: - Ein Ort

struct PlaceView: View {
    let place: Place
    @ObservedObject private var wishes = Wishes.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private func go(_ s: String) { if let u = URL(string: s) { openURL(u) } }

    var body: some View {
        let p = place, wish = wishes.of(p)
        MealPage(title: p.kind) {
            Panel {
                VStack(alignment: .leading, spacing: 6) {
                    Text(p.title).font(HUDFont.display(22)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
                    MealNote(text: p.address.isEmpty ? "Keine Adresse eingetragen, die Karte zeigt die Stelle." : p.address, color: Palette.text, size: 16)
                    if !p.phone.isEmpty { MealNote(text: p.phone, size: 16) }
                }
                .textSelection(.enabled)
            }
            if !p.hours.isEmpty {
                Panel {
                    VStack(alignment: .leading, spacing: 4) {
                        Label2(text: "Öffnungszeiten")
                        if let s = OpenHours.status(p.hours) { MealNote(text: s.text, color: s.open ? Palette.green : Palette.dim, size: 17) }
                        ForEach(p.hours.components(separatedBy: "; "), id: \.self) { MealNote(text: $0, color: Palette.text, size: 16) }
                    }
                }
            }
            Button(wish == nil ? "Auf die Merkliste" : "Von der Merkliste nehmen") {
                if let wish { drop(wish) } else { wishes.add(Wish(title: p.title, text: p.kind, place: p)) }
            }
            .buttonStyle(HUDButtonStyle(filled: wish == nil))
            if !p.phone.isEmpty { Button("Anrufen") { go("tel:" + p.phone.filter { ($0.isASCII && $0.isNumber) || $0 == "+" }) }.buttonStyle(HUDButtonStyle()) }
            Button("Auf der Karte zeigen") { map() }.buttonStyle(HUDButtonStyle())
            if !p.url.isEmpty { Button("Webseite öffnen") { go(p.url) }.buttonStyle(HUDButtonStyle()) }
            if let wish {
                Panel {
                    VStack(alignment: .leading, spacing: 10) {
                        Label2(text: "Deine Notiz")
                        NoteField(hint: "Z. B. Probestunde ausmachen", text: Binding(get: { wish.note }, set: { var w = wish; w.note = $0; wishes.put(w) }))
                    }
                }
            }
            SourceNote()
            Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle())
        }
        .flashBar()
    }

    private func map() {
        var c = URLComponents(string: "https://maps.apple.com/")!
        c.queryItems = [URLQueryItem(name: "ll", value: "\(place.lat),\(place.lon)"), URLQueryItem(name: "q", value: place.title)]
        if let u = c.url { openURL(u) }
    }
}

private struct NoteField: View {
    let hint: String
    @Binding var text: String
    var body: some View {
        TextField(hint, text: Binding(get: { text }, set: { text = String($0.prefix(300)) }), axis: .vertical).lineLimit(3...6).textFieldStyle(HUDFieldStyle())
    }
}

// MARK: - Ideen

private struct IdeasTab: View {
    let search: (String) -> Void
    @State private var mood = ""
    @ObservedObject private var wishes = Wishes.shared
    @Environment(\.palette) private var pal

    var body: some View {
        let c = Discover.catalogue
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(text: "Alle", on: mood.isEmpty) { mood = "" }
                ForEach(c.stimmung, id: \.id) { m in Chip(text: m.titel, on: m.id == mood) { mood = m.id == mood ? "" : m.id } }
            }
        }
        ForEach(c.ideen.filter { mood.isEmpty || $0.tags.contains(mood) }, id: \.titel) { i in card(i) }
    }

    private func card(_ i: Catalogue.Idea) -> some View {
        let w = wishes.of(i)
        return Panel {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(i.titel).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
                        MealNote(text: i.text, size: 15)
                    }
                    Spacer(minLength: 0)
                    Mark(on: w != nil, what: i.titel) {
                        if let w { drop(w) } else { wishes.add(Wish(title: i.titel, text: i.text, search: i.suche)); Router.shared.flash("Steht auf deiner Merkliste") }
                    }
                }
                if !i.suche.isEmpty {
                    Button { search(i.suche) } label: { Text("In der Nähe suchen").font(HUDFont.body(15, bold: true)).foregroundColor(pal.accent).frame(minHeight: 44).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityHint(i.titel)
                }
            }
        }
    }
}

// MARK: - Merkliste

private struct WishTab: View {
    @Binding var tab: Int
    let open: (Place) -> Void
    let edit: (Wish) -> Void
    @ObservedObject private var wishes = Wishes.shared
    @Environment(\.palette) private var pal
    @State private var text = ""

    var body: some View {
        Panel {
            HStack(spacing: 10) {
                TextField("Was möchtest du machen?", text: Binding(get: { text }, set: { text = String($0.prefix(80)) })).textFieldStyle(HUDFieldStyle()).submitLabel(.done).onSubmit(add)
                Button(action: add) {
                    Image(systemName: "plus").font(.system(size: 19, weight: .semibold)).foregroundColor(pal.onAccent).frame(width: 46, height: 46).background(Circle().fill(pal.accent))
                }
                .buttonStyle(SoftPress()).accessibilityLabel("Eintrag hinzufügen")
            }
        }
        if wishes.list.isEmpty {
            MealNote(text: "Hier sammelst du, was du machen möchtest. Merke dir Orte aus der Suche, nimm eine Idee oder schreib selbst etwas auf.", size: 15)
            HStack(spacing: 10) {
                Button("Suchen") { tab = 0 }.buttonStyle(HUDButtonStyle())
                Button("Ideen") { tab = 1 }.buttonStyle(HUDButtonStyle())
            }
        }
        section("Möchte ich machen", wishes.list.filter { !$0.done })
        section("Schon gemacht", wishes.list.filter(\.done))
        if !wishes.list.isEmpty { MealNote(text: "Deine Merkliste bleibt auf diesem iPhone.", size: 13) }
    }

    private func add() {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return }
        wishes.add(Wish(title: s)); text = ""
        hideKeyboard()
    }

    @ViewBuilder private func section(_ title: String, _ l: [Wish]) -> some View {
        if !l.isEmpty {
            SectionTitle(text: title)
            Panel { VStack(alignment: .leading, spacing: 0) { ForEach(l) { w in WishRow(w: w) { if let p = w.place { open(p) } else { edit(w) } } } } }
        }
    }
}

private struct WishRow: View {
    let w: Wish
    let open: () -> Void
    @Environment(\.palette) private var pal
    var body: some View {
        let sub = (w.place.map { [w.text == w.title ? "" : w.text, $0.address] } ?? [w.text]).filter { !$0.isEmpty }.joined(separator: " · ")
        HStack(spacing: 4) {
            Button {
                var n = w; n.done.toggle()
                Wishes.shared.put(n)
                if n.done { Router.shared.flash("Geschafft: \(w.title)") { Wishes.shared.put(w) } }
            } label: {
                Image(systemName: w.done ? "checkmark.circle.fill" : "circle").font(.system(size: 25)).foregroundColor(w.done ? pal.accent : Palette.dim).frame(width: 40, height: 48, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(SoftPress()).accessibilityLabel("\(w.title) gemacht").accessibilityAddTraits(w.done ? .isSelected : [])
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(w.title).font(HUDFont.body(16, bold: true)).foregroundColor(w.done ? Palette.dim : Palette.text).strikethrough(w.done).fixedSize(horizontal: false, vertical: true)
                    if !sub.isEmpty { MealNote(text: sub) }
                    if !w.note.isEmpty { MealNote(text: w.note, color: Palette.text) }
                }
                .multilineTextAlignment(.leading).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityHint("Öffnen")
            DeleteCross("\(w.title) entfernen") { drop(w) }
        }
    }
}

/// Idee oder eigener Eintrag: Name und Notiz ändern, passende Orte suchen
private struct WishEditor: View {
    @State private var w: Wish
    let search: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    init(wish: Wish, search: @escaping (String) -> Void) { _w = State(initialValue: wish); self.search = search }

    private var name: String { w.title.trimmingCharacters(in: .whitespacesAndNewlines) }
    @MainActor private func keep() { if !name.isEmpty { var n = w; n.title = name; Wishes.shared.put(n) } }

    var body: some View {
        MealPage(title: "Eintrag ändern") {
            Panel {
                VStack(alignment: .leading, spacing: 12) {
                    TextField("Was?", text: Binding(get: { w.title }, set: { w.title = String($0.prefix(80)) })).textFieldStyle(HUDFieldStyle()).submitLabel(.done)
                    NoteField(hint: "Notiz, z. B. mit wem oder wann", text: $w.note)
                    Button("In der Nähe suchen") { keep(); dismiss(); search(w.search.isEmpty ? name : w.search) }.buttonStyle(HUDButtonStyle())
                }
            }
            HStack(spacing: 10) {
                Button("Abbrechen") { dismiss() }.buttonStyle(HUDButtonStyle())
                Button("Speichern") { keep(); dismiss() }.buttonStyle(HUDButtonStyle(filled: true)).disabled(name.isEmpty)
            }
        }
    }
}
