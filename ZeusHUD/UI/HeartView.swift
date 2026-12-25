import SwiftUI
import SceneKit

/// 3D-Herz (SceneKit), schlägt im Takt des Pulses. 8 Stile wie in der Web-App.
struct HeartView: UIViewRepresentable {
    let style: HeartStyle
    let bpm: Int?

    func makeCoordinator() -> HeartScene { HeartScene() }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = context.coordinator.scene
        v.backgroundColor = .clear
        v.antialiasingMode = .multisampling4X
        v.isPlaying = true
        v.allowsCameraControl = false
        v.preferredFramesPerSecond = 60
        if UserDefaults.standard.bool(forKey: "heart.nofade") { v.delegate = context.coordinator; context.coordinator.probe(v) } else { context.coordinator.fadeIn(v) }
        context.coordinator.apply(style)
        context.coordinator.setBPM(bpm)
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        context.coordinator.apply(style)
        context.coordinator.setBPM(bpm)
    }
}

final class HeartScene: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    private let pivot = SCNNode()      // dreht sich langsam
    private let beat = SCNNode()       // pulsiert
    private let body = SCNNode()
    private let wire = SCNNode()
    private let ghost = SCNNode()
    private let shards = SCNNode()
    private var currentStyle: HeartStyle?
    private var currentBPM = 0
    private weak var view: SCNView?
    private var frames = 0
    private var shown = false
    private var deadline = Date.distantPast

    override init() {
        super.init()
        scene.background.contents = UIColor.clear

        let cam = SCNNode(); cam.camera = SCNCamera(); cam.camera?.fieldOfView = 38
        cam.position = SCNVector3(0, 0, 7.2)
        cam.camera?.wantsHDR = true
        // Feste Helligkeit: Die Automatik misst den durchsichtigen Hintergrund mit und macht das Herz nach und nach blass
        cam.camera?.wantsExposureAdaptation = false
        cam.camera?.bloomIntensity = 1.2
        cam.camera?.bloomThreshold = 0.55
        cam.camera?.bloomBlurRadius = 10
        scene.rootNode.addChildNode(cam)

        func light(_ type: SCNLight.LightType, _ color: UIColor, _ intensity: CGFloat, _ pos: SCNVector3) {
            let n = SCNNode(); n.light = SCNLight(); n.light!.type = type; n.light!.color = color
            n.light!.intensity = intensity; n.position = pos; n.look(at: SCNVector3Zero); scene.rootNode.addChildNode(n)
        }
        light(.ambient, UIColor(hex: 0x335566), 300, SCNVector3Zero)
        light(.directional, .white, 1400, SCNVector3(3, 4, 6))
        light(.omni, UIColor(hex: 0x29d9ff), 900, SCNVector3(-4, 2, -2))
        light(.omni, UIColor(hex: 0xff1a8c), 700, SCNVector3(2, -3, 4))

        let geo = Self.heartGeometry()
        body.geometry = geo
        wire.geometry = geo.copy() as? SCNGeometry
        ghost.geometry = geo.copy() as? SCNGeometry
        ghost.scale = SCNVector3(1.06, 1.06, 1.06)
        beat.addChildNode(body); beat.addChildNode(wire); beat.addChildNode(ghost)
        pivot.addChildNode(beat)
        pivot.addChildNode(shards)
        scene.rootNode.addChildNode(pivot)

        pivot.runAction(.repeatForever(.sequence([
            .rotateTo(x: 0, y: 0.5, z: 0, duration: 4, usesShortestUnitArc: true),
            .rotateTo(x: 0, y: -0.5, z: 0, duration: 4, usesShortestUnitArc: true)
        ])))
        // Splitter für den Stil SPLITTER
        for i in 0..<18 {
            let s = SCNNode(geometry: SCNPyramid(width: 0.12, height: 0.16, length: 0.12))
            let a = Float(i) / 18 * .pi * 2
            s.position = SCNVector3(cos(a) * 2.1, sin(a * 1.7) * 1.4, sin(a) * 0.8)
            s.runAction(.repeatForever(.rotateBy(x: 1, y: 2, z: 0.5, duration: Double.random(in: 2...5))))
            shards.addChildNode(s)
        }
    }

    /// Beim ersten Start zeichnet SceneKit manchmal kurz eine weiße Fläche statt des Herzens (der Leucht-Effekt wird noch vorbereitet).
    /// Das Herz deshalb erst einblenden, wenn einige Bilder fertig sind und die Ecke nicht mehr weiß ist, spätestens nach 4 Sekunden.
    func fadeIn(_ v: SCNView) {
        view = v
        v.delegate = self
        v.alpha = 0.01   // nicht 0, damit SceneKit sicher weiter zeichnet
        deadline = Date().addingTimeInterval(4)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.show() }
    }

    func renderer(_ renderer: SCNSceneRenderer, didRenderScene scene: SCNScene, atTime time: TimeInterval) {
        guard frames < 5 else { return }
        frames += 1
        if frames == 5 { DispatchQueue.main.async { [weak self] in self?.show() } }
    }

    /// Nur Test: Ecke alle 0,2 s prüfen, ohne auszublenden
    func probe(_ v: SCNView) {
        view = v
        Self.note("Start")
        for i in 1...25 { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.2) { [weak v] in
            guard let v else { return }
            Self.note(Self.cornerIsWhite(v.snapshot()) ? "WEISS" : "ok")
        } }
    }
    static var log: [String] = []
    static func note(_ t: String) {
        log.append(String(format: "%.2f:%@", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 100), t))
        if let o = UserDefaults.standard.string(forKey: "heart.out") { try? log.joined(separator: " ").write(toFile: o, atomically: true, encoding: .utf8) }
    }

    private func show() {
        guard let v = view, !shown else { return }
        Self.note("zeigen? \(Self.cornerIsWhite(v.snapshot()) ? "WEISS" : "ok") Bilder \(frames)")
        if Date() < deadline && Self.cornerIsWhite(v.snapshot()) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.show() }
            return
        }
        shown = true
        UIView.animate(withDuration: 0.3) { v.alpha = 1 }
    }

    /// Oben links liegt nie etwas vom Herz, dort muss das Bild durchsichtig sein
    private static func cornerIsWhite(_ image: UIImage) -> Bool {
        guard let corner = image.cgImage?.cropping(to: CGRect(x: 2, y: 2, width: 1, height: 1)) else { return false }
        var px = [UInt8](repeating: 0, count: 4)
        guard let c = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        c.draw(corner, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return px.allSatisfy { $0 > 200 }
    }

    /// Herzform als extrudierter Bézier-Pfad mit Fase (wie die ExtrudeGeometry der Web-App).
    static func heartGeometry() -> SCNGeometry {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 0, y: -1.45))
        p.addCurve(to: CGPoint(x: -1.6, y: 0.45), controlPoint1: CGPoint(x: -0.5, y: -0.95), controlPoint2: CGPoint(x: -1.6, y: -0.35))
        p.addCurve(to: CGPoint(x: 0, y: 0.95), controlPoint1: CGPoint(x: -1.6, y: 1.45), controlPoint2: CGPoint(x: -0.3, y: 1.6))
        p.addCurve(to: CGPoint(x: 1.6, y: 0.45), controlPoint1: CGPoint(x: 0.3, y: 1.6), controlPoint2: CGPoint(x: 1.6, y: 1.45))
        p.addCurve(to: CGPoint(x: 0, y: -1.45), controlPoint1: CGPoint(x: 1.6, y: -0.35), controlPoint2: CGPoint(x: 0.5, y: -0.95))
        p.close()
        p.flatness = 0.005
        let s = SCNShape(path: p, extrusionDepth: 0.55)
        s.chamferRadius = 0.22
        s.chamferMode = .both
        return s
    }

    func setBPM(_ bpm: Int?) {
        let b = max(40, min(200, bpm ?? 60))
        guard b != currentBPM else { return }
        currentBPM = b
        let period = 60.0 / Double(b)
        beat.removeAction(forKey: "beat")
        let up = SCNAction.scale(to: 1.12, duration: period * 0.12); up.timingMode = .easeOut
        let down = SCNAction.scale(to: 0.98, duration: period * 0.18); down.timingMode = .easeIn
        let up2 = SCNAction.scale(to: 1.05, duration: period * 0.1)
        let rest = SCNAction.scale(to: 1.0, duration: period * 0.6)
        beat.runAction(.repeatForever(.sequence([up, down, up2, rest])), forKey: "beat")
    }

    func apply(_ style: HeartStyle) {
        guard style != currentStyle else { return }
        currentStyle = style
        let c = UIColor(hex: style.c), a2 = UIColor(hex: style.a2)

        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        let w = SCNMaterial()
        w.lightingModel = .constant; w.fillMode = .lines; w.blendMode = .add
        let g = SCNMaterial()
        g.lightingModel = .constant; g.blendMode = .add; g.writesToDepthBuffer = false
        var showWire = true, ghostAlpha: CGFloat = 0, showShards = false, bodyHidden = false

        switch style {
        case .holo:
            m.diffuse.contents = UIColor(hex: 0x2a0418); m.emission.contents = UIColor(hex: 0xff0a6c).withAlphaComponent(0.4)
            m.metalness.contents = 0.85; m.roughness.contents = 0.22; m.transparency = 0.75
            w.diffuse.contents = c.withAlphaComponent(0.55); ghostAlpha = 0.18; g.diffuse.contents = a2
        case .neon:
            m.diffuse.contents = UIColor.black; m.emission.contents = UIColor(hex: 0x064034)   // dunkel, sonst wird das Herz ganz weiß
            m.metalness.contents = 0.3; m.roughness.contents = 0.4
            w.diffuse.contents = c; ghostAlpha = 0.22; g.diffuse.contents = UIColor(hex: 0xff2bd6)
        case .grid:
            bodyHidden = true; w.diffuse.contents = c
            ghostAlpha = 0.08; g.diffuse.contents = c
        case .classic:
            m.diffuse.contents = UIColor(hex: 0xff1838); m.emission.contents = UIColor(hex: 0x5a0010)
            m.metalness.contents = 0.1; m.roughness.contents = 0.2; showWire = false
        case .real:
            m.diffuse.contents = UIColor(hex: 0x4a0208); m.emission.contents = UIColor(hex: 0x120002)
            m.metalness.contents = 0.05; m.roughness.contents = 0.3; showWire = false
            m.clearCoat.contents = 1; m.clearCoatRoughness.contents = 0.05
        case .mech:
            m.diffuse.contents = UIColor(hex: 0x1a1d1f); m.metalness.contents = 0.92; m.roughness.contents = 0.32
            m.emission.contents = UIColor(hex: 0x223300)
            w.diffuse.contents = c.withAlphaComponent(0.9)
        case .circuit:
            m.diffuse.contents = UIColor(hex: 0x14030a); m.metalness.contents = 0.6; m.roughness.contents = 0.35
            m.emission.contents = UIColor(hex: 0x400a0e)
            w.diffuse.contents = c; ghostAlpha = 0.1; g.diffuse.contents = a2
        case .shatter:
            m.diffuse.contents = UIColor(hex: 0x3a0508); m.emission.contents = UIColor(hex: 0xff3a10).withAlphaComponent(0.5)
            m.metalness.contents = 0.2; m.roughness.contents = 0.3
            w.diffuse.contents = UIColor(hex: 0xff7a3a).withAlphaComponent(0.7); showShards = true
        }

        body.geometry?.materials = [m]; body.isHidden = bodyHidden
        wire.geometry?.materials = [w]; wire.isHidden = !showWire
        g.transparency = ghostAlpha
        ghost.geometry?.materials = [g]; ghost.isHidden = ghostAlpha == 0
        shards.isHidden = !showShards
        let sm = SCNMaterial(); sm.diffuse.contents = UIColor(hex: 0x3a0508); sm.emission.contents = UIColor(hex: 0xff2a10)
        shards.childNodes.forEach { $0.geometry?.materials = [sm] }
    }
}

/// Drehende HUD-Ringe um das Herz (SVG-Ringe der Web-App).
struct HUDRings: View {
    @Environment(\.palette) var pal
    let beatToken: Int
    @State private var spin = false
    @State private var pulse = false

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 400
            ZStack {
                ring(r: 188, w: 1, dash: [], o: 0.25).rotationEffect(.degrees(spin ? 360 : 0)).animation(.linear(duration: 40).repeatForever(autoreverses: false), value: spin)
                ring(r: 188, w: 3, dash: [2, 10], o: 0.6).rotationEffect(.degrees(spin ? 360 : 0)).animation(.linear(duration: 40).repeatForever(autoreverses: false), value: spin)
                ring(r: 170, w: 2, dash: [120, 40, 20, 40], o: 0.8).rotationEffect(.degrees(spin ? 360 : 0)).animation(.linear(duration: 24).repeatForever(autoreverses: false), value: spin)
                ring(r: 154, w: 6, dash: [60, 180], o: 0.45).rotationEffect(.degrees(spin ? -360 : 0)).animation(.linear(duration: 14).repeatForever(autoreverses: false), value: spin)
                ring(r: 146, w: 1, dash: [], o: 0.4)
                ZStack {
                    Circle().trim(from: 0.75, to: 1).stroke(pal.accent.opacity(0.9), lineWidth: 2).frame(width: 260, height: 260)
                    Circle().trim(from: 0.25, to: 0.5).stroke(pal.accent.opacity(0.9), lineWidth: 2).frame(width: 260, height: 260)
                }
                .rotationEffect(.degrees(spin ? -360 : 0)).animation(.linear(duration: 8).repeatForever(autoreverses: false), value: spin)
                Circle().stroke(pal.hot, lineWidth: 2).frame(width: 300, height: 300)
                    .scaleEffect(pulse ? 1.25 : 0.7).opacity(pulse ? 0 : 0.9)
                if AppDesign.current.techy {
                    Text("Cardio · Scan").font(HUDFont.mono(9, bold: false)).tracking(HUDFont.wide(2)).textCase(HUDFont.textCase).foregroundColor(Palette.dim).offset(y: -164)
                }
            }
            .frame(width: 400, height: 400)
            .scaleEffect(s)
            .frame(width: geo.size.width, height: geo.size.height)
            .shadow(color: pal.accent.opacity(0.6), radius: 3)
        }
        .onAppear { spin = true }
        .onChange(of: beatToken) { _ in
            pulse = false
            withAnimation(.easeOut(duration: 0.9)) { pulse = true }
        }
        .allowsHitTesting(false)
    }

    private func ring(r: CGFloat, w: CGFloat, dash: [CGFloat], o: Double) -> some View {
        Circle().stroke(pal.accent.opacity(o), style: StrokeStyle(lineWidth: w, dash: dash)).frame(width: r * 2, height: r * 2)
    }
}
