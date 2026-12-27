import Foundation

// Der ganze Weg mit dem echten Server-Teil im lokalen Postgres. Anna ist diese App, Ben handelt direkt in der Datenbank.

private func user(_ n: Int) -> String { "00000000-0000-0000-0000-00000000000\(n)" }
private func sql(_ q: String) async throws -> String { String(decoding: try await Cloud.post("/sql", Data(q.utf8), nil), as: UTF8.self) }
private func acting(_ n: Int, _ q: String) async throws -> String { try await sql("set role authenticated; set request.jwt.claim.sub='\(user(n))'; \(q)") }
private func ben(_ op: String, _ name: String, _ more: String = "") async throws {
    _ = try await acting(2, "select shopping_sync((shopping_sync()->>'list')::uuid, 0, (select jsonb_agg(jsonb_build_object('op','\(op)','id',i->>'id'\(more))) from jsonb_array_elements(shopping_sync()->'items') i where i->>'name'='\(name)'))")
}
private func items() async throws -> String { try await sql("select coalesce(string_agg(name||case when done then '+' else '' end, ',' order by name),'-') from shopping_items") }

@MainActor private func become(_ n: Int?) { Cloud.shared.session = n.map { Cloud.Session(userID: user($0)) }; FamilyList.shared.load(); FamilyList.shared.syncIfOn() }
@MainActor private func idle() async { repeat { await FamilyList.shared.sync().value; try? await Task.sleep(nanoseconds: 20_000_000) } while FamilyList.shared.busy }

@MainActor func walk() async throws {
    let f = FamilyList.shared, p = MealPlans.shared, net = Cloud.shared
    func find(_ n: String) -> FamilyItem? { f.state.view.first { $0.name == n } }
    func onServer(_ want: String, _ what: String) async throws { await idle(); same(try await items(), want, what) }
    _ = try await sql("delete from shopping_lists")
    become(1)
    func ing(_ n: String, _ a: Double, _ u: String, _ c: String) -> [String: Any] { ["name": n, "amount": a, "unit": u, "cat": c] }
    p.week = MealWeek(start: Calendar.current.startOfDay(for: Date()), people: 2, note: "", meals: [PlanMeal(day: 0, meal: "dinner", title: "Nudeln", minutes: 20, grams: 400, kcal: 600, protein: 25, carbs: 80, fat: 15,
        ingredients: [Ingredient(name: "Nudeln", amount: 250, unit: "g", cat: "vorrat"), Ingredient(name: "Tomaten", amount: 4, unit: "Stück", cat: "obst"), Ingredient(name: "Milch", amount: 1000, unit: "ml", cat: "kuehl")], steps: "")])
    p.addOwn("Tee")

    net.missing = true; f.probe(); await idle(); same(f.ready, false, "Server kann es noch nicht")
    f.start(name: "Anna", mine: true); await idle(); same(f.msg.contains("noch nicht freigeschaltet"), true, "Hinweis statt Absturz")
    net.missing = false; become(nil); f.probe(); try await Task.sleep(nanoseconds: 500_000_000); same(f.ready, true, "ohne Anmeldung nur nachgefragt")
    become(1); f.start(name: "Anna", mine: true)
    try await onServer("Milch,Nudeln,Tee,Tomaten", "Liste angelegt")
    same(FamilyRules.code(f.inviteText), f.state.code ?? "?", "Code in der Einladung"); same(f.untilText.range(of: "^\\d+\\. \\p{L}+$", options: .regularExpression) != nil, true, "gilt bis \(f.untilText)")

    _ = try await acting(2, "select shopping_join('\(f.state.code!)','Ben',true)")
    try await ben("done", "Milch", ",'done',true"); await idle()
    same(find("Milch")?.done_by, user(2), "Bens Haken"); same(p.shop.checked, ["milch|1 l"], "Haken auch auf der eigenen Liste"); same(f.state.others.map(\.name), ["Ben"], "Ben ist dabei")
    p.check(p.items.first { $0.name == "Tomaten" }!); try await onServer("Milch+,Nudeln,Tee,Tomaten+", "eigener Haken geht hinaus")
    same(f.open, 2, "zwei offen"); same(f.openNames.sorted(), ["Nudeln", "Tee"], "offene Namen")

    net.offline = true; f.add("TK-Erbsen"); f.check(find("Nudeln")!); await idle()
    same(f.failed, true, "Hinweis ohne Netz"); same(find("Nudeln")?.done, true, "ohne Netz abgehakt"); same(find("TK-Erbsen")?.cat, "tk", "Regal"); same(p.shop.checked.count, 3, "ohne Netz auch auf der eigenen Liste")
    same(Storage.load("family-list.json", as: FamilyState.self)?.ops.count, 2, "wartet gespeichert")
    net.offline = false; try await onServer("Milch+,Nudeln+,TK-Erbsen,Tee,Tomaten+", "nachgeholt"); same(f.failed || !f.state.ops.isEmpty, false, "nichts wartet mehr")

    try await ben("del", "Tee"); await idle(); same(p.shop.own.count, 0, "Ben hat Tee gelöscht")
    p.addOwn("Zimt"); await idle()
    let back = f.remove([find("Zimt")!]); try await onServer("Milch+,Nudeln+,TK-Erbsen,Tomaten+", "Zimt weg"); same(p.shop.own.count, 0, "Zimt auch hier weg")
    back(); try await onServer("Milch+,Nudeln+,TK-Erbsen,Tomaten+,Zimt", "Zimt zurück"); same(p.shop.own.map(\.name), ["Zimt"], "Zimt auch hier zurück")
    let done = f.remove(f.state.view.filter(\.done)); try await onServer("TK-Erbsen,Zimt", "Erledigtes weg"); same(p.shop.checked.count, 3, "bleibt hier abgehakt")
    done(); try await onServer("Milch+,Nudeln+,TK-Erbsen,Tomaten+,Zimt", "Erledigtes zurück")

    f.mine = false; try await onServer("Milch+,Nudeln+,TK-Erbsen,Tomaten+", "ohne eigene Liste"); same(p.shop.own.count, 1, "eigene bleibt")
    become(nil); same(f.state.on, false, "abgemeldet"); become(3); await idle(); same(f.state.on, false, "anderes Konto"); become(1); await idle(); same(f.state.others.count, 1, "wieder da")

    _ = try await acting(1, "select shopping_leave()"); await idle()
    same(f.state.on, false, "nicht mehr dabei"); same(p.shop.own.map(\.name), ["Zimt", "TK-Erbsen"], "Offenes gerettet"); same(Router.shared.toast, "Du bist nicht mehr in der gemeinsamen Liste.", "Meldung")
    let reply = try await acting(2, "select shopping_code()"), code = String(reply[reply.range(of: "\"code\": \"")!.upperBound...].prefix(8))
    var names: [String] = []
    f.look("AAAAAAAA") { names = $0 }; await idle(); same(f.msg.contains("stimmt nicht"), true, "falscher Code")
    f.look(code) { names = $0 }; await idle(); same(names, ["Ben"], "Vorschau"); same(f.state.on, false, "noch nicht dabei")
    f.join(code, name: "Anna", mine: false); await idle(); same(f.state.me?.owner, false, "beigetreten"); same(f.state.code, nil, "Code sieht nur, wer angelegt hat")
    f.mine = true; try await onServer("TK-Erbsen,Zimt", "eigene Liste dazu") // Erledigtes geht nicht noch einmal hinaus
    f.leave(); await idle(); same(f.state.on, false, "gegangen"); same(p.shop.own.count, 2, "nichts verloren, nichts doppelt")
    f.clear(); same(Storage.load("family-list.json", as: FamilyState.self), FamilyState(), "nach dem Löschen des Kontos leer")
}
