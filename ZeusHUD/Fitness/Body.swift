import Foundation

/// Was der Mensch über sich angibt. Leer heißt: nicht gesagt.
struct BodyInfo: Codable, Equatable {
    var cm: Int?
    /// true = Mann, false = Frau, nil = keine Angabe
    var male: Bool?
    /// 0 = wenig, 1 = mittel, 2 = viel Bewegung
    var activity: Int?
    /// -1 = abnehmen, 0 = halten, 1 = zunehmen
    var aim: Int?
    var asked = false
}

/// Kalorienziel aus den Körperdaten. Rechnet auf Android (`fitness/Body.kt`), iPhone und im Web gleich.
/// Ohne UIKit und SwiftUI, damit `tests/start` es ohne Mac prüfen kann.
enum BodyGoal {
    enum Note { case none, young, light }

    /// Tagesbedarf nach Mifflin-St Jeor, mal Bewegung, plus oder minus Ziel. Unter 18 gibt es keinen Vorschlag.
    static func goal(age: Int, cm: Int, kg: Double, male: Bool?, activity: Int, aim: Int) -> (kcal: Int?, note: Note) {
        if age < 18 { return (nil, .young) }
        let sex: Double = male == true ? 5 : male == false ? -161 : -78
        let rest = 10 * kg + 6.25 * Double(cm) - 5 * Double(age) + sex
        let m = Double(cm) / 100
        let light = aim < 0 && kg / (m * m) < 18.5
        let plus: Double = light ? 0 : aim < 0 ? -400 : aim > 0 ? 300 : 0
        let need = rest * [1.4, 1.6, 1.8][min(2, max(0, activity))] + plus
        // Nie unter den Ruhebedarf und nie unter 1.200 kcal
        let kcal = Int((max(need, rest, 1200) / 50).rounded()) * 50
        return (min(4500, max(1200, kcal)), light ? .light : .none)
    }
}

/// Eingaben für Körperdaten und Ziel als Text, so wie sie im Feld stehen
struct BodyInput: Equatable {
    var age = "", cm = "", kg = ""
    /// 0 = Frau, 1 = Mann, 2 = keine Angabe, -1 = noch nichts gewählt
    var sex = -1
    var activity = -1
    /// -1 = abnehmen, 0 = halten, 1 = zunehmen, 2 = noch nichts gewählt
    var aim = 2

    static func num(_ s: String) -> Double? { Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) }
    private static func empty(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespaces).isEmpty }
    var ageN: Int? { Self.num(age).map { Int($0) } }
    var cmN: Int? { Self.num(cm).map { Int($0) } }
    var kgN: Double? { Self.num(kg) }
    var male: Bool? { sex == 0 ? false : sex == 1 ? true : nil }

    /// Was nicht stimmen kann; leere Felder sind erlaubt
    var problem: String? {
        if !Self.empty(age), !(ageN.map { (10...99).contains($0) } ?? false) { return "Das Alter bitte zwischen 10 und 99 Jahren eingeben." }
        if !Self.empty(cm), !(cmN.map { (100...230).contains($0) } ?? false) { return "Die Größe bitte in Zentimetern eingeben, zum Beispiel 175." }
        if !Self.empty(kg), !(kgN.map { (30...250).contains($0) } ?? false) { return "Das Gewicht bitte zwischen 30 und 250 kg eingeben." }
        return nil
    }

    var goal: (kcal: Int?, note: BodyGoal.Note)? {
        guard problem == nil, activity >= 0, aim <= 1, let a = ageN, let c = cmN, let k = kgN else { return nil }
        return BodyGoal.goal(age: a, cm: c, kg: k, male: male, activity: activity, aim: aim)
    }
}
