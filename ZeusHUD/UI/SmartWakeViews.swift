import SwiftUI

// Smart-Wecker und Zifferblätter. Gegenstücke auf Android: ui/SmartWakePanel.kt und ui/FacesPanel.kt.

/// Smart-Wecker einstellen
struct SmartWakePanel: View {
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var s = SmartAlarm.shared

    private var time: Binding<Date> {
        Binding(get: { Calendar.current.date(bySettingHour: s.plan.minute / 60, minute: s.plan.minute % 60, second: 0, of: Date()) ?? Date() },
                set: { d in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                    s.edit { $0.minute = (c.hour ?? 7) * 60 + (c.minute ?? 0) }
                })
    }

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: Binding(get: { s.plan.on }, set: { on in s.edit { $0.on = on } })) { Text("Smart-Wecker").font(HUDFont.body(16)).foregroundColor(Palette.text) }.tint(Palette.green)
                if s.plan.on { settings } else {
                    Text("Weckt dich vor der Weckzeit, sobald du nur noch leicht schläfst. Spätestens zur Weckzeit klingelt er immer.").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var settings: some View {
        DatePicker(selection: time, displayedComponents: .hourAndMinute) { Text("Spätestens um").font(HUDFont.body(16)).foregroundColor(Palette.text) }
            .environment(\.locale, german).frame(minHeight: 44)
        Text("So viel früher darf er wecken").font(HUDFont.body(14)).foregroundColor(Palette.dim)
        Segmented(options: SmartWake.windows.map { ($0, "\($0) min") }, selection: Binding(get: { s.plan.window }, set: { v in s.edit { $0.window = v } }))
        Text("Tage").font(HUDFont.body(14)).foregroundColor(Palette.dim)
        Segmented(options: AlarmTime.presets, selection: Binding(get: { s.plan.days }, set: { v in s.edit { $0.days = v } }))
        HStack(spacing: 5) {
            ForEach(0..<7, id: \.self) { i in
                let on = s.plan.days >> i & 1 != 0
                Button { s.edit { $0.days ^= 1 << i } } label: { Text(WatchAlarm.dayNames[i]).lineLimit(1).fixedSize() }.buttonStyle(HUDButtonStyle(active: on)).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        Text(SmartWake.text(s.plan)).font(HUDFont.body(16)).foregroundColor(Palette.green)
        if s.watchFull { hint("Auf der Uhr sind schon \(AlarmSync.max) Wecker. Lösche einen, damit sie zur Weckzeit auch ohne iPhone klingelt.") }
        else if !w.isConnected, !w.demo { hint("Verbinde deine Uhr. Ohne sie klingelt nur das iPhone, und zwar erst zur Weckzeit.") }
        else if s.plan.backup >= 0 { Text("Zur Sicherheit steht \(SmartWake.clock(s.plan.backup)) Uhr auch als Wecker auf deiner Uhr.").font(HUDFont.body(14)).foregroundColor(Palette.dim) }
        Text("Trag die Uhr nachts, lass das iPhone in der Nähe und wisch DigiFit nicht weg. Ist das iPhone stumm oder ein Fokus an, weckt dich nur die Uhr.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
        Text("DigiFit schätzt den leichten Schlaf aus Puls, Bewegung und den Schlafphasen der Uhr. Das klappt nicht jede Nacht.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
    }

    private func hint(_ t: String) -> some View { Text(t).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
}

/// Der Smart-Wecker klingelt
struct WakeView: View {
    let reason: SmartWake.Reason
    @Environment(\.palette) private var pal
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 20) {
                Text("Guten Morgen").font(HUDFont.display(30, black: true)).foregroundColor(pal.accent)
                TimelineView(.everyMinute) { t in Text(t.date, format: .dateTime.hour().minute()).environment(\.locale, german).font(HUDFont.display(56, black: true)).monospacedDigit().foregroundColor(.white) }
                Text(reason.text).font(HUDFont.body(18)).foregroundColor(.white).multilineTextAlignment(.center)
                Button("Ich bin wach") { SmartAlarm.shared.awake() }.buttonStyle(HUDButtonStyle(filled: true)).frame(width: 220)
            }
            .padding(24)
        }
    }
}

/// Zifferblätter der Uhr: „Zeigen“ schaltet um
struct FacesPanel: View {
    @EnvironmentObject private var w: WatchManager
    @ObservedObject private var s = SmartAlarm.shared
    @State private var rename: WatchFace?
    @State private var text = ""

    var body: some View {
        let note = w.faces.note
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                if !w.isConnected, !w.demo { line("Verbinde und kopple zuerst deine Uhr. Dann siehst du hier ihre Zifferblätter.", Palette.amber) }
                else if let i = w.faces.info {
                    if i.canSwitch { ForEach(i.faces) { row(i, $0) } }
                    else { line("Deine Uhr erlaubt das Umschalten durch eine App nicht. Halte auf der Uhr das Zifferblatt gedrückt, um es dort zu wechseln.", Palette.amber) }
                } else if note == .none { line(FaceNote.asking.text, Palette.dim) }
                if note != .none { line(note.text, note == .done ? Palette.green : note == .failed || note == .noAnswer ? Palette.amber : Palette.dim) }
                if note == .noAnswer { Button("Noch einmal fragen") { w.askFaces() }.buttonStyle(HUDButtonStyle()) }
                if let i = w.faces.info {
                    if i.canSwitch { small("Die Uhr verrät nur die Nummern ihrer Zifferblätter, keine Bilder. Gib ihnen Namen, dann findest du sie schneller.") }
                    if let r = i.room {
                        small((r.kb > 0 ? "Deine Uhr hat Platz für eigene Zifferblätter bis \(r.kb) KB. Hochladen kann DigiFit sie noch nicht." : "Deine Uhr meldet keinen Platz für eigene Zifferblätter.")
                              + " Bildschirmtyp \(r.lcd), Version \(r.tool).")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .alert("Name für das Zifferblatt", isPresented: Binding(get: { rename != nil }, set: { if !$0 { rename = nil } }), presenting: rename) { f in
            TextField("z. B. Sport", text: $text)
            Button("Speichern") { s.nameFace(WatchFaces.key(f), text) }
            Button("Abbrechen", role: .cancel) {}
        }
    }

    private func row(_ i: FaceInfo, _ f: WatchFace) -> some View {
        let on = f.slot == i.current, name = WatchFaces.name(i, f, s.faceNames)
        return HStack(spacing: 8) {
            Text(name).font(HUDFont.body(17)).fontWeight(on ? .bold : .regular).foregroundColor(Palette.text).frame(maxWidth: .infinity, alignment: .leading)
            Button { text = s.faceNames[WatchFaces.key(f)] ?? ""; rename = f } label: { Image(systemName: "pencil") }
                .buttonStyle(HUDButtonStyle()).frame(width: 52).accessibilityLabel("\(name) umbenennen")
            Button(on ? "Ist an" : "Zeigen") { if !on { w.switchFace(f.slot) } }
                .buttonStyle(HUDButtonStyle(active: on)).frame(width: 96).disabled(!on && w.faces.note == .switching).accessibilityLabel(on ? "\(name) ist an" : "\(name) zeigen")
        }
        .frame(minHeight: 52)
    }

    private func line(_ t: String, _ c: Color) -> some View { Text(t).font(HUDFont.body(14)).foregroundColor(c) }
    private func small(_ t: String) -> some View { Text(t).font(HUDFont.body(13)).foregroundColor(Palette.dim) }
}

/// Nur für Bildschirmfotos: beide Bereiche der Seite „Uhr“
struct UhrNeuesDemo: View {
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) { SectionTitle(text: "Smart-Wecker"); SmartWakePanel(); SectionTitle(text: "Zifferblätter"); FacesPanel() }.padding(16)
            }
        }
        .onAppear { SmartAlarm.shared.demo() }
    }
}
