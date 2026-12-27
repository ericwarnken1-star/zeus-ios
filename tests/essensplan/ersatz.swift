// Ersatz für die Teile der App, die es nur auf dem iPhone gibt. Nur für die Prüfung unter Linux.
import Foundation

let german = Locale(identifier: "de_DE")
protocol ObservableObject: AnyObject {}
@propertyWrapper struct Published<V> { var wrappedValue: V }

enum Storage {
    static func load<T: Decodable>(_ name: String, as: T.Type) -> T? { nil }
    static func save<T: Encodable>(_ value: T, _ name: String) { _ = try! JSONEncoder().encode(value) }
}

struct UIBackgroundTaskIdentifier: Equatable { var id: Int; static let invalid = UIBackgroundTaskIdentifier(id: 0) }
@MainActor final class UIApplication {
    static let shared = UIApplication()
    func beginBackgroundTask(expirationHandler: (@MainActor @Sendable () -> Void)? = nil) -> UIBackgroundTaskIdentifier { .init(id: 1) }
    func endBackgroundTask(_ t: UIBackgroundTaskIdentifier) {}
}

final class Cloud {
    static let shared = Cloud()
    struct CloudError: LocalizedError { let message: String; var code: Int = 0; var errorDescription: String? { message } }
    var loggedIn = true
    var body: [String: Any] = [:]
    var answer = ""
    func raw(_ path: String, method: String = "GET", body: Any? = nil, prefer: String? = nil) async throws -> Data {
        self.body = body as! [String: Any]
        _ = try JSONSerialization.data(withJSONObject: self.body)
        return Data(answer.utf8)
    }
}

struct FoodEntry: Codable, Identifiable, Hashable {
    var id = UUID(); var date: Date; var meal: Meal; var name: String; var grams: Double
    var kcal100: Double; var protein100: Double; var carbs100: Double; var fat100: Double; var barcode: String?
    enum Meal: String, Codable, CaseIterable, Identifiable { case breakfast, lunch, dinner, snack; var id: String { rawValue } }
}
final class NutritionStore {
    static let shared = NutritionStore()
    struct Goals { var kcal = 2200.0 }
    var goals = Goals(), proteinGoal = 130.0, foods: [FoodEntry] = []
    func add(_ e: FoodEntry) { foods.append(e) }
    func remove(_ e: FoodEntry) { foods.removeAll { $0.id == e.id } }
}
struct Sample: Codable, Hashable { var t: Date; var v: Double }
