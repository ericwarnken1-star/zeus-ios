// Was der Trainingsplan aus dem Rest der App braucht, hier ohne iPhone
import Foundation

@propertyWrapper struct Published<T> { var wrappedValue: T; init(wrappedValue: T) { self.wrappedValue = wrappedValue } }
protocol ObservableObject: AnyObject {}
struct UIBackgroundTaskIdentifier: Equatable { static let invalid = UIBackgroundTaskIdentifier() }
@MainActor final class UIApplication {
    static let shared = UIApplication()
    func beginBackgroundTask(expirationHandler: @escaping () -> Void) -> UIBackgroundTaskIdentifier { .invalid }
    func endBackgroundTask(_ t: UIBackgroundTaskIdentifier) {}
}
enum Storage {
    static var files: [String: Data] = [:]
    static func save<T: Encodable>(_ v: T, _ name: String) { files[name] = try? JSONEncoder().encode(v) }
    static func load<T: Decodable>(_ name: String, as: T.Type) -> T? { files[name].flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
}
@MainActor final class Cloud {
    static let shared = Cloud()
    struct CloudError: Error { let message: String }
    var loggedIn = true, answer = "", path = "", body: [String: Any] = [:]
    func raw(_ path: String, method: String, body: [String: Any]) async throws -> Data { self.path = path; self.body = body; return Data(answer.utf8) }
}
final class WorkoutSession {
    var age = 30, weight = 75, running = false, paused = false, fallbackKcal = 0.0, sport = Sports.by("run"), log: [String] = []
    func begin(steps: Int?, meters: Double?) { running = true; paused = false; log.append("begin") }
    func togglePause() { paused.toggle() }
    func finish(steps: Int?, meters: Double?, notify: Bool) { running = false; log.append("finish") }
    func discard() { running = false; log.append("discard") }
}
final class WatchManager { let workout = WorkoutSession(); var steps: Int?, meters: Double? }
struct Sport { let id: String, met = 5.0 }
enum Sports { static func by(_ id: String) -> Sport { Sport(id: id) } }
struct LiftSet { var date: Date, exercise: String, kg: Double, reps: Int }
final class StrengthLog {
    static let shared = StrengthLog()
    var sets: [LiftSet] = []
    func add(_ s: LiftSet) { sets.append(s) }
    func best(_ ex: String) -> Double? { nil }
}
enum Screenshots { static let active = false }
func spokenTime(_ s: Int) -> String { "\(s) Sekunden" }

class AVSpeechSynthesizer { weak var delegate: AVSpeechSynthesizerDelegate?; var isSpeaking = false; func speak(_ u: AVSpeechUtterance) {} }
class AVSpeechUtterance { var voice: AVSpeechSynthesisVoice?; init(string: String) {} }
class AVSpeechSynthesisVoice { init?(language: String) {} }
protocol AVSpeechSynthesizerDelegate: AnyObject { func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) }
class AVAudioSession {
    enum Category { case playback }
    enum Mode { case voicePrompt }
    struct Options: OptionSet { let rawValue: Int; static let duckOthers = Options(rawValue: 1), mixWithOthers = Options(rawValue: 2), notifyOthersOnDeactivation = Options(rawValue: 4) }
    static func sharedInstance() -> AVAudioSession { AVAudioSession() }
    func setCategory(_ c: Category, mode: Mode, options: Options) throws {}
    func setActive(_ on: Bool, options: Options = []) throws {}
}
@MainActor final class UIImpactFeedbackGenerator { enum Style { case medium }; init(style: Style) {}; func impactOccurred() {} }
enum CoachContext { static func build(_ w: WatchManager) -> String { "Schritte: 5000" } }
final class Notifier { static let shared = Notifier(); func post(_ a: String, _ b: String, id: String) {} }
