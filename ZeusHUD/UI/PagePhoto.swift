import SwiftUI

/// Foto oben auf den Seiten eines Bereichs, wie in der Web-App
enum PagePhoto: String {
    case training, essen, wohl, freunde, tag, coach, entdecken, uhr, mehr

    /// Nur in den dunklen Designs und nicht mit „Mehr Kontrast“, dort zählt die Lesbarkeit
    static var on: Bool { !TextScale.contrast && [.glas, .cyber, .dunkel].contains(AppDesign.current) }

    init?(folder: Dest) {
        switch folder {
        case .fTraining: self = .training
        case .fWohl: self = .wohl
        case .fFreunde: self = .freunde
        case .fAuswertung: self = .tag
        case .fMehr: self = .mehr
        default: return nil
        }
    }

    /// Bildausschnitt von oben (0) bis unten (1)
    fileprivate var cut: CGFloat {
        switch self {
        case .training: return 0.78
        case .essen: return 0.60
        case .wohl: return 0.48
        case .freunde: return 0.62
        case .tag, .entdecken, .uhr: return 0.40
        case .coach: return 0.60
        case .mehr: return 0.30
        }
    }
}

/// Unterkante des freien Platzes auf dem Bildschirm, für `ClockVeil`
struct PhotoEdgeKey: PreferenceKey {
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = value ?? nextValue() }
}

/// Freier Platz am Anfang einer Seite, dahinter das Foto. Es liegt im Inhalt und läuft deshalb beim Scrollen mit.
/// `bar` = über der Seite liegt eine Kopfleiste. `compact` = weniger Platz, wenn der Kopf der Seite stehen bleibt.
struct PhotoSpace: View {
    let photo: PagePhoto?
    var bar = true
    var compact = false
    init(_ photo: PagePhoto?, bar: Bool = true, compact: Bool = false) { self.photo = photo; self.bar = bar; self.compact = compact }

    var body: some View {
        if let photo, PagePhoto.on, let picture = Picture.load("seite-" + photo.rawValue) {
            let screen = UIScreen.main.bounds
            let gap: CGFloat = compact || screen.height <= 700 ? 64 : 112
            // Das Bild ist quadratisch und so breit wie der Bildschirm. `above` = Abstand vom oberen Bildschirmrand bis zum Inhalt.
            let side = screen.width, above: CGFloat = bar ? 119 : 75
            let seen = min(side, above + gap + (bar ? 45 : 75)), top = photo.cut * (side - seen)
            Color.clear.frame(maxWidth: .infinity).frame(height: gap)
                .background(GeometryReader { g in Color.clear.preference(key: PhotoEdgeKey.self, value: g.frame(in: .global).maxY) })
                .background(alignment: .top) {
                    GeometryReader { g in
                        // Zieht man die Seite nach unten, wächst das Foto mit, statt oben eine Lücke zu lassen
                        let pull = max(0, g.frame(in: .global).minY)
                        Image(uiImage: picture).resizable()
                            .mask(LinearGradient(stops: [.init(color: .black, location: (top + seen * 0.62) / side), .init(color: .clear, location: (top + seen) / side)],
                                                 startPoint: .top, endPoint: .bottom))
                            .scaleEffect((side + pull) / side, anchor: .bottom)
                    }
                    .frame(width: side, height: side)
                    .offset(y: -above - top)
                }
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// Dasselbe Foto fest hinter einer Seite, die oben nicht scrollt (Menü, Atmen). Der Inhalt behält seinen Platz.
struct PhotoBackdrop: View {
    let photo: PagePhoto
    var body: some View {
        if PagePhoto.on, let picture = Picture.load("seite-" + photo.rawValue) {
            GeometryReader { g in
                let side = g.size.width, seen = min(side, 310)
                Image(uiImage: picture).resizable().frame(width: side, height: side)
                    .offset(y: -photo.cut * (side - seen))
                    .frame(width: side, height: seen, alignment: .top).clipped()
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            }
            .ignoresSafeArea()
            // Die Uhrzeit steht hier auf dem Foto, `ClockVeil` bleibt weg
            .preference(key: PhotoEdgeKey.self, value: 1000)
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}
