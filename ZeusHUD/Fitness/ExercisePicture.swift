import SwiftUI

/// Bewegungsbilder zu den Übungen: eigene Zeichnungen aus uebungsbilder.json (dieselbe Datei wie auf Android und im Web).
/// Jedes Bild besteht aus einfachen Formen; die Zahlen wechseln von Bild zu Bild, dazwischen wird gleitend überblendet.
struct MoveShape: Decodable {
    let k: String, c: String
    let w: CGFloat?
    let p: [CGFloat]?
    let i: Int?, n: Int?
}

struct Move: Decodable {
    let mode: String
    let dur: Double
    let a: Double, b: Double
    let shapes: [MoveShape]
    let frames: [[CGFloat]]
    var loops: Bool { mode == "kreis" }

    /// Laufzeit in Sekunden → Bildnummer (Kommazahl)
    func frame(at sec: Double) -> Double {
        let p = (sec / dur).truncatingRemainder(dividingBy: 1)
        return loops ? p * Double(frames.count) : (1 - cos(p * 2 * .pi)) / 2 * Double(frames.count - 1)
    }
}

struct MoveBook: Decodable {
    let w: CGFloat, h: CGFloat, boden: CGFloat
    let farben: [String: [String]]
    let uebungen: [String: Move]

    /// Wird beim ersten Bild einmal gelesen und bleibt dann im Speicher
    static let shared: MoveBook? = {
        guard let url = Bundle.main.url(forResource: "uebungsbilder", withExtension: "json"), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(MoveBook.self, from: data)
    }()
    private static let light = colors(0), dark = colors(1)
    private static func colors(_ i: Int) -> [String: Color] {
        (shared?.farben ?? [:]).mapValues { Color(hex: UInt32($0[i].dropFirst(), radix: 16) ?? 0) }
    }

    static func draw(_ id: String, frame: Double, in ctx: GraphicsContext, size: CGSize) {
        guard let book = shared, let m = book.uebungen[id] else { return }
        let col = AppDesign.current.light ? light : dark
        let n = m.frames.count, i = Int(frame), t = CGFloat(frame - Double(i))
        let a = m.frames[i % n], b = m.frames[m.loops ? (i + 1) % n : min(i + 1, n - 1)]
        var c = ctx
        c.scaleBy(x: size.width / book.w, y: size.width / book.w)
        c.fill(Path(CGRect(x: 0, y: 0, width: book.w, height: book.h)), with: .color(col["grund"] ?? .black))
        c.fill(Path(CGRect(x: 0, y: book.boden, width: book.w, height: book.h - book.boden)), with: .color(col["boden"] ?? .gray))
        func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
        for s in m.shapes {
            let shade = GraphicsContext.Shading.color(col[s.c] ?? .gray)
            let v: [CGFloat]
            if let p = s.p { v = p } else { let o = s.i ?? 0; v = (o..<o + (s.n ?? 0)).map { a[$0] + (b[$0] - a[$0]) * t } }
            switch s.k {
            case "T":
                c.fill(circle(v[0], v[1], v[2]), with: shade)
                c.fill(circle(v[3], v[4], v[5]), with: shade)
                if let q = side(v) { c.fill(q, with: shade) }
            case "C": c.fill(circle(v[0], v[1], v[2]), with: shade)
            case "O": c.stroke(circle(v[0], v[1], v[2]), with: shade, lineWidth: s.w ?? 1)
            default:
                var p = Path()
                p.addLines(stride(from: 0, to: v.count, by: 2).map { CGPoint(x: v[$0], y: v[$0 + 1]) })
                if s.k == "P" { p.closeSubpath(); c.fill(p, with: shade) }
                else { c.stroke(p, with: shade, style: StrokeStyle(lineWidth: s.w ?? 1, lineCap: .round, lineJoin: .round)) }
            }
        }
    }

    /// Fläche zwischen zwei Kreisen (x1, y1, r1, x2, y2, r2) entlang der gemeinsamen Tangenten
    private static func side(_ v: [CGFloat]) -> Path? {
        let dx = v[3] - v[0], dy = v[4] - v[1], d = hypot(dx, dy)
        if d <= abs(v[2] - v[5]) + 0.01 { return nil }
        let ux = dx / d, uy = dy / d, s = (v[2] - v[5]) / d, k = sqrt(1 - s * s)
        let ax = ux * s - uy * k, ay = uy * s + ux * k, bx = ux * s + uy * k, by = uy * s - ux * k
        var p = Path()
        p.move(to: CGPoint(x: v[0] + ax * v[2], y: v[1] + ay * v[2]))
        p.addLine(to: CGPoint(x: v[3] + ax * v[5], y: v[4] + ay * v[5]))
        p.addLine(to: CGPoint(x: v[3] + bx * v[5], y: v[4] + by * v[5]))
        p.addLine(to: CGPoint(x: v[0] + bx * v[2], y: v[1] + by * v[2]))
        p.closeSubpath()
        return p
    }
}

/// Standbild; `end` = Endhaltung statt Ausgangshaltung
struct ExerciseStill: View {
    let id: String
    var end = true
    var body: some View {
        Canvas { ctx, size in
            if let m = MoveBook.shared?.uebungen[id] { MoveBook.draw(id, frame: end ? m.b : m.a, in: ctx, size: size) }
        }
        .aspectRatio(4 / 3, contentMode: .fit)
        .clipShape(ChamferShape())
        .accessibilityHidden(true)
    }
}

/// Zeigt, wie die Übung geht: läuft als Bewegung, beim Antippen stehen Anfang und Ende nebeneinander.
/// Mit „Bewegung reduzieren“ erscheinen gleich die beiden Standbilder.
struct ExercisePicture: View {
    let exercise: Exercise
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var toggled = false
    @State private var start = Date()

    private var move: Move? { MoveBook.shared?.uebungen[exercise.id] }
    private var stills: Bool { reduce != toggled }

    var body: some View {
        if let move {
            Group {
                if stills {
                    HStack(spacing: 8) {
                        still(false, move.loops ? "Bild 1" : "Start")
                        still(true, move.loops ? "Bild 2" : "Ende")
                    }
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 30)) { time in  // 30 Bilder pro Sekunde reichen und schonen den Akku
                        Canvas { ctx, size in
                            MoveBook.draw(exercise.id, frame: move.frame(at: max(0, time.date.timeIntervalSince(start))), in: ctx, size: size)
                        }
                    }
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .clipShape(ChamferShape())
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { toggled.toggle(); start = Date() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Bild zur Übung \(exercise.name)." + (exercise.muscles.count > 1 ? " Rot markiert: \(exercise.muscles)." : ""))
            .accessibilityHint(stills ? "Spielt die Bewegung ab" : "Zeigt Anfang und Ende nebeneinander")
            .accessibilityAddTraits(.isButton)
        }
    }

    private func still(_ end: Bool, _ label: String) -> some View {
        VStack(spacing: 4) {
            ExerciseStill(id: exercise.id, end: end)
            Text(label).font(HUDFont.body(13)).foregroundColor(Palette.dim)
        }
    }
}

/// Erklärung zu den Bildern
struct PictureHint: View {
    var body: some View {
        Text("Rot markiert sind die Muskeln, die arbeiten. Tipp auf ein Bild, um Anfang und Ende nebeneinander zu sehen.")
            .font(HUDFont.body(13)).foregroundColor(Palette.dim)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Gerät mit Vorschaubild (Endhaltung der ersten Übung)
struct EquipmentTile: View {
    let equipment: Equipment
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Panel {
                VStack(spacing: 6) {
                    ExerciseStill(id: equipment.exercises.first?.id ?? "squat")
                    Text(equipment.name).font(HUDFont.body(15)).foregroundColor(Palette.text)
                        .lineLimit(2).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// Eine Übung am Gerät: Bewegungsbild, Muskeln, Schritte
struct ExerciseCard: View {
    let ex: Exercise
    let log: () -> Void
    @Environment(\.palette) var pal
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                Text(ex.name).font(HUDFont.display(17)).foregroundColor(pal.accent)
                ExercisePicture(exercise: ex)
                Text("Muskeln: \(ex.muscles)").font(HUDFont.mono(11)).foregroundColor(Palette.text)
                Text("Wofür: \(ex.purpose)").font(HUDFont.body(15)).foregroundColor(Palette.green)
                ForEach(Array(ex.how.enumerated()), id: \.offset) { i, s in Text("\(i + 1). \(s)").font(HUDFont.body(15)) }
                if !ex.tip.isEmpty { Text(ex.tip).font(HUDFont.body(14)).foregroundColor(Palette.amber) }
                let kind = LiftRules.kind(ex.id)
                if kind != .cardio {
                    Text("Empfehlung: \(kind == .time ? "3 Sätze à 30–60 Sekunden" : kind == .body ? "3 Sätze mit sauberen Wiederholungen" : "3 Sätze à 8–12 Wiederholungen"), 60–90 s Pause.").font(HUDFont.body(13)).foregroundColor(Palette.dim)
                    Button("Sätze eintragen", action: log).buttonStyle(HUDButtonStyle(active: true))
                }
            }
        }
    }
}
