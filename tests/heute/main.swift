import Foundation

// Prüft „Heute steht an“ ohne iPhone, mit denselben Fällen wie auf Android (TodayTest) und im Web (tests/heute/web.js): tests/heute/pruefen.sh
struct Ein: Decodable { let now: Int, meds: [Today.Dose]?, bp: Today.Pressure?, train: Today.Unit?, meals: [Today.Dish]?, pantry: [Today.Stock]? }
struct Fall: Decodable { let fall: String, ein: Ein, aus: [Today.Item] }
struct Faelle: Decodable { let faelle: [Fall] }
let f = try JSONDecoder().decode(Faelle.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
var bad = 0
for x in f.faelle {
    let e = x.ein, got = Today.items(now: e.now, meds: e.meds ?? [], bp: e.bp, train: e.train, meals: e.meals ?? [], pantry: e.pantry ?? [])
    if got != x.aus { bad += 1; print("FALSCH „\(x.fall)“: \(got), erwartet \(x.aus)") }
}
print(bad == 0 ? "Alle \(f.faelle.count) Fälle von „Heute steht an“ stimmen" : "\(bad) Fälle falsch")
exit(bad == 0 ? 0 : 1)
