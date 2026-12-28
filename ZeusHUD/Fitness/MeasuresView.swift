import SwiftUI
import PhotosUI

// Seite „Körpermaße und Fotos“, zu öffnen beim Gewicht. Android: ui/MeasuresScreen.kt, Web: ui-koerpermasse.js

/// Beim Gewicht: letzter Wert und der Weg zur Seite
struct MeasureLink: View {
    @ObservedObject private var store = MeasureStore.shared
    @State private var open = false
    @Environment(\.palette) private var pal
    var body: some View {
        if let s = Measures.summary(store.log) { MealNote(text: s, size: 15) }
        Button("Körpermaße und Fotos") { open = true }.buttonStyle(HUDButtonStyle())
            .sheet(isPresented: $open) { MeasuresView().environment(\.palette, pal) }
    }
}

/// Tagesnummer als Datum für die Auswahl und zurück
private func dayDate(_ d: Int) -> Date {
    let now = Date()
    return Calendar.current.date(byAdding: .day, value: d - GoodStore.number(now), to: now) ?? now
}

struct MeasuresView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Körpermaße und Fotos").font(HUDFont.title).foregroundColor(Palette.text).lineLimit(2).minimumScaleFactor(0.7)
                        Spacer()
                        Button("Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 100)
                    }
                    MeasureInput()
                    MeasureTrend()
                    PhotoPanel()
                }
                .padding(16).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .flashBar()
    }
}

private struct MeasureInput: View {
    @ObservedObject private var store = MeasureStore.shared
    @State private var text: [String: String] = [:]
    @State private var date = Date()
    @State private var how = false

    private func save() {
        var v: [String: Double] = [:]
        for p in Measures.parts {
            let s = text[p.id] ?? ""
            if s.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            guard let x = Measures.parse(s) else { Router.shared.flash("\(p.name): Bitte einen Umfang zwischen 10 und 250 cm eintragen."); return }
            v[p.id] = x
        }
        if v.isEmpty { Router.shared.flash("Trag mindestens ein Maß ein."); return }
        let old = store.log
        store.set(Measures.put(old, GoodStore.number(date), v)); text = [:]; hideKeyboard()
        Router.shared.flash(v.count == 1 ? "Maß eingetragen" : "\(v.count) Maße eingetragen") { MeasureStore.shared.set(old) }
    }

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Körpermaße")
                MealNote(text: "Miss alle zwei bis vier Wochen, am besten morgens. Du musst nicht alles ausfüllen.", color: Palette.text, size: 16)
                ForEach(Measures.parts) { p in
                    HStack(spacing: 10) {
                        Text(p.name).font(HUDFont.body(16)).foregroundColor(Palette.text).lineLimit(1).minimumScaleFactor(0.7).accessibilityHidden(true)
                        Spacer(minLength: 0)
                        TextField(Measures.last(store.log, p.id).map { "zuletzt \(Measures.one($0.v))" } ?? "cm", text: Binding(get: { text[p.id] ?? "" }, set: { text[p.id] = String($0.prefix(5)) }))
                            .keyboardType(.decimalPad).textFieldStyle(HUDFieldStyle()).frame(width: 150).accessibilityLabel("\(p.name) in cm")
                        Text("cm").font(HUDFont.body(15)).foregroundColor(Palette.dim).accessibilityHidden(true)
                    }
                }
                DatePicker("Gemessen am", selection: $date, in: ...Date(), displayedComponents: .date).font(HUDFont.body(16)).foregroundColor(Palette.text).environment(\.locale, german)
                Button("Eintragen") { save() }.buttonStyle(HUDButtonStyle(filled: true))
                Button(how ? "Weniger zeigen" : "So misst du richtig") { withAnimation { how.toggle() } }.buttonStyle(HUDButtonStyle())
                if how { MealNote(text: "Leg das Maßband waagerecht an, ohne es festzuziehen. " + Measures.parts.map { "\($0.name): \($0.how)." }.joined(separator: " "), size: 15) }
            }
        }
    }
}

private struct MeasureTrend: View {
    @ObservedObject private var store = MeasureStore.shared
    @State private var chosen = ""
    @State private var all = false

    var body: some View {
        let log = store.log, have = Measures.parts.filter { Measures.last(log, $0.id) != nil }
        if let part = have.first(where: { $0.id == chosen }) ?? have.first {
            let s = Measures.series(log, part.id), rows = Array(s.reversed().prefix(all ? 400 : 5))
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    Label2(text: "Verlauf")
                    if have.count > 1 {
                        WrapLayout { ForEach(have) { p in Chip(text: p.name, on: p == part) { Haptic.tap(); chosen = p.id; all = false } } }
                    } else { Text(part.name).font(HUDFont.body(17)).foregroundColor(Palette.text) }
                    Text("\(Measures.one(s.last?.v ?? 0)) cm").font(HUDFont.display(28)).foregroundColor(Palette.text)
                    MealNote(text: Measures.change(log, part.id) ?? "Ab der zweiten Messung siehst du hier, was sich verändert.", color: Palette.text, size: 16)
                    if s.count > 1 { HRChart(values: s.suffix(60).map(\.v), color: Hue.weight) }
                    VStack(spacing: 0) {
                        ForEach(rows, id: \.d) { x in
                            HStack {
                                Text(Measures.date(x.d)).font(HUDFont.body(16)).foregroundColor(Palette.text)
                                Spacer()
                                Text("\(Measures.one(x.v)) cm").font(HUDFont.body(16)).foregroundColor(Palette.text)
                                Button {
                                    let old = log
                                    store.set(Measures.remove(log, x.d, part.id))
                                    Router.shared.flash("Maß gelöscht") { MeasureStore.shared.set(old) }
                                } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundColor(Palette.dim).frame(width: 44, height: 44).contentShape(Rectangle()) }
                                    .buttonStyle(.plain).accessibilityLabel("\(part.name) vom \(Measures.date(x.d)) löschen")
                            }
                        }
                    }
                    if s.count > 5 { Button(all ? "Weniger zeigen" : "Alle \(s.count) zeigen") { all.toggle() }.buttonStyle(HUDButtonStyle()) }
                }
            }
        }
    }
}

private struct PhotoPanel: View {
    @ObservedObject private var photos = ProgressPhotos.shared
    /// Gewählte Fotos links und rechts, und ob ein Tipp auf die Reihe darunter das linke wechselt
    @State private var pickLeft: Int?
    @State private var pickRight: Int?
    @State private var leftSide = false
    @State private var busy = false
    @State private var camera = false
    @State private var pending: UIImage?
    @State private var picked: PhotosPickerItem?
    @State private var delete: ProgressPhotos.Photo?

    private func save(_ i: UIImage) {
        busy = true
        Task {
            let p = await photos.add(i, GoodStore.number(Date()))
            busy = false
            if let p { pickRight = p.id; leftSide = false } else { Router.shared.flash("Das Foto ließ sich nicht speichern. Vielleicht ist auf dem iPhone kein Platz mehr.") }
        }
    }

    var body: some View {
        let list = photos.list
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Fortschrittsfotos")
                if let newest = list.last { compare(list, newest) } else {
                    MealNote(text: "Mach ein Foto von dir, immer am selben Platz und im selben Licht. Nach ein paar Wochen siehst du hier vorher und nachher nebeneinander.", color: Palette.text, size: 16)
                }
                HStack(spacing: 8) {
                    Button { camera = true } label: { Label(busy ? "Einen Moment …" : "Foto machen", systemImage: "camera.fill") }.buttonStyle(HUDButtonStyle(filled: true))
                    PhotosPicker(selection: $picked, matching: .images) { Text("Aus Fotos") }.buttonStyle(HUDButtonStyle())
                }
                .disabled(busy)
                MealNote(text: "Maße und Fotos bleiben auf diesem iPhone. Fotos sind in keiner Sicherung, auch nicht in iCloud, und nicht in der Umzugsdatei. Willst du sie behalten, sichere sie vor einem Wechsel über „Teilen“. Löschst du die App, sind sie weg.", size: 13)
            }
        }
        // Erst wenn die Kamera ganz zu ist, speichern
        .sheet(isPresented: $camera, onDismiss: { if let p = pending { pending = nil; save(p) } }) { CameraPicker { pending = $0 }.ignoresSafeArea() }
        .onChange(of: picked) { item in
            guard let item else { return }
            picked = nil; busy = true
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                busy = false
                if let i = data.flatMap(UIImage.init(data:)) { save(i) } else { Router.shared.flash("Das Foto ließ sich nicht öffnen.") }
            }
        }
        .alert("Foto löschen?", isPresented: Binding(get: { delete != nil }, set: { if !$0 { delete = nil } }), presenting: delete) { p in
            Button("Löschen", role: .destructive) { photos.remove(p); Router.shared.flash("Foto gelöscht") }
            Button("Abbrechen", role: .cancel) {}
        } message: { p in Text("Das Foto vom \(Measures.date(p.d)) wird endgültig gelöscht.") }
    }

    @ViewBuilder private func compare(_ list: [ProgressPhotos.Photo], _ newest: ProgressPhotos.Photo) -> some View {
        let setLeft = list.first { $0.id == pickLeft }
        let right = list.first { $0.id == pickRight } ?? list.last { $0 != setLeft } ?? newest
        let left = setLeft.flatMap { $0 == right ? nil : $0 } ?? list.first { $0 != right }
        let now = leftSide ? left ?? right : right
        HStack(alignment: .top, spacing: 10) {
            if let left { PhotoTile(p: left, on: now == left, label: "Links: Foto vom \(Measures.date(left.d))") { leftSide = true } }
            PhotoTile(p: right, on: left != nil && now == right, label: "\(left != nil ? "Rechts: " : "")Foto vom \(Measures.date(right.d))") { leftSide = false }
                .frame(maxWidth: left == nil ? 240 : .infinity)
        }
        .frame(maxWidth: .infinity)
        if list.count > 2 {
            MealNote(text: "Tipp unten auf ein Foto, um es \(now == left ? "links" : "rechts") zu zeigen.")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(list) { p in
                        PhotoTile(p: p, on: p == left || p == right, label: "Foto vom \(Measures.date(p.d)) zeigen", small: true) {
                            if p == left { leftSide = true } else if p == right { leftSide = false } else if leftSide { pickLeft = p.id; pickRight = right.id } else { pickLeft = left?.id; pickRight = p.id }
                        }
                        .frame(width: 96)
                    }
                }
            }
        }
        // Das Foto behält seine Kennung, auch wenn sich das Datum ändert
        DatePicker("Foto vom", selection: Binding(get: { dayDate(now.d) }, set: { d in pickLeft = left?.id; pickRight = right.id; _ = photos.move(now, GoodStore.number(d)) }), in: ...Date(), displayedComponents: .date)
            .font(HUDFont.body(16)).foregroundColor(Palette.text).environment(\.locale, german)
        HStack(spacing: 8) {
            ShareLink(item: ProgressPhotos.url(now)) { Text("Teilen") }.buttonStyle(HUDButtonStyle())
            Button("Löschen") { delete = now }.buttonStyle(HUDButtonStyle())
        }
    }
}

private struct PhotoTile: View {
    let p: ProgressPhotos.Photo
    let on: Bool
    let label: String
    var small = false
    let tap: () -> Void
    @State private var image: UIImage?
    @Environment(\.palette) private var pal

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AppDesign.current.techy ? 4 : 16, style: .continuous)
        Button { Haptic.tap(); tap() } label: {
            VStack(spacing: 0) {
                Color.clear.aspectRatio(small ? 0.92 : 0.75, contentMode: .fit)
                    .overlay { if let image { Image(uiImage: image).resizable().aspectRatio(contentMode: small ? .fill : .fit) } }.clipped()
                Text(Measures.date(p.d)).font(HUDFont.body(small ? 12 : 13)).foregroundColor(Palette.text).multilineTextAlignment(.center).padding(.horizontal, 4).padding(.vertical, 7)
            }
            .frame(maxWidth: .infinity).background(Palette.fill).clipShape(shape)
            .overlay(shape.strokeBorder(on ? pal.accent : Color.clear, lineWidth: 2)).contentShape(shape)
        }
        .buttonStyle(.plain).accessibilityLabel(label).accessibilityAddTraits(on ? .isSelected : [])
        .task(id: p.id) { image = await ProgressPhotos.image(p, small ? 300 : 900) }
    }
}
