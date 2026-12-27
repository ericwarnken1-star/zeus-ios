// Prüft Offers.swift und Pantry.swift ohne iPhone: tests/angebote/pruefen.sh
import Foundation

var fehler = 0
func check(_ ok: Bool, _ what: String) { if ok { print("ok    \(what)") } else { print("FEHLT \(what)"); fehler += 1 } }
func same<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, a == b ? what : "\(what): \(a) statt \(b)") }

let today = "2026-12-29" // Dienstag

@MainActor func tage() {
    same(IsoDay.add("2026-12-29", 7), "2027-01-05", "Tage dazu")
    same(IsoDay.add("2028-02-28", 1), "2028-02-29", "Schaltjahr")
    same(IsoDay.between("2027-03-27", "2027-03-29"), 2, "Zeitumstellung zählt nicht")
    same(IsoDay.weekday(today), 2, "Dienstag"); same(IsoDay.weekday("2027-01-03"), 7, "Sonntag")
    check(IsoDay.make(2027, 2, 29) == nil && IsoDay.make(2027, 13, 1) == nil, "Tage, die es nicht gibt")
    same(IsoDay.of(IsoDay.noon("2027-01-03")), "2027-01-03", "hin und zurück")
}

@MainActor func woerter() {
    func gleich(_ a: String, _ b: String) { same(FoodWords.key(a), FoodWords.key(b), "\(a) = \(b)") }
    func anders(_ a: String, _ b: String) { check(FoodWords.key(a) != FoodWords.key(b), "\(a) ≠ \(b)") }
    for (a, b) in [("Tomaten", "Rispentomaten"), ("Äpfel", "Apfel"), ("Eier", "Ei"), ("Zwiebel", "rote Zwiebeln"), ("Magerquark", "Quark"), ("Möhren", "Karotte"), ("Nudeln", "Pasta"), ("Hack", "Hackfleisch"),
                   ("H-Milch", "Milch"), ("Bio-Bananen", "Banane"), ("Käse (gerieben)", "Käse"), ("Hähnchenbrustfilet", "Hähnchenbrust"), ("Grüne Bohnen", "Bohne"), ("Basmatireis", "Reis"), ("Gehackte Tomaten", "Tomaten gehackt")] { gleich(a, b) }
    for (a, b) in [("Butter", "Buttermilch"), ("Milch", "Buttermilch"), ("Milch", "Kokosmilch"), ("Reis", "Milchreis"), ("Tomaten", "Tomatenmark"), ("Tomaten", "Gehackte Tomaten"), ("Käse", "Frischkäse"), ("Ei", "Eis"),
                   ("Kartoffeln", "Süßkartoffeln"), ("Nüsse", "Erdnüsse")] { anders(a, b) }
    same(FoodWords.key("12 %"), "", "nichts Brauchbares")
}

func o(_ name: String, _ keys: [String], _ price: Double, _ market: String = "Rewe", _ amount: Double = 0, _ unit: String = "", from: String = "2026-12-28", until: String = "2027-01-02", old: Double = 0) -> Offer {
    Offer(name: name, keys: keys, price: price, old: old, amount: amount, unit: unit, market: market, from: from, until: until)
}

@MainActor func angebote() async throws {
    let l = [o("Kerrygold", ["Butter"], 1.79, "Rewe", 250, "g"), o("Butter groß", ["Butter"], 2.99, "Lidl", 500, "g"), o("Müller Buttermilch", ["Buttermilch"], 0.69), o("Alte Butter", ["Butter"], 0.10, until: "2026-12-28"),
             o("Bald Butter", ["Butter"], 0.50, "Rewe", 250, "g", from: "2026-12-31"), o("Nächsten Monat", ["Butter"], 0.1, from: "2027-01-20", until: "2027-01-25")]
    same(Offers.best("Butter", l, today)?.name, "Butter groß", "kleinster Kilopreis, der schon gilt")
    same(Offers.best("Butter", [l[4]], today)?.name, "Bald Butter", "was bald kommt")
    check(Offers.best("Salz", l, today) == nil && Offers.best("Butter", [l[0]], IsoDay.add(today, 9)) == nil, "nichts im Angebot")
    let p = Offers.plan(["Butter", "Buttermilch", "Salz", "Quark"], l + [o("Quark", ["Quark"], 0.99)], today)
    check(p.map(\.market) == ["Rewe", "Lidl"] && p[0].items.count == 2, "wo was kaufen")
    same(Offers.line(o("K", ["Butter"], 1.79, "Rewe", 250, "g", old: 3.39), today), "Rewe · 1,79 € statt 3,39 € für 250 g · bis Samstag", "Zeile auf dem Einkaufszettel")
    same(Offers.time(l[4], today), "ab Donnerstag", "gilt ab"); same(Offers.perText(o("x", [], 2.99, "", 250, "g")), "11,96 € je kg", "Grundpreis")

    let d = Offers.draftOf("", "", "", [o("x", [], 1)], mine: ["Lidl"], today: today)
    check(d.market == "Lidl" && d.from == today && d.until == "2027-01-02" && d.guessed, "Prospekt ohne Datum gilt bis Samstag")
    same(Offers.draftOf("", "", "", [], mine: ["Lidl", "Rewe"], today: today).market, "", "Markt unklar")
    check(!Offers.draftOf("Rewe", "2026-12-28", "2026-12-31", [], mine: ["Lidl"], today: today).guessed, "Datum aus dem Prospekt")
    same(Offers.draftOf("Rewe", "2027-01-04", "", [], mine: [], today: today).until, "2027-01-09", "Prospekt der nächsten Woche")
    same(Offers.draftOf("Rewe", "2027-01-02", "", [], mine: [], today: today).until, "2027-01-02", "am Samstag selbst")

    let s = Offers.shared, now = IsoDay.today
    s.prefs.markets = [Market(chain: "Rewe", name: "", street: "", city: "", lat: 0, lon: 0)]
    Cloud.shared.answer = #"{"chain":"Rewe","from":"\#(now)","until":"\#(IsoDay.add(now, 3))","offers":[{"name":"Kerrygold","keys":["Butter"],"price":1.79,"old":3.39,"amount":250,"unit":"g","app":false},{"name":"Cola","keys":["Cola"],"price":1,"old":0,"amount":0,"unit":"","app":true}]}"#
    s.read { Data([1, 2, 3]) }
    while s.busy { try await Task.sleep(nanoseconds: 5_000_000) }
    check(Cloud.shared.body["image"] as? String == "AQID" && Cloud.shared.body["chains"] as? [String] == ["Rewe"] && s.draft?.offers.count == 2 && s.draft?.market == "Rewe", "Prospekt vom Server gelesen")
    if var f = s.draft { f.off = [f.offers[1].id]; s.take(f) }
    check(s.draft == nil && s.list.map(\.name) == ["Kerrygold"] && s.list[0].until == IsoDay.add(now, 3), "übernommen, Abgewähltes fehlt")
    var again = s.list[0]; again.id = UUID(); again.price = 1.59
    s.add([again]); check(s.list.count == 1 && s.list[0].price == 1.59, "zweimal fotografiert: nur einmal da")
    s.prune(IsoDay.add(now, 4)); check(s.list.isEmpty, "Abgelaufenes verschwindet")
    Cloud.shared.answer = #"{"chain":"","from":"","until":"","offers":[]}"#
    s.read { Data() }
    while s.busy { try await Task.sleep(nanoseconds: 5_000_000) }
    check(s.draft == nil && s.error.contains("keine Angebote"), "leeres Foto")
}

@MainActor func vorrat() {
    func s(_ n: String, _ c: String? = nil) -> PantryItem { Pantry.suggest(n, "", c ?? RecipeText.shelf(n), today) }
    for (n, u) in [("Hackfleisch", true), ("Hähnchenbrust", true), ("Lachsfilet", true), ("Milch", false), ("Salami", false), ("Eier", false), ("Räucherlachs", true), ("Tomaten", false)] { same(s(n).useBy, u, "\(n): \(u ? "Verbrauchsdatum" : "MHD")") }
    check(s("Lachs", "tk").place == "tk" && !s("Lachs", "tk").useBy, "gefroren")
    check(Pantry.left(s("Thunfisch (Dose)", "vorrat"), today) > 100 && Pantry.left(s("Gehackte Tomaten"), today) > 100, "Dosen halten lange")
    for (n, d) in [("Buttermilch", 10), ("Butter", 30), ("Ei", 18)] { same(Pantry.left(s(n), today), d, "\(n) hält \(d) Tage") }
    func i(_ n: Int, _ u: Bool = false, _ g: Bool = false) -> PantryItem { PantryItem(name: "X\(n)", until: IsoDay.add(today, n), useBy: u, guessed: g) }
    same(Pantry.dueText(i(-1, true), today), "Verbrauchsdatum war gestern, nicht mehr essen", "Text 1")
    same(Pantry.dueText(i(-2), today), "MHD war am 27.12. Oft noch gut: ansehen, riechen, probieren", "Text 2")
    check(Pantry.dueText(i(-2, true, true), today).contains("Packung"), "Text 3")
    same(Pantry.dueText(i(1, false, true), today), "Haltbar bis morgen (geschätzt)", "Text 4"); same(Pantry.dueText(i(0, true), today), "Verbrauchen bis heute", "Text 5")
    let l = [i(5), i(0, true), i(1), i(-1, true), i(-2), i(-30)]
    same(Pantry.soon(l, today).map(\.name), ["X-30", "X-2", "X-1", "X0", "X1"], "zuerst essen")
    same(Pantry.useUp(l, today).map(\.name), ["X-2", "X0", "X1"], "Verbrauchsdatum vorbei: nie zum Kochen vorschlagen")
    same(Pantry.message(l, today)?.text, "Heute: X0. Morgen: X1.", "Mitteilung"); check(Pantry.message([i(3), i(-1)], today) == nil, "keine Mitteilung")
    let r = Pantry.reminders(l, today)
    same(r.map { "\($0.day) \($0.text)" }, ["2026-12-29 Heute: X0. Morgen: X1.", "2026-12-30 Heute: X1.", "2027-01-02 Morgen: X5.", "2027-01-03 Heute: X5."], "geplante Erinnerungen")
    same(Pantry.reminders((0..<40).map { i($0 * 3) }, today).count, Pantry.ahead, "nicht zu viele Erinnerungen")

    let items = [ShopItem(name: "Milch", amount: "1 l", cat: "kuehl"), ShopItem(name: "Reis", amount: "500 g", cat: "vorrat")], own = OwnItem(name: "2 Bananen", done: true)
    let shop = ShoppingState(checked: [items[0].id], own: [own]), f = Pantry.fresh(items, shop, PantryState(), today)
    check(f.map(\.item.name) == ["Milch", "Bananen"] && f[1].item.amount == "2 Stück", "abgehakt = eingekauft")
    same(Pantry.fresh(items, shop, PantryState(stocked: ["own:\(own.id)"]), today).count, 1, "nicht zweimal anbieten")
    check(Pantry.has("Vollmilch", PantryState(items: [Pantry.suggest("Milch", "", "kuehl", today)]), today) != nil, "noch im Vorrat")

    let p = Pantry.shared, m = MealPlans.shared
    m.addOwn("Kaffee"); let k = m.shop.own.last!; m.check(k)
    let b = Pantry.fresh(m.items, m.shop, p.state); p.stock(b.map(\.item), all: b.map(\.id))
    check(p.state.items.map(\.name) == ["Kaffee"] && Pantry.fresh(m.items, m.shop, p.state).isEmpty, "in den Vorrat gelegt")
    m.check(k); m.check(k); same(Pantry.fresh(m.items, m.shop, p.state).count, 1, "neu abgehakt = neu gekauft")
    let c = p.state.items[0]; p.freeze(c); check(p.state.items[0].place == "tk" && Pantry.left(p.state.items[0]) == 90, "eingefroren"); p.put(c); same(p.state.items, [c], "Rückgängig")
    same(MealPlans.withPantry("Pizza", []), "Pizza", "Wochenplan ohne Vorrat"); same(MealPlans.withPantry("Pizza", [PantryItem(name: "Quark", until: IsoDay.today)]), "Bald aufbrauchen, am besten in den ersten Tagen: Quark. Pizza", "Wochenplan mit Vorrat")
}

func datum() {
    for (t, d) in ["MHD 12.01.27": "2027-01-12", "Mindestens haltbar bis:\n12.01.2027 L4711 08:15": "2027-01-12", "12 01 2027": "2027-01-12", "12 01 27": "2027-01-12", "06/2027": "2027-06-30", "Ende: 06.2027": "2027-06-30",
                   "12 JAN 2027": "2027-01-12", "MÄR 2027": "2027-03-31", "2027-01-12": "2027-01-12", "2O.1O.2O27": "2027-10-20", "hergestellt 01.12.26\nhaltbar bis 12.01.27": "2027-01-12"] { same(BestBefore.find(t, today), d, "Datum „\(t.replacingOccurrences(of: "\n", with: " / "))“") }
    for t in ["L 123456 0,5 l 3,5 %", "12.13.2027", "01.01.2019", "EAN 4001234567890"] { same(BestBefore.find(t, today), nil, "kein Datum in „\(t)“") }
}

func karte() throws {
    let start = Date(), m = MarketMap(try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8))
    print("Karte in \(Int(Date().timeIntervalSince(start) * 1000)) ms")
    let b = m.near("10115")
    check(b.count > 15 && b[0].km < 1.5 && zip(b, b.dropFirst()).allSatisfy { $0.km <= $1.km }, "Berlin: \(b.count) Märkte, der erste ist \(b.first?.market.title ?? "?")")
    check(!m.knows("00000") && m.near("00000").isEmpty && !m.knows("1011") && m.knows("18565") && !m.near("10118").isEmpty, "PLZ bekannt oder nicht")
    // Dieselben Zahlen wie auf Android
    for p in ["80331", "50667", "18565", "17268", "87561", "99423"] {
        let l = m.near(p)
        print("\(p) \(l.count) bis \(String(format: "%.1f", l.last?.km ?? 0)) km: " + l.prefix(4).map(\.market.title).joined(separator: ", "))
        check(!l.isEmpty, "Märkte in \(p)")
    }
}

tage()
woerter()
try await angebote()
vorrat()
datum()
try karte()
print(fehler == 0 ? "Alles in Ordnung" : "\(fehler) Fehler")
exit(fehler == 0 ? 0 : 1)
