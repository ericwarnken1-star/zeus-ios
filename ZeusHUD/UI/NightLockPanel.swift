import SwiftUI

/// Nachtschutz: stellt zurück, was sich nachts auf der Uhr verstellt. Gegenstück auf Android: ui/NightLockPanel.kt.
struct NightLockPanel: View {
    @EnvironmentObject private var w: WatchManager

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: Binding(get: { w.night.on }, set: { w.setNight($0) })) { Text("Nachtschutz").font(HUDFont.body(16)).foregroundColor(Palette.text) }.tint(Palette.green)
                if w.night.on { settings } else {
                    line("Verstellt sich deine Uhr im Schlaf, stellt DigiFit die Einstellungen wieder so ein, wie sie am Abend waren.", Palette.dim)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var settings: some View {
        line("Von", Palette.dim)
        Segmented(options: NightLock.fromChoices.map { ($0, "\($0 / 60 % 24)") }, selection: Binding(get: { w.night.from }, set: { w.setNightTimes($0, w.night.to) }))
        line("Bis", Palette.dim)
        Segmented(options: NightLock.toChoices.map { ($0, "\($0 / 60)") }, selection: Binding(get: { w.night.to }, set: { w.setNightTimes(w.night.from, $0) }))
        Text("Schützt von \(NightLock.clock(w.night.from)) bis \(NightLock.clock(w.night.to)) Uhr").font(HUDFont.body(16)).foregroundColor(Palette.green)
        if !w.isConnected, !w.demo { line("Verbinde und kopple deine Uhr. Ohne Verbindung kann DigiFit nichts zurückstellen.", Palette.amber) }
        if !w.demo, !w.nightRecent().isEmpty { line("Zuletzt zurückgestellt: \(w.nightRecent().joined(separator: ", "))", Palette.text) }
        small("Geschützt sind Zifferblatt, Helligkeit, Vibration, „Nicht stören“, Anheben, Erinnerungen, Pulsmessung und Uhrzeit-Format, soweit deine Uhr das zulässt. Wecker gehören nicht dazu.")
        small("In dieser Zeit geht die Anzeige beim Anheben nicht an. Willst du nachts etwas ändern, mach es in DigiFit. Lass das iPhone in der Nähe und wisch DigiFit nicht weg.")
        if w.pinLock == true { small("Deine Uhr hat auch eine eigene Code-Sperre. DigiFit kann sie noch nicht einschalten.") }
    }

    private func line(_ t: String, _ c: Color) -> some View { Text(t).font(HUDFont.body(14)).foregroundColor(c) }
    private func small(_ t: String) -> some View { Text(t).font(HUDFont.body(13)).foregroundColor(Palette.dim) }
}

/// Nur für Bildschirmfotos
struct NachtschutzDemo: View {
    @EnvironmentObject private var w: WatchManager
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView { VStack(spacing: 14) { SectionTitle(text: "Nachtschutz"); NightLockPanel() }.padding(16) }
        }
        .onAppear { w.setNight(true) }
    }
}
