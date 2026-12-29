import Foundation

/// Übungen, Geräte und Mini-Workouts – alles lokal in der App, keine Internetverbindung nötig.
struct Exercise: Identifiable, Hashable {
    let id: String
    let name: String
    let muscles: String
    let purpose: String
    let how: [String]
    var tip: String = ""
    var met: Double = 5   // Stoffwechsel-Äquivalent für die Kalorien-Schätzung
}

struct Equipment: Identifiable, Hashable {
    let id: String
    let name: String
    let keywords: [String]   // für die Foto-Erkennung auf dem iPhone (englische Apple-Vision-Begriffe)
    let summary: String
    let exercises: [Exercise]
}

struct MiniStep: Hashable { let exercise: String; let seconds: Int }
struct MiniWorkout: Identifiable, Hashable {
    let id: String
    let name: String
    let minutes: Int
    let place: String
    let goal: String
    let steps: [MiniStep]
    var totalSeconds: Int { steps.reduce(0) { $0 + $1.seconds } }
}

enum Catalog {
    // MARK: Körpergewicht-Übungen (für Mini-Workouts)
    private static let baseBody: [Exercise] = [
        Exercise(id: "squat", name: "Kniebeuge", muscles: "Oberschenkel, Po", purpose: "Kräftigt die größten Muskeln, gut für Knie und Kreislauf",
                 how: ["Füße schulterbreit", "Hüfte nach hinten, als würdest du dich setzen", "Knie über den Füßen, Rücken gerade", "Bis Oberschenkel waagerecht, dann hochdrücken"], met: 5),
        Exercise(id: "pushup", name: "Liegestütz", muscles: "Brust, Schultern, Trizeps", purpose: "Oberkörperkraft und Rumpfspannung",
                 how: ["Hände etwas breiter als Schultern", "Körper eine Linie von Kopf bis Fuß", "Brust bis kurz über den Boden senken", "Kraftvoll hochdrücken"], tip: "Zu schwer? Auf den Knien oder an einer Tischkante.", met: 8),
        Exercise(id: "plank", name: "Unterarmstütz", muscles: "Bauch, unterer Rücken", purpose: "Stabiler Rumpf, schützt den Rücken",
                 how: ["Unterarme unter den Schultern", "Körper gerade halten, Po nicht hoch", "Bauch fest anspannen, ruhig atmen"], met: 4),
        Exercise(id: "lunge", name: "Ausfallschritt", muscles: "Beine, Po, Gleichgewicht", purpose: "Beinkraft und Stabilität",
                 how: ["Großer Schritt nach vorn", "Hinteres Knie Richtung Boden", "Vorderes Knie über dem Fuß", "Zurückdrücken, Seite wechseln"], met: 5),
        Exercise(id: "jumpingjack", name: "Hampelmann", muscles: "Ganzer Körper", purpose: "Puls hoch, wärmt auf", how: ["Springend Beine grätschen und Arme über den Kopf", "Zurück in die Ausgangsstellung"], met: 8),
        Exercise(id: "highknees", name: "Knieheben im Stand", muscles: "Beine, Hüftbeuger", purpose: "Ausdauer und Koordination", how: ["Auf der Stelle laufen", "Knie bis Hüfthöhe", "Arme mitschwingen"], met: 8),
        Exercise(id: "glutebridge", name: "Beckenheben", muscles: "Po, hinterer Oberschenkel", purpose: "Gegen Sitz-Rücken, stärkt die Hüfte",
                 how: ["Rückenlage, Füße aufgestellt", "Becken heben bis Körper gerade", "Oben Po anspannen, langsam ab"], met: 4),
        Exercise(id: "wallsit", name: "Wandsitzen", muscles: "Oberschenkel", purpose: "Beinkraft ohne Geräte, gut im Büro", how: ["Rücken an die Wand", "Runterrutschen bis Knie 90°", "Halten"], met: 4),
        Exercise(id: "chairdip", name: "Stuhl-Dips", muscles: "Trizeps, Schultern", purpose: "Arme straffen", how: ["Hände auf Stuhlkante hinter dir", "Ellbogen nach hinten beugen", "Hochdrücken"], met: 5),
        Exercise(id: "calfraise", name: "Wadenheben", muscles: "Waden", purpose: "Venen-Pumpe, gut nach langem Sitzen", how: ["Gerade stehen", "Auf die Zehenspitzen", "Langsam absenken"], met: 3),
        Exercise(id: "kneepush", name: "Knie-Liegestütz", muscles: "Brust, Schultern, Trizeps", purpose: "Der leichte Weg zum ersten Liegestütz",
                 how: ["Knie auf dem Boden, Hände unter den Schultern", "Knie, Hüfte und Schultern bilden eine Linie", "Brust zum Boden senken", "Kraftvoll hochdrücken"], met: 4),
        Exercise(id: "pikepush", name: "Pike-Liegestütz", muscles: "Schultern, Trizeps", purpose: "Starke Schultern ohne Hanteln",
                 how: ["Hände und Füße auf dem Boden, Po weit oben", "Kopf zwischen den Händen zum Boden senken", "Aus den Schultern hochdrücken"], tip: "Zu schwer? Knie leicht beugen und nur halb senken.", met: 6),
        Exercise(id: "sideplank", name: "Seitstütz", muscles: "Seitlicher Bauch, Hüfte", purpose: "Stabile Körpermitte, entlastet den Rücken",
                 how: ["Unterarm unter der Schulter", "Hüfte heben, bis der Körper gerade ist", "Halten, dann Seite wechseln"], tip: "Zu schwer? Das untere Knie auf dem Boden lassen.", met: 4),
        Exercise(id: "deadbug", name: "Käfer", muscles: "Bauch, tiefe Rumpfmuskeln", purpose: "Kräftigt den Bauch und schont den Rücken",
                 how: ["Rückenlage, Arme zur Decke, Knie über der Hüfte", "Einen Arm und das andere Bein langsam strecken", "Unterer Rücken bleibt am Boden", "Zurück und Seite wechseln"], met: 3.5),
        Exercise(id: "birddog", name: "Vierfüßler diagonal", muscles: "Rücken, Po, Schultern", purpose: "Rücken und Gleichgewicht zugleich",
                 how: ["Hände unter den Schultern, Knie unter der Hüfte", "Einen Arm und das andere Bein strecken", "Kurz halten, Hüfte bleibt gerade", "Seite wechseln"], met: 3),
        Exercise(id: "legraise", name: "Beinheben", muscles: "Unterer Bauch, Hüftbeuger", purpose: "Kraft für die Körpermitte",
                 how: ["Rückenlage, Hände neben dem Po", "Gestreckte Beine nach oben heben", "Langsam senken, ohne abzulegen"], tip: "Zieht es im Rücken, die Knie beugen.", met: 4),
        Exercise(id: "jumpsquat", name: "Sprungkniebeuge", muscles: "Beine, Po, Waden", purpose: "Schnellkraft für die Beine",
                 how: ["In die Kniebeuge gehen", "Kraftvoll nach oben springen", "Weich auf dem ganzen Fuß landen"], met: 8),
        Exercise(id: "sidelunge", name: "Seitlicher Ausfallschritt", muscles: "Beine, Po, innere Schenkel", purpose: "Kräftigt und dehnt die Hüfte",
                 how: ["Weiter Stand", "Gewicht auf ein Bein, Hüfte nach hinten", "Das andere Bein bleibt lang", "Zurück und Seite wechseln"], met: 5),
        Exercise(id: "skater", name: "Skater-Sprung", muscles: "Beine, Po, Ausdauer", purpose: "Seitliche Kraft und Puls",
                 how: ["Seitlich auf ein Bein springen", "Das andere Bein schwingt hinter dich", "Kurz stabil stehen, dann zurück"], met: 8),
        Exercise(id: "hundred", name: "Pilates-Hundert", muscles: "Bauch, Atmung", purpose: "Klassiker aus dem Pilates für die Körpermitte",
                 how: ["Rückenlage, Kopf und Schultern heben", "Beine schräg nach oben strecken", "Gestreckte Arme klein auf und ab bewegen", "5 Bewegungen einatmen, 5 ausatmen"], tip: "Zu schwer? Knie beugen oder den Kopf ablegen.", met: 3.5),
        Exercise(id: "splitsquat", name: "Kniebeuge im Ausfallschritt", muscles: "Beine, Po", purpose: "Starke Beine, jede Seite für sich",
                 how: ["Weiter Schritt, beide Füße bleiben stehen", "Hinteres Knie langsam zum Boden senken", "Über den vorderen Fuß hochdrücken", "Nach dem Satz Seite wechseln"], met: 5),
        Exercise(id: "sitstand", name: "Aufstehen vom Stuhl", muscles: "Beine, Po", purpose: "Kraft für Treppen und Alltag",
                 how: ["Vorn auf dem Stuhl sitzen, Füße hüftbreit", "Oberkörper nach vorn neigen und aufstehen", "Langsam wieder setzen, ohne zu plumpsen"], tip: "Zu leicht? Arme vor der Brust kreuzen.", met: 3),
        Exercise(id: "wallpush", name: "Wand-Liegestütz", muscles: "Brust, Schultern, Trizeps", purpose: "Liegestütz für den sanften Einstieg",
                 how: ["Hände auf Schulterhöhe an die Wand", "Füße einen Schritt zurück, Körper gerade", "Brust zur Wand senken und zurückdrücken"], tip: "Je weiter die Füße hinten stehen, desto schwerer.", met: 3),
        Exercise(id: "hollow", name: "Hollow Hold", muscles: "Bauch, Hüftbeuger", purpose: "Körperspannung für Klimmzüge, Handstand und Turnen",
                 how: ["Rückenlage, unterer Rücken fest am Boden", "Schultern und gestreckte Beine knapp heben", "Arme lang nach hinten, Spannung halten"], tip: "Zu schwer? Knie beugen oder Arme nach vorn nehmen.", met: 4),
        Exercise(id: "bearcrawl", name: "Bärengang", muscles: "Rumpf, Schultern, Beine", purpose: "Ganzer Körper und Koordination",
                 how: ["Vierfüßlerstand, Knie knapp über dem Boden", "Eine Hand und den anderen Fuß zugleich vorsetzen", "Rücken bleibt flach, kleine Schritte"], met: 6),
        Exercise(id: "shadowbox", name: "Schattenboxen", muscles: "Schultern, Rumpf, Ausdauer", purpose: "Hoher Puls ganz ohne Geräte",
                 how: ["Ein Fuß vorn, Knie locker, Hände am Kinn", "Abwechselnd gerade nach vorn schlagen", "Rumpf mitdrehen, Hand schnell zurück zum Kinn"], met: 6),
        Exercise(id: "wallhand", name: "Handstand an der Wand", muscles: "Schultern, Rumpf, Arme", purpose: "Der Weg zum freien Handstand",
                 how: ["Hände schulterbreit, eine Handlänge vor der Wand", "Mit Schwung ein Bein nach dem anderen an die Wand bringen", "Arme gestreckt, Bauch und Po fest, ruhig atmen", "Ein Bein nach dem anderen wieder absetzen"], tip: "Sorge für freien Platz. Zu schwer? Mit dem Bauch zur Wand die Füße nur halb hochlaufen.", met: 4),
        Exercise(id: "neckroll", name: "Nacken lockern", muscles: "Nacken, Schultern", purpose: "Löst Verspannungen vom Bildschirm", how: ["Kopf langsam zur Seite neigen", "Schultern kreisen", "Ruhig atmen"], met: 2),
        Exercise(id: "catcow", name: "Katze-Kuh", muscles: "Wirbelsäule", purpose: "Mobilisiert den Rücken", how: ["Vierfüßlerstand", "Einatmen: Rücken durchhängen, Blick hoch", "Ausatmen: Rücken rund"], met: 2),
        Exercise(id: "mountain", name: "Bergsteiger", muscles: "Bauch, Schultern, Ausdauer", purpose: "Rumpf und Puls zugleich", how: ["Liegestützposition", "Knie abwechselnd zur Brust ziehen", "Hüfte tief halten"], met: 8),
        Exercise(id: "burpee", name: "Burpee", muscles: "Ganzer Körper", purpose: "Maximale Kalorien in kurzer Zeit", how: ["Hocke, Hände auf den Boden", "Füße nach hinten springen", "Zurück und hochspringen"], met: 10),
        Exercise(id: "breath", name: "Ruhig atmen", muscles: "–", purpose: "Senkt Puls und Stress", how: ["4 Sekunden ein", "6 Sekunden aus", "Schultern locker"], met: 1.5),
        Exercise(id: "rest", name: "Pause", muscles: "–", purpose: "Kurz erholen", how: ["Locker gehen, durchatmen"], met: 2),
    ]

    // MARK: Beweglichkeit und Gleichgewicht
    private static let baseMobility: [Exercise] = [
        Exercise(id: "onelegstand", name: "Einbeinstand", muscles: "Füße, Beine, Gleichgewicht", purpose: "Sicherer Stand in jedem Alter",
                 how: ["Gewicht auf ein Bein", "Das andere Knie bis Hüfthöhe heben", "Einen festen Punkt ansehen und halten"], tip: "Schwerer wird es mit geschlossenen Augen, neben einer Wand.", met: 2.5),
        Exercise(id: "standscale", name: "Standwaage", muscles: "Hinterer Oberschenkel, Po, Rücken", purpose: "Gleichgewicht und Kraft zugleich",
                 how: ["Auf einem Bein stehen", "Oberkörper nach vorn neigen, freies Bein nach hinten heben", "Arme nach vorn, Hüfte bleibt gerade"], met: 3),
        Exercise(id: "tree", name: "Baum", muscles: "Füße, Beine, Hüfte", purpose: "Ruhe und Gleichgewicht aus dem Yoga",
                 how: ["Auf einem Bein stehen", "Den anderen Fuß an die Wade oder den Oberschenkel legen, nie ans Knie", "Hände über den Kopf, ruhig atmen"], met: 2.5),
        Exercise(id: "childpose", name: "Kindhaltung", muscles: "Rücken, Schultern, Hüfte", purpose: "Entspannt den ganzen Rücken",
                 how: ["Knien und auf die Fersen setzen", "Oberkörper nach vorn ablegen", "Arme lang nach vorn, Stirn zum Boden"], met: 2),
        Exercise(id: "downdog", name: "Herabschauender Hund", muscles: "Hintere Beine, Waden, Schultern", purpose: "Dehnt die ganze Rückseite",
                 how: ["Aus dem Vierfüßlerstand den Po nach oben schieben", "Arme und Rücken bilden eine Linie", "Fersen abwechselnd zum Boden drücken"], tip: "Knie dürfen gebeugt bleiben.", met: 2.5),
        Exercise(id: "cobra", name: "Kobra", muscles: "Bauch, vordere Schultern, Rücken", purpose: "Öffnet die Brust nach langem Sitzen",
                 how: ["Bauchlage, Hände neben der Brust", "Brust langsam heben", "Schultern weg von den Ohren, Hüfte bleibt am Boden"], met: 2.5),
        Exercise(id: "hipflexor", name: "Hüftbeuger dehnen", muscles: "Hüftbeuger, vorderer Oberschenkel", purpose: "Gegen die Folgen von langem Sitzen",
                 how: ["Ein Knie auf den Boden, der andere Fuß steht vorn", "Hüfte nach vorn schieben", "Oberkörper bleibt aufrecht"], met: 2),
        Exercise(id: "forwardfold", name: "Vorbeuge im Stehen", muscles: "Hinterer Oberschenkel, Rücken", purpose: "Mehr Beweglichkeit in Beinen und Rücken",
                 how: ["Hüftbreit stehen", "Aus der Hüfte nach vorn beugen", "Kopf und Arme locker hängen lassen"], tip: "Knie dürfen leicht gebeugt sein.", met: 2),
        Exercise(id: "quadstretch", name: "Oberschenkel dehnen", muscles: "Vorderer Oberschenkel", purpose: "Tut gut nach Laufen und Radfahren",
                 how: ["Auf einem Bein stehen, bei Bedarf festhalten", "Ferse mit der Hand zum Po ziehen", "Knie nebeneinander, Hüfte nach vorn"], met: 2),
        Exercise(id: "calfstretch", name: "Waden dehnen", muscles: "Waden", purpose: "Beugt verspannten Waden vor",
                 how: ["Hände an die Wand", "Ein Bein weit nach hinten stellen", "Ferse fest auf den Boden drücken"], met: 2),
        Exercise(id: "cheststretch", name: "Brust dehnen", muscles: "Brust, vordere Schultern", purpose: "Gegen runde Schultern",
                 how: ["Aufrecht stehen", "Arme auf Schulterhöhe zur Seite öffnen", "Schulterblätter zusammenziehen, Brust heben"], met: 2),
        Exercise(id: "pelvictilt", name: "Becken kippen", muscles: "Tiefer Bauch, Beckenboden, unterer Rücken", purpose: "Weckt die tiefen Muskeln und lockert den Rücken",
                 how: ["Rückenlage, Füße aufgestellt", "Ausatmen und den unteren Rücken sanft zum Boden drücken", "Einatmen und wieder lösen"], met: 2),
        Exercise(id: "frontsplit", name: "Längsspagat", muscles: "Hüftbeuger, hinterer Oberschenkel", purpose: "Schritt für Schritt zum Spagat",
                 how: ["Aus dem Ausfallschritt den vorderen Fuß nach vorn schieben", "Mit den Händen abstützen, Hüfte gerade", "Nur so tief, wie es ohne Schmerz geht, dann halten"], tip: "Zwei Kissen oder Bücher unter den Händen helfen.", met: 2.5),
        Exercise(id: "straddle", name: "Grätsche im Sitzen", muscles: "Innere Oberschenkel, hintere Beine", purpose: "Bewegliche Hüften für Tanz, Kampfsport und Spagat",
                 how: ["Sitzen, Beine weit öffnen", "Rücken lang, Knie und Zehen zeigen nach oben", "Aus der Hüfte nach vorn neigen und halten"], tip: "Auf einem Kissen sitzen macht es leichter.", met: 2),
        Exercise(id: "legswall", name: "Beine an die Wand", muscles: "Beine, unterer Rücken", purpose: "Entlastet die Beine und beruhigt am Abend",
                 how: ["Seitlich an die Wand setzen", "Hinlegen und die Beine an der Wand hochlegen", "Arme locker ablegen, langsam ausatmen"], met: 1.5),
        Exercise(id: "sidebend", name: "Seitneige", muscles: "Seitlicher Bauch, Rücken", purpose: "Macht die Seite lang und beweglich",
                 how: ["Hüftbreit stehen, einen Arm nach oben", "Langsam zur anderen Seite neigen", "Hüfte bleibt in der Mitte"], met: 2),
        Exercise(id: "butterfly", name: "Schmetterling", muscles: "Innere Oberschenkel, Hüfte", purpose: "Öffnet die Hüfte",
                 how: ["Aufrecht sitzen, Fußsohlen aneinander", "Knie locker nach außen sinken lassen", "Mit geradem Rücken leicht nach vorn neigen"], met: 2),
        Exercise(id: "kneeschest", name: "Knie zur Brust", muscles: "Unterer Rücken, Po", purpose: "Entlastet den unteren Rücken",
                 how: ["Rückenlage", "Beide Knie zur Brust ziehen", "Sanft wiegen und ruhig atmen"], met: 2),
        Exercise(id: "deepsquat", name: "Tiefe Hocke", muscles: "Hüfte, Sprunggelenke, Rücken", purpose: "Bewegliche Hüften und Füße",
                 how: ["Füße etwas breiter als die Schultern", "So tief wie möglich in die Hocke", "Brust aufrecht, Fersen am Boden"], tip: "Kommen die Fersen hoch, ein Buch darunterlegen.", met: 2.5),
        Exercise(id: "warrior", name: "Krieger", muscles: "Beine, Hüfte, Schultern", purpose: "Kraft und Ruhe aus dem Yoga",
                 how: ["Weiter Schritt, vorderer Fuß zeigt nach vorn", "Vorderes Knie beugen, hinteres Bein lang", "Arme waagerecht, Blick über die vordere Hand"], met: 3),
    ]

    // MARK: Alles zusammen
    /// Die neuen Übungen aus ExerciseData, sortiert nach Gerät, „body“ oder „mob“
    private static let more: [String: [Exercise]] = {
        var out: [String: [Exercise]] = [:]
        for l in ExerciseData.more.split(separator: "\n") {
            let w = l.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard w.count == 8 else { continue }
            out[w[0], default: []].append(Exercise(id: w[1], name: w[2], muscles: w[3], purpose: w[4], how: w[5].components(separatedBy: "~"), tip: w[6], met: Double(w[7]) ?? 5))
        }
        return out
    }()
    /// „Pause“ muss die letzte bleiben, darauf fällt `exercise` zurück
    static let bodyweight: [Exercise] = {
        let i = baseBody.firstIndex { $0.id == "neckroll" } ?? 0
        return baseBody[..<i] + (more["body"] ?? []) + baseBody[i...]
    }()
    static let mobility: [Exercise] = baseMobility + (more["mob"] ?? [])
    static let equipment: [Equipment] = baseEquipment.map {
        Equipment(id: $0.id, name: $0.name, keywords: $0.keywords, summary: $0.summary, exercises: $0.exercises + (more[$0.id] ?? []))
    }

    private static let all: [String: Exercise] = Dictionary((bodyweight + mobility + equipment.flatMap(\.exercises)).map { ($0.id, $0) }) { a, _ in a }
    static func exercise(_ id: String) -> Exercise { all[id] ?? bodyweight.last! }

    // MARK: Mini-Workouts für den Alltag
    static let minis: [MiniWorkout] = [
        MiniWorkout(id: "morning", name: "Morgen-Starter", minutes: 5, place: "Zuhause", goal: "Wach werden, Kreislauf an",
                    steps: [.init(exercise: "catcow", seconds: 40), .init(exercise: "jumpingjack", seconds: 40), .init(exercise: "squat", seconds: 40), .init(exercise: "rest", seconds: 15),
                            .init(exercise: "pushup", seconds: 30), .init(exercise: "plank", seconds: 30), .init(exercise: "glutebridge", seconds: 40), .init(exercise: "breath", seconds: 45)]),
        MiniWorkout(id: "office", name: "Büro-Pause", minutes: 4, place: "Am Schreibtisch", goal: "Gegen Sitzen und Verspannung",
                    steps: [.init(exercise: "neckroll", seconds: 45), .init(exercise: "calfraise", seconds: 40), .init(exercise: "wallsit", seconds: 40), .init(exercise: "chairdip", seconds: 30), .init(exercise: "squat", seconds: 40), .init(exercise: "breath", seconds: 45)]),
        MiniWorkout(id: "hiit7", name: "7-Minuten-HIIT", minutes: 7, place: "Überall", goal: "Maximaler Effekt in kurzer Zeit",
                    steps: [.init(exercise: "jumpingjack", seconds: 30), .init(exercise: "rest", seconds: 10), .init(exercise: "wallsit", seconds: 30), .init(exercise: "rest", seconds: 10),
                            .init(exercise: "pushup", seconds: 30), .init(exercise: "rest", seconds: 10), .init(exercise: "plank", seconds: 30), .init(exercise: "rest", seconds: 10),
                            .init(exercise: "highknees", seconds: 30), .init(exercise: "rest", seconds: 10), .init(exercise: "lunge", seconds: 30), .init(exercise: "rest", seconds: 10),
                            .init(exercise: "chairdip", seconds: 30), .init(exercise: "rest", seconds: 10), .init(exercise: "mountain", seconds: 30), .init(exercise: "rest", seconds: 10),
                            .init(exercise: "squat", seconds: 30), .init(exercise: "rest", seconds: 10), .init(exercise: "burpee", seconds: 30)]),
        MiniWorkout(id: "core", name: "Bauch & Rücken", minutes: 5, place: "Zuhause", goal: "Starker Rumpf, weniger Rückenschmerzen",
                    steps: [.init(exercise: "catcow", seconds: 45), .init(exercise: "plank", seconds: 40), .init(exercise: "rest", seconds: 15), .init(exercise: "glutebridge", seconds: 45),
                            .init(exercise: "mountain", seconds: 30), .init(exercise: "rest", seconds: 15), .init(exercise: "plank", seconds: 40), .init(exercise: "breath", seconds: 40)]),
        MiniWorkout(id: "legs", name: "Bein-Booster", minutes: 6, place: "Überall", goal: "Kräftige Beine und Po",
                    steps: [.init(exercise: "squat", seconds: 45), .init(exercise: "rest", seconds: 15), .init(exercise: "lunge", seconds: 45), .init(exercise: "rest", seconds: 15),
                            .init(exercise: "wallsit", seconds: 45), .init(exercise: "calfraise", seconds: 45), .init(exercise: "glutebridge", seconds: 45), .init(exercise: "rest", seconds: 15), .init(exercise: "squat", seconds: 45)]),
        MiniWorkout(id: "calm", name: "Runterkommen", minutes: 3, place: "Überall", goal: "Puls und Stress senken, gut vor dem Schlafen",
                    steps: [.init(exercise: "neckroll", seconds: 40), .init(exercise: "catcow", seconds: 40), .init(exercise: "breath", seconds: 100)]),
    ]

    // MARK: Fitnessgeräte
    private static let baseEquipment: [Equipment] = [
        Equipment(id: "dumbbell", name: "Kurzhanteln", keywords: ["dumbbell", "weight", "hand weight"], summary: "Vielseitig für fast alle Muskeln, trainiert auch Gleichgewicht.", exercises: [
            Exercise(id: "db_curl", name: "Bizeps-Curl", muscles: "Bizeps", purpose: "Stärkere Arme, hilft beim Tragen und Ziehen", how: ["Aufrecht stehen, Ellbogen am Körper", "Hanteln zur Schulter beugen", "Langsam ablassen"], met: 3.5),
            Exercise(id: "db_press", name: "Schulterdrücken", muscles: "Schultern, Trizeps", purpose: "Stabile Schultern", how: ["Hanteln auf Schulterhöhe", "Senkrecht nach oben drücken", "Kontrolliert zurück"], met: 4),
            Exercise(id: "db_row", name: "Einarmiges Rudern", muscles: "Rücken, Bizeps", purpose: "Gerader Rücken, gute Haltung", how: ["Eine Hand und Knie auf der Bank", "Hantel zur Hüfte ziehen", "Schulterblatt nach hinten"], met: 4),
            Exercise(id: "db_goblet", name: "Goblet-Kniebeuge", muscles: "Beine, Po, Rumpf", purpose: "Kniebeuge mit Gewicht, sehr gelenkfreundlich", how: ["Hantel vor der Brust halten", "Tief in die Hocke", "Über die Fersen hochdrücken"], met: 5),
            Exercise(id: "db_floor", name: "Bodendrücken", muscles: "Brust, Trizeps", purpose: "Brusttraining ganz ohne Bank",
                     how: ["Rückenlage, Füße aufgestellt", "Hanteln über der Brust hochdrücken", "Senken, bis die Oberarme den Boden berühren"], met: 4),
            Exercise(id: "db_bench", name: "Kurzhantel-Bankdrücken", muscles: "Brust, Trizeps, Schultern", purpose: "Kräftige Brust auf beiden Seiten gleich",
                     how: ["Rücken auf die Bank, Füße fest am Boden", "Hanteln neben der Brust senken", "Nach oben drücken"], met: 5),
            Exercise(id: "db_hammer", name: "Hammer-Curl", muscles: "Bizeps, Unterarm", purpose: "Kräftige Arme und Griffkraft",
                     how: ["Hanteln neben dem Körper, Daumen zeigen nach vorn", "Zur Schulter beugen, Ellbogen bleiben am Körper", "Langsam ablassen"], met: 3.5),
            Exercise(id: "db_incline", name: "Schrägbankdrücken", muscles: "Obere Brust, Schultern, Trizeps", purpose: "Für den oberen Teil der Brust",
                     how: ["Lehne der Bank auf etwa 30 Grad stellen", "Hanteln neben der oberen Brust senken", "Nach oben drücken"], met: 5),
            Exercise(id: "db_shrug", name: "Schulterheben", muscles: "Nacken, oberer Rücken", purpose: "Kräftiger Nacken",
                     how: ["Hanteln neben dem Körper", "Schultern gerade nach oben ziehen, kurz halten", "Langsam senken, ohne zu kreisen"], met: 3.5),
            Exercise(id: "db_calf", name: "Wadenheben mit Hanteln", muscles: "Waden", purpose: "Stärkere Waden für Sprung und Lauf",
                     how: ["Hanteln neben dem Körper", "Auf die Zehenspitzen, oben kurz halten", "Langsam absenken"], met: 3.5),
            Exercise(id: "db_split", name: "Bulgarische Kniebeuge", muscles: "Beine, Po", purpose: "Viel Kraft in jedem Bein",
                     how: ["Hinteren Fuß auf der Bank ablegen", "Mit den Hanteln gerade nach unten senken", "Über den vorderen Fuß hochdrücken", "Nach dem Satz Seite wechseln"], tip: "Erst ohne Hanteln üben.", met: 5.5),
            Exercise(id: "db_thruster", name: "Thruster", muscles: "Beine, Schultern, Trizeps", purpose: "Ganzer Körper in einer Bewegung",
                     how: ["Hanteln auf den Schultern, tief in die Kniebeuge", "Kraftvoll aufstehen", "Den Schwung nutzen und die Hanteln über den Kopf drücken"], met: 8),
            Exercise(id: "db_carry", name: "Farmer’s Walk", muscles: "Griff, Rumpf, Rücken", purpose: "Tragekraft für Alltag und Sport",
                     how: ["In jede Hand eine schwere Hantel", "Aufrecht stehen, Schultern nach hinten", "Mit kleinen, ruhigen Schritten gehen"], met: 5),
            Exercise(id: "db_lateral", name: "Seitheben", muscles: "Schultern", purpose: "Breitere Schultern",
                     how: ["Hanteln neben dem Körper", "Arme seitlich bis Schulterhöhe heben", "Langsam senken"], tip: "Lieber leicht und sauber als schwer mit Schwung.", met: 3.5),
            Exercise(id: "db_rdl", name: "Rumänisches Kreuzheben", muscles: "Hinterer Oberschenkel, Po, Rücken", purpose: "Kräftigt die ganze Rückseite",
                     how: ["Knie leicht gebeugt, Hanteln vor den Oberschenkeln", "Hüfte weit nach hinten schieben, Rücken gerade", "Bis Mitte Schienbein, dann aufrichten"], met: 5),
            Exercise(id: "db_lunge", name: "Ausfallschritt mit Hanteln", muscles: "Beine, Po", purpose: "Starke Beine und guter Stand",
                     how: ["Hanteln neben dem Körper", "Großer Schritt nach vorn, hinteres Knie zum Boden", "Zurückdrücken, Seite wechseln"], met: 5.5),
            Exercise(id: "db_tri", name: "Trizepsdrücken über Kopf", muscles: "Trizeps", purpose: "Kräftige Oberarme",
                     how: ["Eine Hantel mit beiden Händen über den Kopf", "Hinter den Kopf senken, Ellbogen bleiben oben", "Wieder strecken"], met: 3.5)]),
        Equipment(id: "barbell", name: "Langhantel", keywords: ["barbell", "weightlifting", "bar"], summary: "Für schwere Grundübungen mit viel Kraftzuwachs.", exercises: [
            Exercise(id: "bb_squat", name: "Kniebeuge", muscles: "Beine, Po, Rücken", purpose: "Königsübung für Kraft", how: ["Stange auf dem oberen Rücken", "Hüfte nach hinten, tief gehen", "Knie nach außen, hochdrücken"], tip: "Nur mit sauberer Technik und Sicherheitsablage.", met: 6),
            Exercise(id: "bb_dead", name: "Kreuzheben", muscles: "Rücken, Po, Beine", purpose: "Ganzkörperkraft, starker Rücken", how: ["Stange über der Fußmitte", "Rücken gerade, Hüfte tief", "Mit den Beinen hochstemmen"], met: 6),
            Exercise(id: "bb_bench", name: "Bankdrücken", muscles: "Brust, Trizeps, Schultern", purpose: "Oberkörperkraft", how: ["Auf der Bank, Füße fest", "Stange zur unteren Brust", "Nach oben drücken"], tip: "Mit Hilfe/Spotter trainieren.", met: 5),
            Exercise(id: "bb_curl", name: "Langhantel-Curl", muscles: "Bizeps", purpose: "Der Klassiker für dicke Oberarme",
                     how: ["Stange schulterbreit von unten greifen", "Zur Brust beugen, Ellbogen bleiben am Körper", "Langsam ablassen"], tip: "Ohne Schwung aus dem Rücken.", met: 3.5),
            Exercise(id: "bb_ohp", name: "Überkopfdrücken mit Langhantel", muscles: "Schultern, Trizeps, Rumpf", purpose: "Die große Übung für starke Schultern",
                     how: ["Stange auf den vorderen Schultern", "Bauch und Po fest anspannen", "Gerade über den Kopf drücken, langsam zurück"], met: 5),
            Exercise(id: "bb_front", name: "Frontkniebeuge", muscles: "Vorderer Oberschenkel, Po, Rumpf", purpose: "Kniebeuge mit aufrechtem Rücken",
                     how: ["Stange vorn auf den Schultern, Ellbogen hoch", "Aufrecht tief in die Hocke", "Über den ganzen Fuß hochdrücken"], tip: "Nur mit sauberer Technik und Sicherheitsablage.", met: 6),
            Exercise(id: "bb_row", name: "Langhantel-Rudern", muscles: "Rücken, Bizeps", purpose: "Kräftiger Rücken",
                     how: ["Oberkörper vorgeneigt, Rücken gerade", "Stange zum Bauch ziehen", "Kontrolliert ablassen"], met: 5),
            Exercise(id: "bb_hip", name: "Hip Thrust", muscles: "Po, hinterer Oberschenkel", purpose: "Die stärkste Übung für den Po",
                     how: ["Schulterblätter auf die Bank, Stange auf der Hüfte", "Hüfte heben, bis der Körper gerade ist", "Oben Po anspannen, langsam ab"], tip: "Eine Polsterung um die Stange legen.", met: 5)]),
        Equipment(id: "bench", name: "Hantelbank", keywords: ["bench", "weight bench"], summary: "Unterlage für Drück- und Ruderübungen.", exercises: [
            Exercise(id: "bench_dip", name: "Bank-Dips", muscles: "Trizeps", purpose: "Straffe Arme", how: ["Hände auf die Bank hinter dir", "Ellbogen beugen", "Hochdrücken"], met: 5),
            Exercise(id: "declinepush", name: "Liegestütz mit Füßen hoch", muscles: "Obere Brust, Schultern, Trizeps", purpose: "Schwerer als der normale Liegestütz",
                     how: ["Füße auf die Bank, Hände unter den Schultern", "Körper bleibt gerade wie ein Brett", "Brust zum Boden senken und hochdrücken"], met: 6),
            Exercise(id: "boxjump", name: "Sprung auf die Box", muscles: "Beine, Po, Waden", purpose: "Sprungkraft und Schnelligkeit",
                     how: ["Schulterbreit vor einer stabilen Box oder Bank stehen", "Arme schwingen und mit beiden Füßen hochspringen", "Weich landen, aufrichten und heruntersteigen"], tip: "Erst mit niedriger Höhe üben, die Box darf nicht wackeln.", met: 8),
            Exercise(id: "bench_step", name: "Step-up", muscles: "Beine, Po", purpose: "Treppensteigen mit Kraft", how: ["Ein Fuß auf die Bank", "Hochdrücken bis Stand", "Kontrolliert runter"], met: 6)]),
        Equipment(id: "kettlebell", name: "Kettlebell", keywords: ["kettlebell"], summary: "Schwungübungen für Kraft und Ausdauer zugleich.", exercises: [
            Exercise(id: "kb_swing", name: "Kettlebell-Swing", muscles: "Po, Rücken, Beine", purpose: "Explosive Hüfte, viel Kalorienverbrauch", how: ["Breiter Stand, Kugel zwischen die Beine", "Hüfte kraftvoll nach vorn", "Kugel schwingt bis Brusthöhe"], met: 9),
            Exercise(id: "kb_goblet", name: "Goblet-Kniebeuge", muscles: "Beine, Po", purpose: "Tiefe Kniebeuge mit Gewicht", how: ["Kugel vor der Brust", "Tief hocken", "Hochdrücken"], met: 5)]),
        Equipment(id: "treadmill", name: "Laufband", keywords: ["treadmill", "running machine"], summary: "Ausdauer bei jedem Wetter.", exercises: [
            Exercise(id: "tm_walk", name: "Steigungs-Gehen", muscles: "Beine, Herz-Kreislauf", purpose: "Fettverbrennung, gelenkschonend", how: ["10–12 % Steigung", "5–6 km/h", "Nicht an den Griffen festhalten"], met: 6),
            Exercise(id: "tm_interval", name: "Intervall-Lauf", muscles: "Herz-Kreislauf", purpose: "Ausdauer schnell steigern", how: ["1 min zügig laufen", "1 min gehen", "8–10 Runden"], met: 10)]),
        Equipment(id: "bike", name: "Ergometer / Spinning-Rad", keywords: ["exercise bike", "stationary bicycle", "bicycle", "spin"], summary: "Gelenkschonendes Ausdauertraining.", exercises: [
            Exercise(id: "bike_steady", name: "Grundlagen-Ausdauer", muscles: "Beine, Herz", purpose: "Fettstoffwechsel, Zone 2", how: ["20–40 min", "Puls in Zone 2", "Gleichmäßig treten"], met: 6),
            Exercise(id: "bike_hiit", name: "Sprint-Intervalle", muscles: "Beine, Herz", purpose: "Fitness schnell steigern", how: ["20 s Vollgas", "40 s locker", "8 Runden"], met: 10)]),
        Equipment(id: "rower", name: "Rudergerät", keywords: ["rowing machine", "rower", "ergometer"], summary: "Ganzkörper-Ausdauer, 85 % der Muskeln arbeiten mit.", exercises: [
            Exercise(id: "row_steady", name: "Rudern", muscles: "Beine, Rücken, Arme", purpose: "Ganzkörper-Ausdauer", how: ["Beine – Körper – Arme ziehen", "Arme – Körper – Beine zurück", "24–28 Schläge pro Minute"], met: 7)]),
        Equipment(id: "crosstrainer", name: "Crosstrainer", keywords: ["elliptical", "cross trainer"], summary: "Laufen ohne Stoßbelastung.", exercises: [
            Exercise(id: "ct_steady", name: "Crosstrainer locker", muscles: "Beine, Arme, Herz", purpose: "Ausdauer, gelenkschonend", how: ["Aufrecht stehen", "Arme aktiv mitziehen", "20–40 min"], met: 5)]),
        Equipment(id: "latpull", name: "Latzug", keywords: ["lat pulldown", "cable machine", "pulley"], summary: "Breiter Rücken, Vorbereitung auf Klimmzüge.", exercises: [
            Exercise(id: "lat_pull", name: "Latziehen zur Brust", muscles: "Breiter Rückenmuskel, Bizeps", purpose: "V-Form und gute Haltung", how: ["Stange breit greifen", "Zur oberen Brust ziehen", "Brust raus, langsam zurück"], met: 4)]),
        Equipment(id: "cable", name: "Kabelzug", keywords: ["cable", "crossover", "pulley machine"], summary: "Gleichmäßiger Widerstand in jeder Richtung.", exercises: [
            Exercise(id: "cable_row", name: "Rudern am Kabel", muscles: "Mittlerer Rücken", purpose: "Haltung, gegen runde Schultern", how: ["Aufrecht sitzen", "Griff zum Bauch ziehen", "Schulterblätter zusammen"], met: 4),
            Exercise(id: "cable_fly", name: "Kabel-Fliegende", muscles: "Brust", purpose: "Brust formen", how: ["Arme leicht gebeugt", "Griffe vor der Brust zusammenführen", "Langsam öffnen"], met: 4),
            Exercise(id: "cable_push", name: "Trizepsdrücken", muscles: "Trizeps", purpose: "Straffe Oberarme", how: ["Ellbogen am Körper", "Seil nach unten drücken", "Langsam zurück"], met: 3.5),
            Exercise(id: "cable_curl", name: "Kabel-Curl", muscles: "Bizeps", purpose: "Gleichmäßiger Zug auf den Bizeps",
                     how: ["Griff an der unteren Rolle fassen", "Zur Schulter beugen, Ellbogen bleiben am Körper", "Langsam ablassen"], met: 3.5),
            Exercise(id: "cable_kick", name: "Kickback am Kabel", muscles: "Po, hinterer Oberschenkel", purpose: "Trifft gezielt den Po",
                     how: ["Schlaufe um den Knöchel, am Gerät festhalten", "Bein gestreckt nach hinten führen, Po anspannen", "Langsam zurück, dann Seite wechseln"], met: 3.5),
            Exercise(id: "cable_face", name: "Face Pull", muscles: "Hintere Schulter, oberer Rücken", purpose: "Gesunde Schultern und gute Haltung",
                     how: ["Seil auf Kopfhöhe greifen", "Zum Gesicht ziehen, Ellbogen hoch", "Schulterblätter zusammen, langsam zurück"], met: 3.5)]),
        Equipment(id: "legpress", name: "Beinpresse", keywords: ["leg press"], summary: "Schwere Beinarbeit mit gestütztem Rücken.", exercises: [
            Exercise(id: "lp_press", name: "Beinpressen", muscles: "Oberschenkel, Po", purpose: "Beinkraft ohne Rückenbelastung", how: ["Füße schulterbreit auf der Platte", "Knie bis 90° beugen", "Drücken, Knie nicht ganz durchstrecken"], met: 5)]),
        Equipment(id: "legext", name: "Beinstrecker", keywords: ["leg extension"], summary: "Isoliert den vorderen Oberschenkel.", exercises: [
            Exercise(id: "le_ext", name: "Beinstrecken", muscles: "Vorderer Oberschenkel", purpose: "Kniestabilität", how: ["Polster auf den Schienbeinen", "Beine strecken", "Langsam ablassen"], met: 3.5)]),
        Equipment(id: "legcurl", name: "Beinbeuger", keywords: ["leg curl", "hamstring"], summary: "Hinterer Oberschenkel, wichtig für Knie und Sprint.", exercises: [
            Exercise(id: "lc_curl", name: "Beinbeugen", muscles: "Hinterer Oberschenkel", purpose: "Verletzungsschutz", how: ["Polster über den Fersen", "Fersen zum Po ziehen", "Langsam zurück"], met: 3.5)]),
        Equipment(id: "chestpress", name: "Brustpresse", keywords: ["chest press"], summary: "Sichere Alternative zum Bankdrücken.", exercises: [
            Exercise(id: "cp_press", name: "Brustdrücken", muscles: "Brust, Trizeps", purpose: "Oberkörperkraft", how: ["Griffe auf Brusthöhe", "Nach vorn drücken", "Kontrolliert zurück"], met: 4)]),
        Equipment(id: "shoulderpress", name: "Schulterpresse", keywords: ["shoulder press"], summary: "Schultern stärken mit Führung.", exercises: [
            Exercise(id: "sp_press", name: "Schulterdrücken", muscles: "Schultern", purpose: "Stabile Schultern", how: ["Griffe auf Schulterhöhe", "Nach oben drücken", "Langsam ab"], met: 4)]),
        Equipment(id: "smith", name: "Multipresse (Smith)", keywords: ["smith machine"], summary: "Geführte Langhantel, sicher ohne Partner.", exercises: [
            Exercise(id: "sm_squat", name: "Geführte Kniebeuge", muscles: "Beine, Po", purpose: "Schwere Beine sicher", how: ["Stange auf dem oberen Rücken", "Füße leicht vor dem Körper", "Tief und hoch"], met: 5)]),
        Equipment(id: "pullupbar", name: "Klimmzugstange", keywords: ["pull-up bar", "chin-up", "horizontal bar"], summary: "Rücken und Arme mit dem eigenen Körpergewicht.", exercises: [
            Exercise(id: "pu_pull", name: "Klimmzug", muscles: "Rücken, Bizeps", purpose: "Oberkörperkraft", how: ["Stange schulterbreit", "Brust zur Stange ziehen", "Ganz ablassen"], tip: "Zu schwer? Mit Gummiband oder nur langsam ablassen.", met: 8),
            Exercise(id: "pu_hang", name: "Hängendes Knieheben", muscles: "Bauch", purpose: "Starker Bauch und Griff", how: ["Hängen", "Knie zur Brust", "Langsam ab"], met: 4)]),
        Equipment(id: "dipbar", name: "Dip-Barren", keywords: ["parallel bars", "dip station"], summary: "Trizeps und Brust mit Körpergewicht.", exercises: [
            Exercise(id: "dip_dip", name: "Dips", muscles: "Trizeps, Brust", purpose: "Kraftvolle Arme", how: ["Arme gestreckt stützen", "Ellbogen 90° beugen", "Hochdrücken"], met: 6)]),
        Equipment(id: "band", name: "Widerstandsband", keywords: ["resistance band", "elastic"], summary: "Leicht, überall dabei, schont Gelenke.", exercises: [
            Exercise(id: "band_pull", name: "Band-Pull-Apart", muscles: "Hintere Schulter, oberer Rücken", purpose: "Gute Haltung", how: ["Band vor der Brust", "Arme auseinanderziehen", "Schulterblätter zusammen"], met: 3),
            Exercise(id: "band_walk", name: "Seitwärts gehen", muscles: "Po, Hüfte", purpose: "Hüft- und Kniestabilität", how: ["Band über den Knien", "Leicht in die Hocke", "Seitwärts schritte"], met: 4),
            Exercise(id: "band_row", name: "Rudern mit Band", muscles: "Rücken, Bizeps", purpose: "Rückentraining für zu Hause",
                     how: ["Mit langen Beinen sitzen, Band um die Füße", "Griffe zum Bauch ziehen", "Schulterblätter zusammen, langsam zurück"], met: 3.5)]),
        Equipment(id: "mat", name: "Gymnastikmatte", keywords: ["mat", "yoga mat"], summary: "Für Bauch, Rücken, Dehnen.", exercises: [
            Exercise(id: "mat_crunch", name: "Crunch", muscles: "Gerader Bauch", purpose: "Bauchkraft", how: ["Rückenlage, Beine angewinkelt", "Schultern leicht heben", "Langsam ab"], met: 3.5),
            Exercise(id: "mat_superman", name: "Superman", muscles: "Unterer Rücken", purpose: "Rückenstärkung", how: ["Bauchlage", "Arme und Beine heben", "2 s halten"], met: 3)]),
        Equipment(id: "medball", name: "Medizinball", keywords: ["medicine ball", "ball"], summary: "Für Rumpf und Schnellkraft.", exercises: [
            Exercise(id: "mb_twist", name: "Russian Twist", muscles: "Seitlicher Bauch", purpose: "Drehkraft des Rumpfs", how: ["Sitzen, Oberkörper leicht zurück", "Ball links und rechts ablegen"], met: 4),
            Exercise(id: "mb_slam", name: "Ball-Slam", muscles: "Ganzer Körper", purpose: "Schnellkraft, Stressabbau", how: ["Ball über den Kopf", "Kraftvoll auf den Boden werfen", "Auffangen"], met: 8)]),
        Equipment(id: "stepper", name: "Stepper / Treppe", keywords: ["stair", "stepper", "stairmaster"], summary: "Intensive Ausdauer für Beine und Po.", exercises: [
            Exercise(id: "st_climb", name: "Treppensteigen", muscles: "Beine, Po, Herz", purpose: "Ausdauer, straffe Beine", how: ["Aufrecht bleiben", "Ganzen Fuß aufsetzen", "15–20 min"], met: 9)]),
        Equipment(id: "abcrunch", name: "Bauchmaschine", keywords: ["ab crunch", "abdominal"], summary: "Bauch mit einstellbarem Gewicht.", exercises: [
            Exercise(id: "ab_crunch", name: "Bauchpresse", muscles: "Bauch", purpose: "Starke Körpermitte", how: ["Polster an der Brust", "Oberkörper einrollen", "Langsam zurück"], met: 3.5)]),
        Equipment(id: "hyper", name: "Rückenstrecker", keywords: ["hyperextension", "back extension", "roman chair"], summary: "Unterer Rücken und Po.", exercises: [
            Exercise(id: "hy_ext", name: "Rückenstrecken", muscles: "Unterer Rücken, Po", purpose: "Gegen Rückenschmerzen", how: ["Hüfte am Polster", "Oberkörper senken", "Bis zur Geraden heben"], met: 3.5)]),
    ]
}
