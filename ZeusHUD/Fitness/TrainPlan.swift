import SwiftUI

// KI-Trainingsplan: Auswahl, Anfrage an die KI und Speicher (Android: fitness/TrainPlan.kt, Server: coach-training)

struct TrainMethod: Identifiable { let id: String; let name: String; let about: String; let area: String; var level = 1; var age = 0 }

/// Trainingsziel. `age`: erst ab diesem Alter in der Auswahl. Was dahintersteht, weiß der Server (coach-training/goals.ts).
struct TrainGoal: Identifiable { let id: String; let name: String; let about: String; var age = 0 }
struct TrainGoalGroup: Identifiable { let name: String; var goals: [TrainGoal]; var id: String { name } }

/// Auswahl der Ziele: bis zu drei, auch aus verschiedenen Gruppen. `auto` sind die Ziele vom Tipp auf eine Gruppe, `open` die Gruppen, die auch ohne Ziel offen bleiben.
/// Muss auf Android, iPhone und Web gleich bleiben (tests/trainingsplan/auswahl.json). nil heißt: Es sind schon drei.
struct GoalPick: Equatable {
    static let limit = 3
    var goals: [String]
    var auto: [String] = []
    var open: [Int] = []

    static func group(_ id: String) -> Int { TrainPlans.goalGroups.firstIndex { g in g.goals.contains { $0.id == id } } ?? -1 }

    /// Eine Gruppe geht mit ihrem ersten Ziel an und mit allen ihren Zielen aus
    func theme(_ i: Int) -> GoalPick? {
        let rest = goals.filter { Self.group($0) != i }
        if rest.count < goals.count { return GoalPick(goals: rest, auto: auto.filter { Self.group($0) != i }) }
        let id = TrainPlans.goalGroups[i].goals[0].id
        return goals.count >= Self.limit ? nil : GoalPick(goals: goals + [id], auto: auto + [id], open: [i])
    }

    /// Ein Ziel an- oder abwählen. Das erste ausdrücklich gewählte löst das automatische seiner Gruppe ab.
    func goal(_ id: String) -> GoalPick? {
        let i = Self.group(id)
        let shown = open.contains(i) ? open : open + [i]
        if goals.contains(id) { return GoalPick(goals: goals.filter { $0 != id }, auto: auto.filter { $0 != id }, open: shown) }
        if let old = auto.first(where: { Self.group($0) == i }) { return GoalPick(goals: goals.map { $0 == old ? id : $0 }, auto: auto.filter { $0 != old }, open: shown) }
        return goals.count >= Self.limit ? nil : GoalPick(goals: goals + [id], auto: auto, open: shown)
    }
}

@MainActor
final class TrainPlans: ObservableObject {
    static let shared = TrainPlans()

    nonisolated static let goalGroups = [
        TrainGoalGroup(name: "Körper", goals: [
            TrainGoal(id: "fit", name: "Fit bleiben", about: "Von allem etwas: Kraft, Ausdauer, Beweglichkeit und Gleichgewicht."),
            TrainGoal(id: "abnehmen", name: "Abnehmen", about: "Kraft hält die Muskeln, Ausdauer verbraucht Energie.", age: 18),
            TrainGoal(id: "muskeln", name: "Muskeln aufbauen", about: "Mehr Muskeln am ganzen Körper."),
            TrainGoal(id: "bodybuilding", name: "Bodybuilding", about: "Muskel-Split mit viel Volumen, Isolationsübungen, Supersätzen und Dropsätzen. Am besten 4 bis 6 Tage im Studio.", age: 16),
            TrainGoal(id: "definition", name: "Definition", about: "Muskeln halten und Fett verlieren: schweres Training, kurze Pausen und lockere Ausdauer.", age: 18),
            TrainGoal(id: "straffen", name: "Straffer Körper", about: "Kräftigung mit vielen Wiederholungen, Pilates und Zirkeln."),
            TrainGoal(id: "bauch", name: "Starke Mitte", about: "Bauch, unterer Rücken und Seite, dazu Übungen für den ganzen Körper."),
            TrainGoal(id: "po", name: "Po und Beine", about: "Schwerpunkt auf Po und Beinen, der Oberkörper bleibt dabei."),
            TrainGoal(id: "oberkoerper", name: "Breiter Oberkörper", about: "Schwerpunkt auf Brust, Rücken, Schultern und Armen."),
        ]),
        TrainGoalGroup(name: "Kraft", goals: [
            TrainGoal(id: "staerker", name: "Stärker werden", about: "Wenige schwere Wiederholungen in den großen Übungen."),
            TrainGoal(id: "dreikampf", name: "Kraftdreikampf", about: "Kniebeuge, Bankdrücken und Kreuzheben. Du brauchst eine Langhantel.", age: 16),
            TrainGoal(id: "calisthenics", name: "Calisthenics", about: "Kraft mit dem eigenen Körper: Klimmzüge, Dips, Liegestütze und Haltekraft."),
            TrainGoal(id: "klimmzug", name: "Klimmzüge schaffen", about: "Schritt für Schritt zum ersten oder zu mehr Klimmzügen."),
            TrainGoal(id: "liegestuetz", name: "Mehr Liegestütze", about: "Vom Knie-Liegestütz bis zu langen Serien."),
            TrainGoal(id: "handstand", name: "Handstand lernen", about: "Erst an der Wand: starke Schultern, feste Mitte und viel Übung."),
            TrainGoal(id: "functional", name: "Functional Fitness", about: "Ganzkörper-Kraft mit hohem Puls, Zirkel, EMOM und AMRAP."),
        ]),
        TrainGoalGroup(name: "Ausdauer", goals: [
            TrainGoal(id: "ausdauer", name: "Mehr Ausdauer", about: "Locker, lang und schnell im Wechsel."),
            TrainGoal(id: "laufstart", name: "Laufen anfangen", about: "Laufen und Gehen im Wechsel, bis du 30 Minuten am Stück schaffst."),
            TrainGoal(id: "lauf5", name: "5 km laufen", about: "Durchlaufen oder schneller werden."),
            TrainGoal(id: "lauf10", name: "10 km laufen", about: "Du solltest schon 30 Minuten am Stück laufen können."),
            TrainGoal(id: "halbmarathon", name: "Halbmarathon", about: "Du solltest schon 10 km laufen können. Plane 12 Wochen und einen Tag mit viel Zeit."),
            TrainGoal(id: "marathon", name: "Marathon", about: "Du solltest schon einen Halbmarathon schaffen. Plane 12 Wochen, die langen Läufe dauern länger als deine Zeit je Training.", age: 18),
            TrainGoal(id: "trail", name: "Trailrunning", about: "Laufen am Berg, starke Beine und sichere Füße."),
            TrainGoal(id: "rad", name: "Radfahren", about: "Mehr Druck und Ausdauer auf dem Rad, dazu Kraft für Beine und Rumpf."),
            TrainGoal(id: "schwimmen", name: "Schwimmen", about: "Ausdauer im Wasser, dazu Schultern und Rumpf."),
            TrainGoal(id: "triathlon", name: "Triathlon", about: "Schwimmen, Radfahren und Laufen in einer Woche."),
            TrainGoal(id: "rudern", name: "Rudern", about: "Ausdauer am Rudergerät, dazu Rücken und Beine."),
            TrainGoal(id: "wandern", name: "Wandern und Berge", about: "Ausdauer, starke Beine und trittsichere Füße."),
            TrainGoal(id: "hindernis", name: "Hindernislauf und Hyrox", about: "Laufen und Kraftausdauer in einer Einheit."),
        ]),
        TrainGoalGroup(name: "Sport", goals: [
            TrainGoal(id: "schnell", name: "Schneller und explosiver", about: "Sprünge, Sprints und Schnellkraft."),
            TrainGoal(id: "fussball", name: "Fußball", about: "Sprints, Beinkraft und Schutz für Knie und Leiste."),
            TrainGoal(id: "ballsport", name: "Handball, Basketball, Volleyball", about: "Sprungkraft, Schultern und schnelle Richtungswechsel."),
            TrainGoal(id: "racket", name: "Tennis, Padel, Badminton", about: "Schnelle Beine, Rumpf und gesunde Schultern."),
            TrainGoal(id: "kampfsport", name: "Kampfsport und Boxen", about: "Runden mit hohem Puls, Rumpf und Schnellkraft."),
            TrainGoal(id: "klettern", name: "Klettern und Bouldern", about: "Zugkraft, Rumpf und bewegliche Hüften."),
            TrainGoal(id: "ski", name: "Ski und Snowboard", about: "Beine, Rumpf und Gleichgewicht für die Piste."),
            TrainGoal(id: "golf", name: "Golf", about: "Beweglicher Rumpf, stabile Hüfte und Gleichgewicht."),
            TrainGoal(id: "tanzen", name: "Tanzen", about: "Beweglichkeit, Gleichgewicht und Beinkraft."),
            TrainGoal(id: "reiten", name: "Reiten", about: "Ruhiger Sitz: Rumpf, innere Beine und Gleichgewicht."),
            TrainGoal(id: "surfen", name: "Surfen und Stand-up-Paddling", about: "Schultern zum Paddeln, Rumpf und Gleichgewicht."),
            TrainGoal(id: "sporttest", name: "Sporttest für den Beruf", about: "Für Polizei, Feuerwehr oder Bundeswehr: Lauf, Liegestütze, Klimmzüge und Rumpf."),
            TrainGoal(id: "sportabzeichen", name: "Sportabzeichen", about: "Ausdauer, Kraft, Schnelligkeit und Koordination."),
        ]),
        TrainGoalGroup(name: "Gesundheit", goals: [
            TrainGoal(id: "beweglich", name: "Beweglicher werden", about: "Dehnen, Mobilisieren und Yoga."),
            TrainGoal(id: "spagat", name: "Spagat lernen", about: "Regelmäßig dehnen, mit Kraft in der Hüfte. Das dauert Monate, nie mit Gewalt."),
            TrainGoal(id: "ruecken", name: "Rücken stärken", about: "Rumpf, Rücken und Po, dazu Lockern."),
            TrainGoal(id: "haltung", name: "Haltung und Büro", about: "Gegen runde Schultern und langes Sitzen."),
            TrainGoal(id: "gelenke", name: "Gelenke schonen", about: "Kräftigen ohne Sprünge und mit wenig Druck auf die Gelenke."),
            TrainGoal(id: "herz", name: "Herz und Kreislauf", about: "Regelmäßig locker in Bewegung. Bei Herzkrankheiten erst ärztlich abklären."),
            TrainGoal(id: "knochen", name: "Starke Knochen", about: "Krafttraining mit Belastung und Gleichgewicht. Bei Osteoporose erst ärztlich abklären."),
            TrainGoal(id: "senioren", name: "Fit im Alter", about: "Sicher aufstehen, gehen und stehen: Beinkraft und Gleichgewicht."),
            TrainGoal(id: "wiedereinstieg", name: "Wieder einsteigen", about: "Sanfter Start nach langer Pause."),
            TrainGoal(id: "beckenboden", name: "Beckenboden", about: "Ruhige Kraft aus der Tiefe, mit Atmung."),
            TrainGoal(id: "rueckbildung", name: "Nach der Geburt", about: "Erst nach dem Rückbildungskurs und mit ärztlichem Okay. Ruhiger Aufbau ohne Sprünge."),
        ]),
        TrainGoalGroup(name: "Ausgleich", goals: [
            TrainGoal(id: "stress", name: "Stress abbauen", about: "Ruhige Bewegung, Yoga und Atmen."),
            TrainGoal(id: "schlaf", name: "Besser schlafen", about: "Sanfte Abendeinheiten, die den Puls senken."),
            TrainGoal(id: "morgen", name: "Morgenroutine", about: "Kurz wach werden: Mobilisieren und etwas Kraft. 10 bis 15 Minuten reichen."),
            TrainGoal(id: "pause", name: "Aktive Pause", about: "Kurze Einheiten ohne Umziehen und ohne Schwitzen."),
        ]),
        TrainGoalGroup(name: "Eigenes", goals: [
            TrainGoal(id: "eigen", name: "Eigenes Ziel", about: "Beschreib dein Ziel in deinen Worten, zum Beispiel einen Wettkampf, eine Reise oder eine Sportart."),
        ]),
    ]
    nonisolated static func goal(_ id: String) -> TrainGoal { goalGroups.flatMap(\.goals).first { $0.id == id } ?? goalGroups[0].goals[0] }
    /// Gewählte Ziele, höchstens drei. Leer heißt: von allem etwas. Hat eine ältere Fassung nur `goal` geändert, gilt das.
    nonisolated static func goals(_ p: TrainPrefs, age: Int) -> [String] {
        let l = p.goals ?? []
        let all: [String] = l.first == p.goal ? l : p.goal == "fit" ? [] : [p.goal]
        var out: [String] = []
        for id in all where !out.contains(id) && goalGroups.contains(where: { g in g.goals.contains { $0.id == id && age >= $0.age } }) { out.append(id) }
        return Array(out.prefix(GoalPick.limit))
    }
    nonisolated static func goalNames(_ p: TrainPrefs, age: Int) -> String {
        let l = goals(p, age: age)
        return l.isEmpty ? "Von allem etwas" : l.map { goal($0).name }.joined(separator: " + ")
    }
    /// Kurzfassung der Vorlieben für die Einstellungen
    nonisolated static func summary(_ p: TrainPrefs, age: Int) -> String {
        let days = p.days.count == 1 ? "1 Tag" : "\(p.days.count) Tage"
        return "\(goalNames(p, age: age)), \(days), \(p.minutes) min"
    }
    nonisolated static let areas = [("kraft", "Kraft"), ("ausdauer", "Ausdauer"), ("beweglich", "Beweglichkeit"), ("balance", "Gleichgewicht"), ("erholung", "Erholung")]
    nonisolated static let parts = [("brust", "Brust"), ("ruecken", "Rücken"), ("schultern", "Schultern"), ("arme", "Arme"), ("bauch", "Bauch"), ("beine", "Beine"), ("po", "Po")]
    nonisolated static let splits = [("auto", "KI entscheidet"), ("ganz", "Ganzkörper"), ("oberunter", "Ober- und Unterkörper"), ("ppl", "Drücken, Ziehen, Beine"), ("split", "Einzelne Muskeln")]
    nonisolated static let places = [("zuhause", "Zu Hause"), ("studio", "Studio"), ("draussen", "Draußen")]
    nonisolated static let gear = [("dumbbell", "Kurzhanteln"), ("band", "Widerstandsband"), ("kettlebell", "Kettlebell"), ("bench", "Hantelbank"), ("barbell", "Langhantel"), ("pullupbar", "Klimmzugstange"),
                       ("dipbar", "Dip-Barren"), ("medball", "Medizinball"), ("treadmill", "Laufband"), ("bike", "Ergometer"), ("rower", "Rudergerät"), ("crosstrainer", "Crosstrainer"), ("stepper", "Stepper")]
    /// Sportart, Name, nötiges Gerät
    nonisolated static let sports = [("run", "Laufen", ""), ("walk", "Gehen", ""), ("bike", "Radfahren", ""), ("swim", "Schwimmen", ""), ("treadmill", "Laufband", "treadmill"),
                         ("ergo", "Ergometer", "bike"), ("rower", "Rudergerät", "rower"), ("cross", "Crosstrainer", "crosstrainer"), ("stepper", "Stepper", "stepper")]
    nonisolated static let levels = [(1, "Einsteiger"), (2, "Geübt"), (3, "Profi")]
    nonisolated static let avoid = [("knie", "Knie"), ("ruecken", "Rücken"), ("schulter", "Schultern"), ("handgelenk", "Handgelenke"), ("nacken", "Nacken"), ("huefte", "Hüfte"), ("spruenge", "Keine Sprünge")]

    nonisolated static let methods = [
        TrainMethod(id: "sets", name: "Klassische Sätze", about: "Alle Sätze einer Übung, dann die nächste.", area: "kraft"),
        TrainMethod(id: "heavy", name: "Schwere Sätze", about: "Drei bis sechs schwere Wiederholungen mit langen Pausen.", area: "kraft", level: 2, age: 18),
        TrainMethod(id: "pyramid", name: "Pyramide", about: "12, 10, 8 und 6 Wiederholungen, das Gewicht steigt.", area: "kraft", age: 16),
        TrainMethod(id: "superset", name: "Supersatz", about: "Zwei Übungen direkt hintereinander, dann Pause.", area: "kraft"),
        TrainMethod(id: "dropset", name: "Dropsatz", about: "Nach dem letzten Satz mit weniger Gewicht gleich weiter.", area: "kraft", level: 2, age: 18),
        TrainMethod(id: "slow", name: "Langsam", about: "Vier Sekunden senken, eine halten, zügig hoch.", area: "kraft"),
        TrainMethod(id: "iso", name: "Halteübungen", about: "Position halten und die Spannung nicht verlieren.", area: "kraft"),
        TrainMethod(id: "circuit", name: "Zirkel", about: "Eine Übung nach der anderen, danach die nächste Runde.", area: "kraft"),
        TrainMethod(id: "emom", name: "EMOM", about: "Jede Minute eine Aufgabe. Was von der Minute übrig ist, ist Pause.", area: "kraft"),
        TrainMethod(id: "hiit", name: "HIIT", about: "40 Sekunden Gas geben, 20 Sekunden Pause.", area: "ausdauer"),
        TrainMethod(id: "tabata", name: "Tabata", about: "Acht Mal 20 Sekunden Vollgas mit 10 Sekunden Pause.", area: "ausdauer", level: 2, age: 16),
        TrainMethod(id: "amrap", name: "AMRAP", about: "So viele Runden wie möglich, bis die Zeit um ist.", area: "ausdauer"),
        TrainMethod(id: "zone2", name: "Grundlage", about: "Gleichmäßig und so locker, dass du noch reden kannst.", area: "ausdauer"),
        TrainMethod(id: "runwalk", name: "Lauf-Geh-Wechsel", about: "Laufen und Gehen im Wechsel, ideal zum Einstieg.", area: "ausdauer"),
        TrainMethod(id: "intervals", name: "Intervalle", about: "Schnelle Abschnitte mit lockeren Pausen.", area: "ausdauer"),
        TrainMethod(id: "threshold", name: "Tempo-Einheit", about: "Längere zügige Abschnitte, anstrengend, aber gleichmäßig.", area: "ausdauer", level: 2),
        TrainMethod(id: "fartlek", name: "Fahrtspiel", about: "Das Tempo wechselt spielerisch.", area: "ausdauer"),
        TrainMethod(id: "long", name: "Lange Einheit", about: "Die längste ruhige Einheit der Woche.", area: "ausdauer"),
        TrainMethod(id: "stretch", name: "Dehnen", about: "Ruhig in die Dehnung gehen und halten.", area: "beweglich"),
        TrainMethod(id: "mobility", name: "Mobilisieren", about: "In Bewegung bleiben und die Gelenke lockern.", area: "beweglich"),
        TrainMethod(id: "yoga", name: "Yoga-Fluss", about: "Haltungen fließend verbinden, ruhig atmen.", area: "beweglich"),
        TrainMethod(id: "pilates", name: "Pilates", about: "Ruhige Kraft aus der Körpermitte.", area: "beweglich"),
        TrainMethod(id: "balance", name: "Gleichgewicht", about: "Sicher stehen, auch auf einem Bein.", area: "balance"),
        TrainMethod(id: "breath", name: "Atmen und Lockern", about: "Puls und Stress senken.", area: "erholung"),
    ]
    nonisolated static func method(_ id: String) -> TrainMethod? { methods.first { $0.id == id } }
    nonisolated static func methodName(_ b: TrainBlock) -> String { b.phase == "warm" ? "Aufwärmen" : b.phase == "cool" ? "Ausklang" : method(b.method)?.name ?? "" }
    nonisolated static func methodAbout(_ b: TrainBlock) -> String { b.phase == "warm" ? "Locker starten, Puls und Gelenke wecken." : method(b.method)?.about ?? "" }
    nonisolated static func areaName(_ id: String) -> String { areas.first { $0.0 == id }?.1 ?? "" }
    nonisolated static func sportName(_ id: String) -> String { sports.first { $0.0 == id }?.1 ?? "" }
    /// Geht die Methode mit Niveau und Alter? Der Server lässt sie sonst weg.
    nonisolated static func possible(_ m: TrainMethod, _ p: TrainPrefs, age: Int) -> Bool { m.level <= p.level && age >= m.age }

    @Published var prefs: TrainPrefs = Storage.load("train-prefs.json", as: TrainPrefs.self) ?? TrainPrefs() { didSet { Storage.save(prefs, "train-prefs.json") } }
    @Published private(set) var plan: TrainPlan? = Storage.load("train-plan.json", as: TrainPlan.self)
    /// "" nichts, "plan" der ganze Plan, sonst „ab.tag“
    @Published private(set) var busy = ""
    @Published private(set) var error = ""

    func setGoals(_ l: [String]) {
        var p = prefs
        p.goal = l.first ?? "fit"; p.goals = l
        prefs = p
    }

    func setPlan(_ p: TrainPlan) {
        plan = p; Storage.save(p, "train-plan.json")
        Plans.shared.guided = Self.training(p)
    }

    // MARK: KI

    private func ask(_ extra: [String: Any], _ w: WatchManager) async throws -> Data {
        guard Cloud.shared.loggedIn else { throw Cloud.CloudError(message: "Für den KI-Trainingsplan bitte zuerst anmelden.") }
        let p = prefs, goals = Self.goals(p, age: w.workout.age)
        // Ein Server, der nur ein Ziel kennt, nimmt das erste
        let wishes: [String: Any] = ["goal": goals.first ?? "fit", "goals": goals, "split": p.split, "place": p.place, "level": p.level, "minutes": p.minutes, "weeks": p.weeks, "note": p.note, "age": w.workout.age, "days": p.days,
                                     "areas": p.areas.sorted(), "focus": p.focus.sorted(), "methods": p.methods.sorted(), "gear": p.gear.sorted(), "sports": p.sports.sorted(), "avoid": p.avoid.sorted()]
        return try await Cloud.shared.raw("/functions/v1/coach-training", method: "POST", body: extra.merging(["prefs": wishes]) { a, _ in a })
    }

    private func run(_ what: String, _ block: @escaping () async throws -> Void) {
        guard busy.isEmpty else { return }
        busy = what; error = ""
        // Wer kurz die App wechselt, soll den Plan trotzdem bekommen
        var task = UIBackgroundTaskIdentifier.invalid
        let end = { if task != .invalid { UIApplication.shared.endBackgroundTask(task); task = .invalid } }
        task = UIApplication.shared.beginBackgroundTask(expirationHandler: end)
        Task {
            do { try await block() }
            catch let e as Cloud.CloudError { error = e.message }
            catch is DecodingError { error = "Der Plan ließ sich nicht lesen. Bitte noch einmal versuchen." }
            catch { self.error = "Keine Verbindung. Bitte noch einmal versuchen." }
            busy = ""
            end()
        }
    }

    /// Neuer Plan ab `start`. Der alte bleibt stehen, bis der neue da ist.
    func create(_ w: WatchManager, from start: Date, done: @escaping () -> Void = {}) {
        run("plan") { [self] in
            struct R: Decodable { var note: String?; var sessions: [TrainSession] }
            var last: [String] = []
            for s in plan?.sessions ?? [] where !last.contains(s.title) { last.append(s.title) }
            let weeks = prefs.weeks
            let r = try JSONDecoder().decode(R.self, from: try await ask(["mode": "plan", "context": CoachContext.build(w), "last": Array(last.prefix(14))], w))
            guard !r.sessions.isEmpty else { throw Cloud.CloudError(message: "Die KI hat keinen Plan geliefert. Bitte noch einmal versuchen.") }
            // Wie anstrengend es sein darf, weiß die App schon vom letzten Plan
            setPlan(TrainPlan(id: Int(Date().timeIntervalSince1970), start: Calendar.current.startOfDay(for: start), weeks: weeks, note: r.note ?? "", sessions: r.sessions, adj: plan?.adj ?? [:]))
            if let t = Plans.shared.guided { Plans.shared.start(t) }
            done()
        }
    }

    /// Eine Einheit gegen eine andere tauschen, sie gilt in allen Wochen mit demselben Buchstaben
    func swap(_ s: TrainSession, _ w: WatchManager) {
        run("\(s.ab).\(s.day)") { [self] in
            struct R: Decodable { var session: TrainSession }
            guard let p = plan else { return }
            let have = p.sessions.filter { $0.ab == s.ab && $0.day != s.day }.map(\.title)
            var new = try JSONDecoder().decode(R.self, from: try await ask(["mode": "swap", "day": s.day, "old": s.title, "have": have], w)).session
            new.ab = s.ab; new.day = s.day
            guard var now = plan, now.id == p.id else { return }
            now.sessions = now.sessions.map { $0.ab == s.ab && $0.day == s.day ? new : $0 }
            setPlan(now)
        }
    }

    /// Eigene Änderung: `f` macht aus der alten Einheit eine neue, sie gilt in allen Wochen mit demselben Buchstaben
    func edit(ab: Int, day: Int, _ f: (TrainSession) -> TrainSession) {
        guard var p = plan else { return }
        p.sessions = p.sessions.map { $0.ab == ab && $0.day == day ? f($0) : $0 }
        setPlan(p)
    }

    // MARK: Einheiten

    nonisolated static func key(_ p: TrainPlan, _ week: Int, _ day: Int) -> String { "kt\(p.id).\(week).\(day)" }
    nonisolated static func adj(_ p: TrainPlan, _ s: TrainSession) -> Int { p.adj[s.area] ?? 0 }
    nonisolated static func steps(_ p: TrainPlan, _ s: TrainSession, _ week: Int, light: Bool = false) -> [TrainStep] {
        TrainRules.steps(s, week: week, weeks: p.weeks, adj: adj(p, s), light: light)
    }
    /// Rückmeldung nach der Einheit: -1 zu schwer, 0 passt, 1 zu leicht
    func rate(_ s: TrainSession, _ r: Int) {
        guard var p = plan, r != 0 else { return }
        p.adj[s.area] = min(3, max(-3, Self.adj(p, s) + r)); setPlan(p)
    }
    /// Gewählte Methoden, die in keiner Einheit vorkommen
    func missing(_ p: TrainPlan) -> [String] {
        let have = Set(p.sessions.flatMap(\.methods))
        return Self.methods.filter { prefs.methods.contains($0.id) && !have.contains($0.id) }.map(\.name)
    }

    // MARK: Als normaler Plan (Startseite, Coach, Menü)

    nonisolated static func training(_ p: TrainPlan) -> TrainingPlan {
        TrainingPlan(id: "kt", name: "KI-Trainingsplan", goal: p.note, weeks: p.weeks,
                     sessions: (0..<p.weeks).flatMap { w in TrainRules.sessions(p, w).map { planSession(p, $0, w) } })
    }
    nonisolated static func planSession(_ p: TrainPlan, _ s: TrainSession, _ week: Int, light: Bool = false) -> PlanSession {
        PlanSession(id: key(p, week, s.day), week: week + 1, title: s.title, detail: s.why, kind: .guided(week, s.day), date: TrainRules.date(p, week, s.day),
                    sport: s.gps ? sport(s) : nil, labels: s.gps ? TrainRules.intervals(s, week: week, weeks: p.weeks, adj: adj(p, s), light: light) : [])
    }

    /// Sportart, unter der die Einheit in den Trainings steht
    nonisolated static func sport(_ s: TrainSession) -> String {
        switch s.sport {
        case "run", "treadmill": return "run"
        case "walk": return "walk"
        case "bike": return "cycle"
        case "swim": return "swimpool"
        case "ergo": return "indoorcycle"
        case "rower": return "rowing"
        case "cross": return "elliptical"
        case "stepper": return "stepper"
        default:
            let m = Set(s.blocks.filter { $0.phase == "main" }.map(\.method))
            if !m.isDisjoint(with: ["sets", "heavy", "pyramid", "superset", "dropset", "slow"]) { return "strength" }
            if !m.isDisjoint(with: ["hiit", "tabata", "amrap", "emom", "circuit"]) { return "hiit" }
            return m.contains("yoga") ? "yoga" : m.contains("pilates") ? "pilates" : m.contains("iso") ? "core" : "flex"
        }
    }
}
