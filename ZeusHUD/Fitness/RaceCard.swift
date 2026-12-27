import SwiftUI

/// Rennen gegen sich selbst: vor dem Start die Auswahl, unterwegs der Stand. Gerechnet wird in Race.swift.
struct RaceCard: View {
    @Environment(\.palette) var pal
    @ObservedObject private var run = RunSession.shared

    var body: some View {
        if !run.running { setup } else if let v = run.race { live(v) } else { live(RaceStatus(state: .search, mode: run.raceMode)) }
    }

    private var setup: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    IconChip(symbol: "stopwatch.fill", color: Hue.of(Hue.level, pal), size: 36)
                    Text("Rennen gegen dich selbst").font(HUDFont.display(15)).foregroundColor(Palette.text)
                }
                Segmented(options: RaceMode.allCases.map { ($0, $0.label) }, selection: $run.raceMode)
                Text(hint).font(HUDFont.body(15)).foregroundColor(Palette.dim).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    private var hint: String {
        if run.raceMode == .off { return "Du trainierst ohne Vergleich mit früher." }
        let rival = run.raceMode == .best ? "deiner Bestzeit" : "deinem letzten Mal"
        return "Lauf oder fahr einfach los. Erkennt DigiFit eine Strecke von früher, siehst und hörst du, ob du vor oder hinter \(rival) liegst."
    }

    private func live(_ v: RaceStatus) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                if v.track == nil {
                    Label2(text: "Rennen gegen dich selbst")
                    Text(waiting(v.state)).font(HUDFont.body(16)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
                } else {
                    Label2(text: v.state == .done ? "Im Ziel" : "Gegen dich selbst vom \(RaceText.short(v.day))")
                    Text(headline(v)).font(HUDFont.display(28, black: true)).foregroundColor(color(v)).minimumScaleFactor(0.6).lineLimit(1)
                    if v.state != .done { RaceLane(meters: v.meters, color: color(v), rival: v.mode == .best ? "Bestzeit" : "Letztes Mal") }
                    Text(detail(v)).font(HUDFont.body(15)).foregroundColor(v.state == .done ? Palette.text : Palette.dim).fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
    private func waiting(_ s: RaceState) -> String {
        switch s {
        case .none: return "Diese Strecke ist neu. Beim nächsten Mal trittst du hier gegen heute an."
        case .lost: return "Du bist auf einer anderen Strecke, das Rennen ist zu Ende."
        default: return "Strecke wird erkannt. Das dauert etwa 250 Meter."
        }
    }
    private func color(_ v: RaceStatus) -> Color {
        if v.state == .off { return Palette.dim }
        return RaceText.even(v.gap) ? Palette.text : v.gap < 0 ? Palette.green : Palette.amber
    }
    private func headline(_ v: RaceStatus) -> String {
        let done = v.state == .done
        if RaceText.even(v.gap) { return done ? "Genauso schnell" : "Gleichauf" }
        let word = v.gap < 0 ? (done ? "schneller" : "vorn") : (done ? "langsamer" : "zurück")
        return RaceText.time(Int(abs(v.gap).rounded())) + " " + word
    }
    private func detail(_ v: RaceStatus) -> String {
        if v.state == .done { return "als am \(RaceText.day(v.day)), auf " + String(format: "%.2f km", locale: german, v.length / 1000) }
        if v.state == .off { return "Du bist neben der Strecke von damals." }
        let lead = RaceText.even(v.gap) ? "" : "\(Int(abs(v.meters).rounded())) Meter \(v.gap < 0 ? "Vorsprung" : "Rückstand"), "
        return lead + "noch " + String(format: "%.1f km", locale: german, (v.length - v.pos) / 1000) + " bis ins Ziel"
    }
}

/// Zwei Punkte auf einer Bahn: du und dein früheres Ich. Rechts ist vorn, große Abstände werden gestaucht.
private struct RaceLane: View {
    @Environment(\.palette) var pal
    let meters: Double
    let color: Color
    let rival: String

    var body: some View {
        let far = CGFloat((min(400, abs(meters)) / 400).squareRoot()) * (meters < 0 ? 1 : -1)
        VStack(spacing: 2) {
            GeometryReader { g in
                let mid = g.size.width / 2, half = (mid - 9) * 0.92
                let me = mid + half * far, it = mid - half * far
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: AppDesign.current.techy ? 0 : 5).fill(Palette.fill).frame(height: 10)
                    Rectangle().fill(color.opacity(0.6)).frame(width: abs(me - it), height: 6).offset(x: min(me, it))
                    Circle().strokeBorder(Palette.dim, lineWidth: 3).frame(width: 15, height: 15).offset(x: it - 7.5)
                    Circle().fill(pal.accent).frame(width: 18, height: 18).offset(x: me - 9)
                }
                .frame(height: 26)
            }
            .frame(height: 26)
            HStack {
                name(meters < 0 ? rival : "Du")
                Spacer()
                name(meters < 0 ? "Du" : rival)
            }
        }
        .animation(.easeOut(duration: 0.4), value: far)
        .accessibilityHidden(true)
    }
    private func name(_ t: String) -> some View {
        Text(t).font(HUDFont.body(14, bold: true)).foregroundColor(t == "Du" ? pal.accent : Palette.dim)
    }
}
