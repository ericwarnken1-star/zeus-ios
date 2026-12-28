import SwiftUI

// Wecker der Uhr. Gegenstücke: Android ui/AlarmPanel.kt, Web js/ui-watch.js. Die Regeln stehen in Fitness/TrainingRules.swift (AlarmTime).

private extension WatchAlarm {
    var ring: AlarmTime.Ring { .init(hour: hour, minute: minute, enabled: enabled, days: Int(repeatMask)) }
}

private let alarmsFull = "Die Uhr nimmt höchstens \(AlarmSync.max) Wecker."

/// Wecker der Uhr: antippen zum Ändern, der Schalter rechts macht ihn an und aus
struct AlarmPanel: View {
    @EnvironmentObject private var w: WatchManager
    @Environment(\.palette) private var pal
    @State private var edit: WatchAlarm?
    @State private var fresh = false
    /// Die Sicherung vom Smart-Wecker verwaltet DigiFit selbst
    @ObservedObject private var smart = SmartAlarm.shared

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                if w.alarms.isEmpty { Text("Keine Wecker. Nach dem Koppeln liest die App die Wecker der Uhr.").font(HUDFont.body(14)).foregroundColor(Palette.dim) }
                TimelineView(.everyMinute) { t in
                    if let s = AlarmTime.text(w.alarms.map(\.ring), now: t.date) { Text(s).font(HUDFont.body(16)).foregroundColor(Palette.green) }
                }
                ForEach(w.alarms) { a in
                    if a.id != w.alarms.first?.id { Divider() }
                    if a.repeatMask == 0, a.hour * 60 + a.minute == smart.plan.backup {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(a.timeText).font(HUDFont.display(24)).monospacedDigit().foregroundColor(Palette.dim)
                            Text("Sicherung vom Smart-Wecker").font(HUDFont.body(14)).foregroundColor(Palette.dim)
                        }
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).accessibilityElement(children: .combine)
                    } else { HStack {
                        Button { edit = a } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(a.timeText).font(HUDFont.display(24)).monospacedDigit().foregroundColor(a.enabled ? Palette.text : Palette.dim)
                                Text(AlarmTime.days(Int(a.repeatMask))).font(HUDFont.body(14)).foregroundColor(Palette.dim)
                            }
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityHint("Ändern")
                        Toggle("Wecker \(a.timeText)", isOn: Binding(get: { a.enabled }, set: { on in
                            w.setAlarms(w.alarms.map { var x = $0; if x.id == a.id { x.enabled = on }; return x })
                        }))
                        .labelsHidden().tint(Palette.green)
                    } }
                }
                if w.alarmNote != .none {
                    Text(w.alarmNote.text).font(HUDFont.body(14))
                        .foregroundColor(w.alarmNote == .saved ? Palette.green : w.alarmNote == .sending ? Palette.dim : Palette.amber)
                }
                Button { if w.alarms.count >= AlarmSync.max { Router.shared.flash(alarmsFull) } else { fresh = true } } label: { Label("Neuer Wecker", systemImage: "plus") }
                    .buttonStyle(HUDButtonStyle(filled: true))
                Text("Zum Ändern antippen. Jede Änderung geht von selbst an die Uhr.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
            }
        }
        .sheet(isPresented: $fresh) { AlarmEditor(old: nil).environmentObject(w).environment(\.palette, pal) }
        .sheet(item: $edit) { AlarmEditor(old: $0).environmentObject(w).environment(\.palette, pal) }
    }
}

/// Wecker anlegen oder ändern
struct AlarmEditor: View {
    let old: WatchAlarm?
    @EnvironmentObject private var w: WatchManager
    @Environment(\.palette) private var pal
    @Environment(\.dismiss) private var dismiss
    @State private var time: Date
    @State private var days: Int

    init(old: WatchAlarm?) {
        self.old = old
        _time = State(initialValue: Calendar.current.date(bySettingHour: old?.hour ?? 7, minute: old?.minute ?? 0, second: 0, of: Date()) ?? Date())
        _days = State(initialValue: Int(old?.repeatMask ?? 0))
    }

    private var ring: AlarmTime.Ring {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        return .init(hour: c.hour ?? 7, minute: c.minute ?? 0, enabled: true, days: days)
    }

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HStack {
                        Text(old == nil ? "Neuer Wecker" : "Wecker ändern").font(HUDFont.title).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer()
                        Button("Abbrechen") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 120)
                    }
                    DatePicker("Uhrzeit", selection: $time, displayedComponents: .hourAndMinute).labelsHidden().datePickerStyle(.wheel)
                        .environment(\.locale, german).frame(height: 170).clipped()
                    Segmented(options: AlarmTime.presets, selection: $days)
                    HStack(spacing: 5) {
                        ForEach(0..<7, id: \.self) { i in
                            let on = days >> i & 1 != 0
                            Button { days ^= 1 << i } label: { Text(WatchAlarm.dayNames[i]).lineLimit(1).fixedSize() }.buttonStyle(HUDButtonStyle(active: on)).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    if let s = AlarmTime.text([ring], now: Date()) { Text(s).font(HUDFont.body(16)).foregroundColor(Palette.dim) }
                    Button("Speichern") { save() }.buttonStyle(HUDButtonStyle(filled: true))
                    if let old { Button("Wecker löschen") { remove(old) }.buttonStyle(HUDButtonStyle()) }
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
        }
    }

    private func save() {
        let l = w.alarms, new = ring
        // Die gemeinsame Regel arbeitet ohne Kennung, die alten Wecker behalten ihre
        if let put = AlarmTime.put(l.map(\.ring), old.flatMap { o in l.firstIndex { $0.id == o.id } } ?? -1, new, max: AlarmSync.max) {
            w.setAlarms(put.map { r in
                var a = l.first { $0.ring.same(r) } ?? (r.same(new) ? old : nil) ?? WatchAlarm(hour: r.hour, minute: r.minute, enabled: r.enabled, repeatMask: UInt8(r.days))
                a.hour = r.hour; a.minute = r.minute; a.enabled = r.enabled; a.repeatMask = UInt8(r.days)
                return a
            })
            Haptic.success()
        } else { Router.shared.flash(alarmsFull) }
        dismiss()
    }

    private func remove(_ a: WatchAlarm) {
        w.setAlarms(w.alarms.filter { $0.id != a.id })
        dismiss()
        Router.shared.flash("Wecker \(a.timeText) gelöscht") {
            if w.alarms.count < AlarmSync.max, !w.alarms.contains(where: { AlarmSync.key($0) == AlarmSync.key(a) }) { w.setAlarms(w.alarms + [a]) }
        }
    }
}
