import SwiftUI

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

/// Antwort des Coachs: Überschriften, Aufzählungen und Fettes darstellen statt der Zeichen „##“, „-“ und „**“
struct CoachText: View {
    let text: String
    @Environment(\.palette) private var pal

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(CoachLine.read(text).enumerated()), id: \.offset) { _, l in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if !l.mark.isEmpty { Text(l.mark).font(HUDFont.body(15, bold: true)).foregroundColor(pal.accent).frame(minWidth: 12, alignment: .leading) }
                    styled(l.text).font(HUDFont.body(l.head ? 17 : 15, bold: l.head)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
                }.padding(.leading, CGFloat(l.level) * 14)
            }
        }
    }
    private func styled(_ s: String) -> Text { (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))).map { Text($0) } ?? Text(s) }
}
