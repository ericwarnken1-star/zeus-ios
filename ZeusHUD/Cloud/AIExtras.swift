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
}

extension Plans {
    static var aiPlan: AIPlan? { Storage.load("plan-ai.json", as: AIPlan.self) }

    /// KI-Wochenplan bis Dezember 2026, jetzt gibt es dafür TrainPlans. Laufende Pläne gehen weiter.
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
    /// Erst auswerten, wenn die Kamera ganz zu ist: Sonst verschwindet die Frage nach der Zustimmung mit ihr
    @State private var pending: UIImage?
    @State private var items: [SpokenItem] = []
    @State private var busy = false
    @State private var error = ""

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PhotoSpace(.essen, bar: false)
                    HStack {
                        Text("Foto-Schätzung").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button("Schließen") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: 130)
                    }
                    if let img = image {
                        Image(uiImage: img).resizable().scaledToFill().frame(height: 200).clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                    if busy { HStack { ProgressView().tint(pal.accent); Text("Coach schaut sich dein Essen an …").font(HUDFont.body(15)) } }
                    if !error.isEmpty { Text(error).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                    if !items.isEmpty {
                        FoodReview(items: $items)
                        Text("Geschätzt. Stimmt etwas nicht? Tippe auf den Namen, um das Lebensmittel oder die Menge zu ändern.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                        Button(items.count == 1 ? "Eintragen" : "Alle \(items.count) eintragen") { Haptic.success(); dismiss(); onDone(); items.enter(open: day) }.buttonStyle(HUDButtonStyle(filled: true))
                    }
                    if let img = image, items.isEmpty, !busy {
                        Button("Dieses Foto auswerten") { analyze(img) }.buttonStyle(HUDButtonStyle(filled: true))
                    }
                    Button("Neues Foto") { camera = true }.buttonStyle(HUDButtonStyle())
                }.padding(16)
            }
        }
        .sheet(isPresented: $camera, onDismiss: { if let p = pending { pending = nil; analyze(p) } }) { CameraPicker { pending = $0 }.ignoresSafeArea() }
    }

    private func analyze(_ img: UIImage) {
        image = img; items = []; error = ""
        guard Cloud.shared.loggedIn else { error = "Für die Foto-Schätzung bitte zuerst unter Mehr › Konto anmelden."; return }
        // Fehlt die Zustimmung noch, geht es danach mit diesem Foto weiter
        Consent.shared.withAI(otherwise: { error = "Ohne Zustimmung wird kein Foto verschickt." }) { error = ""; estimate(img) }
    }

    private func estimate(_ img: UIImage) {
        guard let jpeg = img.resized(maxSide: 1024).jpegData(compressionQuality: 0.7) else { return }
        busy = true
        Task {
            do {
                items = try await Cloud.shared.mealPhoto(jpeg: jpeg).map {
                    SpokenItem(name: $0.name, grams: FoodSpeech.round($0.grams), kcal100: $0.kcal100, protein100: $0.protein100, carbs100: $0.carbs100, fat100: $0.fat100, meal: meal)
                }
                if items.isEmpty { error = "Auf dem Foto wurde kein Essen erkannt." }
            } catch { self.error = (error as? Cloud.CloudError)?.message ?? error.localizedDescription }
            busy = false
        }
    }
}
