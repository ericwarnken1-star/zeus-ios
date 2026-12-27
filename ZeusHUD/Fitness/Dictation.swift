import AVFoundation
import Speech
import SwiftUI

/// Darf Apple bei „Essen ansagen“ zuhören, wenn das iPhone Deutsch nicht selbst erkennt? nil = noch nicht gefragt
final class SpeechService: ObservableObject {
    static let shared = SpeechService()
    @Published var allowed: Bool? = UserDefaults.standard.object(forKey: "speech.service") as? Bool {
        didSet { UserDefaults.standard.set(allowed, forKey: "speech.service") }
    }
}

/// Sprache zu Text für „Essen ansagen“.
///
/// Zuerst immer auf dem iPhone selbst: Die Aufnahme verlässt das Gerät nicht. Kann es das nicht, fragt die App einmal,
/// ob Apple zuhören darf; ohne Ja bleibt das Mikrofon aus. DigiFit speichert weder die Aufnahme noch den Satz.
///
/// Alle Aufrufe auf dem Haupt-Thread.
final class Dictation: ObservableObject {
    enum State {
        case idle
        /// Wird vorbereitet; noch nicht sprechen
        case starting
        case listening
        /// Fertig gesprochen, Ergebnis kommt gleich
        case thinking
        /// Nur über Apple möglich: erst fragen
        case askService
        /// Keine deutsche Spracherkennung auf diesem iPhone
        case none
    }

    @Published private(set) var state = State.idle
    /// Was bisher verstanden wurde, während noch gesprochen wird
    @Published private(set) var partial = ""
    /// Lautstärke 0…1 für die Anzeige
    @Published private(set) var level = 0.0
    /// Hinweis, wenn etwas nicht geklappt hat
    @Published private(set) var problem = ""
    /// Mikrofon oder Spracherkennung ist in den iPhone-Einstellungen aus
    @Published private(set) var refused = false

    var onText: ([String]) -> Void = { _ in }

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "de-DE"))
    private var ear: Ear?
    private var heard = HeardText()
    private var onDevice = true
    private var timer: DispatchWorkItem?
    /// Zählt hoch, damit späte Rückrufe eines alten Versuchs nichts mehr auslösen
    private var run = 0
    private static let nothing = "Ich habe nichts verstanden. Tippe auf das Mikrofon und sprich noch einmal."

    var busy: Bool { state == .starting || state == .listening || state == .thinking }

    init() {
        // Anruf, Wecker oder ein neuer Kopfhörer schalten das Mikrofon ab: nehmen, was schon da ist
        for name in [AVAudioSession.interruptionNotification, Notification.Name.AVAudioEngineConfigurationChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(disturbed), name: name, object: nil)
        }
    }
    @objc private func disturbed() { DispatchQueue.main.async { [weak self] in if let self, let ear = self.ear, !ear.running { self.finish() } } }

    func start() {
        guard !busy else { return }
        close(); problem = ""; partial = ""; refused = false; heard = HeardText(); state = .starting
        let mine = run
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] ok in
            DispatchQueue.main.async {
                guard let self, mine == self.run else { return }
                guard ok else { self.refuse(); return }
                SFSpeechRecognizer.requestAuthorization { status in
                    DispatchQueue.main.async {
                        guard mine == self.run else { return }
                        if status == .authorized { self.begin() } else { self.refuse() }
                    }
                }
            }
        }
    }

    private func refuse() { cancel(); refused = true }

    private func begin() {
        guard let recognizer else { state = .none; return }
        if recognizer.supportsOnDeviceRecognition { listen(recognizer, onDevice: true) } else { service() }
    }

    private func service() {
        close()
        guard let recognizer else { state = .none; return }
        guard SpeechService.shared.allowed == true else { state = .askService; return }
        listen(recognizer, onDevice: false)
    }
    func allowService() { SpeechService.shared.allowed = true; state = .idle; start() }
    func denyService() { SpeechService.shared.allowed = false; cancel() }

    private func listen(_ recognizer: SFSpeechRecognizer, onDevice: Bool) {
        close()
        self.onDevice = onDevice
        let mine = run, ear = Ear()
        do {
            try ear.start(recognizer, onDevice: onDevice) { [weak self] event in
                DispatchQueue.main.async { if let self, mine == self.run { self.take(event) } }
            }
        } catch {
            ear.stop(); fail("Das Mikrofon ist gerade belegt, zum Beispiel durch einen Anruf."); return
        }
        self.ear = ear; state = .listening
        wait(8)
    }

    private func take(_ e: Ear.Event) {
        switch e {
        case .level(let v): if state == .listening { level = v }
        case .text(let t, let last):
            if last { done(t.isEmpty ? [partial] : t.map { heard.finished($0) }); return }
            heard.hear(t.first ?? "", at: ProcessInfo.processInfo.systemUptime)
            guard heard.text != partial else { return }
            partial = heard.text
            // Beim Aufzählen macht man Pausen
            if state == .listening { wait(2.5) }
        case .failed(let code): failed(code)
        }
    }

    /// Ist so lange nichts Neues gekommen, ist der Satz zu Ende
    private func wait(_ seconds: Double) {
        timer?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.finish() }
        timer = w
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: w)
    }

    /// Fertig gesprochen: Das bisher Gesagte auswerten
    func finish() {
        if state == .starting { cancel(); return }
        guard state == .listening else { return }
        state = .thinking; level = 0; ear?.stop()
        timer?.cancel()
        let mine = run
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            if let self, mine == self.run { self.done([self.partial]) }
        }
    }

    func cancel() {
        close(); level = 0; partial = ""
        if state != .none { state = .idle }
    }

    private func close() {
        run += 1
        timer?.cancel(); timer = nil
        guard let ear else { return }
        ear.stop(); ear.cancel()
        self.ear = nil
        // Musik wieder laut
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func done(_ texts: [String]) {
        close(); level = 0; partial = ""; state = .idle
        let t = texts.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if t.isEmpty { problem = Self.nothing } else { onText(t) }
    }
    private func fail(_ text: String) { close(); level = 0; partial = ""; state = .idle; problem = text }

    /// Apple nennt die Fehler nur als Zahl: 203 und 1110 = nichts gehört, 201 = Diktierfunktion aus
    private func failed(_ code: Int) {
        if !partial.isEmpty { done([partial]) }
        else if state == .thinking || code == 203 || code == 1110 { fail(Self.nothing) }
        else if code == 201 { fail("Die Diktierfunktion ist aus. Schalte sie in den iPhone-Einstellungen unter „Allgemein“ und „Tastatur“ ein, oder tippe den Satz ein.") }
        else if onDevice { service() }      // iPhone kann Deutsch doch nicht selbst
        else { fail("Die Spracherkennung von Apple hat nicht geantwortet. Hast du Internet? Du kannst den Satz auch eintippen.") }
    }

    deinit { ear?.stop(); ear?.cancel() }
}

/// Mikrofon und Erkennung. Eigene Klasse, weil Ton und Ergebnisse auf anderen Threads ankommen.
private final class Ear {
    enum Event {
        case level(Double)
        /// Mehrere Fassungen, die beste zuerst
        case text([String], last: Bool)
        case failed(Int)
    }
    private let engine = AVAudioEngine()
    private let request = SFSpeechAudioBufferRecognitionRequest()
    private var task: SFSpeechRecognitionTask?
    private var tapped = false
    private struct NoMicrophone: Error {}
    var running: Bool { engine.isRunning }

    func start(_ recognizer: SFSpeechRecognizer, onDevice: Bool, on: @escaping (Event) -> Void) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = onDevice
        request.taskHint = .dictation

        let input = engine.inputNode, format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw NoMicrophone() }
        let request = self.request
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in
            request.append(buffer)
            on(.level(Ear.loudness(buffer)))
        }
        tapped = true
        engine.prepare()
        try engine.start()
        task = recognizer.recognitionTask(with: request) { result, error in
            if let result { on(.text(result.transcriptions.map { $0.formattedString }, last: result.isFinal)) }
            else if let error { on(.failed((error as NSError).code)) }
        }
    }

    /// Mikrofon aus; das Ergebnis darf noch kommen
    func stop() {
        guard tapped else { return }
        tapped = false
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request.endAudio()
    }
    func cancel() { task?.cancel(); task = nil }

    /// 0 = still, 1 = laut
    private static func loudness(_ b: AVAudioPCMBuffer) -> Double {
        guard let s = b.floatChannelData?[0], b.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(b.frameLength) { sum += s[i] * s[i] }
        let db = 10 * log10(Double(sum) / Double(b.frameLength) + 1e-9)
        return min(1, max(0, (db + 50) / 40))
    }
}
