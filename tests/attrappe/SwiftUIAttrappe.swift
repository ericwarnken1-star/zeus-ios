// Nur für die Typprüfung unter Linux: Namen und Signaturen aus SwiftUI, Charts, MapKit, HealthKit … ohne Funktion
import Foundation

@MainActor @preconcurrency protocol View { associatedtype Body: View; @ViewBuilder @MainActor var body: Body { get } }
extension Never: View { typealias Body = Never; var body: Never { fatalError() } }
struct EmptyView: View { typealias Body = Never; var body: Never { fatalError() } }
struct Leaf: View { typealias Body = Never; var body: Never { fatalError() } }
struct TupleView<T>: View { let t: T; typealias Body = Never; var body: Never { fatalError() } }
struct Either<A: View, B: View>: View { typealias Body = Never; var body: Never { fatalError() } }
extension Optional: View where Wrapped: View { typealias Body = Never; var body: Never { fatalError() } }
@resultBuilder enum ViewBuilder {
    static func buildBlock() -> EmptyView { EmptyView() }
    static func buildBlock<C: View>(_ c: C) -> C { c }
    static func buildBlock<each C: View>(_ c: repeat each C) -> TupleView<(repeat each C)> { TupleView(t: (repeat each c)) }
    static func buildIf<C: View>(_ c: C?) -> C? { c }
    static func buildEither<A: View, B: View>(first: A) -> Either<A, B> { fatalError() }
    static func buildEither<A: View, B: View>(second: B) -> Either<A, B> { fatalError() }
    static func buildExpression<C: View>(_ c: C) -> C { c }
}
class Combine { }
protocol ObservableObject: AnyObject { }
@propertyWrapper struct Published<V> { var wrappedValue: V; init(wrappedValue: V) { self.wrappedValue = wrappedValue }; var projectedValue: Int { 0 } }
@propertyWrapper struct State<V> { init(wrappedValue: V) { fatalError() }; init(initialValue: V) { fatalError() }; var wrappedValue: V { get { fatalError() } nonmutating set { } }; var projectedValue: Binding<V> { fatalError() } }
extension State { init() where V: ExpressibleByNilLiteral { fatalError() } }
@propertyWrapper @dynamicMemberLookup struct Binding<V> { init(get: @escaping () -> V, set: @escaping (V) -> Void) { }; var wrappedValue: V { get { fatalError() } nonmutating set { } }; var projectedValue: Binding<V> { self }
    subscript<T>(dynamicMember k: WritableKeyPath<V, T>) -> Binding<T> { fatalError() }; static func constant(_ v: V) -> Binding<V> { fatalError() } }
@dynamicMemberLookup struct ObjectWrapper<O: AnyObject> { subscript<T>(dynamicMember k: ReferenceWritableKeyPath<O, T>) -> Binding<T> { fatalError() } }
@propertyWrapper @MainActor struct ObservedObject<O: ObservableObject> { init(wrappedValue: O) { self.wrappedValue = wrappedValue }; var wrappedValue: O; var projectedValue: ObjectWrapper<O> { fatalError() } }
@propertyWrapper @MainActor struct StateObject<O: ObservableObject> { init(wrappedValue: @autoclosure @escaping () -> O) { }; var wrappedValue: O { fatalError() }; var projectedValue: ObjectWrapper<O> { fatalError() } }
@propertyWrapper @MainActor struct EnvironmentObject<O: ObservableObject> { init() { }; var wrappedValue: O { fatalError() }; var projectedValue: ObjectWrapper<O> { fatalError() } }
@propertyWrapper struct AppStorage<V> { init(wrappedValue: V, _ k: String) { fatalError() }; var wrappedValue: V { get { fatalError() } nonmutating set { } }; var projectedValue: Binding<V> { fatalError() } }
@propertyWrapper struct Environment<V> { init(_ k: KeyPath<EnvironmentValues, V>) { }; var wrappedValue: V { fatalError() } }
protocol EnvironmentKey { associatedtype Value; static var defaultValue: Value { get } }
struct DismissAction { func callAsFunction() { } }
struct EnvironmentValues { var accessibilityReduceMotion: Bool { false }; subscript<K: EnvironmentKey>(k: K.Type) -> K.Value { get { fatalError() } set { } }; var dismiss: DismissAction { fatalError() }; var locale: Locale { get { fatalError() } set { } } }
@propertyWrapper struct FocusState<V: Hashable> { init() { }; var wrappedValue: V { fatalError() }; @propertyWrapper struct Binding { var wrappedValue: V } }

struct HorizontalAlignment { static let leading = Self(), center = Self(), trailing = Self() }
struct VerticalAlignment { static let top = Self(), center = Self(), bottom = Self(), firstTextBaseline = Self() }
struct Alignment { static let leading = Self(), center = Self(), trailing = Self(), top = Self(), bottom = Self(), topLeading = Self(), bottomTrailing = Self() }
struct UnitPoint { static let leading = Self(), center = Self(), trailing = Self(), top = Self(), bottom = Self(), topLeading = Self(), bottomTrailing = Self() }
enum VerticalEdge { case top, bottom }
struct Edge { struct Set: OptionSet { let rawValue: Int; static let horizontal = Set(rawValue: 1), vertical = Set(rawValue: 2), top = Set(rawValue: 4), bottom = Set(rawValue: 8), leading = Set(rawValue: 16), all = Set(rawValue: 31) } }
struct Axis { struct Set: OptionSet { let rawValue: Int; static let horizontal = Set(rawValue: 1), vertical = Set(rawValue: 2) } }
struct VStack<C: View>: View { init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) { }; typealias Body = Never; var body: Never { fatalError() } }
struct HStack<C: View>: View { init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) { }; typealias Body = Never; var body: Never { fatalError() } }
struct ZStack<C: View>: View { init(alignment: Alignment = .center, @ViewBuilder content: () -> C) { }; typealias Body = Never; var body: Never { fatalError() } }
struct ScrollView<C: View>: View { init(_ a: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> C) { }; typealias Body = Never; var body: Never { fatalError() } }
struct GridItem { enum Size { case flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity), fixed(CGFloat) }; init(_ s: Size = .flexible(), spacing: CGFloat? = nil) { } }
struct LazyVGrid<C: View>: View { init(columns: [GridItem], spacing: CGFloat? = nil, @ViewBuilder content: () -> C) { }; typealias Body = Never; var body: Never { fatalError() } }
struct ForEach<D: RandomAccessCollection, ID: Hashable, C>: View { typealias Body = Never; var body: Never { fatalError() } }
extension ForEach where C: View {
    init(_ d: D, @ViewBuilder content: @escaping (D.Element) -> C) where D.Element: Identifiable, ID == D.Element.ID { }
    init(_ d: D, id: KeyPath<D.Element, ID>, @ViewBuilder content: @escaping (D.Element) -> C) { }
    init(_ d: Range<Int>, @ViewBuilder content: @escaping (Int) -> C) where D == Range<Int>, ID == Int { }
}
struct Text: View { init(_ s: String) { }; typealias Body = Never; var body: Never { fatalError() }
    enum Case { case uppercase }
    func font(_ f: Font?) -> Text { self }; func foregroundColor(_ c: Color?) -> Text { self }; func monospacedDigit() -> Text { self }; func tracking(_ t: CGFloat) -> Text { self }; func bold() -> Text { self } }
struct Image: View { init(systemName: String) { }; typealias Body = Never; var body: Never { fatalError() } }
struct Spacer: View { init(minLength: CGFloat? = nil) { }; typealias Body = Never; var body: Never { fatalError() } }
struct Divider: View { init() { }; typealias Body = Never; var body: Never { fatalError() } }
struct Label<T: View, I: View>: View { typealias Body = Never; var body: Never { fatalError() } }
extension Label where T == Text, I == Image { init(_ t: String, systemImage: String) { } }
struct ButtonRole { static let destructive = Self(), cancel = Self() }
struct Button<L: View>: View { init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) { }; typealias Body = Never; var body: Never { fatalError() } }
extension Button where L == Text { init(_ t: String, action: @escaping @MainActor () -> Void) { }; init(_ t: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) { } }
struct Toggle<L: View>: View { init(isOn: Binding<Bool>, @ViewBuilder label: () -> L) { }; typealias Body = Never; var body: Never { fatalError() } }
extension Toggle where L == Text { init(_ t: String, isOn: Binding<Bool>) { } }
struct ProgressView: View { init() { }; typealias Body = Never; var body: Never { fatalError() } }
struct DatePicker<L: View>: View { typealias Body = Never; var body: Never { fatalError() } }
struct DatePickerComponents: OptionSet { let rawValue: Int; static let hourAndMinute = Self(rawValue: 1), date = Self(rawValue: 2) }
extension DatePicker where L == Text { init(_ t: String, selection: Binding<Date>, displayedComponents: DatePickerComponents) { } }
struct GeometryProxy { var size: CGSize { fatalError() }; subscript<T>(_ a: Anchor<T>) -> T { fatalError() } }
struct Anchor<T> { }
struct GeometryReader<C: View>: View { init(@ViewBuilder content: @escaping (GeometryProxy) -> C) { }; typealias Body = Never; var body: Never { fatalError() } }
struct EveryMinute { }
protocol TimelineSchedule { }
extension EveryMinute: TimelineSchedule { }
extension TimelineSchedule where Self == EveryMinute { static var everyMinute: EveryMinute { fatalError() } }
struct TimelineContext { let date: Date }
struct TimelineView<S: TimelineSchedule, C>: View { typealias Body = Never; var body: Never { fatalError() } }
extension TimelineView where C: View { init(_ s: S, @ViewBuilder content: @escaping (TimelineContext) -> C) { } }

struct Font { enum Weight { case regular, medium, semibold, bold, heavy }; static func system(size: CGFloat, weight: Weight = .regular) -> Font { fatalError() } }
protocol ShapeStyle { }
struct Color: View, ShapeStyle, Hashable { typealias Body = Never; var body: Never { fatalError() }; init(red: Double, green: Double, blue: Double, opacity: Double = 1) { }; enum Space { case sRGB }; init(_ s: Space, red: Double, green: Double, blue: Double, opacity: Double = 1) { }; func opacity(_ d: Double) -> Color { self }
    static let clear = Color(red: 0, green: 0, blue: 0), white = clear, black = clear, gray = clear }
extension ShapeStyle where Self == Color { static var white: Color { fatalError() }; static var clear: Color { fatalError() } }
struct LinearGradient: View, ShapeStyle { typealias Body = Never; var body: Never { fatalError() }; init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) { } }
struct StrokeStyle { enum Cap { case round, butt }; enum Join { case round }; init(lineWidth: CGFloat = 1, lineCap: Cap = .butt, lineJoin: Join = .round, dash: [CGFloat] = []) { } }
struct Path { init() { }; init(ellipseIn r: CGRect) { }; mutating func move(to p: CGPoint) { }; mutating func addLine(to p: CGPoint) { }; mutating func closeSubpath() { } }
protocol Shape: View { }
extension Shape { typealias Body = Never; var body: Never { fatalError() }
    func fill(_ c: Color) -> some View { Leaf() }; func fill(_ c: LinearGradient) -> some View { Leaf() }; func stroke(_ c: Color, lineWidth: CGFloat = 1) -> some View { Leaf() } }
enum RoundedCornerStyle { case continuous, circular }
struct RoundedRectangle: Shape { init(cornerRadius: CGFloat, style: RoundedCornerStyle = .circular) { } }
struct Rectangle: Shape { init() { } }
struct Circle: Shape { init() { } }
struct Group<C: View>: View { init(@ViewBuilder content: () -> C) { }; typealias Body = Never; var body: Never { fatalError() } }
struct Capsule: Shape { init() { } }
struct GraphicsContext { struct Shading { static func color(_ c: Color) -> Shading { fatalError() } }; func fill(_ p: Path, with s: Shading) { }; func stroke(_ p: Path, with s: Shading, style: StrokeStyle) { } }
struct Canvas: View { init(renderer: @escaping (inout GraphicsContext, CGSize) -> Void) { }; typealias Body = Never; var body: Never { fatalError() } }

protocol ButtonStyle { }
struct PlainButtonStyle: ButtonStyle { }
extension ButtonStyle where Self == PlainButtonStyle { static var plain: PlainButtonStyle { fatalError() } }
protocol DatePickerStyle { }
struct WheelStyle: DatePickerStyle { }
extension DatePickerStyle where Self == WheelStyle { static var wheel: WheelStyle { fatalError() } }
struct AccessibilityTraits: OptionSet { let rawValue: Int; static let isSelected = Self(rawValue: 1), isHeader = Self(rawValue: 2) }
struct AccessibilityChildBehavior { static let combine = Self(), ignore = Self(), contain = Self() }
enum TextAlignment { case leading, center, trailing }
struct Pub<T> { func receive(on: RunLoop) -> Pub<T> { self } }
extension NotificationCenter { func publisher(for n: Notification.Name) -> Pub<Notification> { fatalError() } }

extension View {
    func font(_ f: Font?) -> some View { self }
    func foregroundColor(_ c: Color?) -> some View { self }
    func foregroundStyle<S: ShapeStyle>(_ s: S) -> some View { self }
    func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View { self }
    func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> some View { self }
    func padding(_ e: Edge.Set = .all, _ l: CGFloat? = nil) -> some View { self }
    func padding(_ l: CGFloat) -> some View { self }
    func lineLimit(_ n: Int?) -> some View { self }
    func minimumScaleFactor(_ f: CGFloat) -> some View { self }
    func fixedSize() -> some View { self }
    func fixedSize(horizontal: Bool, vertical: Bool) -> some View { self }
    func layoutPriority(_ d: Double) -> some View { self }
    func monospacedDigit() -> some View { self }
    func tracking(_ t: CGFloat) -> some View { self }
    func textCase(_ t: Text.Case?) -> some View { self }
    func multilineTextAlignment(_ a: TextAlignment) -> some View { self }
    func buttonStyle<S: ButtonStyle>(_ s: S) -> some View { self }
    func datePickerStyle<S: DatePickerStyle>(_ s: S) -> some View { self }
    func labelsHidden() -> some View { self }
    func tint(_ c: Color?) -> some View { self }
    func opacity(_ d: Double) -> some View { self }
    func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
    func shadow(color: Color = .black, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
    func clipShape<S: Shape>(_ s: S) -> some View { self }
    func clipped() -> some View { self }
    func contentShape<S: Shape>(_ s: S) -> some View { self }
    func background<V: View>(_ v: V, alignment: Alignment = .center) -> some View { self }
    func overlay<V: View>(_ v: V, alignment: Alignment = .center) -> some View { self }
    func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View { self }
    func accessibilityLabel(_ s: String) -> some View { self }
    func accessibilityHint(_ s: String) -> some View { self }
    func accessibilityHidden(_ b: Bool) -> some View { self }
    func accessibilityAddTraits(_ t: AccessibilityTraits) -> some View { self }
    func environment<V>(_ k: WritableKeyPath<EnvironmentValues, V>, _ v: V) -> some View { self }
    func environmentObject<O: ObservableObject>(_ o: O) -> some View { self }
    func onAppear(perform a: (() -> Void)? = nil) -> some View { self }
    func onChange<V: Equatable>(of v: V, perform a: @escaping (V) -> Void) -> some View { self }
    func onReceive<T>(_ p: Pub<T>, perform a: @escaping (T) -> Void) -> some View { self }
    func onTapGesture(count: Int = 1, perform a: @escaping (CGPoint) -> Void) -> some View { self }
    func task(_ a: @escaping @MainActor () async -> Void) -> some View { self }
    func sheet<V: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> V) -> some View { self }
    func sheet<I: Identifiable, V: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> V) -> some View { self }
    func alert<A: View, M: View>(_ t: String, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { self }
    func safeAreaInset<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View { self }
    func id<I: Hashable>(_ i: I) -> some View { self }
    func disabled(_ b: Bool) -> some View { self }
}

// Charts
@resultBuilder enum ChartContentBuilder {
    static func buildBlock<each C: ChartContent>(_ c: repeat each C) -> CC { fatalError() }
    static func buildExpression<C: ChartContent>(_ c: C) -> C { c }
}
protocol ChartContent { }
struct CC: ChartContent { }
extension ForEach: ChartContent where C: ChartContent { }
extension ForEach where C: ChartContent { init(_ d: D, @ChartContentBuilder content: @escaping (D.Element) -> C) where D.Element: Identifiable, ID == D.Element.ID { } }
protocol Plottable { }
extension Double: Plottable { }
extension String: Plottable { }
extension Date: Plottable { }
struct PlottableValue<V> { static func value(_ s: String, _ v: V) -> PlottableValue<V> { fatalError() } }
extension PlottableValue where V == Date { static func value(_ s: String, _ v: Date, unit: Calendar.Component) -> PlottableValue<Date> { fatalError() } }
struct MarkDimension { static func ratio(_ d: Double) -> Self { fatalError() }; static let automatic = Self() }
struct BarMark: ChartContent { init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, width: MarkDimension = .automatic) { } }
struct LineMark: ChartContent { init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) { } }
struct PointMark: ChartContent { init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) { } }
struct AreaMark: ChartContent { init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) { } }
struct RuleMark: ChartContent { init<Y: Plottable>(y: PlottableValue<Y>) { }; init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) { } }
enum Interp { case monotone, linear }
extension ChartContent {
    func foregroundStyle<S: ShapeStyle>(_ s: S) -> CC { fatalError() }
    func foregroundStyle<V: Plottable>(by v: PlottableValue<V>) -> CC { fatalError() }
    func cornerRadius(_ r: CGFloat) -> CC { fatalError() }
    func opacity(_ d: Double) -> CC { fatalError() }
    func lineStyle(_ s: StrokeStyle) -> CC { fatalError() }
    func interpolationMethod(_ i: Interp) -> CC { fatalError() }
    func symbolSize(_ s: CGFloat) -> CC { fatalError() }
}
struct Chart: View { init(@ChartContentBuilder content: () -> CC) { }; init<C: ChartContent>(@ChartContentBuilder _ content: () -> C) { fatalError() }
    init<D: RandomAccessCollection, C: ChartContent>(_ d: D, @ChartContentBuilder content: @escaping (D.Element) -> C) where D.Element: Identifiable { }
    typealias Body = Never; var body: Never { fatalError() } }
struct ChartProxy { var plotAreaFrame: Anchor<CGRect> { fatalError() } }
protocol AxisContent { }
struct AxisMarks: AxisContent { struct Values { static func stride(by: Calendar.Component, count: Int = 1) -> Values { fatalError() }; static let automatic = Values() }
    init(values: Values = .automatic, @AxisMarkBuilder content: @escaping (Int) -> AM) { } }
@resultBuilder enum AxisMarkBuilder { static func buildBlock(_ a: AM...) -> AM { fatalError() } }
struct AM { func foregroundStyle(_ c: Color) -> AM { self } }
func AxisGridLine() -> AM { AM() }
func AxisValueLabel() -> AM { AM() }
func AxisValueLabel(format: Date.FormatStyle, centered: Bool? = nil) -> AM { AM() }
extension View {
    func chartOverlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> V) -> some View { self }
    func chartXAxis(content: () -> AxisMarks) -> some View { self }
    func chartYAxis(content: () -> AxisMarks) -> some View { self }
    func chartXScale(domain: ClosedRange<Date>) -> some View { self }
    func chartYScale(domain: ClosedRange<Double>) -> some View { self }
    func chartForegroundStyleScale(_ d: KeyValuePairs<String, Color>) -> some View { self }
}

// CoreLocation, HealthKit, UIKit, Mitteilungen
struct CLLocationCoordinate2D { var latitude, longitude: Double; init(latitude: Double, longitude: Double) { self.latitude = latitude; self.longitude = longitude } }
typealias CLLocationDistance = Double
class CLLocation: NSObject { var coordinate: CLLocationCoordinate2D { fatalError() }; var altitude = 0.0, horizontalAccuracy = 0.0, verticalAccuracy = 0.0, speed = 0.0, course = 0.0, timestamp = Date()
    init(latitude: Double, longitude: Double) { }; func distance(from: CLLocation) -> Double { 0 }
    init(coordinate c: CLLocationCoordinate2D, altitude: Double, horizontalAccuracy: Double, verticalAccuracy: Double, timestamp: Date) { } }
enum CLAuthorizationStatus { case notDetermined, denied, restricted, authorizedWhenInUse, authorizedAlways }
enum CLAccuracyAuthorization { case fullAccuracy, reducedAccuracy }
enum CLActivityType { case fitness, other }
let kCLLocationAccuracyBest = 0.0
protocol CLLocationManagerDelegate: AnyObject { }
class CLLocationManager: NSObject { weak var delegate: CLLocationManagerDelegate?; var authorizationStatus: CLAuthorizationStatus { .denied }; var accuracyAuthorization: CLAccuracyAuthorization { .fullAccuracy }; var desiredAccuracy = 0.0, distanceFilter = 0.0, activityType = CLActivityType.fitness
    var allowsBackgroundLocationUpdates = false, pausesLocationUpdatesAutomatically = false, showsBackgroundLocationIndicator = false; var location: CLLocation? { nil }
    func requestWhenInUseAuthorization() { }; func startUpdatingLocation() { }; func stopUpdatingLocation() { }; func requestLocation() { }; func requestTemporaryFullAccuracyAuthorization(withPurposeKey: String) { } }
protocol AVSpeechSynthesizerDelegate: AnyObject { }
class AVSpeechSynthesisVoice { init?(language: String) { } }
class AVSpeechUtterance { init(string: String) { }; var voice: AVSpeechSynthesisVoice?; var rate: Float = 0 }
class AVSpeechSynthesizer { weak var delegate: AVSpeechSynthesizerDelegate?; var isSpeaking = false; func speak(_ u: AVSpeechUtterance) { } }
class AVAudioSession { enum Category { case playback }; enum Mode { case `default`, voicePrompt, spokenAudio }; struct CategoryOptions: OptionSet { let rawValue: Int; static let duckOthers = Self(rawValue: 1), mixWithOthers = Self(rawValue: 2), interruptSpokenAudioAndMixWithOthers = Self(rawValue: 4) }
    struct SetActiveOptions: OptionSet { let rawValue: Int; static let notifyOthersOnDeactivation = Self(rawValue: 1) }
    static func sharedInstance() -> AVAudioSession { fatalError() }; func setCategory(_ c: Category, mode: Mode = .default, options: CategoryOptions = []) throws { }; func setActive(_ b: Bool, options: SetActiveOptions = []) throws { } }
class MKMapView { }
class RepCoord<C> { let coordinator: C; init(_ c: C) { coordinator = c } }
@MainActor protocol UIViewRepresentable: View where Body == Never { associatedtype UIViewType; associatedtype Coordinator = Void; typealias Context = RepCoord<Coordinator> }
extension UIViewRepresentable { var body: Never { fatalError() } }
@MainActor protocol UIViewControllerRepresentable: View where Body == Never { associatedtype Coordinator = Void; typealias Context = RepCoord<Coordinator> }
extension UIViewControllerRepresentable { var body: Never { fatalError() } }
@MainActor class UIScreen { static let main = UIScreen(); var bounds: CGRect { .zero }; var brightness: CGFloat = 0 }
struct Animation { static let easeInOut = Self(); static func easeInOut(duration: Double) -> Self { .init() }; static func easeOut(duration: Double) -> Self { .init() }; static let `default` = Self() }
func withAnimation<R>(_ a: Animation? = nil, _ b: () throws -> R) rethrows -> R { try b() }
struct PresentationDetent: Hashable { static let medium = Self(), large = Self() }
struct Picker<L: View, V: Hashable, C: View>: View { typealias Body = Never; var body: Never { fatalError() } }
extension Picker where L == Text { init(_ t: String, selection: Binding<V>, @ViewBuilder content: () -> C) { } }
struct DisclosureGroup<L: View, C: View>: View { typealias Body = Never; var body: Never { fatalError() } }
extension DisclosureGroup where L == Text { init(_ t: String, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> C) { }; init(_ t: String, @ViewBuilder content: @escaping () -> C) { } }
extension View {
    func presentationDetents(_ s: Set<PresentationDetent>) -> some View { self }
    func fullScreenCover<V: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> V) -> some View { self }
    func ignoresSafeArea() -> some View { self }
    func animation<V: Equatable>(_ a: Animation?, value: V) -> some View { self }
    func scaleEffect(_ s: CGFloat) -> some View { self }
    func aspectRatio(_ r: CGFloat? = nil, contentMode: ContentMode) -> some View { self }
    func tag<V: Hashable>(_ v: V) -> some View { self }
}
enum ContentMode { case fit, fill }
class CBPeripheral { }
class HKUnit { static func count() -> HKUnit { fatalError() }; static func minute() -> HKUnit { fatalError() }; func unitDivided(by: HKUnit) -> HKUnit { self } }
enum HKQuantityTypeIdentifier { case heartRate, distanceWalkingRunning }
enum HKWorkoutActivityType { case running, walking, cycling, traditionalStrengthTraining, highIntensityIntervalTraining, other }
class HKSampleType { }
class HKQuantityType: HKSampleType { init(_ i: HKQuantityTypeIdentifier) { } }
class HKQuantity { func doubleValue(for u: HKUnit) -> Double { 0 } }
class HKSample { let startDate = Date() }
class HKQuantitySample: HKSample { let quantity = HKQuantity() }
class HKQuery { struct Options: OptionSet { let rawValue: Int }; static func predicateForSamples(withStart: Date?, end: Date?, options: Options = []) -> NSPredicate { fatalError() } }
class HKSampleQuery: HKQuery { init(sampleType: HKSampleType, predicate: NSPredicate?, limit: Int, sortDescriptors: [NSSortDescriptor]?, resultsHandler: @escaping @Sendable (HKSampleQuery, [HKSample]?, Error?) -> Void) { } }
let HKSampleSortIdentifierStartDate = "startDate"
class HKHealthStore { static func isHealthDataAvailable() -> Bool { true }; func execute(_ q: HKQuery) { } }
class UIColor { convenience init(_ c: Color) { self.init() } }
@MainActor class UIApplication { static let shared = UIApplication(); enum S { case active, inactive, background }; var applicationState: S { .active }; var isIdleTimerDisabled = false
    nonisolated static let didEnterBackgroundNotification = Notification.Name("a"); nonisolated static let willEnterForegroundNotification = Notification.Name("b") }
typealias SystemSoundID = UInt32
func AudioServicesPlayAlertSound(_ s: SystemSoundID) { }
class UNNotificationSound { static let `default` = UNNotificationSound() }
class UNMutableNotificationContent { var title = "", body = ""; var sound: UNNotificationSound? }
class UNTimeIntervalNotificationTrigger { init(timeInterval: TimeInterval, repeats: Bool) { } }
class UNNotificationRequest { init(identifier: String, content: UNMutableNotificationContent, trigger: UNTimeIntervalNotificationTrigger?) { } }
class UNUserNotificationCenter { static func current() -> UNUserNotificationCenter { fatalError() }; func add(_ r: UNNotificationRequest) { } }
struct TextField<L: View>: View { typealias Body = Never; var body: Never { fatalError() } }
extension TextField where L == Text { init(_ t: String, text: Binding<String>) { } }
extension TextField { func textFieldStyle<S>(_ s: S) -> some View { self } }
struct Stepper<L: View>: View { init<V: Strideable>(value: Binding<V>, in: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> L) { }; typealias Body = Never; var body: Never { fatalError() } }
struct Menu<L: View, C: View>: View { init(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L) { }; typealias Body = Never; var body: Never { fatalError() } }
final class UIImage { init?(systemName: String) { }; init?(contentsOfFile: String) { }; init?(data: Data) { } }
extension View { func modifier<M>(_ m: M) -> some View { self } }
