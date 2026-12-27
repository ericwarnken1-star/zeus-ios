import Foundation
// Nachbau der gebrauchten Teile von HealthKit/CoreLocation, nur für die Prüfung auf Linux
struct CLLocation { var n = 0 }
class HKObjectType: NSObject {
    let identifier: String
    init(id: String) { identifier = id }
    override var hash: Int { identifier.hashValue }
    override func isEqual(_ o: Any?) -> Bool { (o as? HKObjectType)?.identifier == identifier }
    static func workoutType() -> HKWorkoutType { HKWorkoutType(id: "workout") }
}
class HKSampleType: HKObjectType {}
class HKWorkoutType: HKSampleType {}
class HKSeriesType: HKSampleType { static func workoutRoute() -> HKSeriesType { HKSeriesType(id: "route") } }
enum HKQuantityTypeIdentifier: String { case heartRate, restingHeartRate, stepCount, distanceWalkingRunning, distanceCycling, distanceSwimming, distanceDownhillSnowSports, distanceWheelchair, activeEnergyBurned, oxygenSaturation, bloodPressureSystolic, bloodPressureDiastolic, respiratoryRate, dietaryEnergyConsumed, dietaryProtein, dietaryCarbohydrates, dietaryFatTotal, dietaryWater, bodyMass, bodyFatPercentage }
class HKQuantityType: HKSampleType {
    convenience init(_ i: HKQuantityTypeIdentifier) { self.init(id: i.rawValue) }
    static func quantityType(forIdentifier i: HKQuantityTypeIdentifier) -> HKQuantityType? { HKQuantityType(i) }
}
enum HKCategoryTypeIdentifier: String { case sleepAnalysis, mindfulSession }
class HKCategoryType: HKSampleType {
    convenience init(_ i: HKCategoryTypeIdentifier) { self.init(id: i.rawValue) }
    static func categoryType(forIdentifier i: HKCategoryTypeIdentifier) -> HKCategoryType? { HKCategoryType(i) }
}
enum HKCorrelationTypeIdentifier: String { case bloodPressure, food }
class HKCorrelationType: HKSampleType {
    convenience init(_ i: HKCorrelationTypeIdentifier) { self.init(id: i.rawValue) }
    static func correlationType(forIdentifier i: HKCorrelationTypeIdentifier) -> HKCorrelationType? { HKCorrelationType(i) }
}
struct HKUnit { static func count() -> HKUnit { HKUnit() }; static func minute() -> HKUnit { HKUnit() }; static func percent() -> HKUnit { HKUnit() }; static func meter() -> HKUnit { HKUnit() }; static func kilocalorie() -> HKUnit { HKUnit() }; static func millimeterOfMercury() -> HKUnit { HKUnit() }; func unitDivided(by: HKUnit) -> HKUnit { self } }
struct HKQuantity { init(unit: HKUnit, doubleValue: Double) {} }
class HKDevice { init(name: String?, manufacturer: String?, model: String?, hardwareVersion: String?, firmwareVersion: String?, softwareVersion: String?, localIdentifier: String?, udiDeviceIdentifier: String?) {} }
class HKObject: NSObject {}
class HKSample: HKObject {
    let sampleType: HKSampleType, startDate: Date, endDate: Date, metadata: [String: Any]?
    init(t: HKSampleType, s: Date, e: Date, m: [String: Any]?) { sampleType = t; startDate = s; endDate = e; metadata = m }
}
class HKQuantitySample: HKSample {
    init(type: HKQuantityType, quantity: HKQuantity, start: Date, end: Date, device: HKDevice? = nil, metadata: [String: Any]? = nil) { super.init(t: type, s: start, e: end, m: metadata) }
}
class HKCategorySample: HKSample {
    init(type: HKCategoryType, value: Int, start: Date, end: Date, device: HKDevice? = nil, metadata: [String: Any]? = nil) { super.init(t: type, s: start, e: end, m: metadata) }
}
class HKCorrelation: HKSample {
    let correlationType: HKCorrelationType, objects: Set<HKSample>
    init(type: HKCorrelationType, start: Date, end: Date, objects: Set<HKSample>, device: HKDevice? = nil, metadata: [String: Any]? = nil) { correlationType = type; self.objects = objects; super.init(t: type, s: start, e: end, m: metadata) }
}
enum HKCategoryValue: Int { case notApplicable }
enum HKCategoryValueSleepAnalysis: Int { case asleepDeep, asleepCore, asleepREM, awake }
let HKMetadataKeySyncIdentifier = "sid", HKMetadataKeySyncVersion = "sv", HKMetadataKeyWasUserEntered = "ue"
enum HKWorkoutActivityType { case running }
enum LocType { case unknown, outdoor }
class HKWorkoutConfiguration { var activityType = HKWorkoutActivityType.running; var locationType = LocType.unknown }
class HKWorkout: HKSample {}
enum HKWorkoutEventType { case pause, resume }
struct HKWorkoutEvent { init(type: HKWorkoutEventType, dateInterval: DateInterval, metadata: [String: Any]?) {} }
enum HKAuthorizationStatus { case notDetermined, sharingDenied, sharingAuthorized }
struct HKError: Error { enum Code { case errorAuthorizationDenied, errorAuthorizationNotDetermined, errorDatabaseInaccessible, errorHealthDataUnavailable, errorHealthDataRestricted, other }; let code: Code; init(_ c: Code) { code = c } }
enum HKQuery { enum Op { case equalTo }; static func predicateForObjects(withMetadataKey: String, operatorType: Op, value: Any) -> Int { 0 } }

var denied = Set<String>(), saved: [HKSample] = [], routeSaved = false, routeBroken = false
func check(_ l: [HKSample]) throws {   // wie Apple: ganz oder gar nicht
    for s in l { for x in (s as? HKCorrelation)?.objects.map({ $0 }) ?? [s] where denied.contains(x.sampleType.identifier) { throw HKError(.errorAuthorizationDenied) } }
}
class HKHealthStore {
    static func isHealthDataAvailable() -> Bool { true }
    func requestAuthorization(toShare: Set<HKSampleType>, read: Set<HKObjectType>) async throws {}
    func authorizationStatus(for t: HKObjectType) -> HKAuthorizationStatus { denied.contains(t.identifier) ? .sharingDenied : .sharingAuthorized }
    func save(_ s: HKObject) async throws { try await save([s]) }
    func save(_ s: [HKObject]) async throws { let l = s.compactMap { $0 as? HKSample }; try check(l); saved += l }
    func deleteObjects(of: HKObjectType, predicate: Int) async throws -> Int { 0 }
}
class HKWorkoutBuilder {
    init(healthStore: HKHealthStore, configuration: HKWorkoutConfiguration, device: HKDevice?) {}
    func addMetadata(_ m: [String: Any]) async throws {}
    func beginCollection(at: Date) async throws {}
    func addSamples(_ s: [HKSample]) async throws { try check(s); saved += s }
    func addWorkoutEvents(_ e: [HKWorkoutEvent]) async throws {}
    func endCollection(at: Date) async throws {}
    func finishWorkout() async throws -> HKWorkout? { let w = HKWorkout(t: HKObjectType.workoutType(), s: Date(), e: Date(), m: nil); try check([w]); saved.append(w); return w }
}
class HKWorkoutRouteBuilder {
    init(healthStore: HKHealthStore, device: HKDevice?) {}
    func insertRouteData(_ r: [CLLocation]) async throws { if routeBroken { throw HKError(.other) } }
    func finishRoute(with: HKWorkout, metadata: [String: Any]?) async throws -> HKSample { routeSaved = true; return with }
}
enum HealthReader { static let readTypes = Set<HKObjectType>() }
