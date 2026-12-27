import SwiftUI

/// „Verbindung“ auf der Uhr-Seite: wann und warum die Uhr getrennt war, und ein Knopf zum Verschicken
struct LinkPanel: View {
    @EnvironmentObject private var w: WatchManager
    @State private var open: Bool
    private let send: () -> Void
    init(open: Bool = false, send: @escaping () -> Void) { _open = State(initialValue: open); self.send = send }

    var body: some View {
        let j = w.journal, last = j.events.last { $0.kind == .dropped }
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Circle().fill(w.linked ? Palette.green : Palette.amber).frame(width: 8, height: 8)
                    Text(w.linked ? "Mit der Uhr verbunden" : "Keine Verbindung zur Uhr").font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text)
                }
                Text(j.summary(Date())).font(HUDFont.body(15)).foregroundColor(Palette.dim).fixedSize(horizontal: false, vertical: true)
                if let last, let c = last.cause {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Zuletzt getrennt \(Self.time(last.t)): \(c.text)").font(HUDFont.body(15)).foregroundColor(Palette.text)
                        if !c.tip.isEmpty { Text(c.tip).font(HUDFont.body(14)).foregroundColor(Palette.dim) }
                    }.fixedSize(horizontal: false, vertical: true)
                }
                DisclosureGroup(isExpanded: $open) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(j.events.suffix(30).reversed()) { row($0) }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                } label: { Text("Alle Ereignisse").font(HUDFont.body(15)).foregroundColor(Palette.text) }
                Button("Protokoll senden", action: send).buttonStyle(HUDButtonStyle())
                Text("Das Protokoll enthält keine Messwerte.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func row(_ e: LinkEvent) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(e.line).font(HUDFont.body(14)).foregroundColor(e.kind == .dropped ? Palette.amber : Palette.text)
            Text([Self.time(e.t), e.seconds.map { "hielt " + LinkJournal.span($0) }].compactMap { $0 }.joined(separator: " · "))
                .font(HUDFont.body(13)).foregroundColor(Palette.dim)
        }.fixedSize(horizontal: false, vertical: true)
    }

    private static func time(_ d: Date) -> String {
        let hm = d.formatted(.dateTime.hour().minute().locale(german)) + " Uhr"
        return Calendar.current.isDateInToday(d) ? "heute, \(hm)" : d.formatted(.dateTime.day().month(.wide).locale(german)) + ", \(hm)"
    }
}
