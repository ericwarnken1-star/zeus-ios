import Foundation
var bad = 0
func ok(_ b: Bool, _ t: String) { print(b ? "ok    " : "FEHLER", t); if !b { bad += 1 } }
let H = HealthExporter.shared, now = Date(), old = now.addingTimeInterval(-20 * 86_400)
for k in ["zeus.health.lastExport", "zeus.health.refused"] { UserDefaults.standard.removeObject(forKey: k) }
var h = HistoryData(), l = LiveLog()
h.hr = [Sample(t: old, v: 60), Sample(t: now, v: 70)]
l.bp = [BloodPressure(t: old, sys: 120, dia: 80), BloodPressure(t: now, sys: 121, dia: 81)]
l.resp = [Sample(t: now, v: 14)]
func types() -> [String] { saved.map(\.sampleType.identifier).sorted() }

// 1 alles erlaubt
var r = try await H.export(history: h, live: l)
ok(types() == ["bloodPressure", "bloodPressure", "heartRate", "heartRate", "respiratoryRate"], "alles erlaubt: \(r)")
// 2 nur ein Blutdruckwert verboten: Puls und Atmung kommen trotzdem an
UserDefaults.standard.removeObject(forKey: "zeus.health.lastExport"); saved = []; denied = ["bloodPressureDiastolic"]
r = try await H.export(history: h, live: l)
ok(types() == ["heartRate", "heartRate", "respiratoryRate"] && !r.contains("Blutdruck"), "Blutdruck verboten: \(r)")
// 3 noch immer verboten: nur Neues
saved = []; r = try await H.export(history: h, live: l)
ok(types() == ["heartRate", "respiratoryRate"], "danach nur Neues: \(r)")
// 4 jetzt erlaubt: auch die alten Blutdruckwerte kommen nach
saved = []; denied = []; r = try await H.export(history: h, live: l)
ok(types().filter { $0 == "bloodPressure" }.count == 2, "später erlaubt, Älteres kommt nach: \(r)")
saved = []; r = try await H.export(history: h, live: l)
ok(types() == ["bloodPressure", "heartRate", "respiratoryRate"], "und dann wieder nur Neues: \(r)")
// 5 gar nichts erlaubt: Meldung statt „nichts Neues“
saved = []; denied = Set(H.writeTypes.map(\.identifier))
do { r = try await H.export(history: h, live: l); ok(false, "nichts erlaubt: \(r)") } catch { ok(HealthExporter.denied(error), "nichts erlaubt: \(HealthExporter.text(error))") }
r = (try? await H.export(history: HistoryData(), live: LiveLog())) ?? "Fehler"; ok(r == "nichts Neues", "nichts da: \(r)")
// 6 Essen: ein Nährwert verboten, der Rest bleibt
func q(_ t: HKQuantityTypeIdentifier) -> HKQuantitySample { HKQuantitySample(type: HKQuantityType(t), quantity: HKQuantity(unit: .count(), doubleValue: 1), start: now, end: now) }
let food = HKCorrelation(type: HKCorrelationType(.food), start: now, end: now, objects: [q(.dietaryEnergyConsumed), q(.dietaryProtein), q(.dietaryFatTotal)], metadata: ["name": "Apfel"])
saved = []; denied = ["dietaryProtein"]; try await H.save([food])
let f = saved.first as? HKCorrelation
ok(saved.count == 1 && f?.objects.count == 2 && f?.metadata?["name"] as? String == "Apfel", "Essen ohne Protein")
saved = []; denied = ["bodyFatPercentage"]; try await H.save([q(.bodyMass), q(.bodyFatPercentage)]); ok(types() == ["bodyMass"], "Gewicht ohne Körperfett")
saved = []; denied = ["dietaryWater"]
do { try await H.save([q(.dietaryWater)]); ok(false, "Wasser verboten") } catch { ok(HealthExporter.denied(error) && saved.isEmpty, "Wasser verboten: still") }
// 7 Training
func run() async throws { try await H.saveWorkout(kind: .running, start: old, end: now, kcal: 300, meters: 5000, hr: [Sample(t: old, v: 140)], route: [CLLocation()]) }
saved = []; denied = ["activeEnergyBurned"]; routeSaved = false; try await run()
ok(types() == ["distanceWalkingRunning", "heartRate", "workout"] && routeSaved, "Training ohne Kalorien, mit Strecke")
saved = []; denied = ["route"]; routeSaved = false; try await run(); ok(types().contains("workout") && !routeSaved, "Training ohne Strecke")
saved = []; denied = []; routeBroken = true; try await run(); ok(types().contains("workout") && !routeSaved, "Strecke scheitert, Training bleibt")
saved = []; denied = ["workout"]; do { try await run(); ok(false, "Training verboten") } catch { ok(HealthExporter.denied(error), "Training verboten: Fehler") }
exit(bad == 0 ? 0 : 1)
