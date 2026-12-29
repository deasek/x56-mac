import SwiftUI
import X56Core

/// Both devices as they lie on the desk, with everything that moves.
struct LivePage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            // The state is read here and not observed: a view that redraws with every report would be busy all the time.
            TimelineView(.animation(minimumInterval: 1 / 30)) { _ in
                let state = model.controls.mapValues(shown)
                ScrollView {
                    HStack(alignment: .top, spacing: 16) {
                        panel(.throttle) { ThrottlePanel(state: state).equatable() }
                        panel(.stick) { StickPanel(state: state).equatable() }
                    }
                    .padding(16)
                }
            }
            Divider()
            LastMoved().padding(.horizontal, 20).padding(.vertical, 12)
        }
    }

    private func panel(_ device: Device, @ViewBuilder _ content: () -> some View) -> some View {
        let here = model.connected.contains(device)
        return VStack(alignment: .leading, spacing: 14) {
            Text(device.title).font(.title3.weight(.semibold))
            content().opacity(here ? 1 : 0.35)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(.quinary, in: .rect(cornerRadius: 12))
        .overlay { if !here { Text("Not connected").font(.headline).padding(10).background(.regularMaterial, in: .capsule) } }
    }
}

private struct LastMoved: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if let id = model.lastMoved, let control = Control.byID[id] {
                Text(control.fullName).font(.headline)
                Text(control.place).foregroundStyle(.secondary)
                Spacer()
                Text(id.rawValue).font(.callout.monospaced()).foregroundStyle(.secondary).textSelection(.enabled).help("The name of this control in profile files")
            } else {
                Text("Move something on the device to see what it is called.").foregroundStyle(.secondary)
                Spacer()
            }
        }
        .lineLimit(1)
    }
}

private struct StickPanel: View, Equatable {
    let state: ControlState
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Cluster("Head of the grip") {
                HStack(alignment: .center, spacing: 14) {
                    Hat("stick.pov", "View", state)
                    Lamp("stick.a", "A", state)
                    Hat("stick.h1", "H1", state)
                    Hat("stick.h2", "H2", state)
                    Lamp("stick.b", "B", state)
                }
            }
            HStack(alignment: .top, spacing: 24) {
                Cluster("Grip") {
                    Pad("stick.x", "stick.y", 150, state)
                    Bar("stick.twist", "Twist", state).frame(width: 150)
                }
                VStack(alignment: .leading, spacing: 14) {
                    Cluster("Left side, thumb") {
                        HStack(spacing: 10) { Pad("stick.thumb.x", "stick.thumb.y", 70, state); Lamp("stick.c", "C", state) }
                    }
                    Cluster("Front, fingers") {
                        Lamp("stick.trigger", "Trigger", state)
                        HStack { Lamp("stick.d", "D", state); Lamp("stick.pinky", "Pinky lever", state) }
                    }
                }
            }
        }
    }
}

private struct ThrottlePanel: View, Equatable {
    let state: ControlState
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 24) {
                Cluster("Levers") {
                    HStack(spacing: 14) { Lever("throttle.lever1", "Left", state); Lever("throttle.lever2", "Right", state) }
                }
                VStack(alignment: .leading, spacing: 14) {
                    Cluster("Right lever, wheels") {
                        HStack(spacing: 12) {
                            Dial("throttle.rty1", "F", state); Lamp("throttle.f", "F", state)
                            Dial("throttle.rty2", "G", state); Lamp("throttle.g", "G", state)
                            Lamp("throttle.sld", "SLD", state)
                        }
                    }
                    Cluster("Right lever, thumb") {
                        HStack(spacing: 12) {
                            Pad("throttle.thumb.x", "throttle.thumb.y", 70, state)
                            Hat("throttle.h3", "H3", state)
                            Hat("throttle.h4", "H4", state)
                        }
                        HStack { Lamp("throttle.thumb.press", "Press", state); Lamp("throttle.e", "E", state); Lamp("throttle.h", "H", state); Lamp("throttle.i", "I", state) }
                    }
                }
            }
            Cluster("Switch and small wheel") {
                HStack {
                    Lamp("throttle.k1.up", "K1 ↑", state); Lamp("throttle.k1.down", "K1 ↓", state)
                    Lamp("throttle.scroll.forward", "Wheel ↑", state); Lamp("throttle.scroll.back", "Wheel ↓", state)
                }
            }
            Cluster("Base") {
                HStack(alignment: .center, spacing: 14) {
                    Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                        GridRow { ForEach([1, 3, 5], id: \.self) { Lamp(ControlID(rawValue: "throttle.sw\($0)"), "SW\($0)", state) } }
                        GridRow { ForEach([2, 4, 6], id: \.self) { Lamp(ControlID(rawValue: "throttle.sw\($0)"), "SW\($0)", state) } }
                    }
                    Dial("throttle.rty3", "RTY3", state); Dial("throttle.rty4", "RTY4", state)
                }
                Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                    ForEach(["up", "down"], id: \.self) { way in
                        GridRow { ForEach(1...4, id: \.self) { Lamp(ControlID(rawValue: "throttle.tgl\($0).\(way)"), "TGL\($0) \(way == "up" ? "↑" : "↓")", state) } }
                    }
                }
                HStack { Text("Mode").foregroundStyle(.secondary); ForEach(["m1", "m2", "s1"], id: \.self) { Lamp(ControlID(rawValue: "throttle.mode.\($0)"), $0.uppercased(), state) } }
            }
        }
    }
}

// MARK: the pieces

/// A titled group of controls that sit together.
private struct Cluster<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder _ content: () -> Content) { self.title = title; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            content
        }
    }
}

private func describe(_ id: ControlID) -> String { Control.byID[id].map { "\($0.name). \($0.place)" } ?? id.rawValue }

/// In steps of one percent: the sensors never stand quite still, and a panel whose values are the same is not drawn again.
private func shown(_ value: Double) -> Double { (value * 100).rounded() / 100 }

private struct Lamp: View, Equatable {
    let id: ControlID, title: String, on: Bool
    init(_ id: ControlID, _ title: String, _ state: ControlState) { (self.id, self.title, on) = (id, title, state[id] ?? 0 > 0.5) }
    var body: some View {
        Text(title).font(.callout.weight(.medium)).lineLimit(1).fixedSize()
            .padding(.horizontal, 8).frame(minWidth: 28, minHeight: 24)
            .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .background(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: .rect(cornerRadius: 6))
            .help(describe(id))
            .accessibilityElement().accessibilityLabel(describe(id)).accessibilityValue(on ? "on" : "off")
    }
}

private struct Hat: View, Equatable {
    let id: String, title: String
    /// Up, right, down, left.
    let held: [Bool]
    init(_ id: String, _ title: String, _ state: ControlState) {
        (self.id, self.title) = (id, title)
        held = ["up", "right", "down", "left"].map { state[ControlID(rawValue: "\(id).\($0)")] ?? 0 > 0.5 }
    }
    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                arrow(held[0], "arrowtriangle.up.fill", 0, -17); arrow(held[2], "arrowtriangle.down.fill", 0, 17)
                arrow(held[3], "arrowtriangle.left.fill", -17, 0); arrow(held[1], "arrowtriangle.right.fill", 17, 0)
                Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            }
            .frame(width: 52, height: 52)
            .background(.quaternary, in: .circle)
        }
        .help(describe(ControlID(rawValue: id + ".up")))
    }
    private func arrow(_ on: Bool, _ icon: String, _ x: CGFloat, _ y: CGFloat) -> some View {
        Image(systemName: icon).font(.system(size: 11)).foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary)).offset(x: x, y: y)
    }
}

/// Two axes of one stick.
private struct Pad: View, Equatable {
    let id: ControlID, x: Double, y: Double, size: CGFloat
    init(_ x: ControlID, _ y: ControlID, _ size: CGFloat, _ state: ControlState) { (id, self.x, self.y, self.size) = (x, state[x] ?? 0, state[y] ?? 0, size) }
    var body: some View {
        let dot = size > 100 ? 14.0 : 10.0, way = (size - dot) / 2
        ZStack {
            Rectangle().fill(.separator).frame(width: 1)
            Rectangle().fill(.separator).frame(height: 1)
            Circle().fill(.tint).frame(width: dot, height: dot).offset(x: x * way, y: y * way)
        }
        .frame(width: size, height: size)
        .background(.quaternary, in: .rect(cornerRadius: 8))
        .help(describe(id))
        .accessibilityElement().accessibilityLabel(describe(id)).accessibilityValue(String(format: "%.0f %%, %.0f %%", x * 100, y * 100))
    }
}

/// An axis that springs back to the middle.
private struct Bar: View, Equatable {
    let id: ControlID, title: String, value: Double
    init(_ id: ControlID, _ title: String, _ state: ControlState) { (self.id, self.title, value) = (id, title, state[id] ?? 0) }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { box in
                let half = box.size.width / 2
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(.tint).frame(width: max(abs(value) * half, 3)).offset(x: value < 0 ? half + value * half : half)
                }
            }
            .frame(height: 10)
            Text(title).font(.caption)
        }
        .help(describe(id))
        .accessibilityElement().accessibilityLabel(describe(id)).accessibilityValue(String(format: "%.0f %%", value * 100))
    }
}

private struct Lever: View, Equatable {
    let id: ControlID, title: String, value: Double
    init(_ id: ControlID, _ title: String, _ state: ControlState) { (self.id, self.title, value) = (id, title, state[id] ?? 0) }
    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 6).fill(.quaternary)
                RoundedRectangle(cornerRadius: 6).fill(.tint).frame(height: max(value * 170, 4))
            }
            .frame(width: 34, height: 170)
            Text("\(Int((value * 100).rounded())) %").font(.caption.monospacedDigit())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(width: 44)
        .help(describe(id))
        .accessibilityElement().accessibilityLabel(describe(id)).accessibilityValue("\(Int(value * 100)) %")
    }
}

private struct Dial: View, Equatable {
    let id: ControlID, title: String, value: Double
    init(_ id: ControlID, _ title: String, _ state: ControlState) { (self.id, self.title, value) = (id, title, state[id] ?? 0) }
    var body: some View {
        ZStack {
            Circle().trim(from: 0, to: 0.75).stroke(.quaternary, style: .init(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: 0.75 * max(value, 0.005)).stroke(.tint, style: .init(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(135))
            Text(title).font(.system(size: 10, weight: .semibold))
        }
        .padding(3).frame(width: 46, height: 46)
        .help(describe(id))
        .accessibilityElement().accessibilityLabel(describe(id)).accessibilityValue("\(Int(value * 100)) %")
    }
}
