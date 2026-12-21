import SwiftUI

// MARK: Server-Aufrufe

struct MealGuess: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String; var grams: Double; var kcal100: Double; var protein100: Double; var carbs100: Double; var fat100: Double
    enum CodingKeys: String, CodingKey { case name, grams, kcal100, protein100, carbs100, fat100 }
}

struct AIPlanDay: Codable, Hashable {
    var day: Int; var kind: String; var title: String; var detail: String
}

struct AIPlan: Codable {
    var created: Date
    var note: String
    var days: [AIPlanDay]
}

extension Cloud {
    func mealPhoto(jpeg: Data) async throws -> [MealGuess] {
        guard loggedIn else { throw CloudError(message: "Für die Foto-Schätzung bitte zuerst unter Mehr › Konto anmelden.") }
        let d = try await raw("/functions/v1/coach", method: "POST", body: ["mode": "meal", "image": jpeg.base64EncodedString()])
        struct R: Codable { var items: [MealGuess]?; var error: String? }
        let r = try JSONDecoder().decode(R.self, from: d)
        if let e = r.error { throw CloudError(message: e) }
        return r.items ?? []
    }

    func weekPlan(context: String) async throws -> AIPlan {
        guard loggedIn else { throw CloudError(message: "Für den KI-Wochenplan bitte zuerst unter Mehr › Konto anmelden.") }
        let d = try await raw("/functions/v1/coach", method: "POST", body: ["mode": "weekplan", "context": context])
        struct R: Codable { var days: [AIPlanDay]?; var note: String?; var error: String? }
        let r = try JSONDecoder().decode(R.self, from: d)
        if let e = r.error { throw CloudError(message: e) }
        guard let days = r.days, !days.isEmpty else { throw CloudError(message: "Der Coach hat keinen Plan geliefert.") }
        return AIPlan(created: Date(), note: r.note ?? "", days: days.sorted { $0.day < $1.day })
    }
}

extension Plans {
    static var aiPlan: AIPlan? { Storage.load("plan-ai.json", as: AIPlan.self) }

    /// KI-Wochenplan als normaler Plan (eine Woche, eine Einheit pro Tag)
    static var aiTraining: TrainingPlan? {
        guard let p = aiPlan else { return nil }
        let stamp = Int(p.created.timeIntervalSince1970)
        let cal = Calendar.current
        let s: [PlanSession] = p.days.enumerated().map { i, d in
            let date = cal.date(byAdding: .day, value: i, to: cal.startOfDay(for: p.created))!
            let label = date.formatted(.dateTime.weekday(.abbreviated))
            let kind: PlanSession.Kind
            switch d.kind {
            case "run": kind = .run
            case "gym": kind = .gym([])
            case "home": kind = .mini("hiit7")
            case "mobility": kind = .mini("calm")
            default: kind = .free
            }
            return PlanSession(id: "ai\(stamp).\(i)", week: 1, title: "\(label) · \(d.title)", detail: d.detail, kind: kind)
        }
        return TrainingPlan(id: "ai", name: "KI-Wochenplan", goal: p.note, weeks: 1, sessions: s)
    }

    @MainActor func makeAIPlan(_ w: WatchManager) async throws {
        let p = try await Cloud.shared.weekPlan(context: CoachContext.build(w))
        Storage.save(p, "plan-ai.json")
        start(Plans.aiTraining!)
    }
}

// MARK: Mahlzeit per Foto

struct MealPhotoView: View {
    let meal: FoodEntry.Meal
    let day: Date
    var onDone: () -> Void
    @ObservedObject private var n = NutritionStore.shared
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @State private var camera = true
    @State private var image: UIImage?
    @State private var items: [MealGuess] = []
    @State private var keep = Set<UUID>()
    @State private var busy = false
    @State private var error = ""

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("FOTO-SCHÄTZUNG").font(HUDFont.display(18, black: true)).foregroundColor(Palette.text)
                        Spacer()
                        Button("SCHLIESSEN") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                    }
                    if let img = image {
                        Image(uiImage: img).resizable().scaledToFill().frame(height: 200).clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                    if busy { HStack { ProgressView().tint(pal.accent); Text("Coach schaut sich dein Essen an …").font(HUDFont.body(15)) } }
                    if !error.isEmpty { Text(error).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                    if !items.isEmpty {
                        Text("Geschätzt. Bitte Mengen prüfen und anpassen.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                        ForEach($items) { $it in
                            Panel {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Button { toggle(it.id) } label: { Text(keep.contains(it.id) ? "☑︎" : "☐").font(.system(size: TextScale.f * 22)).foregroundColor(pal.accent) }
                                        Text(it.name).font(HUDFont.body(16, bold: true)).foregroundColor(Palette.text)
                                        Spacer()
                                        Text("\(Int(it.kcal100 * it.grams / 100)) kcal").font(HUDFont.display(14)).foregroundColor(pal.accent)
                                    }
                                    Stepper(value: $it.grams, in: 5...1500, step: 10) { Text("\(Int(it.grams)) g").font(HUDFont.body(15)) }
                                    Text(String(format: "E %.0f g · K %.0f g · F %.0f g", it.protein100 * it.grams / 100, it.carbs100 * it.grams / 100, it.fat100 * it.grams / 100))
                                        .font(HUDFont.mono(10)).foregroundColor(Palette.dim)
                                }
                            }
                        }
                        let total = items.filter { keep.contains($0.id) }.reduce(0.0) { $0 + $1.kcal100 * $1.grams / 100 }
                        Button("\(keep.count) EINTRAGEN · \(Int(total)) KCAL") { save() }
                            .buttonStyle(HUDButtonStyle(filled: true)).disabled(keep.isEmpty)
                    }
                    Button("NEUES FOTO") { camera = true }.buttonStyle(HUDButtonStyle())
                }.padding(16)
            }
        }
        .sheet(isPresented: $camera) { CameraPicker { img in analyze(img) }.ignoresSafeArea() }
    }

    private func toggle(_ id: UUID) { if keep.contains(id) { keep.remove(id) } else { keep.insert(id) } }

    private func analyze(_ img: UIImage) {
        image = img; items = []; error = ""; busy = true
        guard let jpeg = img.resized(maxSide: 1024).jpegData(compressionQuality: 0.7) else { busy = false; return }
        Task {
            do {
                items = try await Cloud.shared.mealPhoto(jpeg: jpeg)
                keep = Set(items.map(\.id))
                if items.isEmpty { error = "Auf dem Foto wurde kein Essen erkannt." }
            } catch { self.error = (error as? Cloud.CloudError)?.message ?? error.localizedDescription }
            busy = false
        }
    }

    private func save() {
        let cal = Calendar.current
        let date = cal.isDateInToday(day) ? Date() : cal.date(bySettingHour: 12, minute: 0, second: 0, of: day)!
        for it in items where keep.contains(it.id) {
            n.add(FoodEntry(date: date, meal: meal, name: it.name, grams: it.grams, kcal100: it.kcal100, protein100: it.protein100, carbs100: it.carbs100, fat100: it.fat100, barcode: nil))
        }
        dismiss(); onDone()
    }
}

// MARK: KI-Wochenplan erstellen

struct AIPlanButton: View {
    @EnvironmentObject var w: WatchManager
    @State private var busy = false
    @State private var error = ""
    var done: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(busy ? "COACH PLANT DEINE WOCHE …" : "✨ KI-WOCHENPLAN NACH TAGESFORM") {
                busy = true; error = ""
                Task {
                    do { try await Plans.shared.makeAIPlan(w); done() }
                    catch { self.error = (error as? Cloud.CloudError)?.message ?? error.localizedDescription }
                    busy = false
                }
            }
            .buttonStyle(HUDButtonStyle(filled: true)).disabled(busy)
            if !error.isEmpty { Text(error).font(HUDFont.body(13)).foregroundColor(Palette.amber) }
        }
    }
}
