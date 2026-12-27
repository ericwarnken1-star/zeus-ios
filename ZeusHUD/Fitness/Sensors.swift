import Foundation
import CoreBluetooth

/// Weitere Geräte über offene Bluetooth-Standards:
/// - Pulsgurte / Uhren / Tracker mit Standard-Pulsdienst (0x180D), z. B. Polar, Garmin (Puls übertragen), Wahoo, Coros
/// - Körperwaagen mit Standard-Gewichtsdienst (0x181D) und Körperzusammensetzung (0x181B)
/// Alles andere (Withings, Garmin, Oura, Whoop, Fitbit …) kommt über deren Apps nach Apple Health und wird dort gelesen.
final class SensorManager: NSObject, ObservableObject {
    static let shared = SensorManager()

    struct Device: Identifiable { let id: UUID; let name: String; let kind: String; let peripheral: CBPeripheral }

    @Published var found: [Device] = []
    @Published var connected: [UUID: String] = [:]
    /// Gemerkte Geräte, auch wenn sie gerade schlafen (Waagen wachen nur beim Wiegen auf)
    @Published private(set) var saved: [Saved] = []
    struct Saved: Identifiable { let id: UUID; let name: String }
    @Published var scanning = false
    @Published var lastWeight: Double?
    @Published var lastFat: Double?
    @Published var info = ""

    /// Wird mit jedem Puls eines externen Sensors aufgerufen
    var onHeartRate: ((Int) -> Void)?
    private var lastPulse = Date.distantPast
    /// Ein Pulsgurt misst gerade. Er ist genauer als die Uhr und geht deshalb vor.
    var hasPulse: Bool { Date().timeIntervalSince(lastPulse) < 10 }

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]
    private let hrService = CBUUID(string: "180D"), hrChar = CBUUID(string: "2A37")
    private let scaleService = CBUUID(string: "181D"), weightChar = CBUUID(string: "2A9D")
    private let bodyService = CBUUID(string: "181B"), bodyChar = CBUUID(string: "2A9C")
    private let savedKey = "zeus.sensors"
    private var pendingFat: (value: Double, at: Date)?
    private var lastWeightAt = Date.distantPast

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
    }

    func scan() {
        guard central.state == .poweredOn else { info = "Bluetooth ist aus"; return }
        found = []; scanning = true
        info = "Suche läuft. Waage: einmal draufstellen. Pulsgurt: anlegen. Uhr: Puls-Übertragung einschalten."
        central.scanForPeripherals(withServices: [hrService, scaleService, bodyService], options: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { [weak self] in self?.central.stopScan(); self?.scanning = false }
    }

    func connect(_ d: Device) {
        var ids = UserDefaults.standard.stringArray(forKey: savedKey) ?? []
        if !ids.contains(d.id.uuidString) { ids.append(d.id.uuidString) }
        UserDefaults.standard.set(ids, forKey: savedKey)
        peripherals[d.id] = d.peripheral
        saved = saved.filter { $0.id != d.id } + [Saved(id: d.id, name: d.name)]
        d.peripheral.delegate = self
        central.connect(d.peripheral)
    }

    func forget(_ id: UUID) {
        var ids = UserDefaults.standard.stringArray(forKey: savedKey) ?? []
        ids.removeAll { $0 == id.uuidString }
        UserDefaults.standard.set(ids, forKey: savedKey)
        if let p = peripherals[id] { central.cancelPeripheralConnection(p) }
        peripherals[id] = nil; connected[id] = nil
        saved.removeAll { $0.id == id }
    }

    private func reconnectSaved() {
        let ids = (UserDefaults.standard.stringArray(forKey: savedKey) ?? []).compactMap(UUID.init)
        let known = central.retrievePeripherals(withIdentifiers: ids)
        saved = known.map { Saved(id: $0.identifier, name: $0.name ?? "Gerät") }
        for p in known {
            peripherals[p.identifier] = p; p.delegate = self; central.connect(p)  // wartet, bis das Gerät aktiv ist
        }
    }

    private func kind(_ adv: [String: Any]) -> String {
        let s = adv[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        if s.contains(scaleService) || s.contains(bodyService) { return "Waage" }
        if s.contains(hrService) { return "Puls" }
        return "Gerät"
    }
}

extension SensorManager: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state == .poweredOn { reconnectSaved() } else { connected = [:]; scanning = false }   // Bluetooth aus: iOS meldet die Trennung nicht einzeln
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData adv: [String: Any], rssi: NSNumber) {
        guard !found.contains(where: { $0.id == p.identifier }) else { return }
        let name = p.name ?? adv[CBAdvertisementDataLocalNameKey] as? String ?? "Unbekannt"
        found.append(Device(id: p.identifier, name: name, kind: kind(adv), peripheral: p))
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        connected[p.identifier] = p.name ?? "Gerät"
        p.discoverServices([hrService, scaleService, bodyService])
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        connected[p.identifier] = nil
        // Waagen schalten sich nach dem Wiegen aus: automatisch wieder verbinden, sobald sie aufwachen
        if (UserDefaults.standard.stringArray(forKey: savedKey) ?? []).contains(p.identifier.uuidString) { c.connect(p) }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        for s in p.services ?? [] { p.discoverCharacteristics([hrChar, weightChar, bodyChar], for: s) }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for c in s.characteristics ?? [] where [hrChar, weightChar, bodyChar].contains(c.uuid) { p.setNotifyValue(true, for: c) }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard let v = c.value.map([UInt8].init), v.count >= 2 else { return }
        switch c.uuid {
        case hrChar:
            let bpm = v[0] & 1 != 0 && v.count >= 3 ? Int(v[1]) | Int(v[2]) << 8 : Int(v[1])
            if bpm > 0 { lastPulse = Date(); onHeartRate?(bpm) }
        case bodyChar where v.count >= 4:
            // Flags (16 bit), dann Körperfett in 0,1 %
            let fat = Double(Int(v[2]) | Int(v[3]) << 8) / 10
            if fat > 0 && fat < 70 { pendingFat = (fat, Date()); lastFat = fat }
        case weightChar where v.count >= 3:
            let imperial = v[0] & 1 != 0
            let raw = Double(Int(v[1]) | Int(v[2]) << 8)
            let kg = imperial ? raw * 0.01 * 0.45359237 : raw * 0.005
            guard kg > 2 && kg < 300 else { return }
            lastWeight = kg
            // Waagen schicken den Endwert oft mehrfach: nur einmal pro Minute speichern
            guard Date().timeIntervalSince(lastWeightAt) >= 60 else { return }
            lastWeightAt = Date()
            // Der Fettwert gehört nur zu dieser Messung, nicht zur nächsten in ein paar Tagen
            NutritionStore.shared.addWeight((kg * 10).rounded() / 10, fat: pendingFat.flatMap { Date().timeIntervalSince($0.at) < 120 ? $0.value : nil }, source: p.name ?? "Waage")
            pendingFat = nil
            info = String(format: "Gewogen: %.1f kg, gespeichert", locale: german, kg)
        default: break
        }
    }
}
