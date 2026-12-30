import SwiftUI
import MapKit
import CoreLocation
import AVFoundation

/// GPS-Lauf / Radfahrt: Strecke, Tempo, km-Zeiten, Puls von der Uhr. Speichert Workout + Route in Apple Health.
final class RunSession: NSObject, ObservableObject, CLLocationManagerDelegate, AVSpeechSynthesizerDelegate {
    /// Eine laufende Aufzeichnung für die ganze App (Startseite zeigt dann die Karte)
    static let shared = RunSession()
    @Published var sport: Sport = Sports.recent.first { $0.gps } ?? Sports.by("run")
    @Published private(set) var running = false
    @Published private(set) var paused = false
    @Published private(set) var route: [CLLocation] = []
    @Published private(set) var meters: Double = 0
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var splits: [TimeInterval] = []
    /// Höhenmeter bergauf
    @Published private(set) var climb = 0.0
    private var climbNext = 0
    @Published private(set) var hr: [Sample] = []
    @Published var result = ""
    /// Kennung des eben gespeicherten Trainings, für „Training ansehen“
    @Published private(set) var saved: String?
    @Published var authDenied = false
    /// „Genauer Standort“ ist aus: iOS meldet dann nur die ungefähre Gegend, daraus wird keine Strecke
    @Published private(set) var roughOnly = false
    /// Wie gut das GPS-Signal gerade ist
    @Published private(set) var gpsInfo = ""

    private let lm = CLLocationManager()
    private var timer: Timer?
    private var lastTick = Date()
    private var lastSplitAt: TimeInterval = 0
    private(set) var start: Date?
    private let voice = AVSpeechSynthesizer()
    var bpmSource: () -> Int? = { nil }
    /// Intervalle aus einem Trainingsplan, z. B. [("Laufen", 60), ("Gehen", 90), …]
    var intervals: [(String, Int)] = []
    @Published private(set) var intervalText = ""
    private var lastInterval = -1
    var weightKg: Double = 75
    /// Nach dem Speichern: hakt die Einheit im Trainingsplan ab
    var onSaved: (() -> Void)?
    var followRoute: SharedRoute?
    var followPoints: [CLLocation] = []
    /// Live-Standort für Freunde: nur wenn ausdrücklich eingeschaltet, endet mit dem Training
    @Published var shareLive = false { didSet { if !shareLive && oldValue { Task { @MainActor in Cloud.shared.stopLive() } } } }
    private var lastLive = Date.distantPast
    /// Sprach-Coach: sagt Pulszonen-Wechsel, Kilometer und alle 10 Minuten einen Zwischenstand an
    @Published var voiceZones = UserDefaults.standard.object(forKey: "run.voiceZones") as? Bool ?? true {
        didSet { UserDefaults.standard.set(voiceZones, forKey: "run.voiceZones") }
    }
    private var zoneNow = 0
    private var zoneSince = Date()
    private var zoneSaid = Date.distantPast
    private var lastStatusMin = 0
    private var lastHR = Date.distantPast
    private var pauseStart: Date?
    private var pauses: [DateInterval] = []

    /// Rennen gegen sich selbst: gegen niemanden, den letzten Lauf oder die Bestzeit auf derselben Strecke
    @Published var raceMode = RaceMode(rawValue: UserDefaults.standard.string(forKey: "run.race") ?? "") ?? .last {
        didSet { UserDefaults.standard.set(raceMode.rawValue, forKey: "run.race") }
    }
    @Published private(set) var race: RaceStatus?
    /// Die Strecke von damals, für die Karte
    private(set) var raceLine: [CLLocation] = []
    private var engine: RaceEngine?
    private var past: [RacePast]?   // frühere Strecken, geladen beim Start und gebraucht beim ersten GPS-Punkt
    private var moved: [Double] = []   // zu jedem Punkt von `route`: Sekunden in Bewegung seit dem Start

    override init() {
        super.init()
        lm.delegate = self
        voice.delegate = self
        lm.activityType = .fitness
        lm.desiredAccuracy = kCLLocationAccuracyBest
        lm.distanceFilter = 5
    }

    private var afterPause = false
    private var lastSnap = Date()

    /// Zwischenstand sichern, falls iOS die App während des Trainings beendet
    private func snapshot() {
        guard running, let s = start else { return }
        lastSnap = Date()
        let id = sport.id, e = elapsed, k = kcal, m = meters, h = hr, r = route, mv = moved, sp = splits, l = shareLive, now = lastSnap
        WorkoutRescue.save(WorkoutRescue.gps) {
            ActiveWorkout(sport: id, start: s, savedAt: now, elapsed: e, kcal: k, meters: m, hr: h,
                          route: zip(r, mv).map { ActiveWorkout.Point($0, s: $1) }, splits: sp, live: l)
        }
    }

    /// Tempo passend zur Sportart, für den Sperrbildschirm
    private var speedText: String? {
        guard meters > 50, elapsed > 0 else { return nil }
        let mps = meters / elapsed
        func n(_ v: Double, _ unit: String) -> String { String(format: "%.1f ", locale: german, v) + unit }
        switch sport.speed {
        case .pace: return paceText(pace) + " /km"
        case .pace100m: return paceText(pace.map { $0 / 10 }) + " /100 m"
        case .knots: return n(mps * 1.943844, "kn")
        case .kmh, .none: return n(mps * 3.6, "km/h")
        }
    }
    private func showLive(now: Bool = false) {
        LiveWorkout.gps.update(elapsed: elapsed, paused: paused, bpm: bpmSource(), meters: meters, speed: speedText, kcal: kcal, now: now)
    }

    func begin() {
        if lm.authorizationStatus == .notDetermined { lm.requestWhenInUseAuthorization() }
        if lm.authorizationStatus == .denied || lm.authorizationStatus == .restricted { authDenied = true; return }
        route = []; meters = 0; elapsed = 0; splits = []; hr = []; lastSplitAt = 0; result = ""; saved = nil; climb = 0; climbNext = 0
        intervalText = ""; lastInterval = -2; afterPause = false; gpsInfo = "Suche GPS-Signal …"
        zoneNow = 0; zoneSince = Date(); zoneSaid = .distantPast; lastStatusMin = 0; lastHR = .distantPast; pauseStart = nil; pauses = []
        start = Date(); lastTick = Date(); lastSnap = Date()
        endRace(); moved = []
        // Bei Intervallen gibt der Plan das Tempo vor, dann kein Rennen
        if raceMode != .off && intervals.isEmpty { RaceStore.load { [weak self] in self?.past = $0 } }
        running = true; paused = false
        lm.allowsBackgroundLocationUpdates = true
        lm.showsBackgroundLocationIndicator = true
        lm.pausesLocationUpdatesAutomatically = false
        lm.startUpdatingLocation()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        LiveWorkout.gps.start(sport, meters: 0)
        say("\(sport.name) gestartet")
    }

    func togglePause() {
        paused.toggle()
        lastTick = Date()
        if !paused { afterPause = true; endPause() }
        if paused { pauseStart = Date(); snapshot() }
        say(paused ? "Pause" : "Weiter")
        showLive(now: true)
        if paused { lm.stopUpdatingLocation() } else { lm.startUpdatingLocation() }
    }

    private func endPause() {
        guard let p = pauseStart else { return }
        pauses.append(DateInterval(start: p, end: max(p, Date()))); pauseStart = nil
    }

    private func tick() {
        guard running, !paused else { return }
        elapsed += Date().timeIntervalSince(lastTick)
        lastTick = Date()
        if lastTick.timeIntervalSince(lastSnap) >= WorkoutRescue.interval { snapshot() }
        showLive()
        if let e = engine { show(e.view(elapsed)) }
        let bpm = bpmSource()
        if let b = bpm, lastTick.timeIntervalSince(lastHR) >= 5 { lastHR = lastTick; hr.append(Sample(t: lastTick, v: Double(b))) }
        if voiceZones, let b = bpm { coachZone(b) }
        let min = Int(elapsed) / 60
        if voiceZones && min > 0 && min % 10 == 0 && min != lastStatusMin && intervals.isEmpty {
            lastStatusMin = min
            say("\(min) Minuten. " + String(format: "%.1f Kilometer.", locale: german, meters / 1000) + (bpm.map { " Puls \($0)." } ?? "") + " Weiter so!")
        }
        if !intervals.isEmpty {
            var t = 0, idx = -1
            for (i, iv) in intervals.enumerated() { if Int(elapsed) < t + iv.1 { idx = i; break }; t += iv.1 }
            if idx != lastInterval {
                lastInterval = idx
                if idx >= 0 {
                    let iv = intervals[idx]
                    say("\(iv.0), \(spokenTime(iv.1))")
                } else { say("Intervalle geschafft. Locker auslaufen.") }
            }
            if idx >= 0 {
                let left = t + intervals[idx].1 - Int(elapsed)
                intervalText = "\(intervals[idx].0) · noch \(left / 60):\(String(format: "%02d", left % 60)) · \(idx + 1)/\(intervals.count)"
            } else { intervalText = "Intervalle fertig" }
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        guard running, !paused else { return }
        // Nur frische, genaue Punkte; nach einer Pause nicht die Luftlinie mitzählen
        if let l = locs.last, l.horizontalAccuracy >= 0 {
            let m = "\(Int(l.horizontalAccuracy.rounded())) m"
            gpsInfo = roughOnly ? "" : l.horizontalAccuracy < 30 ? "GPS gut (\(m))" : "GPS ungenau (\(m)), warte …"
        }
        var raceSays: [String] = []
        for l in locs where l.horizontalAccuracy >= 0 && l.horizontalAccuracy < 30 && Date().timeIntervalSince(l.timestamp) < 10 {
            if let prev = route.last, !afterPause { meters += l.distance(from: prev) }
            afterPause = false
            route.append(l)
            if let t = raceStep(l) { raceSays.append(t) }
        }
        // Die ganze Strecke geht in den Anstieg ein, deshalb nur alle zehn Punkte rechnen
        if route.count >= climbNext { climb = WorkoutDetail.climb(route.map { TrackPoint($0) }); climbNext = route.count + 10 }
        if shareLive, let l = route.last, Date().timeIntervalSince(lastLive) > 15, let s = start {
            lastLive = Date()
            let b = bpmSource(), sp = sport.id, m = meters
            Task { @MainActor in Cloud.shared.sendLive(l, bpm: b, sport: sp, meters: m, started: s) }
        }
        let km = Int(meters / 1000)
        if km > splits.count {
            let t = elapsed - lastSplitAt
            splits.append(t); lastSplitAt = elapsed
            if voiceZones { say("Kilometer \(km). Zeit für diesen Kilometer: \(Int(t) / 60) Minuten \(Int(t) % 60) Sekunden." + (bpmSource().map { " Puls \($0)." } ?? "")
                                + (raceSays.isEmpty ? engine?.extra(moved.last ?? elapsed) ?? "" : "")) }
        }
        if voiceZones { raceSays.forEach(say) }
    }

    /// Neuer GPS-Punkt fürs Rennen, gibt die Ansage dazu zurück. Im Hintergrund liefert iOS auch mehrere Punkte auf einmal, deshalb zählt die Uhrzeit des Punkts.
    private func raceStep(_ l: CLLocation) -> String? {
        let now = Date(), sec = max(moved.last ?? 0, elapsed + now.timeIntervalSince(lastTick) - max(0, now.timeIntervalSince(l.timestamp)))
        moved.append(sec)
        let p = RacePoint(l)
        if engine == nil, let list = past { engine = RaceEngine(RacePast.near(list, sport: sport.id, p), raceMode); past = nil }
        guard let e = engine else { return nil }
        let text = e.point(p, sec: sec, meters: meters)
        show(e.view(sec))
        return text
    }
    private func show(_ v: RaceStatus) {
        if v.track !== race?.track { raceLine = v.track?.line.map { CLLocation(latitude: $0.lat, longitude: $0.lon) } ?? [] }
        race = v
    }
    private func endRace() { engine = nil; past = nil; race = nil; raceLine = [] }

    #if targetEnvironment(simulator)
    /// Beispiel für die Bildschirmfotos: gut die Hälfte einer Runde, etwas schneller als beim letzten Mal
    func demoRace() {
        func at(_ m: Double) -> CLLocation {
            let a: Double = m / 380
            let lat: Double = 52.5145 + 0.0034 * sin(a)
            let wave: Double = 0.0008 * sin(3 * a)
            let lon: Double = 13.3501 + 0.0056 * cos(a) + wave
            return CLLocation(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon), altitude: 38, horizontalAccuracy: 5, verticalAccuracy: 5,
                              timestamp: Date(timeIntervalSince1970: 1_797_764_400 + m / 3))
        }
        let old = stride(from: 0.0, through: 2350, by: 9).map { m in RacePoint(at(m), s: m / 2.8) }
        let e = RaceEngine([RaceTrack(id: 1_797_764_400_000, route: old)].compactMap { $0 }, .last)
        running = true; route = []; moved = []; engine = e; gpsInfo = "GPS gut (5 m)"
        for m in stride(from: 0.0, through: 1420, by: 9) {
            let l = at(m); route.append(l); moved.append(m / 2.9)
            _ = e.point(RacePoint(l), sec: m / 2.9, meters: m)
            meters = m; elapsed = m / 2.9
        }
        splits = [345]
        show(e.view(elapsed))
    }
    #endif

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        authDenied = m.authorizationStatus == .denied || m.authorizationStatus == .restricted
        roughOnly = !authDenied && m.authorizationStatus != .notDetermined && m.accuracyAuthorization == .reducedAccuracy
    }

    /// Tempo in Sekunden pro km
    var pace: Double? { meters > 50 ? elapsed / (meters / 1000) : nil }
    /// Tempo gerade eben, nil im Stehen und in der Pause
    var paceNow: Double? {
        guard running, !paused else { return nil }
        let n = min(route.count, moved.count)
        return WorkoutDetail.now((max(0, n - 45)..<n).map { TrackPoint(route[$0], s: moved[$0]) }, sec: elapsed)
    }
    var kcal: Double {
        let met = sport.met
        return met * weightKg * elapsed / 3600
    }

    /// Pulszone ansagen, wenn sie sich 20 s lang geändert hat (höchstens alle 60 s)
    private func coachZone(_ bpm: Int) {
        let age = UserDefaults.standard.object(forKey: "zeus.age") as? Int ?? 30
        let z = max(1, PulseMath.zone(bpm, age: age))
        if z != zoneNow { zoneNow = z; zoneSince = Date(); return }
        guard Date().timeIntervalSince(zoneSince) > 20, Date().timeIntervalSince(zoneSaid) > 60, zoneSaid < zoneSince else { return }
        zoneSaid = Date()
        let tips = [1: "Zone 1, ganz locker. Du kannst etwas zulegen.",
                    2: "Zone 2, Grundlagenausdauer. Perfektes Tempo für lange Einheiten.",
                    3: "Zone 3, Ausdauer. Gut so, gleichmäßig atmen.",
                    4: "Zone 4, Schwelle. Das ist hart, halte es nicht zu lange.",
                    5: "Zone 5, Maximum. Bitte etwas langsamer werden."]
        say(tips[z] ?? "")
    }

    /// Abbrechen, ohne das Training zu speichern
    func discard() {
        guard running else { return }
        stopRecording()
        WorkoutRescue.clear(WorkoutRescue.gps); LiveWorkout.gps.end(saved: false)
        route = []; moved = []; start = nil; result = "Verworfen."; saved = nil
        endRace()
    }

    private func stopRecording() {
        timer?.invalidate(); timer = nil
        lm.stopUpdatingLocation()
        endPause()
        running = false; paused = false; gpsInfo = ""; intervalText = ""
        if shareLive { shareLive = false }
    }

    func finish() {
        guard running else { return }
        tick()
        stopRecording()
        guard let s = start, elapsed > 30 else { WorkoutRescue.clear(WorkoutRescue.gps); LiveWorkout.gps.end(saved: false); result = "Zu kurz, nicht gespeichert."; return }
        let end = Date(), dist = meters, energy = kcal, pts = route, samples = hr, k = sport, secs = elapsed, breaks = pauses
        let track = zip(route, moved).map { RacePoint($0, s: $1) }, won = engine?.summary
        let trace = zip(route, moved).map { TrackPoint($0, s: $1) }
        endRace()
        let off = breaks.reduce(0) { $0 + $1.duration }
        // Eine Einheit aus dem Plan zählt erst ab 80 % der geplanten Zeit, ohne Intervalle ab 10 Minuten
        let planned = Double(intervals.reduce(0) { $0 + $1.1 }), done = secs >= (planned > 0 ? planned * 0.8 : 600)
        let mean = samples.isEmpty ? nil : Int(samples.map(\.v).reduce(0, +) / Double(samples.count))
        LiveWorkout.gps.end(saved: true, elapsed: elapsed, meters: dist, speed: speedText, avg: mean, kcal: energy)
        result = "Speichere …"
        say("Training beendet")
        Task { @MainActor in
            // Zuerst in der App speichern, Apple Health danach getrennt: lehnt Health ab, ist das Training trotzdem da
            let hrs = samples.map(\.v)
            let avg = hrs.isEmpty ? nil : hrs.reduce(0, +) / Double(hrs.count)
            WorkoutLog.add(kind: k.id, start: s, end: end, kcal: energy, meters: dist, avgHR: avg, maxHR: hrs.max(), paused: off)
            WeekStories.keep(pts.map { ($0.coordinate.latitude, $0.coordinate.longitude) }, of: s)
            RaceStore.add(start: s, sport: k.id, route: track)
            WorkoutTraces.keep(kind: k.id, start: s, hr: samples, route: trace)
            Rec.shared.saved(kind: k.id, start: s, route: track)
            self.saved = "\(k.id)-\(Int(s.timeIntervalSince1970))"
            WorkoutRescue.clear(WorkoutRescue.gps)
            Badges.shared.record(.workout)
            var text = String(format: "Gespeichert: %.2f km, %d min, %d kcal", locale: german, dist / 1000, Int(secs / 60), Int(energy))
            if let won { text += "\n" + won }
            if let save = self.onSaved { if done { save() } else { text += "\nPlan-Einheit noch nicht erledigt (zu kurz)." } }
            if let fr = self.followRoute, let att = RouteMath.attempt(route: self.followPoints, path: pts) {
                if fr.own == true { text += "\n„\(fr.title)“: \(durationText(att.seconds)) vom Start bis zum Ziel" }
                else if !RouteFind.fair(fr.kind, k.id) { text += "\n„\(fr.title)“: \(durationText(att.seconds)), ohne Wertung, weil die Sportart nicht zur Route passt." }
                else if let msg = await Cloud.shared.addAttempt(route: fr, start: att.start, seconds: att.seconds, avgHR: avg) { text += "\n" + msg }
            } else if self.followRoute != nil {
                text += "\nRoute nicht vollständig abgefahren, keine Zeit gewertet."
            }
            Cloud.shared.uploadWorkout(kind: k.id, start: s, end: end, kcal: energy,
                                       avgHR: avg.map(Int.init), maxHR: hrs.max().map(Int.init), meters: dist, seconds: secs)
            Strava.shared.saved(kind: k.id, start: s, seconds: secs, meters: dist, kcal: energy, hr: samples, route: trace)
            Records.shared.noteRun(meters: dist, seconds: secs, splits: self.splits)
            Cloud.shared.postToFeed(sport: k.id, title: self.followRoute.flatMap { $0.own == true ? nil : $0.title } ?? k.name,   // der Name einer eigenen Route bleibt privat
                                      start: s, seconds: Int(secs), meters: dist, kcal: energy, avgHR: avg)
            XP.shared.workout(minutes: secs / 60, meters: dist)
            self.result = text
            do {
                try await HealthExporter.shared.saveWorkout(kind: k.hk, start: s, end: end, kcal: energy, meters: dist, hr: samples, route: pts, distanceType: k.distanceType, pauses: breaks)
                self.result += "\nAuch in Apple Health, mit Karte."
            } catch {
                self.result += "\nApple Health hat es nicht angenommen (\(HealthExporter.text(error))). In DigiFit ist es gespeichert."
            }
        }
    }

    private func say(_ t: String) {
        // Sprachansagen auch bei gesperrtem Bildschirm, Musik wird kurz leiser
        let a = AVAudioSession.sharedInstance()
        try? a.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .mixWithOthers])
        try? a.setActive(true)
        let u = AVSpeechUtterance(string: t)
        u.voice = AVSpeechSynthesisVoice(language: "de-DE")
        voice.speak(u)
    }
}

/// Zeit zum Vorlesen: „45 Sekunden“, „eine Minute“, „2 Minuten 30“, ab 10 Minuten ohne Sekunden
func spokenTime(_ secs: Int) -> String {
    let s = secs >= 600 ? (secs + 30) / 60 * 60 : secs, m = s / 60, r = s % 60
    return m == 0 ? "\(r) Sekunden" : (m == 1 ? "eine Minute" : "\(m) Minuten") + (r > 0 ? " \(r)" : "")
}

func paceText(_ secPerKm: Double?) -> String {
    guard let p = secPerKm, p.isFinite, p < 3600 else { return "--:--" }
    return String(format: "%d:%02d", Int(p) / 60, Int(p) % 60)
}

/// Karte mit der gelaufenen Strecke
struct RouteMap: UIViewRepresentable {
    let route: [CLLocation]
    let color: UIColor
    var guide: [CLLocation] = []     // Route zum Nachlaufen (grau) oder Vorschau
    var follow = true
    var radar = false
    /// Rennen gegen sich selbst: hier war man damals gerade
    var ghost: RacePoint?
    func makeUIView(context: Context) -> MKMapView {
        let m = MKMapView()
        m.delegate = context.coordinator
        context.coordinator.map = m
        m.showsUserLocation = follow
        if follow { m.userTrackingMode = .follow }
        m.overrideUserInterfaceStyle = .dark
        return m
    }
    func updateUIView(_ m: MKMapView, context: Context) {
        context.coordinator.color = color
        context.coordinator.setRadar(radar)
        context.coordinator.setGhost(ghost)
        context.coordinator.setStart(guide.count > 1 ? guide.first?.coordinate : nil)
        m.removeOverlays(m.overlays.filter { $0 is MKPolyline })
        let g = guide.map(\.coordinate)
        if g.count > 1 {
            let line = MKPolyline(coordinates: g, count: g.count); line.title = "guide"
            m.addOverlay(line)
            if !follow && context.coordinator.fittedCount != g.count {
                context.coordinator.fittedCount = g.count
                m.setVisibleMapRect(line.boundingMapRect, edgePadding: UIEdgeInsets(top: 30, left: 30, bottom: 30, right: 30), animated: false)
            }
        }
        let coords = route.map(\.coordinate)
        if coords.count > 1 { m.addOverlay(MKPolyline(coordinates: coords, count: coords.count)) }
        #if targetEnvironment(simulator)
        // Prüfbilder: Der Simulator hat keinen Standort, darum einmal auf die Beispielstrecke zoomen
        if Screenshots.active, follow, coords.count > 1, context.coordinator.fittedCount == 0 {
            context.coordinator.fittedCount = coords.count
            m.userTrackingMode = .none
            m.setVisibleMapRect(MKPolyline(coordinates: coords, count: coords.count).boundingMapRect, edgePadding: UIEdgeInsets(top: 30, left: 30, bottom: 30, right: 30), animated: false)
        }
        #endif
    }
    func makeCoordinator() -> Coord { Coord() }
    final class Coord: NSObject, MKMapViewDelegate {
        var color: UIColor = .cyan
        var fittedCount = 0
        weak var map: MKMapView?
        private var radarOverlay: RadarOverlay?
        private var timer: Timer?
        private var ghost: MKPointAnnotation?
        private var start: StartPoint?

        /// Grüner Punkt: hier beginnt die Route
        final class StartPoint: MKPointAnnotation {}
        func setStart(_ at: CLLocationCoordinate2D?) {
            guard let at else {
                if let s = start { map?.removeAnnotation(s); start = nil }
                return
            }
            if let s = start { s.coordinate = at; return }
            let s = StartPoint()
            s.coordinate = at; s.title = "Start"
            map?.addAnnotation(s); start = s
        }

        func setGhost(_ p: RacePoint?) {
            guard let p else {
                if let g = ghost { map?.removeAnnotation(g); ghost = nil }
                return
            }
            let at = CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon)
            if let g = ghost { g.coordinate = at; return }
            let g = MKPointAnnotation()
            g.coordinate = at; g.title = "Dein früheres Ich"
            map?.addAnnotation(g); ghost = g
        }
        func mapView(_ m: MKMapView, viewFor a: MKAnnotation) -> MKAnnotationView? {
            guard a is MKPointAnnotation else { return nil }
            if a is StartPoint {
                let v = m.dequeueReusableAnnotationView(withIdentifier: "start") ?? MKAnnotationView(annotation: a, reuseIdentifier: "start")
                v.annotation = a
                v.frame = CGRect(x: 0, y: 0, width: 16, height: 16)
                v.backgroundColor = UIColor(red: 0.19, green: 0.82, blue: 0.35, alpha: 1)
                v.layer.cornerRadius = 8; v.layer.borderWidth = 3; v.layer.borderColor = UIColor.white.cgColor
                return v
            }
            let v = m.dequeueReusableAnnotationView(withIdentifier: "ghost") ?? MKAnnotationView(annotation: a, reuseIdentifier: "ghost")
            v.annotation = a
            v.frame = CGRect(x: 0, y: 0, width: 18, height: 18)
            v.backgroundColor = .white
            v.layer.cornerRadius = 9; v.layer.borderWidth = 4
            v.layer.borderColor = UIColor(red: 1, green: 0.70, blue: 0.24, alpha: 1).cgColor
            return v
        }

        /// Regenradar an/aus; solange es an ist, alle 5 Minuten neu laden
        func setRadar(_ on: Bool) {
            guard on != (radarOverlay != nil) else { return }
            if on {
                reloadRadar()
                timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in self?.reloadRadar() }
            } else {
                timer?.invalidate(); timer = nil
                if let o = radarOverlay { map?.removeOverlay(o) }
                radarOverlay = nil
            }
        }
        private func reloadRadar() {
            guard let m = map else { return }
            let new = RadarOverlay()
            m.insertOverlay(new, at: 0, level: .aboveRoads)
            if let old = radarOverlay { m.removeOverlay(old) }
            radarOverlay = new
        }
        deinit { timer?.invalidate() }

        func mapView(_ m: MKMapView, rendererFor o: MKOverlay) -> MKOverlayRenderer {
            if let t = o as? MKTileOverlay {
                let r = MKTileOverlayRenderer(tileOverlay: t); r.alpha = 0.6
                return r
            }
            let r = MKPolylineRenderer(overlay: o)
            let isGuide = (o as? MKPolyline)?.title == "guide"
            r.strokeColor = isGuide ? (m.showsUserLocation ? UIColor.white.withAlphaComponent(0.45) : color) : color
            r.lineWidth = isGuide ? 4 : 5
            return r
        }
    }
}

struct RunView: View {
    @EnvironmentObject var w: WatchManager
    @Environment(\.palette) var pal
    @Environment(\.dismiss) var dismiss
    @ObservedObject private var run = RunSession.shared
    var plan: PlanSession?
    var follow: SharedRoute?
    var followPoints: [CLLocation] = []
    /// Gleich mit dem Countdown anfangen, wenn man schon auf „Start“ getippt hat
    var go = false
    /// Sekunden bis zum Start, 0 = kein Countdown
    @State private var left = 0
    @State private var counting: Task<Void, Never>?
    @State private var sharing = false
    @State private var ownOpen = false
    @State private var findOpen = false
    @AppStorage(RadarStatus.key) private var radar = true

    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(spacing: 12) {
                    HStack {
                        Text("GPS-Training").font(HUDFont.title).foregroundColor(Palette.text)
                        Spacer()
                        Button(run.running ? "Minimieren" : "Fertig") { dismiss() }.buttonStyle(HUDButtonStyle()).frame(width: run.running ? 130 : 100)
                    }
                    if let f = route { Text("\(f.icon) \(f.title)").font(HUDFont.mono(11)).foregroundColor(pal.accent) }
                    RouteMap(route: run.route, color: UIColor(pal.accent), guide: guide, radar: radar, ghost: ghost)
                        .frame(height: 260)
                        .clipShape(ChamferShape())
                        .overlay(ChamferShape().stroke(pal.accent.opacity(0.4), lineWidth: 1))
                    RadarBar(short: run.running)
                    if run.running && run.raceMode != .off && run.intervals.isEmpty { RaceCard() }
                    if let p = plan { Text(p.title).font(HUDFont.mono(11)).foregroundColor(pal.accent) }
                    if !run.intervalText.isEmpty { Text(run.intervalText).font(HUDFont.display(16)).foregroundColor(Palette.green) }
                    ValueTiles(tiles: tiles)
                    if run.running { Text(under).font(HUDFont.body(14)).foregroundColor(Palette.dim) }
                    // Das Ergebnis steht direkt unter den Werten, nicht erst am Ende der Seite
                    if !run.result.isEmpty { Text(run.result).font(HUDFont.body(15)).foregroundColor(Palette.green).multilineTextAlignment(.center) }
                    if !run.running {
                        SavedWorkoutButton(id: run.saved)
                        if run.route.count > 10 && follow == nil { Button("Strecke als Route teilen") { sharing = true }.buttonStyle(HUDButtonStyle()) }
                    }
                    if run.authDenied { Text("Standort ist für die App aus. Bitte in Einstellungen › DigiFit › Standort „Beim Verwenden“ erlauben.").font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                    if run.roughOnly { Text("„Genauer Standort“ ist für die App aus, so lässt sich keine Strecke messen. Bitte in Einstellungen › DigiFit › Standort einschalten.").font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                    if !run.running && plan == nil && follow == nil {
                        kindPicker
                        FindRoutesCard(open: $findOpen)
                        OwnRoutesCard(open: $ownOpen)
                    }
                    if !run.running { WeatherCard(sport: run.sport) }
                    if !run.running && plan?.intervals.isEmpty ?? true { RaceCard() }
                    options
                }
                .padding(16)
            }
            .safeAreaInset(edge: .bottom) {
                if left > 0 { CountdownBar(left: left, cancel: stopCount) { stopCount(); run.begin() } }
                else { TrainDock(running: run.running, paused: run.paused, soFar: String(format: "%.2f km in ", locale: german, run.meters / 1000) + durationText(Int(run.elapsed)),
                          start: count, pause: { run.togglePause() }, finish: { run.finish() }, discard: { run.discard() }) }
            }
        }
        .onAppear {
            guard !run.running else { return }
            prepare()
            if go && counting == nil { count() }
        }
        .onDisappear(perform: stopCount)
        .ownRoutes($ownOpen) { prepare() }
        .onChange(of: ownOpen) { if $0 { stopCount() } }   // sonst startet das Training, während man zeichnet
        .onChange(of: findOpen) { if $0 { stopCount() } else { prepare() } }
        .sheet(isPresented: $findOpen) { ProGate("Routen") { RoutesView() }.environmentObject(w).environment(\.palette, pal) }
        .sheet(isPresented: $sharing) {
            ProGate("Routen teilen") { ShareRouteView(path: run.route, kind: run.sport.id) }.environment(\.palette, pal)
        }
    }

    /// Was diese Seite aufzeichnen soll. Auch nach der Rückkehr von den eigenen Routen, sonst zählte die letzte davon hier weiter.
    private func prepare() {
        guard !run.running else { return }
        run.intervals = []; run.onSaved = nil; run.followRoute = nil; run.followPoints = []
        let wm = w
        run.bpmSource = { [weak wm] in wm?.bpm }
        run.weightKg = NutritionStore.shared.latestKg ?? 75
        if let p = plan { run.intervals = p.intervals; run.sport = Sports.by(p.sport ?? "run"); run.onSaved = { Plans.shared.complete(p) } }
        if let f = follow { run.followRoute = f; run.followPoints = followPoints; run.sport = Sports.by(f.kind) }
    }

    private func count() {
        guard !run.running, left == 0 else { return }
        left = FlowRules.count
        if Screenshots.active { return }
        counting = Task { @MainActor in
            while left > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                left -= 1
            }
            run.begin()
        }
    }
    private func stopCount() { counting?.cancel(); left = 0 }

    /// Beim Rennen gegen sich selbst liegt die Strecke von damals auf der Karte
    private var guide: [CLLocation] { !run.running || !followPoints.isEmpty ? followPoints : run.followPoints.isEmpty ? run.raceLine : run.followPoints }
    /// Auch wenn man das laufende Training von einer anderen Stelle aus wieder öffnet
    private var route: SharedRoute? { follow ?? (run.running ? run.followRoute : nil) }
    private var ghost: RacePoint? {
        guard run.running, let v = run.race, v.state == .race else { return nil }
        return v.ghost
    }

    private var tiles: [ValueTile] {
        let now = run.sport.tempo(run.paceNow), mean = run.sport.tempo(run.pace)
        return [
            ValueTile("Distanz", String(format: "%.2f", locale: german, run.meters / 1000), "km"),
            ValueTile("Zeit", durationText(Int(run.elapsed))),
            ValueTile("Puls", w.bpm.map(String.init) ?? "--", "BPM"),
            ValueTile("Tempo jetzt", now.value, now.unit),
            ValueTile("Ø Tempo", mean.value, mean.unit),
            run.sport.paced ? ValueTile("Letzter km", paceText(run.splits.last)) : ValueTile("Anstieg", "\(Int(run.climb.rounded()))", "m"),
        ]
    }
    /// „312 kcal · 45 m Anstieg · GPS gut (5 m)“
    private var under: String {
        var out = ["\(Int(run.kcal)) kcal"]
        if run.sport.paced && run.climb >= 10 { out.append("\(Int(run.climb.rounded())) m Anstieg") }
        if !run.gpsInfo.isEmpty { out.append(run.gpsInfo) }
        return out.joined(separator: " · ")
    }

    @State private var picking = false
    private var kindPicker: some View {
        Button("\(run.sport.icon) \(run.sport.name) · ändern") { picking = true }
            .buttonStyle(HUDButtonStyle(active: true))
            .sheet(isPresented: $picking) { SportPicker(selected: $run.sport, gpsOnly: true).environment(\.palette, pal) }
    }

    @ViewBuilder private var options: some View {
        if run.running {
            if run.shareLive {
                HStack {
                    Text("● Live für Freunde sichtbar").font(HUDFont.body(14)).foregroundColor(Palette.green)
                    Spacer()
                    Button("Live aus") { run.shareLive = false }.buttonStyle(HUDButtonStyle()).frame(width: 110)
                }
            }
        } else {
            Panel {
                VStack(alignment: .leading, spacing: 8) {
                    LockscreenToggle()
                    Toggle(isOn: $run.voiceZones) { Text("Sprach-Coach: Pulszonen, Kilometer und alle 10 Minuten ein Zwischenstand").font(HUDFont.body(15)) }.tint(pal.accent)
                    if Cloud.shared.loggedIn {
                        Toggle(isOn: $run.shareLive) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Live mit Freunden teilen").font(HUDFont.body(15))
                                Text("Nur für dieses Training. Freunde sehen deinen Standort, deinen Puls und die Distanz. Beim Beenden wird alles gelöscht.")
                                    .font(HUDFont.body(12)).foregroundColor(Palette.dim)
                            }
                        }.tint(pal.accent)
                    }
                }
            }
        }
    }
}


/// Ansagen für Mini-Workouts: auch bei stummem iPhone, Musik wird nur kurz leiser statt anzuhalten
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = Speaker()
    private let voice = AVSpeechSynthesizer()
    override init() { super.init(); voice.delegate = self }
    func say(_ t: String) {
        guard !t.isEmpty, !Screenshots.active else { return }
        let a = AVAudioSession.sharedInstance()
        try? a.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .mixWithOthers])
        try? a.setActive(true)
        let u = AVSpeechUtterance(string: t); u.voice = AVSpeechSynthesisVoice(language: "de-DE"); voice.speak(u)
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        if !s.isSpeaking { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
}

extension RunSession {
    /// Nach der Ansage Musik wieder laut
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        if !s.isSpeaking { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
}
