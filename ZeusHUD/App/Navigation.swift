import Combine
import SwiftUI

/// Alle Ziele der App an einer Stelle: für Kacheln, Ordner, Suche und eigene Seiten.
enum Dest: String, CaseIterable, Identifiable, Codable, Hashable {
    // Ordner
    case fAuswertung, fTraining, fWohl, fFreunde, fMehr
    // Seiten
    case tagesform, woche, statistik, bericht, level, uhr
    case gps, training, nachtragen, kiplan, trainVorlieben, kraft, rekorde, plan, geraete, atmen, routen, entdecken
    case essen, essenSprache, fotoEssen, wasser, ernaehrung, ziele, waagen, essensplan, essensVorlieben, einkauf, familie, rezepte, angebote, vorrat
    case coach
    case buddy, stimmung, zyklus, medis, blutdruck, werte
    case freunde, konto, wusel
    case importieren, aussehen, alle, backup, umzug, pro, datenschutz, anleitung, support
    case einstellungen
    // Bereiche der Einstellungen (`SettingsArea`, gleiche Namen)
    case setIch, setAussehen, setBereiche, setHinweise, setUhr, setTraining, setEssen, setGesundheit, setPrivat, setDaten, setApp

    var id: String { rawValue }
    /// Bereich der Einstellungen, falls dieses Ziel einer ist
    var area: SettingsArea? { SettingsArea(rawValue: rawValue) }

    var title: String {
        switch self {
        case .fAuswertung: return "Auswertung"
        case .fTraining: return "Fitness"
        case .fWohl: return "Wohlbefinden"
        case .fFreunde: return "Freunde"
        case .fMehr: return "Mehr"
        case .tagesform: return "Mein Tag"
        case .woche: return "Deine Woche"
        case .statistik: return "Statistik"
        case .bericht: return "Bericht"
        case .level: return "Level"
        case .uhr: return "Uhr"
        case .gps: return "GPS-Training"
        case .training: return "Training"
        case .nachtragen: return "Nachtragen"
        case .kraft: return "Kraft"
        case .rekorde: return "Rekorde"
        case .kiplan: return "Trainingsplan"
        case .trainVorlieben: return "Trainings-Vorlieben"
        case .plan: return "Pläne"
        case .geraete: return "Geräte-Scan"
        case .atmen: return "Atmen"
        case .routen: return "Routen"
        case .entdecken: return "Entdecken"
        case .essen: return "Essen +"
        case .essenSprache: return "Essen ansagen"
        case .fotoEssen: return "Essen-Foto"
        case .wasser: return "+250 ml"
        case .ernaehrung: return "Ernährung"
        case .ziele: return "Ziele"
        case .essensplan: return "Essensplan"
        case .essensVorlieben: return "Essens-Vorlieben"
        case .einkauf: return "Einkaufen"
        case .familie: return "Gemeinsame Liste"
        case .rezepte: return "Rezepte"
        case .angebote: return "Angebote"
        case .vorrat: return "Vorrat"
        case .waagen: return "Waagen & Gurte"
        case .coach: return "Coach"
        case .buddy: return "Mein Fluselo"
        case .stimmung: return "Stimmung"
        case .zyklus: return "Zyklus"
        case .medis: return "Medikamente"
        case .blutdruck: return "Blutdruck"
        case .werte: return "Meine Werte"
        case .freunde: return "Feed & Duelle"
        case .konto: return "Konto"
        case .wusel: return "Fluselo"
        case .importieren: return "Import"
        case .aussehen: return "Aussehen"
        case .alle: return "Alle Funktionen"
        case .backup: return "Sicherung"
        case .umzug: return "Umzug"
        case .pro: return "DigiFit Pro"
        case .datenschutz: return "Datenschutz"
        case .anleitung: return "Anleitungen"
        case .support: return "Support"
        case .einstellungen: return "Einstellungen"
        case .setIch, .setAussehen, .setBereiche, .setHinweise, .setUhr, .setTraining, .setEssen, .setGesundheit, .setPrivat, .setDaten, .setApp: return area?.head ?? "Einstellungen"
        }
    }

    var symbol: String {
        switch self {
        case .fAuswertung: return "chart.bar.fill"
        case .fTraining: return "figure.run"
        case .fWohl: return "leaf.fill"
        case .fFreunde: return "person.2.fill"
        case .fMehr: return "ellipsis"
        case .tagesform: return "sun.max.fill"
        case .woche: return "play.rectangle.fill"
        case .statistik: return "chart.bar.xaxis"
        case .bericht: return "stethoscope"
        case .level: return "star.fill"
        case .uhr: return "applewatch"
        case .gps: return "map.fill"
        case .training: return "stopwatch.fill"
        case .nachtragen: return "clock.arrow.circlepath"
        case .kraft: return "dumbbell.fill"
        case .rekorde: return "trophy.fill"
        case .kiplan: return "sparkles"
        case .trainVorlieben: return "heart.fill"
        case .plan: return "calendar"
        case .geraete: return "camera.viewfinder"
        case .atmen: return "wind"
        case .routen: return "point.topleft.down.curvedto.point.bottomright.up"
        case .entdecken: return "mappin.and.ellipse"
        case .essen: return "fork.knife"
        case .essenSprache: return "mic.fill"
        case .fotoEssen: return "camera.fill"
        case .wasser: return "drop.fill"
        case .ernaehrung: return "carrot.fill"
        case .ziele: return "target"
        case .essensplan: return "calendar"
        case .essensVorlieben: return "heart.fill"
        case .einkauf: return "cart.fill"
        case .familie: return "person.2.fill"
        case .rezepte: return "book.fill"
        case .angebote: return "tag.fill"
        case .vorrat: return "refrigerator.fill"
        case .waagen: return "scalemass.fill"
        case .coach: return "sparkles"
        case .buddy: return "pawprint.fill"
        case .stimmung: return "face.smiling"
        case .zyklus: return "circle.dotted"
        case .medis: return "pills.fill"
        case .blutdruck: return "heart.text.square.fill"
        case .werte: return "testtube.2"
        case .freunde: return "bubble.left.and.bubble.right.fill"
        case .konto: return "person.crop.circle"
        case .wusel: return "link"
        case .importieren: return "square.and.arrow.down.fill"
        case .aussehen: return "paintbrush.fill"
        case .alle: return "square.grid.3x3.fill"
        case .backup: return "arrow.clockwise.icloud.fill"
        case .umzug: return "iphone"
        case .pro: return "crown.fill"
        case .datenschutz: return "hand.raised.fill"
        case .anleitung: return "questionmark"
        case .support: return "bubble.left.and.text.bubble.right.fill"
        case .einstellungen: return "gearshape.fill"
        case .setIch, .setAussehen, .setBereiche, .setHinweise, .setUhr, .setTraining, .setEssen, .setGesundheit, .setPrivat, .setDaten, .setApp: return area?.symbol ?? "gearshape.fill"
        }
    }

    var color: Color {
        switch self {
        case .tagesform, .fAuswertung: return Color(hex: 0xff9f0a)
        case .woche: return Color(hex: 0x8a3ffc)
        case .statistik, .bericht: return Color(hex: 0x2e8bff)
        case .level: return Color(hex: 0xffc02e)
        case .rekorde: return Color(hex: 0xf2a60c)
        case .uhr, .waagen: return Color(hex: 0x5b6b86)
        case .gps, .routen: return Color(hex: 0x22b573)
        case .training, .nachtragen, .kiplan, .trainVorlieben, .kraft, .plan, .geraete, .fTraining: return Color(hex: 0xff5e3a)
        case .buddy: return Color(hex: 0xf0503f)
        case .atmen, .stimmung, .zyklus, .medis, .blutdruck, .werte, .fWohl: return Color(hex: 0x8e6bff)
        case .essen, .essenSprache, .fotoEssen, .ernaehrung, .ziele, .essensplan, .essensVorlieben, .einkauf, .familie, .rezepte, .angebote, .vorrat: return Color(hex: 0x34b84a)
        case .entdecken: return Color(hex: 0x1db8a0)
        case .wasser: return Color(hex: 0x22a7f2)
        case .coach: return Color(hex: 0x5e7bff)
        case .freunde, .konto, .wusel, .fFreunde: return Color(hex: 0x1fb3c9)
        case .importieren, .aussehen, .alle, .einstellungen, .fMehr: return Color(hex: 0x7c7f8a)
        case .backup, .umzug, .anleitung, .support: return Color(hex: 0x2e8bff)
        case .pro: return Color(hex: 0xffb020)
        case .datenschutz: return Color(hex: 0x5b6b86)
        case .setIch, .setAussehen, .setBereiche, .setHinweise, .setUhr, .setTraining, .setEssen, .setGesundheit, .setPrivat, .setDaten, .setApp: return area?.color ?? Color(hex: 0x7c7f8a)
        }
    }

    /// Suchbegriffe
    var keywords: String {
        switch self {
        case .tagesform: return "fortschritt erholung readiness belastung schlaf serien rekorde vo2max abzeichen tagesform heute schritte übersicht"
        case .woche: return "wochenrückblick rückblick story wochenbericht beste momente rekorde teilen bilder sonntag wrapped"
        case .statistik: return "verlauf woche monat schritte schlaf puls diagramm"
        case .bericht: return "gesundheit hinweise auffällig zusammenfassung auswertung schlaf ruhepuls stress spo2 trend"
        case .level: return "xp punkte abenteuer virtuelle strecken alpen jakobsweg herz stile freischalten"
        case .uhr: return "zeus verbinden bluetooth herz hud wecker smart-wecker schlafphase zifferblatt zifferblätter watchface benachrichtigungen akku wetter live werte puls spo2 sauerstoff blutdruck stress armband smartwatch"
        case .gps: return "laufen joggen radfahren karte strecke tempo segeln kajak kanu wandern spazieren gehen walken fahrrad"
        case .training: return "workout puls zonen sportart starten sport herzfrequenz"
        case .nachtragen: return "training vergessen eintragen manuell von hand nachträglich gestern workout hinzufügen"
        case .rekorde: return "persönlicher rekord pr bestwert bestzeit bestleistung maximum duell herausfordern wettkampf freunde vergleichen"
        case .kraft: return "gewichte sätze logbuch gym krafttraining hanteln muskeln"
        case .kiplan: return "ki trainingsplan plan erstellen workout kraft ausdauer beweglichkeit dehnen yoga pilates hiit tabata zirkel intervalle supersatz gleichgewicht wochenplan muskelaufbau abnehmen bodybuilding dreikampf calisthenics klimmzug liegestütz halbmarathon marathon triathlon trainingsziel ziele kombinieren spagat handstand haltung beckenboden"
        case .trainVorlieben: return "ziel ziele kombinieren tage geräte methoden schonen"
        case .plan: return "trainingsplan couch 5k gym einsteiger wochenplan fertige pläne"
        case .geraete: return "foto fitnessgerät übungen gym kamera"
        case .atmen: return "entspannen meditation stress ruhe"
        case .routen: return "verzeichnis teilen bewerten rekord bestenliste strecke nachlaufen zeichnen"
        case .entdecken: return "suche arzt ärzte zahnarzt physio physiotherapie fitnessstudio sport verein hobby hobbys aktivitäten ausflug freizeit in der nähe umkreis merkliste wunschliste möchte ich machen ideen kurs yoga klettern schwimmbad"
        case .essen: return "kalorien lebensmittel barcode mahlzeit eintragen kcal scannen"
        case .essenSprache: return "sprache sprechen sagen diktieren mikrofon stimme kalorien lebensmittel mahlzeit eintragen satz"
        case .fotoEssen: return "kalorien schätzen ki foto mahlzeit"
        case .wasser: return "trinken wasser glas getränk"
        case .ernaehrung: return "kalorien nährwerte fasten gewicht kcal eiweiß essen trinken wiegen eintragen abnehmen körpermaße bauchumfang taille maßband fortschrittsfotos"
        case .ziele: return "kalorienziel wasserziel zielgewicht schrittziel"
        case .essensplan: return "wochenplan essen kochen rezepte ki vorschläge vorlieben allergie mag ich nicht"
        case .essensVorlieben: return "mag ich nicht allergie unverträglichkeit vegetarisch vegan"
        case .einkauf: return "einkaufsliste einkaufszettel zutaten supermarkt wochenplan"
        case .familie: return "einkaufsliste teilen familie gemeinsam einladen code partner wg"
        case .rezepte: return "rezept kochen backen kochbuch gerichte zutaten einkaufsliste ki idee"
        case .angebote: return "supermarkt prospekt sparen einkaufen plz markt rewe edeka lidl aldi netto penny kaufland preis"
        case .vorrat: return "mhd mindesthaltbarkeit haltbar kühlschrank ablaufen verbrauchsdatum lebensmittel aufbrauchen einfrieren"
        case .waagen: return "waage brustgurt sensoren bluetooth wiegen gewicht pulsgurt"
        case .coach: return "ki fragen tipps claude chat"
        case .buddy: return "fluselo maskottchen figur begleiter outfit kleiderschrank belohnung laune motivation fit müde"
        case .stimmung: return "laune gefühl energie tagebuch wohlbefinden mood"
        case .zyklus: return "periode menstruation regel eisprung frauen"
        case .medis: return "tabletten pillen supplements supplemente vitamine erinnerung einnahme medizin packung nachfüllen rezept"
        case .blutdruck: return "messgerät foto systolisch diastolisch mmhg rr puls tagebuch übersicht"
        case .werte: return "labor laborwerte befund blutbild blutwerte blutzucker glukose sensor cgm libre dexcom cholesterin hba1c verlauf übersicht foto pdf arzttermin arztbesuch fragen zusammenfassung"
        case .freunde: return "feed kudos kommentare challenges live standort freunde challenge duell hinzufügen einladen"
        case .konto: return "anmelden registrieren sync sicherung freunde rangliste löschen einwilligung abmelden passwort ändern email hinzufügen einladen"
        case .wusel: return "verbinden app"
        case .importieren: return "importieren apple health strava garmin komoot myfitnesspal gpx tcx csv vergangenheit"
        case .aussehen: return "design farben herz stil hell dunkel glas warm cyber schrift größe groß kontrast lesbarkeit dunkelmodus"
        case .backup: return "datensicherung backup sichern wiederherstellen"
        case .umzug: return "handywechsel neues iphone altes handy übertragen mitnehmen sichern zurückholen datei passwort export"
        case .pro: return "abo kaufen premium preis kündigen free abonnement bezahlen"
        case .datenschutz: return "impressum agb rechtliches einwilligung konto löschen privatsphäre blockieren"
        case .support: return "hilfe problem fehler ticket frage kontakt melden kundendienst beschwerde idee e-mail email chat ki"
        case .anleitung: return "hilfe verbinden koppeln schritt für schritt uhr brustgurt waage apple health dexcom strava garmin komoot myfitnesspal fluselo problem"
        case .einstellungen: return "optionen konfiguration mitteilungen benachrichtigungen erinnerungen schalter alter gewicht startseite sprach-coach schrittziel schrift"
        default: return ""
        }
    }

    /// Inhalt der Ordner. Was als Reiter auf einer anderen Seite steht (`AreaRules`), steht hier nicht noch einmal.
    var children: [Dest] {
        switch self {
        case .fAuswertung: return [.tagesform, .level]
        case .fTraining: return [.gps, .training, .nachtragen, .kiplan, .kraft, .rekorde, .geraete, .routen, .entdecken, .atmen]
        case .fWohl: return [.buddy, .werte, .blutdruck, .stimmung, .zyklus, .medis, .entdecken, .atmen]
        case .fFreunde: return [.freunde, .rekorde, .routen, .konto]
        case .fMehr: return [.einstellungen, .support, .anleitung, .uhr, .ernaehrung, .essensplan, .rezepte, .einkauf, .ziele, .waagen, .importieren, .backup, .umzug, .aussehen, .konto] + (Pro.salesEnabled ? [.pro] : []) + [.datenschutz, .alle]
        default: return []
        }
    }
    var isFolder: Bool { !children.isEmpty }

    static var searchable: [Dest] { allCases.filter { !$0.isFolder && $0.area == nil && ($0 != .pro || Pro.salesEnabled) } }
}

/// Steuert, wohin ein Tipp führt: Reiter wechseln, Seite öffnen, Vollbild (Training) oder Aktion.
@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var tab = UserDefaults.standard.bool(forKey: "screenshots") ? UserDefaults.standard.integer(forKey: "zeus.tab") : 0
    @Published var homePath: [Dest] = []
    @Published var morePath: [Dest] = []
    @Published var cover: Dest?
    /// Kurze Meldung unten (`FlashBar`), nach dem Löschen mit „Rückgängig“
    @Published private(set) var toast = ""
    @Published private(set) var undo: (() -> Void)?
    private var flashNo = 0
    /// Reiter auf der offenen Seite wechseln (`TabbedPage`)
    let turn = PassthroughSubject<Dest, Never>()
    /// Die Seite „Uhr“ soll gleich nach der Uhr suchen (aus der Einführung)
    @Published var scanWatch = false
    /// Obere Kante der schwebenden Leiste (Fensterkoordinaten)
    @Published var barTop: CGFloat = .infinity
    @Published var switcher = UserDefaults.standard.bool(forKey: "screenshots") && UserDefaults.standard.bool(forKey: "switcher")
    /// Zuletzt geöffnete Bereiche für den Umschalter ("t1"…"t4" = Reiter, sonst Dest)
    @Published var recents: [String] = UserDefaults.standard.stringArray(forKey: "recents") ?? ["t1", "statistik", "gps", "t3"] {
        didSet { UserDefaults.standard.set(recents, forKey: "recents") }
    }

    func note(_ key: String) {
        guard key != "t0" else { return }
        recents.removeAll { $0 == key }
        recents.append(key)
        if recents.count > 10 { recents.removeFirst(recents.count - 10) }
    }

    /// Noch ein Tipp auf den offenen Reiter: nach oben, wie auf dem iPhone üblich
    func select(tab t: Int) {
        if t == tab, t == 1 || t == 2 { ScrollTop.go() }
        tab = t; note("t\(t)")
    }

    /// Herz in der Leiste: sofort zur Startseite. Ein zweiter Tipp gleich danach zeigt, was zuletzt offen war.
    private var heartAt = Date.distantPast
    func heart() {
        let now = Date()
        if now.timeIntervalSince(heartAt) < 0.38 { heartAt = .distantPast; switcher = true } else { heartAt = now; home() }
    }

    func openRecent(_ key: String) {
        if key.hasPrefix("t"), let t = Int(key.dropFirst()) { select(tab: t) }
        else if let d = Dest(rawValue: key) { homePath = []; morePath = []; open(d) }
    }

    /// Aus einer Mitteilung heraus öffnen. Ist die Seite schon offen, bleibt sie stehen. Eine offene Wochen-Story läge darüber, darum geht sie zuerst zu.
    func show(_ d: Dest) {
        WeekUi.shared.close { if self.top != d || d.tabs != nil { self.open(d) } }
    }
    /// Oberste Seite im offenen Reiter der Leiste
    private var top: Dest? { tab == 4 ? morePath.last : tab == 0 ? homePath.last : nil }

    static func recentInfo(_ key: String) -> (title: String, symbol: String, color: Color) {
        switch key {
        case "t1": return ("Training", "figure.run", Color(hex: 0xff5e3a))
        case "t2": return ("Essen", "fork.knife", Color(hex: 0x34b84a))
        case "t3": return ("Coach", "sparkles", Color(hex: 0x5e7bff))
        case "t4": return ("Mehr", "square.grid.2x2.fill", Color(hex: 0x7c7f8a))
        default:
            let d = Dest(rawValue: key) ?? .alle
            return (d.title, d.symbol, d.color)
        }
    }

    func open(_ d: Dest) {
        if !d.isFolder && d != .wasser { note(d.rawValue) }
        switch d {
        case .gps, .training, .essen, .essenSprache, .fotoEssen: cover = d
        case .wasser:
            let n = NutritionStore.shared
            n.addWater(250)
            flash("250 ml eingetragen. Heute \(liters(n.waterMl(on: Date()))) von \(liters(n.goals.waterMl)) l.") { n.undoWater() }
        case .coach: select(tab: 3)
        case .ernaehrung: select(tab: 2)
        default:
            if d.tabs != nil {
                turn.send(d)
                // Liegt die Seite schon vorn, wechselt nur ihr Reiter
                if top?.main == d.main { return }
            }
            if tab == 4 { morePath.append(d) } else { tab = 0; homePath.append(d) }
        }
    }

    /// Schließt eine Seite, falls sie noch vorne liegt
    func leave(_ d: Dest) {
        if morePath.last == d { morePath.removeLast() }
        if homePath.last == d { homePath.removeLast() }
    }

    /// Home führt immer zur Startseite: Unterseiten und offene Ordner schließen
    func home() {
        homePath = []
        tab = 0
        closeFolder.toggle()
    }
    /// Startseite öffnen und gleich zum Bearbeiten umschalten (aus den Einstellungen)
    func editHomePage() {
        home()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.editHome.toggle() }
    }
    @Published var editHome = false
    /// Startseite beobachtet das, um einen offenen Ordner zu schließen
    @Published var closeFolder = false

    /// Mit `undo` bleibt die Meldung länger stehen und hat einen Knopf „Rückgängig“
    func flash(_ s: String, undo: (() -> Void)? = nil) {
        flashNo += 1
        let no = flashNo
        toast = s; self.undo = undo
        Haptic.tap()
        UIAccessibility.post(notification: .announcement, argument: undo == nil ? s : s + ". Rückgängig ist möglich.")
        // Lange Sätze bleiben länger stehen, sonst sind sie nicht zu schaffen
        let seconds = undo == nil ? min(6, max(2.2, 1 + Double(s.count) * 0.06)) : 7
        DispatchQueue.main.asyncAfter(deadline: .now() + (Screenshots.active ? 60 : seconds)) { if self.flashNo == no { self.toast = ""; self.undo = nil } }
    }
    func takeBack() {
        let u = undo
        flashNo += 1; toast = ""; undo = nil
        u?()
    }
}

/// Rollt die sichtbare Seite an den Anfang
@MainActor
enum ScrollTop {
    static func go() {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows.first { $0.isKeyWindow } }).first else { return }
        let middle = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        func find(_ v: UIView) -> UIScrollView? {
            if let s = v as? UIScrollView, s.contentSize.height > s.bounds.height, s.convert(s.bounds, to: nil).contains(middle) { return s }
            for c in v.subviews { if let s = find(c) { return s } }
            return nil
        }
        guard let s = find(window) else { return }
        s.setContentOffset(CGPoint(x: s.contentOffset.x, y: -s.adjustedContentInset.top), animated: true)
    }
}

/// Inhalt eines Ziels (für Navigation per Push)
struct DestView: View {
    let dest: Dest
    @Binding var style: HeartStyle
    @ObservedObject private var pro = Pro.shared
    init(dest: Dest, style: Binding<HeartStyle>) { self.dest = dest; self._style = style }
    var body: some View {
        if dest.tabs == nil { page(dest).environment(\.pageTint, dest.pageTint) } else { TabbedPage(dest) { page($0) }.id(dest) }
    }
    @ViewBuilder private func page(_ d: Dest) -> some View { if pro.allows(d) { content(d) } else { ProView(feature: d.title) } }
    @ViewBuilder private func content(_ d: Dest) -> some View {
        switch d {
        case .fAuswertung, .fTraining, .fWohl, .fFreunde, .fMehr: FolderView(folder: d)
        case .tagesform: ProgressTab()
        case .woche: WeekView()
        case .statistik: StatsView()
        case .bericht: InsightsView()
        case .level: LevelView()
        case .uhr: ContentView(style: $style)
        case .nachtragen: AddWorkoutView()
        case .kraft: StrengthView()
        case .rekorde: RecordsView()
        case .kiplan: TrainPlanView()
        case .trainVorlieben: TrainPrefsView()
        case .plan: PlanPicker()
        case .geraete: GymView()
        case .atmen: BreathView()
        case .routen: RoutesView()
        case .entdecken: DiscoverView()
        case .ziele: GoalsView()
        case .essensplan: MealPlanView()
        case .essensVorlieben: MealPrefsView()
        case .einkauf: ShoppingView()
        case .familie: FamilyView()
        case .rezepte: RecipesView()
        case .angebote: OffersView()
        case .vorrat: PantryView()
        case .waagen: DevicesView()
        case .buddy: FluseloBuddyView()
        case .stimmung: WellnessView(tab: 0)
        case .zyklus: WellnessView(tab: 1)
        case .medis: WellnessView(tab: 2)
        case .blutdruck: BPDiaryView()
        case .werte: ValuesView()
        case .freunde: SocialView()
        case .konto: AccountView()
        case .wusel: FluseloLinkView()
        case .importieren: ImportView()
        case .aussehen: DesignView(style: $style)
        case .alle: AllFunctionsView()
        case .backup: BackupView()
        case .umzug: TransferView()
        case .pro: ProView()
        case .datenschutz: PrivacyView()
        case .anleitung: GuidesView()
        case .support: SupportView()
        case .einstellungen: SettingsView()
        case .setIch, .setAussehen, .setBereiche, .setHinweise, .setUhr, .setTraining, .setEssen, .setGesundheit, .setPrivat, .setDaten, .setApp: SettingsAreaView(area: d.area ?? .setApp)
        case .gps, .training, .essen, .essenSprache, .fotoEssen, .wasser, .coach, .ernaehrung: EmptyView()
        }
    }
}

// MARK: - Bausteine

/// Runde Kachel mit Symbol und Beschriftung (wie App-Symbole)
struct RoundTile: View {
    let dest: Dest
    var size: CGFloat = 62
    var body: some View {
        Button { Router.shared.open(dest) } label: {
            VStack(spacing: 6) {
                ZStack {
                    IconFill(color: dest.color).clipShape(IconOutline(size: size))
                    if dest.isFolder {
                        let kids = Array(Areas.shared.menu(dest.children).prefix(4))
                        LazyVGrid(columns: [GridItem(.fixed(size * 0.24)), GridItem(.fixed(size * 0.24))], spacing: size * 0.06) {
                            ForEach(kids) { k in
                                IconFill(color: k.color).frame(width: size * 0.24, height: size * 0.24).clipShape(RoundedRectangle(cornerRadius: 4))
                                    .overlay(Image(systemName: k.symbol).font(.system(size: TextScale.f * size * 0.12, weight: .bold)).foregroundColor(IconFill.ink(k.color)))
                            }
                        }
                    } else {
                        Image(systemName: dest.symbol).font(.system(size: TextScale.f * size * 0.4, weight: .semibold)).foregroundColor(IconFill.ink(dest.color))
                    }
                }
                .frame(width: size, height: size)
                .overlay(IconOutline(size: size).stroke(IconFill.rim(dest.color), lineWidth: 1))
                .overlay(alignment: .topTrailing) { ProLockBadge(dest: dest, size: size) }
                .shadow(color: .black.opacity(0.2), radius: 5, y: 3)
                Text(dest.title).font(HUDFont.ui(12, .semibold)).foregroundColor(Palette.text)
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .shadow(color: AppDesign.current.light ? .clear : .black.opacity(0.7), radius: 3, y: 1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PressScale())
    }
}

struct TileGrid: View {
    let items: [Dest]
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 18) {
            ForEach(items) { RoundTile(dest: $0) }
        }
    }
}

struct FolderView: View {
    let folder: Dest
    @ObservedObject private var areas = Areas.shared
    init(folder: Dest) { self.folder = folder }
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PhotoSpace(PagePhoto(folder: folder))
                    TileGrid(items: areas.menu(folder.children)).padding(.top, 12)
                }.padding(16)
            }
        }
        .navigationTitle(folder.title)
    }
}

struct AllFunctionsView: View {
    @ObservedObject private var areas = Areas.shared
    var body: some View {
        // Ein Abschnitt, von dem nur noch steht, was auch woanders steht, fällt weg, wie ein Ordner auf der Startseite
        let folders = areas.home([[Dest.fAuswertung, .fTraining, .fWohl, .fFreunde, .fMehr].map { HomeItem.folder($0.title, $0.children) }])[0]
        let gone = Dest.searchable.filter { $0.main == $0 && areas.hidden($0) }
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PhotoSpace(.mehr)
                    ForEach(folders) { section($0.name, $0.apps) }
                    if !gone.isEmpty { section("Ausgeblendet", gone) }
                    Button("Meine Bereiche") { Router.shared.open(.setBereiche) }.buttonStyle(HUDButtonStyle())
                }.padding(16)
            }
        }
        .navigationTitle("Alle Funktionen")
    }
    @ViewBuilder private func section(_ title: String, _ pages: [Dest]) -> some View {
        Text(title).font(HUDFont.ui(17, .bold)).foregroundColor(Palette.text).accessibilityAddTraits(.isHeader)
        TileGrid(items: pages)
    }
}

/// Suche über alle Funktionen
struct SearchView: View {
    @Environment(\.dismiss) var dismiss
    /// Der Suchtext kommt nur für Bildschirmfotos aus den Startwerten
    @State private var q = Screenshots.active ? UserDefaults.standard.string(forKey: "suche.text") ?? "" : ""
    @FocusState private var focus: Bool
    private var empty: Bool { q.trimmingCharacters(in: .whitespaces).isEmpty }
    /// Funktionen und Einstellungen zusammen. Gibt es bei einem davon genaue Treffer, zählen Tippfehler nirgends.
    private var results: (pages: [Dest], settings: [(area: SettingsArea, item: Setting, words: String)]) {
        let pages = Dest.searchable
        if empty { return (Areas.shared.menu(pages), []) }
        let all = q.trimmingCharacters(in: .whitespaces).count < 2 ? [] : SettingsArea.searchable
        var list: [(title: String, words: String)] = pages.map { (title: $0.title, words: $0.keywords) }
        list += all.map { (title: $0.item.title, words: $0.words) }
        let hits = Finder.find(q, in: list)
        return (hits.filter { $0 < pages.count }.map { pages[$0] }, Array(hits.filter { $0 >= pages.count }.map { all[$0 - pages.count] }.prefix(8)))
    }
    private func leave(_ then: @escaping () -> Void) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { then() } }
    private func go(_ d: Dest) { leave { Router.shared.open(d) } }
    private func line(_ title: String, _ symbol: String, _ color: Color, hint: String = "", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconFill(color: color).frame(width: 36, height: 36).clipShape(IconOutline(size: 36))
                    .overlay(Image(systemName: symbol).font(.system(size: TextScale.f * 15, weight: .semibold)).foregroundColor(IconFill.ink(color)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(HUDFont.ui(16, .medium)).foregroundColor(Palette.text)
                    if !hint.isEmpty { Text(hint).font(HUDFont.ui(13)).foregroundColor(Palette.dim) }
                }.multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "chevron.right").foregroundColor(Palette.dim)
            }.padding(.vertical, 6).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    var body: some View {
        let found = results
        NavigationStack {
            ZStack {
                HUDBackground()
                VStack(spacing: 12) {
                    SearchField("Suchen, z. B. Schlaf, Kajak, Wasser …", text: $q, focus: $focus)
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            if empty {
                                // Ohne Suchwort zuerst, was zuletzt offen war
                                let recents = Array(Router.shared.recents.reversed().prefix(4))
                                if !recents.isEmpty { SectionTitle(text: "Zuletzt benutzt") }
                                ForEach(recents, id: \.self) { k in
                                    let r = Router.recentInfo(k)
                                    line(r.title, r.symbol, r.color) { leave { Router.shared.openRecent(k) } }
                                }
                                SectionTitle(text: "Alle Funktionen")
                            }
                            ForEach(found.pages) { d in line(d.title, d.symbol, d.color, hint: Areas.shared.note(d)) { go(d) } }
                            ForEach(found.settings, id: \.item.title) { f in line(f.item.title, f.area.symbol, f.area.color, hint: "Einstellungen › \(f.area.title)") { go(f.area.dest) } }
                            if found.pages.isEmpty && found.settings.isEmpty {
                                Text("Nichts gefunden. Versuch ein anderes Wort, z. B. „Schlaf“ oder „Rezepte“.").font(HUDFont.body(16)).foregroundColor(Palette.dim)
                                    .multilineTextAlignment(.center).padding(.top, 20)
                            }
                        }
                    }
                    .scrollDismissesKeyboard(.interactively)
                }.padding(16)
            }
            .navigationTitle("Suche").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        .onAppear { focus = true }
    }
}

/// Aussehen: Design und Herz-Stil wählen
struct DesignView: View {
    @Environment(\.palette) private var pal
    @Binding var style: HeartStyle
    init(style: Binding<HeartStyle>) { _style = style }
    @AppStorage("zeus.design") private var design = AppDesign.glas.rawValue
    @ObservedObject private var xp = XP.shared
    @AppStorage("zeus.bigText") private var big = false
    @AppStorage("zeus.contrast") private var contrast = false
    var body: some View {
        ZStack {
            HUDBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PhotoSpace(.mehr)
                    SectionTitle(text: "Design")
                    ForEach(AppDesign.allCases) { d in
                        Button { design = d.rawValue } label: {
                            HStack(spacing: 12) {
                                preview(d).frame(width: 54, height: 54).clipShape(RoundedRectangle(cornerRadius: 12))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(d.label).font(HUDFont.ui(17, .semibold)).foregroundColor(Palette.text)
                                    Text(d.info).font(HUDFont.ui(13)).foregroundColor(Palette.dim)
                                }
                                Spacer()
                                if design == d.rawValue { Image(systemName: "checkmark.circle.fill").font(.title2).foregroundColor(pal.accent) }
                            }
                            .multilineTextAlignment(.leading)
                            .padding(12).background(CardBackground(shape: RoundedRectangle(cornerRadius: 26, style: .continuous)))
                        }.buttonStyle(PressScale()).accessibilityAddTraits(design == d.rawValue ? .isSelected : [])
                    }
                    SectionTitle(text: "Lesbarkeit")
                    VStack(spacing: 10) {
                        Toggle("Größere Schrift", isOn: $big).foregroundColor(Palette.text)
                        Toggle("Mehr Kontrast", isOn: $contrast).foregroundColor(Palette.text)
                    }
                    .font(HUDFont.body(17)).tint(pal.accent).padding(16).background(CardBackground(shape: RoundedRectangle(cornerRadius: 26, style: .continuous)))
                    SectionTitle(text: "Herz")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(HeartStyle.allCases) { s in
                            let free = xp.unlocked(s) || s == style
                            Button { if free { style = s } else { xp.tellLocked(s) } } label: {
                                VStack(spacing: 4) {
                                    Circle().fill(Color(hex: s.c)).frame(width: 34, height: 34)
                                        .overlay(Circle().inset(by: -4).stroke(Palette.text, lineWidth: s == style ? 2.5 : 0)).padding(4)
                                    HStack(spacing: 3) {
                                        if !free { Image(systemName: "lock.fill").font(.system(size: TextScale.f * 9)).accessibilityLabel("Gesperrt bis") }
                                        Text(free ? s.label.capitalized : "L\(XP.unlockLevel(s))")
                                    }.font(HUDFont.ui(12, .semibold)).foregroundColor(Palette.text)
                                }.frame(maxWidth: .infinity).contentShape(Rectangle()).opacity(free ? 1 : 0.45)
                            }.buttonStyle(PressScale()).accessibilityAddTraits(s == style ? .isSelected : [])
                        }
                    }
                }.padding(16)
            }
        }
        .navigationTitle("Aussehen")
    }

    @ViewBuilder private func preview(_ d: AppDesign) -> some View {
        switch d {
        case .cyber: ZStack { Color(hex: 0x02070f); Circle().fill(Color(hex: 0x29d9ff)).frame(width: 18).blur(radius: 6) }
        case .glas: LinearGradient(colors: [Color(hex: 0x12233f), Color(hex: 0x7a2f36), Color(hex: 0x0a0c14)], startPoint: .top, endPoint: .bottom)
        case .warm: LinearGradient(colors: [Color(hex: 0x3a4152), Color(hex: 0x9a6a52), Color(hex: 0x2a1f1c)], startPoint: .top, endPoint: .bottom)
        case .dunkel: Color.black.overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.18)))
        case .hell: Color(hex: 0xf2f2f7).overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.3)))
        }
    }
}

/// Hält unten so viel frei, wie die schwebende Leiste verdeckt.
/// Nötig für Seiten in einem NavigationStack, denn dort kommt der Abstand von `safeAreaInset` außen nicht an.
struct AboveBar: ViewModifier {
    @ObservedObject private var router = Router.shared
    @State private var bottom: CGFloat = 0
    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: max(0, bottom - router.barTop)) }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { bottom = $0 }
    }
}

/// Untere Leiste wie im neuen iOS: schwebende Glas-Kapsel, der gewählte Reiter liegt auf einer helleren Fläche.
/// In der Mitte das Herz (Home, Doppeltipp = Umschalter).
struct BottomBar: View {
    @ObservedObject var router = Router.shared
    @ObservedObject private var areas = Areas.shared
    @Environment(\.palette) var pal
    @Namespace private var ns
    init() {}
    var body: some View {
        // Beide Hälften sind gleich breit, damit das Herz auch mit ausgeblendeten Bereichen in der Mitte bleibt
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                if !areas.hidden(.training) { item(1, "figure.run", "Training") }
                if !areas.hidden(.ernaehrung) { item(2, "fork.knife", "Essen") }
                if areas.hidden(.training) && areas.hidden(.ernaehrung) { myDay }
            }
            .frame(maxWidth: .infinity)
            Image(systemName: "heart.fill").font(.system(size: 25, weight: .semibold)).foregroundColor(pal.onAccent)
                .frame(width: 54, height: 54)
                .background(Circle().fill(pal.accent.opacity(router.tab == 0 ? 1 : 0.85)))
                .overlay(Circle().stroke(IconFill.edge, lineWidth: 1))
                .padding(.horizontal, 7)
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(.spring(response: 0.35)) { router.heart() } }
                .accessibilityLabel("Startseite").accessibilityAddTraits(router.tab == 0 ? [.isButton, .isSelected] : .isButton)
            HStack(spacing: 0) {
                if !areas.hidden(.coach) { item(3, "sparkles", "Coach") }
                item(4, "square.grid.2x2.fill", "Mehr")
            }
            .frame(maxWidth: .infinity)
        }
        .padding(4)
        .background(GlassBackground(shape: Capsule(), veil: 0.5).shadow(color: .black.opacity(AppDesign.current.light ? 0.12 : 0.3), radius: 16, y: 6))
        .frame(maxWidth: 480)
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 4)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { router.barTop = $0 }
    }

    private func item(_ i: Int, _ sym: String, _ label: String) -> some View {
        let on = router.tab == i
        return button(sym, label, on: on) {
            if on && i == 4 { router.morePath = [] }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { router.select(tab: i) }
        }
    }

    /// Sind Training und Essen ausgeblendet, steht links „Mein Tag“
    private var myDay: some View {
        let on = router.tab == 0 && router.homePath.last?.main == .tagesform
        return button(Dest.tagesform.symbol, Dest.tagesform.title, on: on) { if !on { router.home(); router.open(.tagesform) } }
    }

    private func button(_ sym: String, _ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: sym).font(.system(size: 20, weight: .semibold)).frame(height: 24)
                Text(label).font(.system(size: 11, weight: on ? .semibold : .medium))
            }
            .foregroundColor(on ? pal.accent : AppDesign.current.techy ? Palette.dim : Palette.text)
            .frame(maxWidth: .infinity).frame(height: 54)
            .background {
                if on && !AppDesign.current.techy {
                    Capsule().fill(Palette.text.opacity(AppDesign.current.light ? 0.07 : 0.13)).matchedGeometryEffect(id: "auswahl", in: ns)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
