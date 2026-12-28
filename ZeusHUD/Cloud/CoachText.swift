import SwiftUI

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
