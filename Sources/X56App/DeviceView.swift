import SceneKit
import SwiftUI
import X56Core

/// The model of the device on its stage. It follows the real one, names what is pressed, and can be turned with the mouse.
struct DeviceView: View {
    /// The colours of a profile; without one, those that are in use now.
    var lights: Lights?
    @Environment(AppModel.self) private var model
    @State private var callouts: [Callout] = []
    @State private var turns = 0

    /// The name of a control, at the place where it is in the picture.
    struct Callout: Identifiable, Equatable {
        let id: ControlID, at: CGPoint
        /// Where the name stands: above its control, and higher still if another name is already there.
        var label = CGPoint.zero
    }

    var body: some View {
        let light = { (d: Device) in NSColor((lights ?? model.active.lights)[d].map(Color.init) ?? (lights == nil ? Theme.quietLight : Color(white: 0.12))) }
        ZStack {
            DeviceScene(source: model, stick: light(.stick), throttle: light(.throttle), present: model.connected, homes: turns, callouts: $callouts)
                .accessibilityElement().accessibilityLabel("Model of the device").accessibilityValue(callouts.map { name($0.id) }.joined(separator: ", "))
            let named = lights == nil ? callouts : []
            Path { path in for c in named { path.move(to: c.at); path.addLine(to: c.label) } }.stroke(Theme.pressed.opacity(0.75), lineWidth: 1.5).allowsHitTesting(false)
            ForEach(named) { callout in
                Text(name(callout.id)).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.black.opacity(0.85))
                    .padding(.horizontal, 9).frame(height: 22).background(Theme.pressed, in: .capsule).shadow(color: .black.opacity(0.4), radius: 5, y: 2)
                    .fixedSize().position(callout.label)
            }
            .allowsHitTesting(false)
        }
        .overlay(alignment: .bottomTrailing) {
            Button("Turn Back", systemImage: "arrow.counterclockwise") { turns += 1 }.labelStyle(.iconOnly).buttonStyle(.bordered).buttonBorderShape(.circle).controlSize(.large)
                .help("Turn the model back. Drag to turn it, scroll to come closer.").padding(16)
        }
        .overlay { missing }
    }

    @ViewBuilder private var missing: some View {
        if model.connected.count < 2 {
            Label(model.connected.isEmpty ? "No X-56 connected" : "\(Device.allCases.first { !model.connected.contains($0) }?.title ?? "") not connected", systemImage: "cable.connector.slash")
                .font(.headline).padding(.horizontal, 16).padding(.vertical, 10).background(.black.opacity(0.5), in: .capsule).frame(maxHeight: .infinity, alignment: .top).padding(.top, 20).allowsHitTesting(false)
        }
    }
    private func name(_ id: ControlID) -> String { Control.byID[id]?.name ?? id.rawValue }
}

private struct DeviceScene: NSViewRepresentable {
    let source: AppModel, stick: NSColor, throttle: NSColor, present: Set<Device>, homes: Int
    @SwiftUI.Binding var callouts: [DeviceView.Callout]

    func makeCoordinator() -> Follower { Follower(source) }

    func makeNSView(context: Context) -> NSView {
        let follower = context.coordinator
        #if DEBUG
        // What the graphics card draws cannot be read back from a window, so for pictures the scene is drawn into an image.
        if source.demo != nil { return follower.still() }
        #endif
        let view = follower.view
        view.scene = follower.device.scene
        view.pointOfView = follower.device.camera
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.allowsCameraControl = true
        view.defaultCameraController.interactionMode = .orbitTurntable
        view.defaultCameraController.target = DeviceModel.target
        view.defaultCameraController.minimumVerticalAngle = 4
        view.defaultCameraController.maximumVerticalAngle = 85
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        follower.start()
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        let follower = context.coordinator, out = $callouts
        follower.report = { new in if out.wrappedValue != new { out.wrappedValue = new } }
        follower.device.setLight(stick, on: .stick); follower.device.setLight(throttle, on: .throttle)
        for device in Device.allCases { follower.device.setPresent(present.contains(device), device) }
        if follower.homes != homes { follower.homes = homes; follower.goHome() }
        follower.isStale = true
    }
    static func dismantleNSView(_ view: NSView, coordinator: Follower) { coordinator.stop() }
}

/// Brings the model to where the device stands, softly, and only while something moves.
private final class Follower: NSObject {
    let device = DeviceModel(), view = SCNView()
    var report: ([DeviceView.Callout]) -> Void = { _ in }
    var homes = 0, isStale = true
    private let source: AppModel
    private var link: CADisplayLink?
    private var shown: ControlState = [:]
    private var lastEye = simd_float4x4()
    private var pressed: [ControlID] = []

    init(_ source: AppModel) { self.source = source }

    func start() {
        let link = view.displayLink(target: self, selector: #selector(step))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
    }
    func stop() { link?.invalidate(); link = nil }

    @objc private func step(_ link: CADisplayLink) {
        guard view.window?.occlusionState.contains(.visible) == true else { return }
        let goal = source.controls, ease = 1 - exp(-(link.targetTimestamp - link.timestamp) * 32)
        var moved = isStale
        for (id, value) in goal {
            let now = shown[id] ?? 0, way = value - now
            // The sensors never stand quite still; less than this cannot be seen.
            guard abs(way) > 0.004 else { continue }
            shown[id] = Control.byID[id]?.isAxis == true ? now + way * ease : value
            moved = true
        }
        if moved {
            SCNTransaction.begin(); SCNTransaction.disableActions = true
            device.show(shown)
            pressed = Self.pressed(shown)
            device.light(Set(pressed))
            SCNTransaction.commit()
        }
        let eye = view.pointOfView?.presentation.simdWorldTransform ?? lastEye
        guard moved || eye != lastEye else { return }
        (lastEye, isStale) = (eye, false)
        let height = view.bounds.height
        report(callouts { let p = view.projectPoint($0); return CGPoint(x: p.x, y: height - p.y) })
    }

    /// The mode switch and the switches of the base stay on; a name for each of them all the time would only be in the way.
    private static func pressed(_ state: ControlState) -> [ControlID] { state.filter { $0.value > 0.5 && Control.byID[$0.key]?.isAxis == false }.map(\.key).sorted { $0.rawValue < $1.rawValue } }
    private func callouts(_ place: (SCNVector3) -> CGPoint) -> [DeviceView.Callout] {
        var taken: [CGRect] = []
        // The lowest one takes its place first; the others give way upwards.
        return pressed.filter { !$0.rawValue.contains(".mode.") }.compactMap { id in device.spots[id].map { DeviceView.Callout(id: id, at: place($0.presentation.worldPosition)) } }
            .sorted { $0.at.y > $1.at.y }.map { callout in
                let width = ((Control.byID[callout.id]?.name ?? "") as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold)]).width + 24
                var box = CGRect(x: callout.at.x - width / 2, y: callout.at.y - 37, width: width, height: 22)
                while let other = taken.first(where: { $0.insetBy(dx: -4, dy: -3).intersects(box) }) { box.origin.y = other.minY - 27 }
                taken.append(box)
                var callout = callout; callout.label = CGPoint(x: box.midX, y: box.midY); return callout
            }
    }

    func goHome() {
        SCNTransaction.begin(); SCNTransaction.animationDuration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.45
        view.defaultCameraController.stopInertia()
        view.pointOfView = device.camera
        device.home()
        SCNTransaction.commit()
    }

    #if DEBUG
    func still() -> NSView {
        let picture = Still()
        picture.draw = { [unowned self] size in
            device.show(source.controls); pressed = Self.pressed(source.controls); device.light(Set(pressed))
            let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
            renderer.scene = device.scene; renderer.pointOfView = device.camera
            let image = renderer.snapshot(atTime: 0, with: CGSize(width: size.width * 2, height: size.height * 2), antialiasingMode: .multisampling4X)
            report(callouts { let p = renderer.projectPoint($0); return CGPoint(x: p.x / 2, y: size.height - p.y / 2) })
            return image
        }
        return picture
    }
    final class Still: NSImageView {
        var draw: ((NSSize) -> NSImage)?
        override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric) }
        override func layout() {
            super.layout()
            imageScaling = .scaleAxesIndependently
            guard bounds.width > 10, let draw, image == nil || image!.size.width != bounds.width * 2 else { return }
            let size = bounds.size
            Task { image = draw(size) }
        }
    }
    #endif
}
