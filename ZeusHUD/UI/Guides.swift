import SwiftUI

/// Anleitungen zum Verbinden (Uhr, Gurt, Waage, Apple Health, andere Apps, Fluselo).
/// Die Texte stehen in anleitungen.json und kommen für Android, iPhone und Web aus einer Quelle.
/// Heißt ein Knopf in der App anders, muss auch die Anleitung angepasst werden.
struct Guide: Decodable, Identifiable {
    /// t = was zu tun ist, d = Zusatz, wahl = je App ein eigener Weg
    struct Step: Decodable { let t: String; let d: String?; let wahl: [Way]? }
    struct Way: Decodable { let n: String; let s: String }
    struct Help: Decodable { let f: String; let a: String }

    let id: String, titel: String, kurz: String
    let brauchst: [String]
    let schritte: [Step]
    let fertig: String
    let hilfe: [Help]
    let ziel: String

    var dest: Dest {
        switch ziel {
        case "WAAGEN": return .waagen
        case "IMPORT": return .importieren
        case "WERTE": return .werte
        case "WUSEL": return .wusel
        default: return .uhr
        }
    }

    /// Eigenes Zeichen und eigene Farbe je Anleitung, damit man sie in der Liste auf einen Blick findet
    var look: (symbol: String, color: Color) {
        switch id {
        case "uhr": return ("applewatch", Dest.uhr.color)
        case "koppeln": return ("moon.fill", Hue.sleep)
        case "mitteilungen": return ("bell.fill", Hue.day)
        case "gurt": return ("heart.fill", Hue.pulse)
        case "waage": return ("scalemass.fill", Hue.weight)
        case "health": return ("heart.text.square.fill", Hue.protein)
        case "andere": return ("square.and.arrow.down.fill", Dest.backup.color)
        case "strecken": return ("figure.run", Hue.distance)
        case "essen": return ("fork.knife", Hue.food)
        case "zucker": return ("drop.fill", Hue.breath)
        case "zuckerdatei": return ("doc.text.fill", Hue.breath)
        default: return (dest.symbol, dest.color)
        }
    }

    static let all: [Guide] = {
        guard let url = Bundle.main.url(forResource: "anleitungen", withExtension: "json"), let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Guide].self, from: data)) ?? []
    }()
}

@MainActor
final class Guides: ObservableObject {
    static let shared = Guides()
    /// Die aufgeklappte Anleitung; immer nur eine
    @Published var open: String? = Screenshots.active ? UserDefaults.standard.string(forKey: "anleitung") : nil
    /// Aus der Übersicht geöffnet: Seite soll zur Anleitung rollen
    var jump: String? = Screenshots.active ? UserDefaults.standard.string(forKey: "anleitung") : nil

    func show(_ g: Guide) {
        open = g.id
        jump = g.id
        Router.shared.open(g.dest)
    }
}

/// Seite zum Rollen, die von selbst zur gewählten Anleitung springt
struct GuideScroll<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView { content }
                .onAppear {
                    guard let id = Guides.shared.jump else { return }
                    // Erst wenn die Seite hereingeschoben und aufgebaut ist
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        guard Guides.shared.jump == id else { return }
                        Guides.shared.jump = nil
                        withAnimation { proxy.scrollTo("anleitung-" + id, anchor: .top) }
                    }
                }
        }
    }
}

/// Karte „So geht’s“ auf der Seite, um die es geht: Tippen klappt die Schritte an Ort und Stelle auf.
struct GuideCard: View {
    let ids: [String]
    init(_ ids: String...) { self.ids = ids }
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 2) {
                Label2(text: "So geht’s, Schritt für Schritt")
                ForEach(ids.compactMap { id in Guide.all.first { $0.id == id } }) { GuideRow(g: $0) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct GuideRow: View {
    let g: Guide
    @ObservedObject private var guides = Guides.shared
    @Environment(\.palette) private var pal
    var body: some View {
        let on = guides.open == g.id
        VStack(alignment: .leading, spacing: 0) {
            FoldButton(open: on, action: { guides.open = on ? nil : g.id }) {
                IconChip(symbol: g.look.symbol, color: Hue.of(g.look.color, pal), size: 32)
                Text(g.titel).font(HUDFont.display(17)).foregroundColor(Palette.text)
            }
            .frame(minHeight: 54)
            if on { GuideSteps(g: g) }
        }
        .id("anleitung-" + g.id)
    }
}

/// Zeile, die einen Bereich darunter auf- und zuklappt
private struct FoldButton<Content: View>: View {
    let open: Bool
    let action: () -> Void
    @ViewBuilder var content: Content
    var body: some View {
        Button { withAnimation(.easeInOut(duration: 0.2)) { action() } } label: {
            HStack(spacing: 12) {
                content.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.dim).rotationEffect(.degrees(open ? 180 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(open ? "offen" : "zu")
    }
}

private struct GuideSteps: View {
    let g: Guide
    @Environment(\.palette) private var pal
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            line(g.kurz, 16, Palette.text)
            VStack(alignment: .leading, spacing: 6) {
                head("Das brauchst du")
                ForEach(g.brauchst, id: \.self) { tick($0, Palette.dim) }
            }
            ForEach(Array(g.schritte.enumerated()), id: \.offset) { i, s in step(i + 1, s) }
            VStack(alignment: .leading, spacing: 6) {
                head("Geschafft, wenn du das siehst")
                tick(g.fertig, Palette.green)
            }
            if !g.hilfe.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    head("Klappt etwas nicht?")
                    ForEach(g.hilfe, id: \.f) { HelpRow(h: $0) }
                }
            }
        }
        .padding(.top, 4).padding(.bottom, 14)
    }

    private func step(_ n: Int, _ s: Guide.Step) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(HUDFont.display(16)).foregroundColor(pal.onAccent)
                .frame(width: 32, height: 32).background(Circle().fill(pal.accent))
            VStack(alignment: .leading, spacing: 4) {
                Text(s.t).font(HUDFont.body(17, bold: true)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
                if let d = s.d { line(d, 15, Palette.dim) }
                ForEach(s.wahl ?? [], id: \.n) { w in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(w.n).font(HUDFont.body(15, bold: true)).foregroundColor(Palette.text)
                        line(w.s, 15, Palette.dim)
                    }.padding(.top, 6)
                }
            }
            .padding(.top, 5)
        }
        .accessibilityElement(children: .combine)
    }
    private func line(_ t: String, _ size: CGFloat, _ color: Color) -> some View {
        Text(t).font(HUDFont.body(size)).foregroundColor(color).fixedSize(horizontal: false, vertical: true)
    }
    private func head(_ t: String) -> some View {
        Text(t).font(HUDFont.display(15)).foregroundColor(Palette.text).accessibilityAddTraits(.isHeader)
    }
    private func tick(_ t: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundColor(color).accessibilityHidden(true)
            line(t, 15, Palette.text)
        }
    }
}

private struct HelpRow: View {
    let h: Guide.Help
    @State private var on = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FoldButton(open: on, action: { on.toggle() }) {
                Text(h.f).font(HUDFont.body(15)).foregroundColor(Palette.text)
            }
            .frame(minHeight: 48)
            if on { Text(h.a).font(HUDFont.body(15)).foregroundColor(Palette.dim).fixedSize(horizontal: false, vertical: true).padding(.bottom, 8) }
        }
    }
}

/// Übersicht: Was möchtest du verbinden? Ein Tipp führt auf die passende Seite, die Anleitung ist dort schon offen.
struct GuidesView: View {
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PhotoSpace(.mehr)
                    Text("Was möchtest du verbinden? Tippe es an. Du kommst auf die richtige Seite, und die Schritte sind dort schon offen.")
                        .font(HUDFont.body(16)).foregroundColor(Palette.text)
                    ForEach(Guide.all) { g in AskCard(symbol: g.look.symbol, color: g.look.color, text: g.titel) { Guides.shared.show(g) } }
                    Button("Einführung noch einmal zeigen") { Intro.shared.open() }.buttonStyle(HUDButtonStyle()).padding(.top, 6)
                }.padding(16).padding(.bottom, 40)
            }
        }
        .navigationTitle("Anleitungen")
        .navigationBarTitleDisplayMode(.inline)
    }
}
