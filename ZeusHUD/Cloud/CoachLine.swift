import Foundation

/// Eine Zeile der Antwort. `mark`: „•“ oder „1.“, `level`: Einrückung. Gleiche Regeln wie auf Android (ui/More.kt).
struct CoachLine: Hashable {
    var head = false
    var mark = ""
    var level = 0
    let text: String

    static func read(_ text: String) -> [CoachLine] {
        text.components(separatedBy: .newlines).compactMap { raw -> CoachLine? in
            let l = raw.trimmingCharacters(in: .whitespaces)
            // Leere Zeilen und Trennstriche weglassen
            if l.isEmpty || (l.count >= 3 && Set(l).count == 1 && "-*_".contains(l.first!)) { return nil }
            let hashes = l.prefix { $0 == "#" }.count
            if (1...6).contains(hashes), l.dropFirst(hashes).first == " " {
                return CoachLine(head: true, text: l.dropFirst(hashes).trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "**", with: ""))
            }
            guard let gap = l.firstIndex(of: " ") else { return CoachLine(text: l) }
            let first = String(l[..<gap]), rest = l[gap...].trimmingCharacters(in: .whitespaces), number = first.dropLast()
            let level = raw.prefix { $0 == " " || $0 == "\t" }.count >= 2 ? 1 : 0
            if ["-", "*", "•"].contains(first) { return CoachLine(mark: "•", level: level, text: rest) }
            if (1...2).contains(number.count), number.allSatisfy({ $0.isASCII && $0.isNumber }), let end = first.last, end == "." || end == ")" { return CoachLine(mark: "\(number).", level: level, text: rest) }
            return CoachLine(text: l)
        }
    }
}
