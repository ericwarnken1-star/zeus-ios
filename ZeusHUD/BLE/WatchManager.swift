import Foundation
import CoreBluetooth
import AudioToolbox
import UIKit
import UserNotifications

/// Bluetooth-Verbindung zur Zeus 2.0 und alle Live-Werte für die Oberfläche.
final class WatchManager: NSObject, ObservableObject {
    enum Status: Equatable {
        case off, idle, scanning, connecting, needsBind, confirmOnWatch, connected, failed(String)
        var text: String {
            switch self {
            case .off: return "BT aus"
            case .idle: return "Getrennt"
            case .scanning: return "Suche …"
            case .connecting: return "Verbinde …"
            case .needsBind: return "Nur live"
            case .confirmOnWatch: return "Auf Uhr bestätigen"
            case .connected: return "Verbunden"
            case .failed: return "Fehler"
            }
        }
    }

    struct Found: Identifiable { let id: UUID; let name: String; let rssi: Int; let peripheral: CBPeripheral }

    // MARK: Anzeige
    @Published var status: Status = .idle
    @Published var message = ""
    @Published var found: [Found] = []
    @Published var bpm: Int?
    @Published var spo2: Int?
    @Published var bp: (sys: Int, dia: Int)?
    @Published var resp: Int?
    @Published var stress: Int?
    /// Kennungen aus der Geräte-Info, siehe WatchFeatures. nil = noch nicht gemeldet (kommt erst nach dem Koppeln)
    @Published var features: Set<Int>?
    @Published var steps: Int?
    /// Wann der Schrittstand zuletzt von der Uhr kam
    private(set) var stepsAt: Date?
    /// Schritte von heute: live von der Uhr. Ist sie nicht verbunden, zählt der Verlauf (nil = noch keine)
    var stepsToday: Int? {
        if demo { return steps }
        let n = max(steps ?? 0, history.steps(on: Date()))
        return n > 0 || steps != nil ? n : nil
    }
    @Published var meters: Double?
    @Published var kcal: Int?
    @Published var battery: Int?
    @Published var charging = false
    @Published var restingHR: Int?
    @Published var hrTrace: [Double] = []
    @Published var todaySleep: (deep: Int, light: Int)? // Minuten, aus dem Tageswert der Uhr
    @Published private(set) var alarms: [WatchAlarm] = []
    @Published private(set) var alarmNote = AlarmNote.none
    private let alarmSync = AlarmSync()
    @Published private(set) var faces = FaceState()
    private let faceControl = FaceControl()
    @Published private(set) var night = NightState()
    private let nightLock = NightLock()
    private var nightRead = 0
    /// Hat die Uhr eine eigene Code-Sperre? nil = noch nicht bekannt
    @Published private(set) var pinLock: Bool?
    /// Smart-Wecker sammelt gerade Pulswerte
    private var observing = false
    /// Nur Schlaf für den Smart-Wecker: ohne Anzeige, Schlafbericht und Export
    private var syncQuiet = false
    @Published var syncProgress: Double = 0
    @Published var syncInfo = "Holt Schritte, Schlaf, Puls, SpO₂ und Stress der letzten Tage von der Uhr und speichert alles in Apple Health."
    @Published var healthInfo = ""
    @Published var log: [String] = []
    @Published var findingWatch = false
    @Published var phoneAlarm = false
    @Published var liveOn = true
    @Published var wristOn = true
    @Published var dndOn = false
    @Published var moveOn = false
    @Published var moveInterval = 60
    @Published var drinkOn = false
    @Published var drinkInterval = 60
    @Published var hrMonOn = false
    @Published var hrMonInterval = 30
    @Published var demo = false
    let workout = WorkoutSession()

    @Published private(set) var history: HistoryData = Storage.load("history.json", as: HistoryData.self) ?? HistoryData()
    @Published private(set) var live: LiveLog = Storage.load("live.json", as: LiveLog.self) ?? LiveLog()

    var autoHealth: Bool {
        get { UserDefaults.standard.object(forKey: "zeus.autoHealth") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "zeus.autoHealth"); objectWillChange.send() }
    }

    // MARK: Bluetooth intern
    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var seq: UInt16 = 0
    private var reader = FrameReader()
    private var writeQueue: [Data] = []
    private var waitingForWrite = false
    private var writeAt = Date.distantPast
    private var timers: [Timer] = []
    private var devInfo: [UInt8]?
    private var loggedIn = false
    private var wantScan = false

    private var sync = (queue: [UInt8](), type: Int(-1), started: false, buf: [UInt8](), total: 0)
    private var syncTimer: Timer?
    private var beepTimer: Timer?
    private var demoTimer: Timer?

    private let savedIDKey = "zeus.peripheral"

    // MARK: Verbindung überwachen
    /// Wann und warum die Verbindung weg war (bleibt nach einem Neustart erhalten)
    @Published private(set) var journal = LinkJournal()
    /// Die Uhr misst, findet aber keinen Puls (sitzt locker oder liegt auf dem Tisch)
    @Published private(set) var noPulse = false
    private var guarding = LinkWatch()
    private var guardTimer: Timer?
    private var loginSent = false
    private var loginOpen = false
    private var otherAppNoted = false
    private var zeroSince: Date?
    private var connectingSince: Date?
    private var failures = 0
    /// Grund, wenn DigiFit die Verbindung selbst neu aufbaut
    private var relinkCause: DropCause?
    private var lastDropNote = Date.distantPast

    /// Für Fenster, die über allem erscheinen (Zustimmung, Pro)
    static weak var current: WatchManager?

    override init() {
        super.init()
        WatchManager.current = self
        central = CBCentralManager(delegate: self, queue: nil,
                                   options: [CBCentralManagerOptionRestoreIdentifierKey: "zeus.central",
                                             CBCentralManagerOptionShowPowerAlertKey: true])
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
        startAlarmSync()
        startFaces()
        startNight()
        SmartAlarm.shared.start(self)
        if Screenshots.active {
            journal = LinkJournal.sample()
            seedDemo()
        } else {
            Notifier.shared.requestPermission()
            journal = Storage.load("link-log.json", as: LinkJournal.self) ?? LinkJournal()
            // Erst im nächsten Durchlauf ist bekannt, ob iOS die App im Hintergrund gestartet hat
            let launch = Date()
            DispatchQueue.main.async { [weak self] in self?.note { $0.started(Date(), active: UIApplication.shared.applicationState != .background, launch: launch) } }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.checkLink() }
        // Pulsgurte und andere Standard-Pulsmesser (Bluetooth 0x180D) speisen dieselbe Anzeige
        SensorManager.shared.onHeartRate = { [weak self] v in DispatchQueue.main.async { self?.externalBPM(v) } }
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self, !self.demo else { return }
            self.newDay()
        }
    }

    /// Puls von externem Sensor (Brustgurt usw.)
    func externalBPM(_ v: Int) { setBPM(v) }

    /// Live-Pulswerte von heute (für die Tagesbelastung), höchstens einer pro Minute
    @Published private(set) var liveHR: [Sample] = []

    var isConnected: Bool { status == .connected }
    /// Ist eine Uhr gemerkt? Sonst heißt es „Uhr verbinden“ statt „Uhr getrennt“.
    var paired: Bool { UserDefaults.standard.string(forKey: savedIDKey) != nil }
    /// Für die Anzeige: Besteht die Bluetooth-Verbindung? Gilt auch ohne Kopplung („Nur live“) und wenn gerade kein Puls kommt.
    var linked: Bool { demo || peripheral?.state == .connected }
    /// Verbunden, auch ohne Anmeldung (Live-Werte)
    var hasLink: Bool { writeChar != nil && peripheral?.state == .connected }

    // MARK: Protokoll-Log
    private func addLog(_ s: String) {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        log.append("[\(f.string(from: Date()))] \(s)")
        if log.count > 300 { log.removeFirst(log.count - 300) }
    }
    private func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined(separator: " ") }

    // MARK: Suchen / Verbinden
    func startScan() {
        if demo { toggleDemo() }
        found = []
        wantScan = true
        guard central.state == .poweredOn else { message = "Bluetooth ist aus"; return }
        message = ""
        if !hasLink { status = .scanning }
        scanNo += 1
        let no = scanNo
        // Bereits mit iOS verbundene Uhr gleich anbieten
        for p in central.retrieveConnectedPeripherals(withServices: [FC.service, FC.wechatService]) {
            found.append(Found(id: p.identifier, name: p.name ?? "Zeus", rssi: 0, peripheral: p))
        }
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            guard let self, no == self.scanNo else { return }
            self.central.stopScan()
            guard self.status == .scanning else { return }
            self.status = .idle
            if self.found.isEmpty { self.message = "Keine Uhr gefunden. Ist sie in der Nähe und geladen?" }
        }
    }
    /// Damit das Ende einer alten Suche keine neue abbricht
    private var scanNo = 0

    func connect(_ p: CBPeripheral) {
        central.stopScan()
        scanNo += 1
        wantScan = false
        // Eine andere Uhr gewählt: die alte Verbindung (auch eine wartende) beenden, sonst melden sich beide
        if let old = peripheral, old.identifier != p.identifier { cleanup(); central.cancelPeripheralConnection(old) }
        peripheral = p
        p.delegate = self
        UserDefaults.standard.set(p.identifier.uuidString, forKey: savedIDKey)
        status = .connecting
        connectingSince = Date()
        addLog("Verbinde mit \(p.name ?? "Gerät")")
        central.connect(p, options: nil)
    }

    func disconnect() {
        note { $0.dropped(Date(), cause: .user, active: self.appActive, battery: self.battery) }
        Notifier.shared.cancel("disc")
        connectingSince = nil; features = nil
        UserDefaults.standard.removeObject(forKey: savedIDKey)
        cleanup()
        if let p = peripheral { central.cancelPeripheralConnection(p) }
        peripheral = nil
        message = ""
        status = .idle
    }

    /// Alles, was nur mit bestehender Verbindung gilt
    private func cleanup() {
        timers.forEach { $0.invalidate() }; timers = []
        guardTimer?.invalidate(); guarding.stop()
        writeChar = nil; loggedIn = false; reader.reset(); writeQueue = []; waitingForWrite = false
        loginSent = false; loginOpen = false; zeroSince = nil
        if noPulse { noPulse = false }
        alarmSync.offline()
        faceControl.offline(); observing = false
        sync.type = -1; syncTimer?.invalidate()
        findingWatch = false
        if !SensorManager.shared.hasPulse { bpmStale?.invalidate(); bpm = nil }
    }

    private func reconnectSaved() {
        guard let s = UserDefaults.standard.string(forKey: savedIDKey), let id = UUID(uuidString: s) else { return }
        if let p = central.retrievePeripherals(withIdentifiers: [id]).first {
            // Bleibt offen, bis die Uhr in Reichweite ist – auch im Hintergrund.
            connect(p)
            return
        }
        // iOS hat die Kennung vergessen: Ist genau eine passende Uhr mit dem iPhone verbunden, ist es diese
        let near = central.retrieveConnectedPeripherals(withServices: [FC.service])
        if near.count == 1 { connect(near[0]); return }
        note { $0.note(Date(), "Das iPhone kennt die gemerkte Uhr nicht mehr", active: self.appActive) }
        status = .idle
        message = "Das iPhone findet deine Uhr nicht mehr. Bitte tippe auf „Verbinden“ und wähle sie neu aus."
    }

    // MARK: Verbindung überwachen
    private var appActive: Bool { UIApplication.shared.applicationState == .active }

    private func note(_ change: (inout LinkJournal) -> Void) {
        guard !Screenshots.active else { return }
        var j = journal
        change(&j)
        guard j != journal else { return }
        journal = j
        Storage.save(j, "link-log.json")
    }

    /// Frisch verbunden (oder von iOS wiederhergestellt): alles neu aufsetzen
    private func setUp(_ p: CBPeripheral) {
        cleanup()
        seq = 0; otherAppNoted = false; failures = 0; connectingSince = nil; relinkCause = nil
        Notifier.shared.cancel("disc"); Notifier.shared.clear("disc")
        status = .connecting
        guarding.begin(Date())
        guardTimer = Timer.scheduledTimer(withTimeInterval: LinkWatch.every, repeats: true) { [weak self] _ in self?.guardTick() }
        p.discoverServices([FC.service, FC.wechatService])
    }

    private func guardTick() {
        guard let p = peripheral, p.state == .connected else { return }
        if waitingForWrite, Date().timeIntervalSince(writeAt) > 10 {
            addLog("Uhr bestätigt das Senden nicht, mache weiter")
            waitingForWrite = false; pump()
        }
        switch guarding.tick(Date(), writable: writeChar != nil, wantsLive: (liveOn || observing) && sync.type == -1) {
        case .none: break
        case .limited:
            addLog("Uhr antwortet nicht auf die Anmeldung")
            note { $0.note(Date(), "Uhr antwortet nicht auf die Anmeldung", active: self.appActive, battery: self.battery) }
            status = .needsBind
            message = "Die Uhr antwortet nicht auf die Anmeldung. Live-Werte laufen weiter. Starte die Uhr neu, wenn das so bleibt."
            startLimited()
        case .probe:
            addLog("Lange nichts gehört, frage die Uhr")
            send(.settings, FC.Key.batt)
        case .relink:
            relink(.stalled)
        case .restartLive(let hard):
            addLog("Live-Messung kommt nicht mehr, starte sie neu")
            if hard { note { $0.note(Date(), "Live-Messung stand, neu gestartet", active: self.appActive, battery: self.battery) } }
            if hard { send(.sync, FC.Key.realtime, [0, 0, 5, 3]) }
            startRealtime()
        }
    }

    /// Verbindung selbst trennen und gleich neu aufbauen. Das Neuverbinden macht `didDisconnectPeripheral`.
    private func relink(_ cause: DropCause) {
        guard let p = peripheral else { return }
        addLog("Verbinde neu: \(cause.text)")
        relinkCause = cause
        central.cancelPeripheralConnection(p)
    }

    /// App wieder offen: Steht die Verbindung noch, und wird sonst wirklich darauf gewartet?
    private func checkLink() {
        guard !demo, central.state == .poweredOn, paired, status != .scanning else { return }
        guard let p = peripheral else { reconnectSaved(); return }
        switch p.state {
        case .connected:
            if writeChar == nil, guardTimer?.isValid != true { setUp(p) }
        case .connecting:
            // iOS hängt gelegentlich in einem alten Versuch fest
            guard let t = connectingSince, Date().timeIntervalSince(t) > 30 else { return }
            central.cancelPeripheralConnection(p)
            connect(p)
        default: connect(p)
        }
    }

    private func beginLogin() {
        guard !loginSent, writeChar != nil else { return }
        loginSent = true; loginOpen = true
        addLog("FitCloud-Dienst bereit, melde an …")
        send(.auth, FC.Key.login, token())
    }

    /// Verbindungs-Protokoll als Textdatei, ohne Messwerte
    func linkReport() -> URL {
        let i = Bundle.main.infoDictionary
        let head = ["DigiFit \(i?["CFBundleShortVersionString"] as? String ?? "") (Build \(i?["CFBundleVersion"] as? String ?? "")), iOS \(UIDevice.current.systemVersion)",
                    "Anzeige: \(status.text), Bluetooth-Verbindung: \(linked ? "ja" : "nein"), gekoppelt: \(loggedIn ? "ja" : "nein")",
                    "Live-Messung: \(liveOn ? "an" : "aus"), Puls: \(bpm != nil ? "kommt" : noPulse ? "Uhr misst, findet keinen" : "kommt nicht")"]
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("DigiFit-Verbindung.txt")
        try? journal.report(Date(), head: head, log: log).write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    // MARK: Senden
    private func send(_ cmd: FC.Cmd, _ key: UInt8, _ data: [UInt8] = [], restore: Bool = false) {
        guard writeChar != nil else { return }
        // Selbst geändert: Das soll der Nachtschutz nicht zurückstellen
        if cmd == .settings, !restore, loggedIn, let t = NightLock.type(Int(key)), let v = NightLock.clean(t, data, feat) { nightLock.sent(t, v) }
        let f = FC.encode(cmd: cmd, key: key, data: data, seq: seq)
        seq &+= 1
        // Der Schlüssel der Anmeldung gehört nicht ins Log, das man verschickt
        addLog(cmd == .auth ? "→ \(cmd.rawValue)/\(key) (Inhalt ausgeblendet)" : "→ \(cmd.rawValue)/\(key) \(hex(f))")
        rawWrite(f)
    }

    private func rawWrite(_ bytes: [UInt8]) {
        var i = 0
        while i < bytes.count {
            writeQueue.append(Data(bytes[i..<min(i + 20, bytes.count)]))
            i += 20
        }
        pump()
    }

    private func pump() {
        guard !waitingForWrite, let p = peripheral, let c = writeChar, !writeQueue.isEmpty else { return }
        let chunk = writeQueue.removeFirst()
        if c.properties.contains(.write) {
            waitingForWrite = true; writeAt = Date()
            p.writeValue(chunk, for: c, type: .withResponse)
        } else {
            p.writeValue(chunk, for: c, type: .withoutResponse)
            DispatchQueue.main.async { self.pump() }
        }
    }

    private func token() -> [UInt8] {
        var t = UserDefaults.standard.string(forKey: "zeus.token")
        if t == nil { t = String(Int(Date().timeIntervalSince1970 * 1000), radix: 36); UserDefaults.standard.set(t, forKey: "zeus.token") }
        var out = [UInt8](repeating: 0, count: 32)
        for (i, b) in Array(t!.utf8).prefix(28).enumerated() { out[i] = b }
        return out
    }

    // MARK: Empfangen
    private func onNotify(_ v: [UInt8]) {
        guarding.received(Date())
        for o in reader.feed(v, at: Date()) {
            switch o {
            case .ack: break                                  // Bestätigung unserer Nachricht
            case .junk: addLog("← ? \(hex(v))")
            case .encrypted: addLog("← verschlüsselt (nicht unterstützt) \(hex(v))")
            case .dropped(let n): addLog("Abgerissene Nachricht verworfen (\(n) Byte)")
            case .crcError(let seq, let p):
                addLog("← CRC-Fehler \(hex(p))"); rawWrite(FC.ack(seq: seq, error: true))
            case .frame(let seq, let p):
                rawWrite(FC.ack(seq: seq, error: false))
                addLog(p.first == FC.Cmd.auth.rawValue ? "← \(FC.Cmd.auth.rawValue) (Inhalt ausgeblendet)" : "← \(hex(p))")
                parse(p)
            }
        }
    }

    private func parse(_ p: [UInt8]) {
        guard p.count >= 2 else { return }
        let cmd = p[0]
        var o = 2
        while o + 3 <= p.count {
            let key = p[o], len = Int(p[o + 1]) << 8 | Int(p[o + 2])
            o += 3
            if o + len > p.count { break }
            handle(cmd, key, Array(p[o..<o + len]))
            o += len
        }
    }

    private func handle(_ cmd: UInt8, _ key: UInt8, _ d: [UInt8]) {
        let auth = FC.Cmd.auth.rawValue, set = FC.Cmd.settings.rawValue, syn = FC.Cmd.sync.rawValue
        switch (cmd, key) {
        case (auth, FC.Key.loginR) where !loginOpen:
            // Antwort auf eine Anmeldung, die nicht von DigiFit kam: Eine andere App auf dem iPhone spricht auch mit der Uhr
            addLog("Andere App hat sich an der Uhr angemeldet")
            if !otherAppNoted {
                otherAppNoted = true
                note { $0.note(Date(), "Eine andere App (z. B. FitCloudPro) nutzt die Uhr gleichzeitig", active: self.appActive, battery: self.battery) }
            }
        case (auth, FC.Key.loginR):
            loginOpen = false
            if d.first == 0 { addLog("Login OK"); onReady() }
            else if d.first == 1 {
                // Uhr kennt diese App noch nicht. Koppeln NICHT automatisch: das kann die Verbindung
                // zur FitCloudPro-App lösen. Bis der Nutzer zustimmt, laufen Live-Werte ohne Anmeldung.
                status = .needsBind
                message = "Live-Werte laufen. Für Verlauf, Schlaf und Einstellungen die App mit der Uhr koppeln."
                startLimited()
            } else { message = "Login fehlgeschlagen (Code \(d.first ?? 255))"; status = .failed("Login") }
        case (auth, FC.Key.bindR):
            if d.first == 0 { addLog("Kopplung OK"); onReady() }
            else {
                let m = [2: "auf der Uhr abgebrochen", 3: "Zeit abgelaufen", 5: "Uhr muss zurückgesetzt werden"][Int(d.first ?? 0)] ?? "Code \(d.first ?? 0)"
                // Die Verbindung steht weiter, Live-Werte laufen
                message = "Kopplung fehlgeschlagen: \(m)"; status = .needsBind
            }
        case (set, FC.Key.battR) where d.count >= 3:
            battery = Int(d[2]); charging = d[0] == 1
            if Notifier.shared.lowBattery, !charging, d[2] > 0, d[2] <= 20 {
                Notifier.shared.post("Uhr-Akku schwach", "Deine Uhr hat noch \(d[2]) %. Zeit zum Laden.", id: "batt", minGap: 6 * 3600)
            }
        case (set, FC.Key.battPush):
            send(.settings, FC.Key.batt)
        case (set, FC.Key.rhrR):
            var o = d.count - 5
            while o >= 0 {
                if d[o + 4] > 0 {
                    restingHR = Int(d[o + 4])
                    checkRestingHR(Int(d[o + 4]))
                    live.restingHR.merge([Sample(t: FC.secondTs(d, o), v: Double(d[o + 4]))], limit: 40_000)
                    saveLive(); break
                }
                o -= 5
            }
        case (set, FC.Key.configR):
            parseConfig(d)
        case (set, FC.Key.alarmsR):
            alarmSync.fromWatch(FC.decodeAlarms(d))
        case (set, FC.Key.alarmPush):
            send(.settings, FC.Key.alarms)
        case (set, FC.Key.cfgPush):
            send(.settings, FC.Key.config)
        case (set, FC.Key.findPhone):
            setPhoneAlarm(true)
        case (set, FC.Key.findPhoneStop):
            setPhoneAlarm(false)
        case (set, FC.Key.facesR):
            guard let i = WatchFaces.parse(d, multi: feat(WatchFaces.multi), canSwitch: feat(WatchFaces.canSwitch), newUi: feat(WatchFaces.newUi), longNo: feat(WatchFaces.longNo)) else {
                addLog("Zifferblätter: Antwort zu kurz (\(d.count) Byte)"); break
            }
            addLog("Zifferblätter: \(i.faces.count), an ist Platz \(i.current) (Nummer \(i.currentNo)), Umschalten \(i.canSwitch ? "erlaubt" : "nicht erlaubt"), Bildschirm \(i.room?.lcd ?? 0), Werkzeug \(i.room?.tool ?? ""), Platz für eigene \(i.room?.kb ?? 0) KB")
            faceControl.fromWatch(i)
            // Solange DigiFit selbst umschaltet, meldet die Uhr noch das alte
            if faceControl.state.note != .switching { nightLock.faces(i.current, canSwitch: i.canSwitch) }
        case (set, FC.Key.event):
            // 1 und 9 melden nur den Akku
            if let a = d.first, a != 1, a != 9 { faceControl.changed() }
        case (syn, FC.Key.syncStart):
            sync.started = true
        case (syn, FC.Key.syncChunk):
            if sync.started { sync.buf += d }
        case (syn, FC.Key.syncFin):
            syncFinish(d)
        case (syn, FC.Key.todayR) where d.count >= 24:
            steps = Int(FC.u32(d, 0)); stepsCame()
            SmartAlarm.shared.steps(steps ?? 0)
            if (steps ?? 0) >= StepGoal.value { Badges.shared.record(.steps) }
            if Notifier.shared.stepGoal, (steps ?? 0) >= StepGoal.value {
                Notifier.shared.postOncePerDay("Schrittziel geschafft! 🎉", "\(steps!.formatted()) Schritte heute. Stark!", id: "steps")
            }
            meters = Double(FC.u32(d, 4))
            let st = steps, mt = meters ?? 0
            Task { @MainActor in XP.shared.daily(steps: st, goal: StepGoal.value); Adventures.shared.syncSteps(todayMeters: mt); WidgetBridge.push(self) }
            let rawK = Int(FC.u32(d, 8))
            kcal = rawK > 20000 ? rawK / 1000 : rawK
            let deep = Int(FC.u32(d, 12)), light = Int(FC.u32(d, 16))
            if deep > 0 || light > 0 { todaySleep = (deep, light) }
        case (syn, FC.Key.realtimeR) where d.count >= 8:
            guarding.liveCame(Date())
            if d[6] > 0 { zeroSince = nil; if noPulse { noPulse = false } } else {
                let z = zeroSince ?? Date(); zeroSince = z
                if !noPulse, Date().timeIntervalSince(z) > 45 { noPulse = true }
            }
            if d[6] > 0, !SensorManager.shared.hasPulse { setBPM(Int(d[6])) }
            if d[7] > 0 { spo2 = Int(d[7]) }
            let hasBP = d.count > 9 && d[8] > 0 && d[9] > 0, hasResp = d.count > 10 && d[10] > 0
            if hasBP { bp = (Int(d[9]), Int(d[8])) }
            if hasResp { resp = Int(d[10]) }
            // Beides in einem Zug merken, sonst sperrt der Blutdruck die Atmung für 5 Minuten
            if hasBP || hasResp {
                logLive { log in
                    if hasBP { log.bp.merge([BloodPressure(t: Date(), sys: Int(d[9]), dia: Int(d[8]))], limit: 40_000) }
                    if hasResp { log.resp.merge([Sample(t: Date(), v: Double(d[10]))], limit: 40_000) }
                }
            }
            let sIdx = d.count == 12 ? 11 : d.count >= 17 ? 16 : -1
            if sIdx > 0, d[sIdx] > 0 { stress = Int(d[sIdx]) }
        default:
            break
        }
    }

    private func parseConfig(_ d: [UInt8]) {
        var o = 0
        var items: [Int: [UInt8]] = [:]
        while o + 2 <= d.count {
            let ty = d[o], ln = Int(d[o + 1])
            let it = Array(d[min(o + 2, d.count)..<min(o + 2 + ln, d.count)])
            o += 2 + ln
            if NightLock.labels[Int(ty)] != nil { items[Int(ty)] = it }
            switch ty {
            case 17 where it.count >= 38:
                devInfo = it
                let on = WatchFeatures.read(it)
                features = on
                pinLock = feat(NightLock.pin)
                // Erst jetzt nach den Zifferblättern fragen: Die Geräte-Info sagt, wie die Antwort zu lesen ist
                if loggedIn { faceControl.changed() }
                addLog("Geräte-Info: Firmware \(it[26]).\(String(format: "%02d", it[27])), Puls \(feat(0)), SpO₂ \(feat(1)), Stress \(feat(13)), HRV \(feat(594)), REM \(feat(523))")
                WatchFeatures.log(on).forEach { addLog($0) }
            case 36 where it.count >= 5:
                hrMonOn = it[0] == 1
                if it.count >= 7 { hrMonInterval = Int(it[5]) << 8 | Int(it[6]) }
            case 39 where it.count >= 7:
                moveOn = it[0] & 1 == 1; moveInterval = Int(it[5]) << 8 | Int(it[6])
            case 42 where it.count >= 7:
                drinkOn = it[0] == 1; drinkInterval = Int(it[1]) << 8 | Int(it[2])
            case 45 where it.count >= 5:
                wristOn = it[0] == 1
            case 78 where it.count >= 6:
                dndOn = it[0] == 1
            default: break
            }
        }
        // Erst wenn die Geräte-Info da ist: Sie sagt, welche Einstellungen die Uhr wie annimmt
        guard loggedIn, devInfo != nil else { return }
        let known = items.compactMap { t, v in NightLock.clean(t, v, feat).map { (t, $0) } }
        if !known.isEmpty { nightLock.config(Dictionary(uniqueKeysWithValues: known)) }
    }

    private func feat(_ f: Int) -> Bool { FC.feature(f, info: devInfo) }

    private var lastLiveLog = Date.distantPast
    /// Blutdruck und Atmung kommen nur live. Höchstens alle 5 Minuten einen Wert für Apple Health merken.
    private func logLive(_ change: (inout LiveLog) -> Void) {
        guard Date().timeIntervalSince(lastLiveLog) > 300 else { return }
        change(&live)
        lastLiveLog = Date()
        saveLive()
    }
    private func saveLive() { Storage.save(live, "live.json") }

    private var bpmStale: Timer?
    private func setBPM(_ v: Int) {
        bpm = v
        // Kommt 45 Sekunden kein neuer Wert, gilt der Puls als unbekannt (kein alter Wert bleibt stehen)
        bpmStale?.invalidate()
        bpmStale = Timer.scheduledTimer(withTimeInterval: 45, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.bpm = nil }
        }
        let n = Notifier.shared
        // Im Training ist hoher Puls gewollt: dann nicht melden
        if !demo, n.highHR, v >= n.highHRLimit, !training {
            n.post("Hoher Puls: \(v) BPM", "Dein Puls liegt über \(n.highHRLimit). Kurz durchatmen?", id: "hr", minGap: 15 * 60)
        }
        checkSustained(v)
        if !demo { SmartAlarm.shared.bpm(v) }
        workout.add(bpm: v)
        if !demo, Date().timeIntervalSince(liveHR.last?.t ?? .distantPast) >= 60 {
            liveHR.removeAll { !Calendar.current.isDateInToday($0.t) }
            liveHR.append(Sample(t: Date(), v: Double(v)))
        }
        hrTrace.append(Double(v))
        if hrTrace.count > 120 { hrTrace.removeFirst(hrTrace.count - 120) }
    }

    /// Läuft gerade ein Training, egal ob mit oder ohne GPS?
    private var training: Bool { workout.running || RunSession.shared.running }

    // Puls 10 Minuten lang auffällig (außer im Training)
    private var highSince: Date?
    private var lowSince: Date?
    private var lastBPM = Date.distantPast
    private func checkSustained(_ v: Int) {
        let n = Notifier.shared, now = Date()
        // Nach einer Messlücke (über 2 Minuten ohne Wert) beginnt die Zählung neu
        if now.timeIntervalSince(lastBPM) > 120 { highSince = nil; lowSince = nil }
        lastBPM = now
        guard n.restingWarn, !demo, !training else { highSince = nil; lowSince = nil; return }
        highSince = v >= n.restHigh ? highSince ?? now : nil
        lowSince = v > 0 && v < n.restLow ? lowSince ?? now : nil
        if let h = highSince, now.timeIntervalSince(h) > 600 {
            n.post("Puls dauerhaft hoch", "Seit über 10 Minuten über \(n.restHigh) BPM, ohne Training. Alles okay?", id: "sustHigh", minGap: 3 * 3600)
        }
        if let l = lowSince, now.timeIntervalSince(l) > 600 {
            n.post("Puls dauerhaft niedrig", "Seit über 10 Minuten unter \(n.restLow) BPM.", id: "sustLow", minGap: 3 * 3600)
        }
    }

    /// Neuer Schrittstand: Fluselos Anstupser für heute Abend neu rechnen
    private func stepsCame() {
        stepsAt = Date()
        Task { @MainActor in Nudges.shared.refresh(self) }
    }

    /// Neuer Tag: die Uhr zählt wieder ab null. Ohne Verbindung blieben sonst die Werte von gestern stehen.
    private func newDay() {
        steps = nil; meters = nil; kcal = nil; todaySleep = nil
        liveHR.removeAll { !Calendar.current.isDateInToday($0.t) }
        send(.sync, FC.Key.today)
    }

    /// Ohne Anmeldung liefert die Uhr Live-Messung, Akku und Tageswerte.
    private func startLimited() {
        guarding.run(Date())
        startRealtime()
        send(.settings, FC.Key.batt)
        send(.sync, FC.Key.today)
        timers.forEach { $0.invalidate() }
        timers = [
            Timer.scheduledTimer(withTimeInterval: 150, repeats: true) { [weak self] _ in self?.startRealtime() },
            Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.send(.sync, FC.Key.today) },
            Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in self?.send(.settings, FC.Key.batt) }
        ]
    }

    /// Koppeln auf Wunsch des Nutzers: Uhr zeigt eine Bestätigung an.
    func bindWatch() {
        guard writeChar != nil else { return }
        status = .confirmOnWatch
        message = "Bitte die Kopplung auf der Uhr bestätigen"
        send(.auth, FC.Key.bind, token())
        // Ohne Antwort der Uhr nicht ewig auf die Bestätigung warten
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in
            guard let self, self.status == .confirmOnWatch else { return }
            self.status = .needsBind
            self.message = "Die Uhr hat die Kopplung nicht bestätigt. Du kannst es noch einmal versuchen."
        }
    }

    /// Warnt, wenn der Ruhepuls deutlich über dem eigenen 14-Tage-Schnitt oder außerhalb der eingestellten Grenzen liegt.
    private func checkRestingHR(_ v: Int) {
        let n = Notifier.shared
        guard n.restingWarn else { return }
        let from = Date().addingTimeInterval(-14 * 86_400)
        let past = live.restingHR.filter { $0.t > from }.map(\.v)
        let avg = past.count >= 5 ? past.reduce(0, +) / Double(past.count) : nil
        if v > n.restHigh || v < n.restLow {
            n.postOncePerDay("Ruhepuls auffällig: \(v) BPM", "Dein Ruhepuls liegt \(v > n.restHigh ? "über \(n.restHigh)" : "unter \(n.restLow)") BPM. Beobachte das und sprich bei Beschwerden mit einer Ärztin oder einem Arzt.", id: "rhr")
        } else if let avg, Double(v) > avg + 10 {
            n.postOncePerDay("Ruhepuls erhöht: \(v) BPM", "Dein Schnitt der letzten 14 Tage liegt bei \(Int(avg.rounded())). Das kann an Stress, wenig Schlaf oder einem Infekt liegen.", id: "rhr")
        }
    }

    private func onReady() {
        guarding.run(Date())
        loggedIn = true
        message = ""
        status = .connected
        send(.settings, FC.Key.sdk, [0, 0, 0, 7])
        send(.settings, FC.Key.time, FC.packTime(Date()))
        send(.settings, FC.Key.config)
        startRealtime()
        send(.settings, FC.Key.batt)
        send(.sync, FC.Key.today)
        send(.settings, FC.Key.rhr)
        nightLock.connected()
        alarmSync.connected()
        SmartAlarm.shared.ready()
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.startHistorySync() }
        timers.forEach { $0.invalidate() }
        timers = [
            Timer.scheduledTimer(withTimeInterval: 150, repeats: true) { [weak self] _ in self?.startRealtime() },
            Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.send(.sync, FC.Key.today) },
            Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in self?.send(.settings, FC.Key.batt); self?.nightTick() },
            // stündlich Verlauf holen, solange die App läuft
            Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in self?.startHistorySync() }
        ]
    }

    // MARK: Uhr-Funktionen
    private func startRealtime() { if liveOn || observing { send(.sync, FC.Key.realtime, [0, 0x43, 5, 3]  /* Puls(1) + SpO₂(2) + Stress(64) */) } }
    func toggleLive() { liveOn.toggle(); zeroSince = nil; noPulse = false; measure() }
    private func measure() { if liveOn || observing { startRealtime() } else { send(.sync, FC.Key.realtime, [0, 0, 5, 3]) } }
    func syncTime() { send(.settings, FC.Key.time, FC.packTime(Date())); flash("Uhrzeit an die Uhr gesendet") }
    func refreshValues() { send(.settings, FC.Key.batt); send(.sync, FC.Key.today); send(.settings, FC.Key.rhr); flash("Werte werden geholt …") }
    func toggleFindWatch() {
        findingWatch.toggle()
        send(.settings, findingWatch ? FC.Key.findWatch : FC.Key.findWatchStop)
        if findingWatch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in if self?.findingWatch == true { self?.toggleFindWatch() } }
        }
    }
    func toggleWrist() { wristOn.toggle(); send(.settings, FC.Key.wristW, [UInt8(wristOn ? 1 : 0)] + FC.be16(nightLock.wristWindow.0) + FC.be16(nightLock.wristWindow.1) + [0, 0, 0, 0]) }
    func toggleDND() { dndOn.toggle(); send(.settings, FC.Key.dndW, [UInt8(dndOn ? 1 : 0), 0, 0x05, 0x28, 0x01, 0x68]) }

    /// Erinnerungen aktiv 08:00–20:00, Pulsmessung rund um die Uhr (wie in der Web-App)
    func sendSedentary() { send(.settings, FC.Key.sedentaryW, [UInt8(moveOn ? 1 : 0)] + FC.be16(480) + FC.be16(1200) + FC.be16(moveInterval)) }
    func sendDrink() { send(.settings, FC.Key.drinkW, [UInt8(drinkOn ? 1 : 0)] + FC.be16(drinkInterval) + FC.be16(480) + FC.be16(1200) + [0, 0]) }
    func sendHrMon() { send(.settings, FC.Key.hrMonW, [UInt8(hrMonOn ? 1 : 0), 0, 0] + FC.be16(1439) + (feat(274) ? FC.be16(hrMonInterval) : [])) }

    // MARK: Wecker
    private func startAlarmSync() {
        let s = alarmSync
        s.online = { [weak self] in self.map { $0.isConnected && $0.loggedIn } ?? false }
        s.send = { [weak self] in self?.send(.settings, FC.Key.alarmsW, FC.encodeAlarms($0)) }
        s.read = { [weak self] in self?.send(.settings, FC.Key.alarms) }
        s.save = { Storage.save($0, "alarms.json") }
        s.show = { [weak self] list, note in
            guard let self, !self.demo else { return }
            self.alarms = list; self.alarmNote = note
        }
        s.load(Storage.load("alarms.json", as: AlarmStore.self) ?? AlarmStore())
    }
    /// Wecker geändert: geht von selbst an die Uhr. Im Demo-Modus bleibt alles nur auf dem Bildschirm.
    func setAlarms(_ a: [WatchAlarm]) { if demo { alarms = a } else { alarmSync.edit(a) } }

    // MARK: Zifferblätter
    private func startFaces() {
        let f = faceControl
        f.online = { [weak self] in self.map { $0.isConnected && $0.loggedIn } ?? false }
        f.read = { [weak self] in self?.send(.settings, FC.Key.faces) }
        // Nur der Platz, die Uhr behält dabei ihre eigenen Einstellungen für das Zifferblatt
        f.change = { [weak self] in self?.send(.settings, FC.Key.faceSet, [UInt8($0)]) }
        f.show = { [weak self] s in if let self, !self.demo { self.faces = s } }
    }
    func askFaces() { if !demo { faceControl.ask() } }
    func switchFace(_ slot: Int) {
        if !demo { nightLock.faceChosen(slot); faceControl.tap(slot); return }
        faces.info?.current = slot; faces.note = .done
    }

    // MARK: Nachtschutz
    private func startNight() {
        let n = nightLock
        n.write = { [weak self] type, v in
            guard let self, self.loggedIn else { return }
            self.addLog("Nachtschutz: \(NightLock.labels[type] ?? "")")
            self.send(.settings, UInt8(NightLock.key(type)), v, restore: true)
        }
        n.switchFace = { [weak self] in self?.faceControl.tap($0) }
        n.recheck = { [weak self] in
            guard let self else { return }
            self.nightRead += 1
            let g = self.nightRead
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                if let self, self.nightRead == g, self.loggedIn { self.send(.settings, FC.Key.config) }
            }
        }
        n.save = { [weak self] s in
            Storage.save(s, "night-lock.json")
            if let self, !self.demo { self.night = s }
        }
        n.load(Storage.load("night-lock.json", as: NightState.self) ?? NightState())
        night = n.state
    }
    private func nightTick() { if nightLock.due() { send(.settings, FC.Key.config); faceControl.ask() } }
    func nightRecent() -> [String] { nightLock.recent() }
    /// In der Vorführung bleibt alles nur auf dem Bildschirm
    func setNight(_ on: Bool) {
        if demo { night.on = on; return }
        nightLock.turn(on)
        if on { faceControl.ask() }
    }
    func setNightTimes(_ from: Int, _ to: Int) { if demo { night.from = from; night.to = to } else { nightLock.times(from, to) } }

    // MARK: Smart-Wecker
    /// Uhr kurz vibrieren lassen, ohne „Uhr finden“ in der App umzuschalten
    func buzz(_ on: Bool) { send(.settings, on ? FC.Key.findWatch : FC.Key.findWatchStop) }
    func observe(_ on: Bool) {
        guard on != observing else { return }
        observing = on
        if !liveOn { measure() }
    }
    func syncSleep() {
        guard isConnected, sync.type == -1 else { return }
        syncQuiet = true
        sync.queue = [2]; sync.total = 1
        nextSync()
    }
    /// Sicherung für den Smart-Wecker auf die Uhr legen oder wegnehmen. nil = geht gerade nicht (Uhr nicht verbunden)
    func wakeBackup(own: Int, want: Int) -> SmartWake.Backup? {
        if demo || (want >= 0 && !isConnected) { return nil }
        let l = alarmSync.store.mine, b = SmartWake.backup(l, own: own, want: want, max: AlarmSync.max)
        if b.alarms != l { alarmSync.edit(b.alarms) }
        return b
    }

    private func flash(_ s: String) {
        message = s
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in if self?.message == s { self?.message = "" } }
    }

    // MARK: Uhr sucht Handy
    func setPhoneAlarm(_ on: Bool) {
        phoneAlarm = on
        beepTimer?.invalidate()
        Task { @MainActor in
            if on { TopPresenter.present(PhoneAlarmView(), blocking: true, tag: "alarm") } else { TopPresenter.close(tag: "alarm") }
        }
        guard on else { return }
        // Nach 30 Sekunden von selbst aufhören
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in if self?.phoneAlarm == true { self?.setPhoneAlarm(false) } }
        let beep = { AudioServicesPlayAlertSound(SystemSoundID(1005)) }
        beep()
        beepTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { _ in beep() }
        if UIApplication.shared.applicationState != .active {
            let c = UNMutableNotificationContent()
            c.title = "Hier bin ich!"; c.body = "Deine Uhr sucht dieses iPhone."; c.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "findphone", content: c, trigger: nil))
        }
    }

    // MARK: Verlauf
    func startHistorySync() {
        guard isConnected, sync.type == -1 else { return }
        var q: [UInt8] = [1, 2]
        if feat(0) || devInfo == nil { q.append(3) }
        if feat(22) { q.append(131) }
        if feat(1) || devInfo == nil { q.append(4) }
        if feat(22) && feat(1) { q.append(132) }
        if feat(13) { q.append(18) }
        if feat(22) && feat(13) { q.append(146) }
        syncQuiet = false
        sync.queue = q; sync.total = q.count
        syncInfo = "Synchronisiere Verlauf …"
        nextSync()
    }

    private func nextSync() {
        if !syncQuiet { syncProgress = sync.total > 0 ? Double(sync.total - sync.queue.count) / Double(sync.total) : 0 }
        syncTimer?.invalidate()
        guard !sync.queue.isEmpty else { sync.type = -1; if !syncQuiet { finishHistory() }; return }
        let t = sync.queue.removeFirst()
        sync.type = Int(t); sync.started = false; sync.buf = []
        send(.sync, FC.Key.syncReq, [t])
        syncTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: false) { [weak self] _ in
            self?.addLog("Sync Typ \(t) ohne Antwort"); self?.nextSync()
        }
    }

    private func syncFinish(_ d: [UInt8]) {
        guard sync.type != -1 else { return }
        syncTimer?.invalidate()
        let declared = d.count == 4 ? Int(FC.u32(d, 0)) : -1
        let ok = declared == sync.buf.count
        send(.sync, FC.Key.syncAck, [UInt8(ok ? 0 : 1)])
        if ok {
            var h = history
            let n = FC.decodeHistory(type: UInt8(sync.type), bytes: sync.buf, info: devInfo, into: &h)
            history = h
            addLog("Verlauf Typ \(sync.type): \(n) Einträge")
        } else {
            addLog("Sync Typ \(sync.type): Länge passt nicht (\(declared) / \(sync.buf.count))")
        }
        nextSync()
    }

    /// Übernimmt importierte Vergangenheit (Apple Health, Dateien) in den Verlauf
    func importHistory(_ h: HistoryData, live l: LiveLog) {
        var x = history
        // Nur Tage ohne Uhrdaten übernehmen, sonst zählen Schritte und Schlaf doppelt
        x.hr.merge(ImportedDays.fresh(h.hr, existing: x.hr, kind: "hr"), limit: HistoryLimit.hr)
        x.spo2.merge(ImportedDays.fresh(h.spo2, existing: x.spo2, kind: "spo2"), limit: HistoryLimit.spo2)
        x.stress.merge(ImportedDays.fresh(h.stress, existing: x.stress, kind: "stress"), limit: HistoryLimit.stress)
        x.steps.merge(ImportedDays.fresh(h.steps, existing: x.steps, kind: "steps"), limit: HistoryLimit.steps)
        x.sleep.merge(ImportedDays.fresh(h.sleep, existing: x.sleep, kind: "sleep"), limit: HistoryLimit.sleep)
        history = x
        Storage.save(history, "history.json")
        var y = live
        y.restingHR.merge(l.restingHR, limit: 10_000)
        live = y
        saveLive()
    }

    private func finishHistory() {
        Storage.save(history, "history.json")
        stepsCame()
        syncInfo = "Fertig: \(history.hr.count) Pulswerte, \(history.steps.count) Schritt-Blöcke, \(history.sleep.count) Schlafabschnitte, \(history.spo2.count) SpO₂, \(history.stress.count) Stress."
        if autoHealth { exportToHealth() }
        sleepReport()
        weeklyReport()
        let h = history, l = live
        Task { @MainActor in await Cloud.shared.sync(history: h, live: l) }
    }

    /// Neue Werte für die Wochen-Story. Hat die Woche dafür zu wenig, kommt sonntags wie bisher die Kurzfassung des Berichts.
    private func weeklyReport() {
        Task { @MainActor in
            await WeekUi.shared.refresh(self)
            guard Notifier.shared.weeklyReport, Calendar.current.component(.weekday, from: Date()) == 1, WeekUi.shared.ready, !WeekUi.shared.hasStory else { return }
            let lines = WeeklySummary.build(history: history, live: live)
            let items = InsightEngine.build(InsightEngine.input(history: history, live: live, health: nil))
            guard !lines.isEmpty || !items.isEmpty else { return }
            let text = [WeeklySummary.notificationText(lines), items.isEmpty ? "" : InsightEngine.headline(items)].filter { !$0.isEmpty }.joined(separator: "\n")
            Notifier.shared.postOncePerDay("Dein Wochenbericht", text, id: "weekly")
        }
    }

    private func sleepReport() {
        let seg = lastNight
        guard !seg.isEmpty, let end = seg.last?.end, Calendar.current.isDateInToday(end) else { return }
        var m: [SleepStage: Double] = [:]
        seg.forEach { m[$0.stage, default: 0] += $0.end.timeIntervalSince($0.start) / 60 }
        let total = Int((m[.deep] ?? 0) + (m[.light] ?? 0) + (m[.rem] ?? 0))
        guard total > 60 else { return }
        if total >= 7 * 60 { Badges.shared.record(.sleep) }
        guard Notifier.shared.sleepReport else { return }
        let f = { (x: Double?) in sleepTime(x ?? 0) }
        Notifier.shared.postOncePerDay("Schlaf: \(sleepTime(Double(total)))",
                                       "Tief \(f(m[.deep])) · Leicht \(f(m[.light])) · REM \(f(m[.rem])) · Wach \(f(m[.awake]))",
                                       id: "sleep")
    }

    func exportToHealth(full: Bool = false) {
        healthInfo = "Speichere in Apple Health …"
        let h = history, l = live
        Task { @MainActor in
            do {
                let r = try await HealthExporter.shared.export(history: h, live: l, full: full)
                self.healthInfo = "In Apple Health gespeichert: \(r)"
                if Notifier.shared.healthDone, r != "nichts Neues" {
                    Notifier.shared.post("Apple Health aktualisiert", r, id: "health", minGap: 600)
                }
            } catch {
                self.healthInfo = "Apple Health: \(HealthExporter.text(error))"
            }
        }
    }

    /// CSV wie in der Web-App
    func exportCSV() -> URL {
        let iso = ISO8601DateFormatter()
        var rows = ["typ;zeit;wert;ende"]
        history.hr.forEach { rows.append("puls;\(iso.string(from: $0.t));\(Int($0.v));") }
        history.spo2.forEach { rows.append("spo2;\(iso.string(from: $0.t));\(Int($0.v));") }
        history.stress.forEach { rows.append("stress;\(iso.string(from: $0.t));\(Int($0.v));") }
        history.steps.forEach { rows.append("schritte;\(iso.string(from: $0.t));\($0.steps);") }
        history.sleep.forEach { rows.append("schlaf_\($0.stage.rawValue);\(iso.string(from: $0.start));;\(iso.string(from: $0.end))") }
        live.bp.forEach { rows.append("blutdruck;\(iso.string(from: $0.t));\($0.sys)/\($0.dia);") }
        live.resp.forEach { rows.append("atmung;\(iso.string(from: $0.t));\(Int($0.v));") }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("DigiFit-Verlauf.csv")
        try? rows.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Schlafabschnitte der Nacht, aus der man heute aufgewacht ist (ab 18 Uhr gestern)
    var lastNight: [SleepSegment] {
        let today = Calendar.current.startOfDay(for: Date())
        // Von hinten suchen: der Verlauf ist sortiert und kann sehr lang sein
        return Array(history.sleep.suffix(400)).filter { $0.night == today }
    }

    // MARK: Demo
    /// Nur für Bildschirmfotos im Simulator: Beispieldaten für 14 Tage
    private func seedDemo() {
        let cal = Calendar.current
        var h = HistoryData(), l = LiveLog()
        let today = cal.startOfDay(for: Date())
        // Serien liest `Badges` beim ersten Zugriff aus dieser Datei
        if Storage.modified("badges.json") == nil {
            func days(_ back: [Int]) -> Set<String> {
                Set(back.compactMap { cal.date(byAdding: .day, value: -$0, to: today) }.map { d in
                    let c = cal.dateComponents([.year, .month, .day], from: d)
                    return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
                })
            }
            Storage.save(["steps": days([1, 2, 3, 4, 5]), "water": days([1, 2]), "workout": days([0, 1, 2, 3]), "sleep": days(Array(0..<9))], "badges.json")
        }
        for d in 0..<14 {
            let day = cal.date(byAdding: .day, value: -d, to: today)!
            let bed = cal.date(byAdding: .minute, value: -(75 + (d * 17) % 50), to: day)!
            var t = bed
            for (i, len) in [25, 50, 20, 45, 30, 55, 25, 40, 30, 35, 20].enumerated() {
                let stage: SleepStage = [.light, .deep, .light, .rem, .light, .deep, .rem, .light, .rem, .light, .awake][i]
                let end = t.addingTimeInterval(Double(len + (d % 3) * 3) * 60)
                h.sleep.append(SleepSegment(start: t, end: end, stage: stage)); t = end
            }
            for hour in 7..<22 where d > 0 || hour <= 15 {
                let ts = cal.date(byAdding: .hour, value: hour, to: day)!
                let st = 300 + ((hour * 37 + d * 91) % 900)
                h.steps.append(StepBlock(t: ts, seconds: 3600, steps: st, meters: Double(st) * 0.72, kcal: Double(st) / 25))
                h.hr.append(Sample(t: ts, v: Double(68 + (hour * 7 + d * 3) % 30)))
                if hour == 18 && d % 2 == 0 { for m in stride(from: 0, to: 40, by: 2) { h.hr.append(Sample(t: ts.addingTimeInterval(Double(m) * 60), v: Double(135 + m % 20))) } }
            }
            l.restingHR.append(Sample(t: day.addingTimeInterval(8 * 3600), v: Double(56 + d % 4)))
            h.spo2.append(Sample(t: day.addingTimeInterval(3 * 3600), v: Double(96 + d % 3)))
        }
        h.sleep.sort { $0.start < $1.start }; h.hr.sort { $0.t < $1.t }; h.steps.sort { $0.t < $1.t }
        history = h; live = l
        status = .connected
        toggleDemo()
        alarms = [WatchAlarm(hour: 6, minute: 30, enabled: true, repeatMask: 31)]; alarmNote = .saved
        let n = NutritionStore.shared
        if n.foods.isEmpty {
            n.foods = [
                FoodEntry(date: Date(), meal: .breakfast, name: "Haferflocken mit Beeren", grams: 250, kcal100: 150, protein100: 6, carbs100: 24, fat100: 3, fiber100: 4.4, sugar100: 3.5, salt100: 0.1),
                FoodEntry(date: Date(), meal: .lunch, name: "Hähnchen, Reis, Brokkoli", grams: 420, kcal100: 140, protein100: 12, carbs100: 15, fat100: 3),
                FoodEntry(date: Date(), meal: .snack, name: "Skyr Natur", grams: 150, kcal100: 63, protein100: 11, carbs100: 4, fat100: 0.2, fiber100: 0, sugar100: 4, salt100: 0.12),
            ]
            n.water = [Sample(t: Date(), v: 500), Sample(t: Date(), v: 750)]
            n.weights = (0..<20).map { WeightEntry(date: cal.date(byAdding: .day, value: -$0 * 2, to: Date())!, kg: 82.4 - Double(20 - $0) * 0.12, fatPercent: 19, source: "Demo") }
        }
        if Plans.shared.activeID == nil { Plans.shared.activeID = "c25k" }
        if WorkoutLog.all().isEmpty {
            #if targetEnvironment(simulator)
            WorkoutDemo.seed()
            #endif
            let start = Date().addingTimeInterval(-40 * 60)
            WorkoutLog.add(kind: "run", start: start, end: start.addingTimeInterval(24 * 60), kcal: 262, meters: 4100, avgHR: 142, maxHR: 168)
        }
        Task { @MainActor in
            if XP.shared.points == 0 { XP.shared.add(740, "Demo") }
            if Adventures.shared.activeID == nil { Adventures.shared.start(Adventures.all[0]); Adventures.shared.addMeters(87_400) }
            #if targetEnvironment(simulator)
            Wellness.shared.demo()
            #endif
        }
    }

    func toggleDemo() {
        demo.toggle()
        demoTimer?.invalidate()
        guard demo else {
            // Demo-Werte nicht stehen lassen
            bpm = nil; spo2 = nil; steps = nil; meters = nil; kcal = nil; bp = nil; resp = nil; stress = nil; battery = nil; restingHR = nil
            alarmSync.publish()
            faces = faceControl.state
            return
        }
        alarmNote = .none
        faces = FaceState(info: FaceInfo(current: 0, currentNo: 1201, faces: [WatchFace(slot: 0, no: 1201, version: 1, type: 0), WatchFace(slot: 1, no: 1202, version: 1, type: 0),
                                                                              WatchFace(slot: 2, no: 1203, version: 1, type: 0), WatchFace(slot: 3, no: 5120, version: 1, type: 16)], canSwitch: true))
        var st = 4200
        demoTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.setBPM(66 + Int.random(in: 0...14))
            st += Int.random(in: 0...3)
            self.spo2 = 97 + Int.random(in: 0...1)
            self.steps = st; self.meters = Double(st) * 0.72; self.kcal = st / 28
            self.bp = (118 + Int.random(in: 0...6), 76 + Int.random(in: 0...4))
            self.resp = 14 + Int.random(in: 0...2); self.stress = 28 + Int.random(in: 0...6)
            self.battery = 82; self.restingHR = 58
        }
    }
}

// MARK: - CBCentralManagerDelegate
extension WatchManager: CBCentralManagerDelegate {
    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        // Nur die gemerkte Uhr übernehmen, nicht irgendeine
        let id = UserDefaults.standard.string(forKey: savedIDKey)
        if let p = (dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral])?.first(where: { $0.identifier.uuidString == id }) {
            peripheral = p; p.delegate = self
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if status == .off { status = .idle }
            if let p = peripheral, p.state == .connected {
                addLog("Verbindung von iOS übernommen")
                note { $0.connected(Date(), active: self.appActive, battery: self.battery) }
                setUp(p)
            }
            else if wantScan { startScan() }
            else { reconnectSaved() }
        case .unauthorized:
            status = .off; message = "Bitte Bluetooth erlauben: Einstellungen › DigiFit › Bluetooth"
        default:
            // Ohne Bluetooth meldet iOS die Trennung nicht einzeln
            note { $0.dropped(Date(), cause: .bluetooth, active: self.appActive, battery: self.battery) }
            cleanup()
            status = .off
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        let name = p.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? ""
        guard !name.isEmpty, !found.contains(where: { $0.id == p.identifier }) else { return }
        found.append(Found(id: p.identifier, name: name, rssi: rssi.intValue, peripheral: p))
        // Zeus-Uhren nach oben
        found.sort { ($0.name.localizedCaseInsensitiveContains("zeus") ? 0 : 1, -$0.rssi) < ($1.name.localizedCaseInsensitiveContains("zeus") ? 0 : 1, -$1.rssi) }
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        guard p.identifier == peripheral?.identifier else { return }
        addLog("Verbunden, suche Dienste …")
        note { $0.connected(Date(), active: self.appActive, battery: self.battery) }
        setUp(p)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        guard p.identifier == peripheral?.identifier else { return }
        let e = error as NSError?, cause = DropCause.from(domain: e?.domain, code: e?.code)
        failures += 1
        addLog("Verbinden fehlgeschlagen: \(Self.detail(e))")
        note { $0.note(Date(), "Verbinden fehlgeschlagen: \(cause.text) (\(Self.detail(e)))", active: self.appActive) }
        status = .connecting
        message = cause.tip.isEmpty ? DropCause.failed.tip : cause.tip
        // Nicht aufgeben: gleich noch einmal, danach in wachsenden Abständen (höchstens 1 Minute)
        if failures == 1 { connectingSince = Date(); central.connect(p, options: nil); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + min(60, pow(2, Double(min(failures, 6))))) { [weak self] in
            guard let self, self.peripheral === p, p.state == .disconnected, self.central.state == .poweredOn else { return }
            self.connectingSince = Date()
            self.central.connect(p, options: nil)
        }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        // Selbst getrennt oder inzwischen eine andere Uhr gewählt: da ist schon aufgeräumt
        guard p.identifier == peripheral?.identifier else { addLog("Getrennt"); return }
        let e = error as NSError?, cause = relinkCause ?? DropCause.from(domain: e?.domain, code: e?.code)
        relinkCause = nil
        addLog("Getrennt: \(cause.text) (\(Self.detail(e)))")
        let detail = e == nil ? "" : Self.detail(e)
        let was = journal.since != nil
        note { $0.dropped(Date(), cause: cause, detail: detail, active: self.appActive, battery: self.battery) }
        cleanup()
        // Automatisch wieder verbinden, sobald die Uhr zurück ist
        status = .connecting
        if was {
            message = cause == .pairing || cause == .encryption ? cause.tip : "Verbindung verloren: \(cause.text). DigiFit verbindet sich von selbst neu."
            // Erst melden, wenn sie nicht gleich wiederkommt. `setUp` nimmt die Mitteilung zurück.
            if Notifier.shared.disconnect, Date().timeIntervalSince(lastDropNote) > 1800 {
                lastDropNote = Date()
                Notifier.shared.schedule("Uhr getrennt", "\(cause.text). DigiFit verbindet sich neu, sobald die Uhr in der Nähe ist.", at: Date().addingTimeInterval(120), id: "disc")
            }
        }
        connectingSince = Date()
        // Nach dem Aufräumen eines alten Versuchs läuft der neue womöglich schon
        if p.state != .connected { central.connect(p, options: nil) }
    }

    private static func detail(_ e: NSError?) -> String { e.map { "\($0.domain) \($0.code), \($0.localizedDescription)" } ?? "ohne Fehler" }
}

// MARK: - CBPeripheralDelegate
extension WatchManager: CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard p === peripheral else { return }
        for s in p.services ?? [] {
            if s.uuid == FC.service { p.discoverCharacteristics([FC.write, FC.notify], for: s) }
            if s.uuid == FC.wechatService { p.discoverCharacteristics([FC.wechatSteps], for: s) }
        }
        if p.services?.contains(where: { $0.uuid == FC.service }) != true {
            message = "Uhr verbunden, aber der Datendienst fehlt. Bitte System-Log schicken."
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for c in s.characteristics ?? [] {
            switch c.uuid {
            case FC.write: writeChar = c
            case FC.notify, FC.wechatSteps: p.setNotifyValue(true, for: c)
            default: break
            }
        }
        // Nach dem Wiederherstellen sind die Benachrichtigungen schon an, dann meldet iOS das nicht noch einmal
        if s.characteristics?.contains(where: { $0.uuid == FC.notify && $0.isNotifying }) == true { beginLogin() }
        if s.uuid == FC.wechatService, let c = s.characteristics?.first(where: { $0.uuid == FC.wechatSteps }) { p.readValue(for: c) }
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        guard c.uuid == FC.notify else { return }
        if let e = error as NSError? {
            addLog("Datenkanal nicht offen: \(Self.detail(e))")
            note { $0.note(Date(), "Datenkanal der Uhr ließ sich nicht öffnen (\(Self.detail(e)))", active: self.appActive, battery: self.battery) }
        } else if c.isNotifying { beginLogin() }
    }

    /// Die Uhr hat ihre Dienste neu aufgebaut (z. B. nach einem Neustart): Die alten Kanäle gelten nicht mehr
    func peripheral(_ p: CBPeripheral, didModifyServices invalidated: [CBService]) {
        guard p === peripheral, p.state == .connected, invalidated.contains(where: { $0.uuid == FC.service || $0.uuid == FC.wechatService }) else { return }
        addLog("Dienste der Uhr haben sich geändert, suche neu …")
        note { $0.note(Date(), "Uhr hat ihre Dienste neu aufgebaut", active: self.appActive, battery: self.battery) }
        setUp(p)
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard let v = c.value else { return }
        let b = [UInt8](v)
        if c.uuid == FC.notify { onNotify(b) }
        else if c.uuid == FC.wechatSteps, b.count >= 4 {
            // WeChat-Format: Flags, dann je 3 Byte Little Endian (Schritte, Meter, Kalorien in cal)
            func u24(_ i: Int) -> Int { i + 2 < b.count ? Int(b[i]) | Int(b[i + 1]) << 8 | Int(b[i + 2]) << 16 : 0 }
            if b[0] & 1 != 0 {
                steps = u24(1); stepsCame()
                if u24(1) >= StepGoal.value { Badges.shared.record(.steps) }
                if Notifier.shared.stepGoal, u24(1) >= StepGoal.value {
                    Notifier.shared.postOncePerDay("Schrittziel geschafft! 🎉", "\(u24(1).formatted()) Schritte heute. Stark!", id: "steps")
                }
            }
            if b[0] & 2 != 0, b.count >= 7 { meters = Double(u24(4)) }
            if b[0] & 4 != 0, b.count >= 10 { kcal = u24(7) / 1000 }
        }
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) {
        if let error { addLog("Schreibfehler: \(error.localizedDescription)") }
        waitingForWrite = false
        pump()
    }

    func peripheralIsReady(toSendWriteWithoutResponse p: CBPeripheral) { pump() }
}
