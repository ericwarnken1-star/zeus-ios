import Foundation

// Prüft die Suche ohne iPhone, mit denselben Fällen wie auf Android (FinderTest) und im Web (tests/suche/web.js): tests/suche/pruefen.sh
struct Fall: Decodable { let suche: String, treffer: [String] }
struct Faelle: Decodable { let liste: [[String]], faelle: [Fall] }
let f = try JSONDecoder().decode(Faelle.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
var bad = 0
for x in f.faelle {
    let got = Finder.find(x.suche, in: f.liste.map { (title: $0[0], words: $0[1]) }).map { f.liste[$0][0] }
    if got != x.treffer { bad += 1; print("FALSCH „\(x.suche)“: \(got), erwartet \(x.treffer)") }
}
print(bad == 0 ? "Alle \(f.faelle.count) Fälle der Suche stimmen" : "\(bad) Fälle falsch")
exit(bad == 0 ? 0 : 1)
