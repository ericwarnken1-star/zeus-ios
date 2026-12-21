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
    static let bodyweight: [Exercise] = [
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
        Exercise(id: "neckroll", name: "Nacken lockern", muscles: "Nacken, Schultern", purpose: "Löst Verspannungen vom Bildschirm", how: ["Kopf langsam zur Seite neigen", "Schultern kreisen", "Ruhig atmen"], met: 2),
        Exercise(id: "catcow", name: "Katze-Kuh", muscles: "Wirbelsäule", purpose: "Mobilisiert den Rücken", how: ["Vierfüßlerstand", "Einatmen: Rücken durchhängen, Blick hoch", "Ausatmen: Rücken rund"], met: 2),
        Exercise(id: "mountain", name: "Bergsteiger", muscles: "Bauch, Schultern, Ausdauer", purpose: "Rumpf und Puls zugleich", how: ["Liegestützposition", "Knie abwechselnd zur Brust ziehen", "Hüfte tief halten"], met: 8),
        Exercise(id: "burpee", name: "Burpee", muscles: "Ganzer Körper", purpose: "Maximale Kalorien in kurzer Zeit", how: ["Hocke, Hände auf den Boden", "Füße nach hinten springen", "Zurück und hochspringen"], met: 10),
        Exercise(id: "breath", name: "Ruhig atmen", muscles: "–", purpose: "Senkt Puls und Stress", how: ["4 Sekunden ein", "6 Sekunden aus", "Schultern locker"], met: 1.5),
        Exercise(id: "rest", name: "Pause", muscles: "–", purpose: "Kurz erholen", how: ["Locker gehen, durchatmen"], met: 2),
    ]

    static func exercise(_ id: String) -> Exercise { (bodyweight + equipment.flatMap(\.exercises)).first { $0.id == id } ?? bodyweight.last! }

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
    static let equipment: [Equipment] = [
        Equipment(id: "dumbbell", name: "Kurzhanteln", keywords: ["dumbbell", "weight", "hand weight"], summary: "Vielseitig für fast alle Muskeln, trainiert auch Gleichgewicht.", exercises: [
            Exercise(id: "db_curl", name: "Bizeps-Curl", muscles: "Bizeps", purpose: "Stärkere Arme, hilft beim Tragen und Ziehen", how: ["Aufrecht stehen, Ellbogen am Körper", "Hanteln zur Schulter beugen", "Langsam ablassen"], met: 3.5),
            Exercise(id: "db_press", name: "Schulterdrücken", muscles: "Schultern, Trizeps", purpose: "Stabile Schultern", how: ["Hanteln auf Schulterhöhe", "Senkrecht nach oben drücken", "Kontrolliert zurück"], met: 4),
            Exercise(id: "db_row", name: "Einarmiges Rudern", muscles: "Rücken, Bizeps", purpose: "Gerader Rücken, gute Haltung", how: ["Eine Hand und Knie auf der Bank", "Hantel zur Hüfte ziehen", "Schulterblatt nach hinten"], met: 4),
            Exercise(id: "db_goblet", name: "Goblet-Kniebeuge", muscles: "Beine, Po, Rumpf", purpose: "Kniebeuge mit Gewicht, sehr gelenkfreundlich", how: ["Hantel vor der Brust halten", "Tief in die Hocke", "Über die Fersen hochdrücken"], met: 5)]),
        Equipment(id: "barbell", name: "Langhantel", keywords: ["barbell", "weightlifting", "bar"], summary: "Für schwere Grundübungen mit viel Kraftzuwachs.", exercises: [
            Exercise(id: "bb_squat", name: "Kniebeuge", muscles: "Beine, Po, Rücken", purpose: "Königsübung für Kraft", how: ["Stange auf dem oberen Rücken", "Hüfte nach hinten, tief gehen", "Knie nach außen, hochdrücken"], tip: "Nur mit sauberer Technik und Sicherheitsablage.", met: 6),
            Exercise(id: "bb_dead", name: "Kreuzheben", muscles: "Rücken, Po, Beine", purpose: "Ganzkörperkraft, starker Rücken", how: ["Stange über der Fußmitte", "Rücken gerade, Hüfte tief", "Mit den Beinen hochstemmen"], met: 6),
            Exercise(id: "bb_bench", name: "Bankdrücken", muscles: "Brust, Trizeps, Schultern", purpose: "Oberkörperkraft", how: ["Auf der Bank, Füße fest", "Stange zur unteren Brust", "Nach oben drücken"], tip: "Mit Hilfe/Spotter trainieren.", met: 5)]),
        Equipment(id: "bench", name: "Hantelbank", keywords: ["bench", "weight bench"], summary: "Unterlage für Drück- und Ruderübungen.", exercises: [
            Exercise(id: "bench_dip", name: "Bank-Dips", muscles: "Trizeps", purpose: "Straffe Arme", how: ["Hände auf die Bank hinter dir", "Ellbogen beugen", "Hochdrücken"], met: 5),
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
            Exercise(id: "cable_push", name: "Trizepsdrücken", muscles: "Trizeps", purpose: "Straffe Oberarme", how: ["Ellbogen am Körper", "Seil nach unten drücken", "Langsam zurück"], met: 3.5)]),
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
            Exercise(id: "band_walk", name: "Seitwärts gehen", muscles: "Po, Hüfte", purpose: "Hüft- und Kniestabilität", how: ["Band über den Knien", "Leicht in die Hocke", "Seitwärts schritte"], met: 4)]),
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
