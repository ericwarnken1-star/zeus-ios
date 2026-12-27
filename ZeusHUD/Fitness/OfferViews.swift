import PhotosUI
import SwiftUI

// Supermarkt-Angebote: Märkte zur PLZ wählen, Prospekt lesen lassen, sehen wo was günstiger ist (Android: ui/PantryScreens.kt)

/// Vor dem Foto nach Anmeldung und Zustimmung fragen, damit es danach nicht verloren ist
@MainActor func needAI(_ then: () -> Void) { needLogin { if Consent.shared.allowsAI() { then() } } }

extension LabPhoto {
    /// Verkleinertes JPEG für den Server
    static func jpeg(_ image: UIImage, side: CGFloat = 2200) async -> Data? {
        await Task.detached(priority: .userInitiated) { upright(image, side)?.jpegData(compressionQuality: 0.8) }.value
    }
    /// Der ganze Text auf dem Foto, eine Zeile je Textstück
    static func text(_ image: UIImage) async -> String {
        await Task.detached(priority: .userInitiated) {
            guard let cg = upright(image, 3200)?.cgImage else { return "" }
            return (LabVision.words(cg) ?? []).map(\.text).joined(separator: "\n")
        }.value
    }
}

extension Binding where Value == String {
    /// Tag als Text für eine Datums-Auswahl
    @MainActor var asDate: Binding<Date> { Binding<Date>(get: { IsoDay.noon(wrappedValue) }, set: { wrappedValue = IsoDay.of($0) }) }
}

struct OffersView: View {
    @State var choose = Offers.shared.prefs.markets.isEmpty
    @ObservedObject private var offers = Offers.shared
    @ObservedObject private var plans = MealPlans.shared
    @ObservedObject private var family = FamilyList.shared
    @Environment(\.palette) private var pal
    @Environment(\.openURL) private var openURL
    @State private var camera = false
    @State private var library = false
    @State private var pending: UIImage?
    @State private var picked: PhotosPickerItem?

    var body: some View {
        MealPage(title: "Angebote") {
            if choose || offers.prefs.markets.isEmpty { MarketPicker { choose = false } }
            else if let d = offers.draft { DraftPanel(d: d) }
            else { overview }
        }
        .onAppear { offers.prune() }
        // Erst wenn die Kamera ganz zu ist, weitermachen
        .sheet(isPresented: $camera, onDismiss: { if let p = pending { pending = nil; offers.read { await LabPhoto.jpeg(p) } } }) { CameraPicker { pending = $0 }.ignoresSafeArea() }
        .photosPicker(isPresented: $library, selection: $picked, matching: .images)
        .onChange(of: picked) { item in
            guard let item else { return }
            picked = nil
            offers.read {
                guard let d = try? await item.loadTransferable(type: Data.self), let i = UIImage(data: d) else { return nil }
                return await LabPhoto.jpeg(i)
            }
        }
    }

    @ViewBuilder private var overview: some View {
        if !offers.list.isEmpty { plan }
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Deine Märkte")
                ForEach(offers.prefs.markets, id: \.self) { m in MealNote(text: m.address.isEmpty ? m.title : "\(m.title), \(m.address)", color: Palette.text, size: 16) }
                Button("Märkte ändern") { choose = true }.buttonStyle(HUDButtonStyle())
            }
        }
        scan
        if !offers.list.isEmpty {
            SectionTitle(text: "Alle Angebote")
            ForEach(offers.list.map(\.market).once().sorted { $0.abcKey < $1.abcKey }, id: \.self) { m in MarketOffers(market: m, list: offers.list.filter { $0.market == m }) }
            MealNote(text: "Die KI hat die Preise von deinem Foto abgelesen. Es gilt immer der Preis im Markt.", size: 13)
        }
    }

    @ViewBuilder private var plan: some View {
        let names = family.openNames, stops = Offers.plan(names, offers.list)
        SectionTitle(text: "Wo was kaufen")
        if stops.isEmpty { MealNote(text: names.isEmpty ? "Deine Einkaufsliste ist leer." : "Von deiner Einkaufsliste ist gerade nichts im Angebot.", size: 15) }
        ForEach(stops) { StopPanel(stop: $0, all: names.count) }
        Button("Einkaufsliste") { Router.shared.open(.einkauf) }.buttonStyle(HUDButtonStyle())
    }

    private var scan: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Text("Prospekt einlesen").font(HUDFont.display(20)).foregroundColor(Palette.text)
                MealNote(text: "Fotografiere eine Prospektseite oder nimm ein Bildschirmfoto vom Online-Prospekt. Die KI liest die Preise ab, und auf deiner Einkaufsliste steht dann, wo es was günstiger gibt.", size: 15)
                if offers.busy {
                    HStack(spacing: 10) { ProgressView().tint(pal.accent); MealNote(text: "Die KI liest den Prospekt …", color: pal.accent, size: 16) }
                }
                if !offers.error.isEmpty { MealNote(text: offers.error, color: Palette.amber, size: 15) }
                Button { needAI { camera = true } } label: { Label("Prospekt fotografieren", systemImage: "camera.fill") }.buttonStyle(HUDButtonStyle(filled: true)).disabled(offers.busy)
                Button("Aus Fotos") { needAI { library = true } }.buttonStyle(HUDButtonStyle()).disabled(offers.busy)
                ForEach(offers.brands.filter { Offers.pages[$0] != nil }, id: \.self) { b in
                    Button("Prospekt von \(b) öffnen") { if let u = Offers.pages[b].flatMap({ URL(string: $0) }) { openURL(u) } }.buttonStyle(HUDButtonStyle())
                }
            }
        }
    }
}

/// Was man in diesem Markt von der Liste mitnimmt
private struct StopPanel: View {
    let stop: Offers.Stop
    let all: Int
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                Text(stop.market).font(HUDFont.display(18)).foregroundColor(Palette.text)
                MealNote(text: "\(stop.items.count) von \(all) auf deiner Liste \(stop.items.count == 1 ? "ist" : "sind") hier im Angebot", size: 13)
                ForEach(stop.items) { i in
                    OfferRow(title: i.name, note: [i.offer.name.lowercased() == i.name.lowercased() ? "" : i.offer.name, Offers.size(i.offer), Offers.time(i.offer), i.offer.app ? Offers.appOnly : ""], offer: i.offer)
                }
            }
        }
    }
}

private struct OfferRow: View {
    let title: String
    let note: [String]
    let offer: Offer
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                MealNote(text: title, color: Palette.text, size: 16)
                MealNote(text: note.filter { !$0.isEmpty }.joined(separator: " · "), size: 13)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Offers.euro(offer.price)).font(HUDFont.display(17)).foregroundColor(Palette.text)
                if offer.old > 0 { MealNote(text: "statt \(Offers.euro(offer.old))", size: 13) }
            }
            .layoutPriority(1)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}

private struct MarketOffers: View {
    let market: String
    let list: [Offer]
    @State private var open = false
    @Environment(\.palette) private var pal

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 4) {
                Button { withAnimation(.easeOut(duration: 0.2)) { open.toggle() } } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(market).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text)
                            MealNote(text: "\(list.count) \(list.count == 1 ? "Angebot" : "Angebote"), bis \(Offers.day(list.map(\.until).max() ?? ""))", size: 13)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim).rotationEffect(.degrees(open ? 90 : 0))
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint(open ? "Angebote schließen" : "Angebote zeigen")
                if open { rows }
            }
        }
    }

    @ViewBuilder private var rows: some View {
        ForEach(list.sorted { $0.name.abcKey < $1.name.abcKey }) { o in
            let word = o.keys.first ?? o.name
            HStack(spacing: 10) {
                OfferRow(title: o.name, note: [Offers.size(o), Offers.perText(o), Offers.time(o), o.app ? Offers.appOnly : ""], offer: o)
                Button { MealPlans.shared.addOwn(word); Router.shared.flash("\(word) steht auf der Einkaufsliste") } label: {
                    Image(systemName: "plus").font(.system(size: 16, weight: .semibold)).foregroundColor(pal.accent).frame(width: 44, height: 44).background(Circle().fill(Palette.fill))
                }
                .buttonStyle(SoftPress()).accessibilityLabel("\(word) auf die Einkaufsliste")
            }
        }
        Button("Angebote von \(market) löschen") {
            let before = Offers.shared.list
            Offers.shared.remove(market: market)
            Router.shared.flash("Angebote gelöscht") { Offers.shared.putBack(before) }
        }
        .buttonStyle(HUDButtonStyle())
    }
}

/// Was die KI gelesen hat, vor dem Übernehmen
private struct DraftPanel: View {
    let d: FlyerDraft
    @ObservedObject private var offers = Offers.shared

    private func change(_ f: (inout FlyerDraft) -> Void) { var n = d; f(&n); offers.draft = n }
    private var from: Binding<String> { Binding(get: { d.from }, set: { v in change { $0.from = v; $0.until = max(v, $0.until) } }) }
    private var until: Binding<String> { Binding(get: { d.until }, set: { v in change { $0.until = v; $0.from = min(v, $0.from); $0.guessed = false } }) }

    var body: some View {
        let n = d.offers.filter { !d.off.contains($0.id) }.count, ready = n > 0 && !d.market.isEmpty
        SectionTitle(text: "Stimmt das so?")
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Welcher Markt?")
                WrapLayout {
                    ForEach((offers.brands + [d.market]).filter { !$0.isEmpty }.once(), id: \.self) { b in Chip(text: b, on: b == d.market) { change { $0.market = b } } }
                }
                DatePicker("Gültig von", selection: from.asDate, displayedComponents: .date)
                DatePicker("Gültig bis", selection: until.asDate, displayedComponents: .date)
                if d.guessed { MealNote(text: "Auf dem Foto stand kein Enddatum. Schau bitte kurz auf den Prospekt.", color: Palette.amber) }
            }
            .font(HUDFont.body(16)).foregroundColor(Palette.text).environment(\.locale, german)
        }
        Panel {
            VStack(alignment: .leading, spacing: 0) {
                Label2(text: "Gelesen, tippe an, was nicht stimmt")
                ForEach(d.offers) { o in
                    CheckRow(name: o.name, amount: Offers.euro(o.price), done: !d.off.contains(o.id), note: note(o), strike: false) {
                        change { if $0.off.contains(o.id) { $0.off.remove(o.id) } else { $0.off.insert(o.id) } }
                    }
                }
            }
        }
        Button(d.market.isEmpty ? "Bitte den Markt wählen" : n == 1 ? "1 Angebot übernehmen" : "\(n) Angebote übernehmen") { offers.take(d); Router.shared.flash("Angebote übernommen") }
            .buttonStyle(HUDButtonStyle(filled: true)).disabled(!ready)
        Button("Verwerfen") { offers.draft = nil; Router.shared.flash("Prospekt verworfen") { Offers.shared.draft = d } }.buttonStyle(HUDButtonStyle())
    }

    private func note(_ o: Offer) -> String {
        [o.old > 0 ? "statt \(Offers.euro(o.old))" : "", Offers.size(o), o.app ? Offers.appOnly : ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// PLZ eingeben, Märkte in der Nähe antippen
private struct MarketPicker: View {
    let done: () -> Void
    @ObservedObject private var offers = Offers.shared
    @Environment(\.openURL) private var openURL
    @State private var plz = Screenshots.active ? UserDefaults.standard.string(forKey: "angebote.plz") ?? "" : Offers.shared.prefs.plz
    @State private var near: [MarketMap.Near] = []
    @State private var note = ""
    @State private var find = ""

    var body: some View {
        let mine = offers.prefs.markets, n = mine.count
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Text("Wo kaufst du ein?").font(HUDFont.display(20)).foregroundColor(Palette.text)
                TextField("Deine PLZ", text: Binding(get: { plz }, set: { plz = String($0.filter { $0.isASCII && $0.isNumber }.prefix(5)) })).textFieldStyle(HUDFieldStyle()).keyboardType(.numberPad)
                if note.isEmpty { MealNote(text: "Deine PLZ bleibt auf dem iPhone.", size: 13) } else { MealNote(text: note, color: Palette.amber, size: 15) }
            }
        }
        .task(id: plz) { await look(plz) }
        // Gewählte bleiben sichtbar, auch wenn sie woanders liegen, z. B. bei der Arbeit
        let away = mine.filter { m in !near.contains { $0.market == m } }
        if !away.isEmpty {
            Panel {
                VStack(alignment: .leading, spacing: 0) {
                    Label2(text: "Schon gewählt")
                    ForEach(away, id: \.self) { m in CheckRow(name: m.title, amount: m.city, done: true, strike: false) { offers.toggle(m) } }
                }
            }
        }
        if !near.isEmpty { list }
        Button(n == 0 ? "Bitte mindestens einen Markt wählen" : n == 1 ? "Mit 1 Markt weiter" : "Mit \(n) Märkten weiter", action: done)
            .buttonStyle(HUDButtonStyle(filled: true)).disabled(n == 0)
        if !near.isEmpty {
            Button { if let u = URL(string: "https://www.openstreetmap.org/copyright") { openURL(u) } } label: { MealNote(text: "Märkte: © OpenStreetMap-Mitwirkende", size: 13).frame(minHeight: 44) }.buttonStyle(.plain)
        }
    }

    private var hits: [MarketMap.Near] {
        let words = find.split(separator: " ")
        return near.filter { x in words.allSatisfy { "\(x.market.title) \(x.market.chain) \(x.market.address)".localizedCaseInsensitiveContains($0) } }
    }

    private var list: some View {
        let hits = self.hits
        return Panel {
            VStack(alignment: .leading, spacing: 0) {
                Label2(text: "Märkte in der Nähe").padding(.bottom, 8)
                if near.count > 20 { TextField("Suchen, z. B. Lidl oder Straße", text: $find).textFieldStyle(HUDFieldStyle()).submitLabel(.done).autocorrectionDisabled() }
                if hits.isEmpty { MealNote(text: "Dazu ist in der Nähe nichts eingetragen.", size: 15).padding(.top, 10) }
                ForEach(hits.prefix(25), id: \.self) { x in
                    CheckRow(name: x.market.title, amount: String(format: "%.1f km", locale: german, x.km), done: offers.prefs.markets.contains(x.market), note: x.market.address, strike: false) { offers.toggle(x.market) }
                }
                if hits.count > 25 { MealNote(text: "Weitere \(hits.count - 25) findest du über die Suche.", size: 13) }
            }
        }
    }

    private func look(_ p: String) async {
        near = []; note = ""
        guard p.count == 5 else { return }
        let map = await offers.map()
        guard !Task.isCancelled else { return }
        guard map.knows(p) else { note = "Diese PLZ kenne ich nicht. Bitte prüfe die Zahl."; return }
        let l = await Task.detached(priority: .userInitiated) { map.near(p) }.value
        guard !Task.isCancelled else { return }
        near = l
        if offers.prefs.plz != p { offers.prefs.plz = p; hideKeyboard() }
        if l.isEmpty { note = "Im Umkreis von 25 km ist kein Supermarkt eingetragen." }
    }
}
