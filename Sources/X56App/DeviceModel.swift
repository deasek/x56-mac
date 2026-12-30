import SceneKit
import X56Core

/// A simplified X-56 in three dimensions, in centimetres, with everything where it sits on the real one. `show` moves it as the real one stands.
/// x goes to the right, y up, z towards the pilot.
final class DeviceModel {
    let scene = SCNScene()
    let camera = SCNNode()
    /// The part of each control that lights up; also the place where its name is shown.
    private(set) var spots: [ControlID: SCNNode] = [:]

    private let stickPivot = SCNNode(), stickTwist = SCNNode()
    private var levers: [ControlID: SCNNode] = [:], dials: [ControlID: SCNNode] = [:]
    /// Things that lean with several controls: thumb sticks and hats by two axes or four buttons, switches by two.
    private var thumbs: [(node: SCNNode, x: ControlID, y: ControlID)] = []
    private var hats: [(node: SCNNode, name: String)] = []
    private var toggles: [(node: SCNNode, up: ControlID, down: ControlID)] = []
    private var modeKnob = SCNNode()
    private var rings: [Device: SCNMaterial] = [:], glows: [Device: SCNLight] = [:], halos: [Device: SCNMaterial] = [:]
    private var bodies: [Device: SCNNode] = [:]
    private var pressed: Set<ControlID> = []
    /// How a control looks when nobody touches it.
    private var resting: [ObjectIdentifier: (Any?, Any?, Any?)] = [:]

    private let shell = material(0x24262C, roughness: 0.5), dark = material(0x15161B, roughness: 0.45), gloss = material(0x0C0D11, roughness: 0.18), rubber = material(0x101115, roughness: 0.8)
    private let chrome = material(0xDDE1E8, roughness: 0.2, metalness: 1), silver = material(0xB4B9C2, roughness: 0.38, metalness: 0.85), trim = material(0x565A64, roughness: 0.45, metalness: 0.4)

    init() {
        surroundings()
        makeStick()
        makeThrottle()
    }

    // MARK: showing a state

    func show(_ state: ControlState) {
        let value = { (id: ControlID) in CGFloat(state[id] ?? 0) }
        stickPivot.eulerAngles = SCNVector3(value("stick.y") * 0.30, 0, -value("stick.x") * 0.30)
        stickTwist.eulerAngles.y = -value("stick.twist") * 0.42
        for (id, node) in levers { node.eulerAngles.x = 0.36 - value(id) * 0.72 }
        for (id, node) in dials { node.eulerAngles.y = 2.35 - value(id) * 4.7 }
        for thumb in thumbs { thumb.node.eulerAngles = SCNVector3(value(thumb.y) * 0.42, 0, -value(thumb.x) * 0.42) }
        for hat in hats {
            let on = { (way: String) in value(ControlID(rawValue: "\(hat.name).\(way)")) }
            hat.node.eulerAngles = SCNVector3((on("down") - on("up")) * 0.34, 0, (on("left") - on("right")) * 0.34)
        }
        for toggle in toggles { toggle.node.eulerAngles.x = (value(toggle.down) - value(toggle.up)) * 0.42 }
        modeKnob.eulerAngles.y = (value("throttle.mode.m1") - value("throttle.mode.s1")) * 0.7
    }

    /// Lights up what is pressed. Returns false if nothing changed.
    @discardableResult func light(_ now: Set<ControlID>) -> Bool {
        guard now != pressed else { return false }
        for id in now.symmetricDifference(pressed) {
            guard let node = spots[id] else { continue }
            // A hat is one spot for four buttons.
            let on = now.contains { spots[$0] === node }
            guard let look = node.geometry?.firstMaterial else { continue }
            if resting[ObjectIdentifier(node)] == nil { resting[ObjectIdentifier(node)] = (look.diffuse.contents, look.metalness.contents, look.roughness.contents) }
            // Lit plastic has the colour of its lamp, and no reflections of its own.
            look.diffuse.contents = on ? Self.ember : resting[ObjectIdentifier(node)]!.0
            look.metalness.contents = on ? 0 : resting[ObjectIdentifier(node)]!.1
            look.emission.contents = on ? Self.orange : NSColor.black
            look.roughness.contents = on ? 0.6 : resting[ObjectIdentifier(node)]!.2
        }
        pressed = now
        return true
    }

    func setLight(_ colour: NSColor, on device: Device) {
        rings[device]?.emission.contents = colour
        glows[device]?.color = colour
        halos[device]?.multiply.contents = colour
    }
    func setPresent(_ here: Bool, _ device: Device) { bodies[device]?.opacity = here ? 1 : 0.18 }

    static let orange = NSColor(srgbRed: 1, green: 0.50, blue: 0.08, alpha: 1)
    private static let ember = NSColor(srgbRed: 0.35, green: 0.12, blue: 0.01, alpha: 1)
    private static let cyan = NSColor(srgbRed: 0.25, green: 0.82, blue: 1, alpha: 1)

    // MARK: light and camera

    private func surroundings() {
        // A soft box above and a cool horizon: enough for plastic to look like plastic.
        let sky = NSImage(size: NSSize(width: 512, height: 256), flipped: true) { box in
            NSGradient(colors: [NSColor(white: 0.95, alpha: 1), NSColor(srgbRed: 0.42, green: 0.52, blue: 0.75, alpha: 1), NSColor(srgbRed: 0.07, green: 0.09, blue: 0.17, alpha: 1), NSColor(srgbRed: 0.02, green: 0.03, blue: 0.06, alpha: 1)], atLocations: [0, 0.3, 0.55, 1], colorSpace: .sRGB)?.draw(in: box, angle: 90)
            NSColor.white.setFill(); NSBezierPath(roundedRect: NSRect(x: 60, y: 30, width: 130, height: 46), xRadius: 12, yRadius: 12).fill()
            return true
        }
        scene.lightingEnvironment.contents = sky
        // The stage itself; the glow on the desk is added to it, so it cannot be left to the window behind.
        scene.background.contents = NSImage(size: NSSize(width: 8, height: 512), flipped: false) { box in NSGradient(starting: NSColor(Theme.stageBottom), ending: NSColor(Theme.stageTop))?.draw(in: box, angle: 90); return true }
        scene.lightingEnvironment.intensity = 1.9

        let key = SCNNode()
        key.light = SCNLight()
        key.light!.type = .directional; key.light!.intensity = 1300; key.light!.color = NSColor(srgbRed: 1, green: 0.96, blue: 0.90, alpha: 1)
        key.light!.castsShadow = true; key.light!.shadowMode = .forward; key.light!.shadowRadius = 6; key.light!.shadowSampleCount = 16; key.light!.shadowMapSize = CGSize(width: 2048, height: 2048)
        key.light!.shadowColor = NSColor(white: 0, alpha: 0.6); key.light!.orthographicScale = 34; key.light!.maximumShadowDistance = 200
        key.position = SCNVector3(-22, 46, 26); key.look(at: SCNVector3(0, 4, 0))
        scene.rootNode.addChildNode(key)
        let rim = SCNNode()
        rim.light = SCNLight(); rim.light!.type = .directional; rim.light!.intensity = 650; rim.light!.color = NSColor(srgbRed: 0.55, green: 0.72, blue: 1, alpha: 1)
        rim.position = SCNVector3(24, 18, -34); rim.look(at: SCNVector3(0, 6, 0))
        scene.rootNode.addChildNode(rim)

        camera.camera = SCNCamera()
        camera.camera!.fieldOfView = 27; camera.camera!.zNear = 1; camera.camera!.zFar = 400
        camera.camera!.wantsHDR = true; camera.camera!.bloomIntensity = 0.7; camera.camera!.bloomThreshold = 0.85; camera.camera!.bloomBlurRadius = 9; camera.camera!.wantsExposureAdaptation = false
        home()
        scene.rootNode.addChildNode(camera)
    }
    static let target = SCNVector3(0.4, 10.6, 0)
    /// Where the pilot sits, a little to the side and higher.
    func home() {
        camera.position = SCNVector3(2, 43, 73)
        camera.look(at: Self.target)
    }

    // MARK: the stick

    private static let baseHeight: CGFloat = 5.4

    private func makeStick() {
        let body = SCNNode(); body.position = SCNVector3(12.2, 0, 0); bodies[.stick] = body
        scene.rootNode.addChildNode(body)
        foot(.stick, body)
        let top = holder(body, 0, Self.baseHeight, 0)
        // The well of the gimbal, and the lit marks around it.
        add(SCNCylinder(radius: 5.1, height: 0.2), gloss, top, 0, 0.05, -0.8)
        for (r, pipe) in [(5.0, 0.2), (3.9, 0.16)] as [(CGFloat, CGFloat)] { let ring = SCNTorus(ringRadius: r, pipeRadius: pipe); ring.ringSegmentCount = 72; add(ring, dark, top, 0, 0.12, -0.8) }
        merged(top) { marks in for side in [-1.0, 1.0] {
            for n in 0..<22 {
                let a = (CGFloat(n) - 10.5) * 0.072, mark = add(SCNBox(width: 1.05, height: 0.08, length: 0.36, chamferRadius: 0), rings[.stick]!, marks, side * cos(a) * 6.5, 0.06, sin(a) * 6.5 - 0.8)
                mark.eulerAngles.y = -side * a
            }
        } }
        plate("X-56", top, z: 7.3)

        stickPivot.position = SCNVector3(0, 0.2, -0.8); stickPivot.scale = SCNVector3(0.92, 0.92, 0.92); top.addChildNode(stickPivot)
        // The spring, between its two discs.
        add(SCNCylinder(radius: 2.5, height: 0.5), gloss, stickPivot, 0, 0.35, 0)
        merged(stickPivot) { spring in for n in 0..<6 { let coil = add(SCNTorus(ringRadius: 1.25, pipeRadius: 0.17), silver, spring, 0, 0.85 + CGFloat(n) * 0.4, 0); coil.eulerAngles.z = 0.1 } }
        add(SCNCylinder(radius: 0.8, height: 3.6), dark, stickPivot, 0, 2, 0)
        let collar = add(SCNCylinder(radius: 2.15, height: 0.95), dark, stickPivot, 0, 3.5, 0); knurl(collar, 2.15, 0.95, 36, dark)
        stickTwist.position = SCNVector3(0, 4, 0); stickPivot.addChildNode(stickTwist)

        // The shelf of the hand: six corners, longer on the right.
        let shelf = slab([(-2.7, 1.6), (-1.4, 3.3), (2.6, 3.3), (4.5, 1.7), (4.5, -1.3), (2.4, -2.9), (-1.6, -2.9), (-2.7, -1.4)], height: 1.15, bevel: 0.28, dark)
        shelf.position.y = 0; stickTwist.addChildNode(shelf)

        // The handle leans away from the pilot.
        let grip = Loft([
            .init(y: 0.9, x: 0.1, z: 0.5, rx: 2.15, rz: 2.75), .init(y: 3.0, x: 0.05, z: 0.2, rx: 2.05, rz: 2.6), .init(y: 5.5, x: 0, z: -0.25, rx: 2.0, rz: 2.35), .init(y: 8.0, x: 0, z: -0.8, rx: 1.95, rz: 2.15),
            .init(y: 10.2, x: 0.1, z: -1.4, rx: 2.0, rz: 2.0), .init(y: 12.0, x: 0.25, z: -2.0, rx: 2.35, rz: 1.95), .init(y: 13.2, x: 0.3, z: -2.4, rx: 2.5, rz: 1.8),
        ], corner: 2.7)
        stickTwist.addChildNode(grip.node(shell))
        // The ledge of the thumb on the left, with the small stick.
        let ledge = Loft([.init(y: 0, x: 0.9, z: 0, rx: 0.5, rz: 0.9), .init(y: 1.6, x: 0.45, z: 0, rx: 1.0, rz: 1.15), .init(y: 2.7, x: 0, z: 0, rx: 1.35, rz: 1.15), .init(y: 3.0, x: 0, z: 0, rx: 1.2, rz: 1.0)], corner: 2.6).node(shell)
        ledge.position = SCNVector3(-2.05, 5.4, 0.2); ledge.eulerAngles = SCNVector3(0.12, 0, 0.1); stickTwist.addChildNode(ledge)
        thumb("stick.thumb.x", "stick.thumb.y", press: "stick.c", aimed(stickTwist, SCNVector3(-2.35, 8.35, 0.65), SIMD3(-0.35, 0.8, 0.5)), size: 0.72)

        // The head: a cut plate that looks up at the pilot. On it x is right and z is down.
        let face = aimed(stickTwist, SCNVector3(0.35, 14.9, -1.0), SIMD3(0.06, 0.62, 0.78))
        let outline: [(CGFloat, CGFloat)] = [(-3.3, 1.2), (-2.9, -1.4), (-1.9, -2.7), (1.7, -2.9), (3.3, -1.5), (3.3, 1.0), (2.1, 2.7), (-1.7, 2.4)]
        let head = slab(outline, height: 3.1, bevel: 0.35, shell); head.position.y = -3.1; face.addChildNode(head)
        let glass = slab(outline.map { ($0.0 * 0.9, $0.1 * 0.9) }, height: 0.2, bevel: 0.06, gloss); glass.position.y = -0.03; face.addChildNode(glass)
        let seam = add(SCNBox(width: 0.1, height: 0.06, length: 4.9, chamferRadius: 0), trim, face, -0.35, 0.18, -0.1); seam.eulerAngles.y = -0.16

        hat("stick.pov", .dish, holder(face, -1.75, 0.1, -0.05), size: 1.15)
        knob("stick.a", 0.55, holder(face, -0.35, 0.1, -1.75), look: silver)
        hat("stick.h1", .dome, holder(face, 1.45, 0.1, -1.25), size: 1.15)
        hat("stick.h2", .castle, holder(face, 0.95, 0.1, 1.15), size: 1.05)
        // Button B at the end of its horn, on the right.
        let horn = holder(face, 3.1, -1.4, 0); horn.eulerAngles.z = -.pi / 2 - 0.12
        add(SCNCone(topRadius: 0.85, bottomRadius: 1.45, height: 1.5), shell, horn, 0, 0.5, 0)
        knob("stick.b", 0.66, holder(horn, 0, 1.25, 0), look: trim)

        // On the far side: trigger, button D and the pinky lever on its arm.
        let trigger = Loft([.init(y: 0, x: 0, z: 0.5, rx: 0.42, rz: 0.4), .init(y: 1.2, x: 0, z: -0.1, rx: 0.5, rz: 0.45), .init(y: 2.6, x: 0, z: -0.1, rx: 0.55, rz: 0.6), .init(y: 3.6, x: 0, z: 0.5, rx: 0.6, rz: 0.9)], corner: 2.8).node(Self.copy(trim))
        trigger.position = SCNVector3(0.2, 8.9, -4.3); stickTwist.addChildNode(trigger); spots["stick.trigger"] = trigger
        knob("stick.d", 0.5, grip.mount(stickTwist, y: 3.4, angle: 180), look: silver)
        let arm = add(SCNBox(width: 1.1, height: 0.7, length: 2.6, chamferRadius: 0.2), dark, stickTwist, -0.4, 0.7, -3.7); arm.eulerAngles.y = 0.1
        let pinky = Loft([.init(y: 0, x: 0, z: 0, rx: 0.4, rz: 0.4), .init(y: 1.6, x: 0, z: 0.15, rx: 0.34, rz: 0.28), .init(y: 3.1, x: 0, z: -0.45, rx: 0.38, rz: 0.2)], corner: 2.6).node(Self.copy(trim))
        pinky.position = SCNVector3(-0.4, 0.9, -4.6); stickTwist.addChildNode(pinky); spots["stick.pinky"] = pinky
    }

    // MARK: the throttle

    private func makeThrottle() {
        let body = SCNNode(); body.position = SCNVector3(-11.6, 0, 0); bodies[.throttle] = body
        scene.rootNode.addChildNode(body)
        foot(.throttle, body)
        let top = holder(body, 0, Self.baseHeight, 0)
        // The panel of the switches runs along the front and up the right side.
        let panel = slab([(-8.6, 8.6), (-8.6, 4.2), (4.6, 4.2), (4.6, -8.0), (8.7, -8.0), (8.7, 5.2), (5.6, 8.6)], height: 0.22, bevel: 0.06, gloss); top.addChildNode(panel)
        // The arch over which the levers run, with a lit scale beside each slot.
        let bow = NSBezierPath(); bow.flatness = 0.004
        bow.appendArc(withCenter: CGPoint(x: 0, y: -8), radius: 9.2, startAngle: 60.4, endAngle: 119.6); bow.close()
        let arch = add(SCNShape(path: bow, extrusionDepth: 9.6), dark, top, -1.4, 0, -2.4); arch.eulerAngles.y = .pi / 2
        merged(top) { marks in for x in [-3.4, 0.6] as [CGFloat] {
            for n in 0..<15 {
                let a = (CGFloat(n) - 7) * 0.062, isLong = n % 7 == 0
                let mark = add(SCNBox(width: isLong ? 1.3 : 0.75, height: 0.05, length: 0.13, chamferRadius: 0), rings[.throttle]!, marks, x + (isLong ? 0.27 : 0), cos(a) * 9.23 - 8.0, -sin(a) * 9.23 - 2.4)
                mark.eulerAngles.x = -a
            }
        } }

        // Two halves of one barrel, that turn about an axis low in the base.
        let left = Loft([
            .init(y: -6.4, x: 0.1, z: 0.1, rx: 2.6, rz: 2.5), .init(y: -6.1, x: 0.1, z: 0.1, rx: 3.05, rz: 2.95), .init(y: -5.2, x: 0.05, z: 0, rx: 3.3, rz: 3.2), .init(y: -2.5, x: 0, z: 0, rx: 3.45, rz: 3.35), .init(y: -0.12, x: 0, z: 0, rx: 3.5, rz: 3.4),
        ], corner: 2.5)
        let right = Loft([
            .init(y: 0.12, x: 0, z: 0, rx: 3.5, rz: 3.4), .init(y: 1.8, x: -0.1, z: 0, rx: 3.45, rz: 3.35), .init(y: 3.4, x: -0.45, z: -0.15, rx: 3.05, rz: 3.05), .init(y: 5.0, x: -1.15, z: -0.6, rx: 2.3, rz: 2.4), .init(y: 6.6, x: -1.55, z: -0.9, rx: 1.75, rz: 1.95), .init(y: 7.3, x: -1.6, z: -0.95, rx: 1.35, rz: 1.5),
        ], corner: 2.5)
        for (id, half, x) in [("throttle.lever1", left, -2.2), ("throttle.lever2", right, 1.8)] as [(ControlID, Loft, CGFloat)] {
            let lever = SCNNode(); lever.position = SCNVector3(0, Self.baseHeight - 8.0, -2.4); body.addChildNode(lever); levers[id] = lever
            let handle = holder(lever, 0, 13.4, 0)
            add(SCNBox(width: 1.5, height: 3.4, length: 2.2, chamferRadius: 0.2), dark, handle, x, -3.6, 0)
            // The body was built upright; here its axis lies from left to right.
            let shape = half.node(shell); shape.eulerAngles.z = -.pi / 2; handle.addChildNode(shape)
            if id == "throttle.lever2" { controls(on: handle) } else {
                // The wheel and the switch of the fingers, on the edge that looks away.
                let wheel = holder(handle, -2.6, 2.75, -2.15); wheel.eulerAngles = SCNVector3(-0.7, 0, 0)
                let roll = add(SCNCylinder(radius: 0.75, height: 0.8), Self.copy(silver), wheel, 0, 0, 0); roll.eulerAngles.z = .pi / 2; knurl(roll, 0.75, 0.8, 22, silver)
                spots["throttle.scroll.forward"] = roll; spots["throttle.scroll.back"] = roll
                let k1 = holder(handle, -4.3, 2.7, -2.1); k1.eulerAngles = SCNVector3(-0.7, 0, 0); toggle("throttle.k1.up", "throttle.k1.down", k1, size: 0.6)
            }
        }

        // Along the front: the switches SW between their guards.
        for n in 0..<4 { guardBar(top, -5.1 + CGFloat(n) * 3.05) }
        for n in 0..<3 { toggle(ControlID(rawValue: "throttle.sw\(n * 2 + 1)"), ControlID(rawValue: "throttle.sw\(n * 2 + 2)"), holder(top, -3.57 + CGFloat(n) * 3.05, 0.25, 6.5)) }
        dial("throttle.rty3", holder(top, 5.9, 0.2, 4.6)); dial("throttle.rty4", holder(top, 7.4, 0.2, 2.0))
        for (n, at) in [(5.8, -0.8), (7.4, -2.8), (5.8, -4.6), (7.4, -6.6)].enumerated() {
            toggle(ControlID(rawValue: "throttle.tgl\(n + 1).up"), ControlID(rawValue: "throttle.tgl\(n + 1).down"), holder(top, at.0, 0.25, at.1), size: 0.92)
        }
        // The mode switch in the left corner, with a lamp for each place.
        let mode = holder(top, -7.2, 0.2, 6.9)
        add(SCNCylinder(radius: 1.05, height: 0.5), rubber, mode, 0, 0.25, 0)
        mode.addChildNode(modeKnob); add(SCNBox(width: 0.65, height: 1.1, length: 1.9, chamferRadius: 0.12), dark, modeKnob, 0, 0.95, 0)
        for (n, name) in ["m1", "m2", "s1"].enumerated() {
            let a = CGFloat(n - 1) * 0.7
            spots[ControlID(rawValue: "throttle.mode.\(name)")] = add(SCNSphere(radius: 0.2), Self.copy(trim), mode, sin(a) * 1.5, 0.05, -cos(a) * 1.5)
        }
    }

    /// Everything that sits on the right half of the barrel.
    private func controls(on handle: SCNNode) {
        // The silver wheels of the finger: F on top of the snout, G below it.
        dial("throttle.rty1", aimed(handle, SCNVector3(5.9, 3.1, -0.9), SIMD3(0.10, 1, -0.05)), press: "throttle.f", radius: 1.5)
        dial("throttle.rty2", aimed(handle, SCNVector3(5.9, -0.05, -0.8), SIMD3(0.10, -1, 0.1)), press: "throttle.g", radius: 1.15)
        // The slider and the panel of the thumb look to the right and at the pilot.
        let slide = aimed(handle, SCNVector3(4.45, 1.55, 1.75), SIMD3(0.45, 0.12, 0.88))
        add(SCNBox(width: 2.0, height: 0.3, length: 0.95, chamferRadius: 0.14), gloss, slide, 0, 0, 0)
        spots["throttle.sld"] = add(SCNBox(width: 1.05, height: 0.45, length: 0.72, chamferRadius: 0.16), Self.copy(silver), slide, -0.25, 0.18, 0)
        let panel = aimed(handle, SCNVector3(3.75, -1.15, 2.05), SIMD3(0.55, -0.10, 0.83))
        let back = slab([(-1.9, 1.6), (-1.3, -1.6), (1.9, -1.6), (1.9, 0.6), (1.2, 1.6)], height: 0.75, bevel: 0.12, gloss); back.position.y = -0.45; panel.addChildNode(back)
        spots["throttle.e"] = add(SCNBox(width: 0.85, height: 0.3, length: 0.7, chamferRadius: 0.1), Self.copy(silver), panel, -0.5, 0.35, -0.8)
        thumb("throttle.thumb.x", "throttle.thumb.y", press: "throttle.thumb.press", holder(panel, -0.75, 0.25, 0.65), size: 0.55)
        hat("throttle.h3", .ring, holder(panel, 0.95, 0.25, -0.75), size: 0.75); hat("throttle.h4", .ring, holder(panel, 0.65, 0.25, 0.7), size: 0.7)
        let edge = aimed(handle, SCNVector3(1.6, -1.9, 3.0), SIMD3(0.1, -0.35, 0.93))
        knob("throttle.h", 0.3, holder(edge, -0.45, 0.02, 0)); knob("throttle.i", 0.3, holder(edge, 0.5, 0.02, 0))
    }

    // MARK: the pieces

    /// The box on the desk, in two halves, and the glow of its lights.
    private func foot(_ device: Device, _ body: SCNNode) {
        let r = 9.5, c = 1.0, corners: [(CGFloat, CGFloat)] = [(-r, -r + c), (-r + c, -r), (r - c, -r), (r, -r + c), (r, r - c), (r - c, r), (-r + c, r), (-r, r - c)]
        let upper = slab(corners, height: 3.0, bevel: 0.22, shell); upper.position.y = Self.baseHeight - 3.0; body.addChildNode(upper)
        let lower = slab(corners.map { ($0.0 * 0.965, $0.1 * 0.965) }, height: 2.2, bevel: 0.3, dark); lower.position.y = 0.15; body.addChildNode(lower)
        for x in [-8.5, 8.5] as [CGFloat] { for z in [-8.5, 8.5] as [CGFloat] where !(device == .throttle && x < 0 && z > 0) { add(SCNCylinder(radius: 0.42, height: 0.1), gloss, body, x, Self.baseHeight + 0.02, z) } }
        let light = SCNMaterial(); light.lightingModel = .constant; light.diffuse.contents = NSColor.black; rings[device] = light
        let halo = SCNMaterial(); halo.lightingModel = .constant; halo.diffuse.contents = Self.spot; halo.blendMode = .add; halo.writesToDepthBuffer = false; halos[device] = halo
        let plane = SCNNode(geometry: SCNPlane(width: 48, height: 44)); plane.geometry!.materials = [halo]; plane.eulerAngles.x = -.pi / 2; plane.position.y = 0.02; plane.castsShadow = false
        body.addChildNode(plane)
        let glow = SCNNode(); glow.light = SCNLight(); glow.light!.type = .omni; glow.light!.intensity = 110; glow.light!.attenuationEndDistance = 26; glow.position = SCNVector3(0, 1.5, 15); body.addChildNode(glow)
        glows[device] = glow.light
    }
    /// A flat piece with corners, lying on its back: x to the right, the second number towards the pilot.
    private func slab(_ corners: [(CGFloat, CGFloat)], height: CGFloat, bevel: CGFloat, _ look: SCNMaterial) -> SCNNode {
        let path = NSBezierPath(), round = min(bevel * 2, 0.7)
        path.flatness = 0.02
        // Every corner is rounded a little.
        for n in corners.indices {
            let p = corners[n], a = corners[(n + corners.count - 1) % corners.count], b = corners[(n + 1) % corners.count]
            func near(_ q: (CGFloat, CGFloat)) -> CGPoint { let d = hypot(q.0 - p.0, q.1 - p.1), t = min(round / d, 0.45); return CGPoint(x: p.0 + (q.0 - p.0) * t, y: -(p.1 + (q.1 - p.1) * t)) }
            n == 0 ? path.move(to: near(a)) : path.line(to: near(a))
            path.curve(to: near(b), controlPoint1: CGPoint(x: p.0, y: -p.1), controlPoint2: CGPoint(x: p.0, y: -p.1))
        }
        path.close()
        let shape = SCNShape(path: path, extrusionDepth: height); shape.chamferRadius = bevel; shape.chamferMode = .front; shape.materials = [look]
        let inner = SCNNode(geometry: shape); inner.eulerAngles.x = -.pi / 2; inner.position.y = height / 2
        let node = SCNNode(); node.addChildNode(inner); return node
    }
    private func plate(_ text: String, _ top: SCNNode, z: CGFloat) {
        let back = slab([(-5.6, 1.0), (-4.9, -1.0), (5.6, -1.0), (4.9, 1.0)], height: 0.12, bevel: 0.03, gloss); back.position = SCNVector3(0, 0, z); top.addChildNode(back)
        let letters = SCNText(string: text, extrusionDepth: 0.05); letters.font = .systemFont(ofSize: 1.5, weight: .heavy); letters.flatness = 0.02; letters.materials = [trim]
        let node = SCNNode(geometry: letters), box = letters.boundingBox
        node.pivot = SCNMatrix4MakeTranslation((box.min.x + box.max.x) / 2, (box.min.y + box.max.y) / 2, 0); node.eulerAngles.x = -.pi / 2; node.position = SCNVector3(0, 0.13, z); top.addChildNode(node)
    }
    /// Many small pieces that never move against one another, made into one: each piece of its own would cost as much as a big one.
    private func merged(_ parent: SCNNode, _ build: (SCNNode) -> Void) {
        let parts = SCNNode(); build(parts)
        let one = parts.flattenedClone(); one.castsShadow = false; parent.addChildNode(one)
    }
    /// Grooves around a wheel.
    private func knurl(_ wheel: SCNNode, _ radius: CGFloat, _ height: CGFloat, _ count: Int, _ look: SCNMaterial) {
        merged(wheel) { ribs in
            for n in 0..<count { let a = CGFloat(n) / CGFloat(count) * 2 * .pi, rib = add(SCNBox(width: radius * 0.1, height: height * 0.86, length: radius * 0.1, chamferRadius: 0), look, ribs, sin(a) * radius, 0, cos(a) * radius); rib.eulerAngles.y = a + .pi / 4 }
        }
    }
    /// A mount at a place, looking that way; its x axis stays as level as it can.
    private func aimed(_ parent: SCNNode, _ at: SCNVector3, _ way: SIMD3<Float>) -> SCNNode {
        let out = simd_normalize(way), node = SCNNode()
        let ahead = abs(out.y) > 0.95 ? SIMD3<Float>(0, 0, 1) : SIMD3<Float>(0, -1, 0), down = simd_normalize(ahead - out * simd_dot(ahead, out)), right = simd_cross(out, down)
        node.simdTransform = simd_float4x4(SIMD4(right, 0), SIMD4(out, 0), SIMD4(down, 0), SIMD4(Float(at.x), Float(at.y), Float(at.z), 1))
        parent.addChildNode(node); return node
    }
    private static let spot = NSImage(size: NSSize(width: 256, height: 256), flipped: false) { box in
        NSColor.black.setFill(); box.fill()
        let c = NSGraphicsContext.current!.cgContext, middle = CGPoint(x: box.midX, y: box.midY)
        let shades = [0.60, 0.44, 0.17, 0.04, 0].map { CGColor(gray: $0, alpha: 1) }
        c.drawRadialGradient(CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: shades as CFArray, locations: [0, 0.4, 0.68, 0.86, 1])!, startCenter: middle, startRadius: 0, endCenter: middle, endRadius: box.width / 2, options: [])
        return true
    }

    private func holder(_ parent: SCNNode, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> SCNNode { let n = SCNNode(); n.position = SCNVector3(x, y, z); parent.addChildNode(n); return n }

    @discardableResult private func add(_ shape: SCNGeometry, _ look: SCNMaterial, _ parent: SCNNode, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> SCNNode {
        shape.materials = [look]
        if let c = shape as? SCNCylinder { c.radialSegmentCount = 48 }
        if let b = shape as? SCNBox, b.chamferSegmentCount < 4 { b.chamferSegmentCount = 4 }
        let node = SCNNode(geometry: shape); node.position = SCNVector3(x, y, z); parent.addChildNode(node); return node
    }

    /// All of these stand on their mount, whose y axis points away from the surface.
    private func knob(_ id: ControlID, _ radius: CGFloat, _ mount: SCNNode, look: SCNMaterial? = nil) {
        add(SCNCylinder(radius: radius + 0.13, height: 0.3), rubber, mount, 0, 0, 0)
        let cap = SCNCylinder(radius: radius, height: 0.5), node = add(cap, Self.copy(look ?? trim), mount, 0, 0.25, 0); spots[id] = node
        add(SCNTorus(ringRadius: radius * 0.86, pipeRadius: radius * 0.14), look ?? trim, mount, 0, 0.47, 0)
    }
    private enum HatStyle { case dish, dome, castle, ring }
    private func hat(_ name: String, _ style: HatStyle, _ mount: SCNNode, size: CGFloat) {
        add(SCNCone(topRadius: 0.72 * size, bottomRadius: 0.95 * size, height: 0.5 * size), rubber, mount, 0, 0.2 * size, 0)
        let lean = SCNNode(); mount.addChildNode(lean); hats.append((lean, name))
        add(SCNCylinder(radius: 0.45 * size, height: 1.0 * size), dark, lean, 0, 0.6 * size, 0)
        let cap: SCNNode
        switch style {
        case .dish:
            cap = add(SCNCone(topRadius: 0.95 * size, bottomRadius: 0.6 * size, height: 0.3 * size), Self.copy(silver), lean, 0, 1.1 * size, 0)
            add(SCNTorus(ringRadius: 0.88 * size, pipeRadius: 0.08 * size), chrome, lean, 0, 1.25 * size, 0); add(SCNCylinder(radius: 0.2 * size, height: 0.1), dark, lean, 0, 1.26 * size, 0)
        case .dome:
            cap = add(SCNSphere(radius: 0.95 * size), Self.copy(shell), lean, 0, 0.95 * size, 0); cap.scale.y = 0.55
            for (r, y) in [(0.84, 1.23), (0.62, 1.36), (0.38, 1.45)] as [(CGFloat, CGFloat)] { add(SCNTorus(ringRadius: r * size, pipeRadius: 0.055 * size), trim, lean, 0, y * size, 0) }
        case .castle:
            cap = add(SCNCylinder(radius: 0.62 * size, height: 0.5 * size), Self.copy(shell), lean, 0, 1.1 * size, 0)
            for n in 0..<4 { let a = CGFloat(n) * .pi / 2; let tooth = add(SCNBox(width: 0.55 * size, height: 0.62 * size, length: 0.4 * size, chamferRadius: 0.06), dark, lean, sin(a) * 0.72 * size, 1.12 * size, cos(a) * 0.72 * size); tooth.eulerAngles.y = a }
            add(SCNTorus(ringRadius: 0.38 * size, pipeRadius: 0.06 * size), trim, lean, 0, 1.36 * size, 0)
        case .ring:
            cap = add(SCNCylinder(radius: 0.72 * size, height: 0.55 * size), Self.copy(silver), lean, 0, 1.15 * size, 0); add(SCNCylinder(radius: 0.4 * size, height: 0.1), dark, lean, 0, 1.42 * size, 0)
        }
        for way in ["up", "right", "down", "left"] { spots[ControlID(rawValue: "\(name).\(way)")] = cap }
    }
    private func thumb(_ x: ControlID, _ y: ControlID, press: ControlID, _ mount: SCNNode, size: CGFloat) {
        add(SCNCylinder(radius: 1.1 * size, height: 0.3), rubber, mount, 0, 0, 0)
        add(SCNSphere(radius: 0.75 * size), gloss, mount, 0, 0.05, 0)
        let lean = SCNNode(); mount.addChildNode(lean); thumbs.append((lean, x, y))
        add(SCNCylinder(radius: 0.3 * size, height: 1.2 * size), dark, lean, 0, 0.8 * size, 0)
        let cap = add(SCNCylinder(radius: 0.78 * size, height: 0.5 * size), Self.copy(trim), lean, 0, 1.45 * size, 0); knurl(cap, 0.78 * size, 0.5 * size, 16, dark); spots[press] = cap
    }
    private func pointer(_ parent: SCNNode, _ length: CGFloat, _ y: CGFloat, _ z: CGFloat) {
        let mark = SCNMaterial(); mark.lightingModel = .constant; mark.diffuse.contents = Self.cyan
        add(SCNBox(width: 0.18, height: 0.08, length: length, chamferRadius: 0.03), mark, parent, 0, y, z)
    }
    /// A black knob of the base.
    private func dial(_ id: ControlID, _ mount: SCNNode) {
        merged(mount) { ticks in for n in 0..<17 { let a = 2.35 - CGFloat(n) / 16 * 4.7; let tick = add(SCNBox(width: 0.08, height: 0.05, length: 0.26, chamferRadius: 0), trim, ticks, -sin(a) * 1.25, 0.03, -cos(a) * 1.25); tick.eulerAngles.y = a } }
        let turn = SCNNode(); mount.addChildNode(turn); dials[id] = turn
        let knob = add(SCNCone(topRadius: 0.72, bottomRadius: 0.88, height: 1.7), dark, turn, 0, 0.85, 0); knurl(knob, 0.8, 1.6, 18, rubber)
        pointer(turn, 0.6, 1.72, -0.38)
    }
    /// A silver wheel of the throttle, with a button in its middle.
    private func dial(_ id: ControlID, _ mount: SCNNode, press: ControlID, radius r: CGFloat) {
        add(SCNCylinder(radius: r * 0.92, height: 0.4), rubber, mount, 0, 0, 0)
        let turn = SCNNode(); mount.addChildNode(turn); dials[id] = turn
        let rim = add(SCNCylinder(radius: r, height: r * 0.3), silver, turn, 0, r * 0.28, 0); knurl(rim, r, r * 0.3, 40, silver)
        let cone = add(SCNCone(topRadius: r * 0.66, bottomRadius: r * 0.95, height: r * 0.5), silver, turn, 0, r * 0.68, 0); cone.castsShadow = false
        pointer(turn, r * 0.34, r * 0.95, -r * 0.52)
        spots[press] = add(SCNCylinder(radius: r * 0.4, height: 0.2), Self.copy(gloss), mount, 0, r * 0.96, 0)
    }
    /// A chrome switch that is pushed away from the pilot or towards him.
    private func toggle(_ up: ControlID, _ down: ControlID, _ mount: SCNNode, size: CGFloat = 1) {
        add(SCNCylinder(radius: 0.62 * size, height: 0.12), chrome, mount, 0, 0, 0)
        add(SCNCone(topRadius: 0.3 * size, bottomRadius: 0.46 * size, height: 0.4 * size), chrome, mount, 0, 0.22 * size, 0)
        let lean = SCNNode(); mount.addChildNode(lean); toggles.append((lean, up, down))
        add(SCNCylinder(radius: 0.17 * size, height: 1.1 * size), chrome, lean, 0, 0.7 * size, 0)
        let bat = add(SCNCapsule(capRadius: 0.3 * size, height: 1.35 * size), Self.copy(chrome), lean, 0, 1.6 * size, 0)
        spots[up] = bat; spots[down] = bat
    }
    /// The bow that keeps a sleeve from a switch.
    private func guardBar(_ top: SCNNode, _ x: CGFloat) {
        for z in [5.0, 8.0] as [CGFloat] { add(SCNCylinder(radius: 0.36, height: 0.35), rubber, top, x, 0.35, z); add(SCNCylinder(radius: 0.17, height: 1.3), chrome, top, x, 1.0, z) }
        let bow = add(SCNCapsule(capRadius: 0.17, height: 3.34), chrome, top, x, 1.65, 6.5); bow.eulerAngles.x = .pi / 2
    }

    private static func material(_ hex: Int, roughness: CGFloat, metalness: CGFloat = 0) -> SCNMaterial {
        let m = SCNMaterial(); m.lightingModel = .physicallyBased
        m.diffuse.contents = NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        m.roughness.contents = roughness; m.metalness.contents = metalness
        return m
    }
    /// A control that lights up needs a material of its own.
    private static func copy(_ m: SCNMaterial) -> SCNMaterial { m.copy() as! SCNMaterial }
}

/// A smooth body through a stack of ovals, for everything that a hand closes around.
private struct Loft {
    struct Section { var y, x, z, rx, rz: CGFloat }
    let sections: [Section]
    /// 2 is an oval, more is squarer.
    let corner: CGFloat
    init(_ sections: [Section], corner: CGFloat = 2) { (self.sections, self.corner) = (sections, corner) }

    /// Between the given ovals the outline is bent softly.
    func section(_ y: CGFloat) -> Section {
        let n = max(1, min(sections.count - 1, sections.firstIndex { $0.y >= y } ?? sections.count - 1))
        let a = sections[max(n - 2, 0)], b = sections[n - 1], c = sections[n], d = sections[min(n + 1, sections.count - 1)]
        let t = (y - b.y) / (c.y - b.y)
        func bend(_ k: KeyPath<Section, CGFloat>) -> CGFloat {
            let slope = { (p: Section, q: Section) in q.y == p.y ? 0 : (q[keyPath: k] - p[keyPath: k]) / (q.y - p.y) }
            let m0 = slope(a, c) * (c.y - b.y), m1 = slope(b, d) * (c.y - b.y), t2 = t * t, t3 = t2 * t
            return (2 * t3 - 3 * t2 + 1) * b[keyPath: k] + (t3 - 2 * t2 + t) * m0 + (3 * t2 - 2 * t3) * c[keyPath: k] + (t3 - t2) * m1
        }
        return Section(y: y, x: bend(\.x), z: bend(\.z), rx: bend(\.rx), rz: bend(\.rz))
    }
    /// Angle 0 looks at the pilot, 90 degrees to the right.
    func point(_ y: CGFloat, _ a: CGFloat) -> SIMD3<Float> {
        let s = section(y), square = { (v: CGFloat) in v < 0 ? -pow(-v, 2 / corner) : pow(v, 2 / corner) }
        return SIMD3(Float(s.x + square(sin(a)) * s.rx), Float(y), Float(s.z + square(cos(a)) * s.rz))
    }
    func normal(_ y: CGFloat, _ a: CGFloat) -> SIMD3<Float> {
        let low = sections[0].y, high = sections.last!.y, e: CGFloat = 0.05
        let up = point(min(y + e, high), a) - point(max(y - e, low), a), round = point(y, a + 0.02) - point(y, a - 0.02)
        return simd_normalize(simd_cross(round, up))
    }

    func node(_ look: SCNMaterial) -> SCNNode {
        let around = 72, along = 64, low = sections[0].y, high = sections.last!.y
        var points: [SCNVector3] = [], normals: [SCNVector3] = [], index: [Int32] = []
        for j in 0...along {
            let y = low + (high - low) * CGFloat(j) / CGFloat(along)
            for i in 0..<around { let a = CGFloat(i) / CGFloat(around) * 2 * .pi; points.append(SCNVector3(point(y, a))); normals.append(SCNVector3(normal(y, a))) }
        }
        for j in 0..<along { for i in 0..<around {
            let a = Int32(j * around + i), b = Int32(j * around + (i + 1) % around), c = a + Int32(around), d = b + Int32(around)
            index += [a, b, c, b, d, c]
        } }
        for (j, up) in [(0, false), (along, true)] {
            // The lids have their own points, because their normals look up or down.
            let s = section(up ? high : low), start = Int32(points.count), n = SCNVector3(0, up ? 1 : -1, 0)
            points.append(SCNVector3(s.x, s.y, s.z)); normals.append(n)
            for i in 0..<around { points.append(points[j * around + i]); normals.append(up ? normals[j * around + i] : n) }
            for i in 0..<Int32(around) { let a = start + 1 + i, b = start + 1 + (i + 1) % Int32(around); index += up ? [start, a, b] : [start, b, a] }
        }
        let shape = SCNGeometry(sources: [SCNGeometrySource(vertices: points), SCNGeometrySource(normals: normals)], elements: [SCNGeometryElement(indices: index, primitiveType: .triangles)])
        look.isDoubleSided = false
        shape.materials = [look]
        return SCNNode(geometry: shape)
    }

    /// A place on the surface for a control; its y axis points outwards, its z axis down.
    func mount(_ parent: SCNNode, y: CGFloat, angle: CGFloat) -> SCNNode {
        let a = angle * .pi / 180, out = normal(y, a), node = SCNNode()
        let down = simd_normalize(SIMD3<Float>(0, -1, 0) - out * simd_dot(SIMD3<Float>(0, -1, 0), out)), right = simd_cross(out, down)
        node.simdTransform = simd_float4x4(SIMD4(right, 0), SIMD4(out, 0), SIMD4(down, 0), SIMD4(point(y, a), 1))
        parent.addChildNode(node)
        return node
    }
}
