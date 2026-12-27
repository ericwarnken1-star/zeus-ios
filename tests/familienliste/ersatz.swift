// Ersatz für die Teile der App, die es nur auf dem iPhone gibt. Nur für die Prüfung unter Linux.
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

let german = Locale(identifier: "de_DE")
protocol ObservableObject: AnyObject {}
@propertyWrapper struct Published<V> { var wrappedValue: V }
enum Screenshots { static let active = false }

/// Liegt im Speicher, aber als JSON, damit das Speichern und Laden mitgeprüft wird
enum Storage {
    nonisolated(unsafe) static var files: [String: Data] = [:]
    static func load<T: Decodable>(_ name: String, as: T.Type) -> T? { files[name].flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
    static func save<T: Encodable>(_ value: T, _ name: String) { files[name] = try! JSONEncoder().encode(value) }
}
@MainActor final class Router {
    static let shared = Router()
    var toast = ""
    func flash(_ s: String, undo: (() -> Void)? = nil) { toast = s }
}

struct UIBackgroundTaskIdentifier: Equatable { var id: Int; static let invalid = UIBackgroundTaskIdentifier(id: 0) }
@MainActor final class UIApplication {
    static let shared = UIApplication()
    func beginBackgroundTask(expirationHandler: (@MainActor @Sendable () -> Void)? = nil) -> UIBackgroundTaskIdentifier { .init(id: 1) }
    func endBackgroundTask(_ t: UIBackgroundTaskIdentifier) {}
}

/// Spricht mit der Brücke zum lokalen Postgres statt mit dem echten Server
final class Cloud {
    static let shared = Cloud()
    struct CloudError: LocalizedError { let message: String; var code: Int = 0; var errorDescription: String? { message } }
    struct Session { var userID: String }
    var session: Session?
    var loggedIn: Bool { session != nil }
    var offline = false, missing = false
    static let bridge = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : ""

    func raw(_ path: String, method: String = "GET", body: Any? = nil, prefer: String? = nil) async throws -> Data { try await send(path, body, session?.userID) }
    func anon(_ path: String, body: Any) async throws -> Data { try await send(path, body, nil) }
    private func send(_ path: String, _ body: Any?, _ user: String?) async throws -> Data {
        if offline { throw URLError(.notConnectedToInternet) }
        if missing { throw CloudError(message: "Could not find the function", code: 404) }
        return try await Self.post(path, try JSONSerialization.data(withJSONObject: body ?? [:]), user)
    }
    static func post(_ path: String, _ body: Data, _ user: String?) async throws -> Data {
        var r = URLRequest(url: URL(string: bridge + path)!); r.httpMethod = "POST"; r.httpBody = body; r.setValue(user, forHTTPHeaderField: "X-User")
        let (d, a) = try await URLSession.shared.data(for: r), code = (a as! HTTPURLResponse).statusCode
        if code != 200 { throw CloudError(message: String(decoding: d, as: UTF8.self), code: code) }
        return d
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
