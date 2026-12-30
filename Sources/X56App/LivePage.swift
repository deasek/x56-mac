import SwiftUI
import X56Core

/// Both devices as they stand on the desk: as a model that moves with the real one, or as a panel with every control and its name.
struct LivePage: View {
    enum Look: String, CaseIterable { case model = "3D", panel = "Panel" }
    @AppStorage("look3D") private var look = Look.model

    var body: some View {
        VStack(spacing: 0) {
            switch look { case .model: DeviceView(); case .panel: PanelView() }
            LastMoved()
        }
        .onStage()
        .toolbar {
            Picker("View", selection: $look) { ForEach(Look.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).help("A model of the device, or a panel with all names")
        }
    }
}

private struct PanelView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        GeometryReader { room in
            // The state is read here and not observed: a view that redraws with every report would be busy all the time.
            TimelineView(.animation(minimumInterval: 1 / 30)) { _ in
                let state = model.controls.mapValues(shown)
                HStack(alignment: .top, spacing: 0) {
                    device(.throttle) { ThrottleView(state: state, light: light(.throttle)).equatable() }
                    device(.stick) { StickView(state: state, light: light(.stick)).equatable() }
                }
                .frame(width: Board.size.width, height: Board.size.height)
                .scaleEffect(min(room.size.width / Board.size.width, room.size.height / Board.size.height, 1.5))
                .frame(width: room.size.width, height: room.size.height)
            }
        }
    }

    private func light(_ device: Device) -> Color { model.active.lights[device].map(Color.init) ?? Theme.quietLight }

    private func device(_ device: Device, @ViewBuilder _ content: () -> some View) -> some View {
        let here = model.connected.contains(device)
        return content()
            .opacity(here ? 1 : 0.25)
            .overlay {
                if !here {
                    Label("\(device.title) not connected", systemImage: "cable.connector.slash").font(.headline)
                        .padding(.horizontal, 16).padding(.vertical, 10).background(.black.opacity(0.5), in: .capsule)
                }
            }
    }
}

/// The drawing has one size, and the page scales it. Places are in points of this board.
private enum Board {
    static let size = CGSize(width: 880, height: 580)
    static let throttle = CGSize(width: 500, height: 580)
    static let stick = CGSize(width: 380, height: 580)
}

private extension View {
    /// By its middle.
    func at(_ x: CGFloat, _ y: CGFloat) -> some View { position(x: x, y: y) }
}

/// Says what was moved last, where it sits, and how far it is.
private struct LastMoved: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        HStack(spacing: 12) {
            if let id = model.lastMoved, let control = Control.byID[id] {
                ControlTile(control: control)
                VStack(alignment: .leading, spacing: 1) {
                    Text(control.fullName).font(.headline)
                    Text(control.place).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Text(id.rawValue).font(.callout.monospaced()).foregroundStyle(.secondary).textSelection(.enabled).help("The name of this control in profile files")
            } else {
                Image(systemName: "hand.point.up.left").foregroundStyle(.secondary)
                Text("Move something on the device to see what it is called.").foregroundStyle(.secondary)
                Spacer()
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 20).frame(height: 56)
        .background(.black.opacity(0.22))
        .overlay(alignment: .top) { Rectangle().fill(Theme.edge).frame(height: 1) }
    }
}

// MARK: the stick, seen by the pilot

private struct StickView: View, Equatable {
    let state: ControlState, light: Color
    private func value(_ id: ControlID) -> Double { state[id] ?? 0 }

    var body: some View {
        let x = value("stick.x"), y = value("stick.y")
        ZStack {
            Base(light: light).frame(width: 270, height: 84).at(205, 456)
            Grip(state: state)
                .frame(width: 300, height: 400)
                .rotationEffect(.degrees(x * 11), anchor: UnitPoint(x: 0.55, y: 1.05))
                .offset(y: y * 12)
                .at(190, 226)
            HStack(spacing: 14) {
                Meter("stick.x", "Left / right", state); Meter("stick.y", "Fore / aft", state); Meter("stick.twist", "Twist", state)
            }
            .at(205, 542)
        }
        .frame(width: Board.stick.width, height: Board.stick.height)
    }
}

/// The grip with everything on it, on 300 by 400 points.
private struct Grip: View {
    let state: ControlState
    var body: some View {
        ZStack {
            // On the far side of the grip: these are named beside it.
            Reach(from: CGPoint(x: 62, y: 262), to: CGPoint(x: 118, y: 236)); Reach(from: CGPoint(x: 62, y: 306), to: CGPoint(x: 124, y: 306)); Reach(from: CGPoint(x: 62, y: 350), to: CGPoint(x: 116, y: 362))
            GripShape().fill(LinearGradient(colors: Theme.shell, startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay { GripShape().stroke(Theme.edge, lineWidth: 1.5) }
                .shadow(color: .black.opacity(0.45), radius: 16, y: 10)
            // Rubber where the palm lies.
            VStack(spacing: 7) { ForEach(0..<7, id: \.self) { _ in Capsule().fill(.black.opacity(0.20)).frame(width: 78, height: 3) } }.at(182, 306)
            Hat("stick.pov", "View", state, isSilver: true).at(126, 74)
            Knob("stick.a", "A", state).at(176, 52)
            Hat("stick.h1", "H1", state).at(224, 80)
            Hat("stick.h2", "H2", state).at(214, 150)
            Knob("stick.b", "B", state).at(272, 122)
            ThumbStick("stick.thumb.x", "stick.thumb.y", press: "stick.c", "C", state).at(116, 162)
            Chip("stick.trigger", "Trigger", state).at(34, 262)
            Chip("stick.d", "D", state).at(34, 306)
            Chip("stick.pinky", "Pinky", state).at(34, 350)
        }
    }
}

private nonisolated struct GripShape: Shape {
    func path(in box: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 116, y: 26))
            p.addCurve(to: CGPoint(x: 250, y: 30), control1: CGPoint(x: 150, y: 8), control2: CGPoint(x: 214, y: 8))
            p.addCurve(to: CGPoint(x: 284, y: 142), control1: CGPoint(x: 286, y: 52), control2: CGPoint(x: 300, y: 100))
            p.addCurve(to: CGPoint(x: 236, y: 232), control1: CGPoint(x: 270, y: 182), control2: CGPoint(x: 238, y: 196))
            p.addCurve(to: CGPoint(x: 252, y: 352), control1: CGPoint(x: 234, y: 276), control2: CGPoint(x: 252, y: 312))
            p.addCurve(to: CGPoint(x: 236, y: 394), control1: CGPoint(x: 252, y: 376), control2: CGPoint(x: 254, y: 394))
            p.addLine(to: CGPoint(x: 134, y: 394))
            p.addCurve(to: CGPoint(x: 116, y: 356), control1: CGPoint(x: 114, y: 394), control2: CGPoint(x: 114, y: 376))
            p.addCurve(to: CGPoint(x: 122, y: 230), control1: CGPoint(x: 118, y: 306), control2: CGPoint(x: 132, y: 268))
            p.addCurve(to: CGPoint(x: 76, y: 162), control1: CGPoint(x: 116, y: 204), control2: CGPoint(x: 82, y: 200))
            p.addCurve(to: CGPoint(x: 116, y: 26), control1: CGPoint(x: 68, y: 108), control2: CGPoint(x: 78, y: 46))
            p.closeSubpath()
        }
    }
}

/// A thin line from a name to the place it belongs to.
private struct Reach: View {
    let from: CGPoint, to: CGPoint
    var body: some View {
        Path { $0.move(to: from); $0.addLine(to: to) }.stroke(.white.opacity(0.28), lineWidth: 1)
    }
}

/// The foot of the stick with its ring of light.
private struct Base: View {
    let light: Color
    var body: some View {
        ZStack {
            UnevenRoundedRectangle(topLeadingRadius: 46, bottomLeadingRadius: 20, bottomTrailingRadius: 20, topTrailingRadius: 46).fill(Theme.gradient(Theme.shellDark))
                .overlay { UnevenRoundedRectangle(topLeadingRadius: 46, bottomLeadingRadius: 20, bottomTrailingRadius: 20, topTrailingRadius: 46).stroke(Theme.edge, lineWidth: 1) }
            Capsule().fill(light).frame(height: 5).padding(.horizontal, 26).shadow(color: light, radius: 8).offset(y: 18)
        }
        .background { Ellipse().fill(RadialGradient(colors: [light.opacity(0.5), light.opacity(0)], center: .center, startRadius: 60, endRadius: 190)).frame(width: 380, height: 150).offset(y: 14) }
    }
}

// MARK: the throttle, seen from above

private struct ThrottleView: View, Equatable {
    let state: ControlState, light: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 60).fill(RadialGradient(colors: [light.opacity(0.5), light.opacity(0)], center: .center, startRadius: 150, endRadius: 300)).frame(width: 520, height: 600).at(250, 300)
            RoundedRectangle(cornerRadius: 30).fill(Theme.gradient(Theme.shell)).frame(width: 440, height: 500)
                .overlay { RoundedRectangle(cornerRadius: 30).stroke(Theme.edge, lineWidth: 1.5) }
                .shadow(color: .black.opacity(0.45), radius: 18, y: 12)
                .at(250, 296)
            levers
            grip
            base
            Capsule().fill(light).frame(width: 380, height: 5).shadow(color: light, radius: 8).at(250, 530)
        }
        .frame(width: Board.throttle.width, height: Board.throttle.height)
    }

    private var levers: some View {
        ZStack {
            Lever("throttle.lever1", "Left", state).at(84, 194)
            Lever("throttle.lever2", "Right", state).at(150, 194)
        }
    }

    /// The side of the right lever that faces the thumb, with the wheels of its front.
    private var grip: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20).fill(Theme.gradient(Theme.shellDark)).overlay { RoundedRectangle(cornerRadius: 20).stroke(Theme.edge, lineWidth: 1) }.frame(width: 256, height: 272).at(326, 206)
            Dial("throttle.rty1", press: "throttle.f", "F", state).at(240, 114)
            Dial("throttle.rty2", press: "throttle.g", "G", state).at(302, 114)
            Knob("throttle.sld", "SLD", state).at(354, 114)
            Rocker("throttle.k1.up", "throttle.k1.down", "K1", state, height: 54).at(392, 118)
            Rocker("throttle.scroll.forward", "throttle.scroll.back", "Wheel", state, height: 54).at(429, 118)
            ThumbStick("throttle.thumb.x", "throttle.thumb.y", press: "throttle.thumb.press", "", state).at(244, 214)
            Hat("throttle.h3", "H3", state).at(322, 214)
            Hat("throttle.h4", "H4", state).at(400, 214)
            Knob("throttle.e", "E", state).at(262, 296)
            Knob("throttle.h", "H", state).at(326, 296)
            Knob("throttle.i", "I", state).at(390, 296)
        }
    }

    private var base: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { n in
                Rocker(ControlID(rawValue: "throttle.sw\(n * 2 + 1)"), ControlID(rawValue: "throttle.sw\(n * 2 + 2)"), "SW\(n * 2 + 1)·\(n * 2 + 2)", state, height: 62, width: 36).at(76 + CGFloat(n) * 50, 410)
            }
            Dial("throttle.rty3", "3", state).at(236, 402)
            Dial("throttle.rty4", "4", state).at(294, 402)
            ForEach(1...4, id: \.self) { n in
                Rocker(ControlID(rawValue: "throttle.tgl\(n).up"), ControlID(rawValue: "throttle.tgl\(n).down"), "TGL\(n)", state, height: 62, width: 24).at(314 + CGFloat(n) * 32, 410)
            }
            ModeSwitch(state: state).at(250, 492)
        }
    }
}

// MARK: the pieces

private func describe(_ id: ControlID) -> String { Control.byID[id].map { "\($0.name). \($0.place)" } ?? id.rawValue }

/// In steps of one percent: the sensors never stand quite still, and a panel whose values are the same is not drawn again.
private func shown(_ value: Double) -> Double { (value * 100).rounded() / 100 }
private func percent(_ value: Double) -> String { "\(Int((value * 100).rounded())) %" }
private func isOn(_ state: ControlState, _ id: ControlID) -> Bool { state[id] ?? 0 > 0.5 }

private extension Shape {
    /// Raised plastic; lit from inside while it is pressed.
    func cap(_ on: Bool, _ colours: [Color] = Theme.shell) -> some View {
        fill(on ? AnyShapeStyle(Theme.pressed) : AnyShapeStyle(Theme.gradient(colours)))
            .overlay { stroke(on ? Color.white.opacity(0.6) : Theme.edge, lineWidth: 1) }
            .shadow(color: on ? Theme.pressed.opacity(0.9) : .black.opacity(0.35), radius: on ? 9 : 2, y: on ? 0 : 1.5)
    }
}

private struct Name: View {
    let text: String, on: Bool
    init(_ text: String, _ on: Bool = false) { (self.text, self.on) = (text, on) }
    var body: some View { Text(text).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(on ? Color.black.opacity(0.85) : .white.opacity(0.82)).lineLimit(1).fixedSize() }
}

/// A round button.
private struct Knob: View, Equatable {
    let id: ControlID, title: String, on: Bool
    init(_ id: ControlID, _ title: String, _ state: ControlState) { (self.id, self.title, on) = (id, title, isOn(state, id)) }
    var body: some View {
        Circle().cap(on).frame(width: 32, height: 32).overlay { Name(title, on) }
            .help(describe(id)).accessibilityElement().accessibilityLabel(describe(id)).accessibilityValue(on ? "on" : "off")
    }
}

/// A button that cannot be seen from here, by its name.
private struct Chip: View, Equatable {
    let id: ControlID, title: String, on: Bool
    init(_ id: ControlID, _ title: String, _ state: ControlState) { (self.id, self.title, on) = (id, title, isOn(state, id)) }
    var body: some View {
        Capsule().cap(on).frame(width: 58, height: 26).overlay { Name(title, on) }
            .help(describe(id)).accessibilityElement().accessibilityLabel(describe(id)).accessibilityValue(on ? "on" : "off")
    }
}

/// Four ways; its cap leans the way it is pushed.
private struct Hat: View, Equatable {
    let id: String, title: String, isSilver: Bool
    /// Up, right, down, left.
    let held: [Bool]
    init(_ id: String, _ title: String, _ state: ControlState, isSilver: Bool = false) {
        (self.id, self.title, self.isSilver) = (id, title, isSilver)
        held = ["up", "right", "down", "left"].map { isOn(state, ControlID(rawValue: "\(id).\($0)")) }
    }
    var body: some View {
        let any = held.contains(true)
        ZStack {
            Circle().fill(Theme.well).overlay { Circle().stroke(Theme.edge, lineWidth: 1) }
            ForEach(0..<4, id: \.self) { n in
                Image(systemName: "arrowtriangle.up.fill").font(.system(size: 8)).foregroundStyle(held[n] ? Theme.pressed : .white.opacity(0.4)).offset(y: -23).rotationEffect(.degrees(Double(n) * 90))
            }
            Circle().cap(any, isSilver ? [Color(white: 0.86), Color(white: 0.60)] : Theme.shell).frame(width: 34, height: 34)
                .overlay { Name(title, any || isSilver) }
                .offset(x: (held[1] ? 5 : 0) - (held[3] ? 5 : 0), y: (held[2] ? 5 : 0) - (held[0] ? 5 : 0))
        }
        .frame(width: 58, height: 58)
        .help(describe(ControlID(rawValue: id + ".up")))
        .accessibilityElement().accessibilityLabel(Control.byID[ControlID(rawValue: id + ".up")]?.place ?? id)
        .accessibilityValue(zip(["up", "right", "down", "left"], held).filter(\.1).map(\.0).joined(separator: " "))
    }
}

/// A small stick for the thumb, that can also be pressed.
private struct ThumbStick: View, Equatable {
    let id: ControlID, title: String, x: Double, y: Double, on: Bool
    init(_ x: ControlID, _ y: ControlID, press: ControlID, _ title: String, _ state: ControlState) { (id, self.title, self.x, self.y, on) = (x, title, state[x] ?? 0, state[y] ?? 0, isOn(state, press)) }
    var body: some View {
        let isMoved = abs(x) > 0.05 || abs(y) > 0.05
        ZStack {
            Circle().fill(Theme.well).overlay { Circle().stroke(isMoved ? Theme.axis : Theme.edge, lineWidth: isMoved ? 2 : 1) }
            Circle().cap(on).frame(width: 34, height: 34).overlay { if title.isEmpty { Circle().fill(isMoved ? Theme.axis : .white.opacity(0.5)).frame(width: 7, height: 7) } else { Name(title, on) } }
                .offset(x: x * 13, y: y * 13)
        }
        .frame(width: 62, height: 62)
        .help(describe(id)).accessibilityElement().accessibilityLabel(describe(id)).accessibilityValue("\(percent(x)), \(percent(y))")
    }
}

/// A switch with two ends that springs back, or stays.
private struct Rocker: View, Equatable {
    let up: ControlID, title: String, isUp: Bool, isDown: Bool, height: CGFloat, width: CGFloat
    init(_ up: ControlID, _ down: ControlID, _ title: String, _ state: ControlState, height: CGFloat, width: CGFloat = 26) {
        (self.up, self.title, isUp, isDown, self.height, self.width) = (up, title, isOn(state, up), isOn(state, down), height, width)
    }
    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(Theme.well).overlay { RoundedRectangle(cornerRadius: 8).stroke(Theme.edge, lineWidth: 1) }
                VStack(spacing: 2) { half(isUp, "chevron.up"); half(isDown, "chevron.down") }.padding(3)
            }
            .frame(width: width, height: height)
            Text(title).font(.system(size: 10, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.7)).fixedSize()
        }
        .help(describe(up)).accessibilityElement().accessibilityLabel(describe(up)).accessibilityValue(isUp ? "up" : isDown ? "down" : "off")
    }
    private func half(_ on: Bool, _ icon: String) -> some View {
        RoundedRectangle(cornerRadius: 5).cap(on).overlay { Image(systemName: icon).font(.system(size: 9, weight: .bold)).foregroundStyle(on ? Color.black.opacity(0.8) : .white.opacity(0.55)) }
    }
}

/// A wheel that stays where it is turned to, some with a button in the middle.
private struct Dial: View, Equatable {
    let id: ControlID, title: String, value: Double, on: Bool, hasButton: Bool
    init(_ id: ControlID, press: ControlID? = nil, _ title: String, _ state: ControlState) { (self.id, self.title, value, on, hasButton) = (id, title, state[id] ?? 0, press.map { isOn(state, $0) } ?? false, press != nil) }
    var body: some View {
        ZStack {
            Circle().trim(from: 0, to: 0.75).stroke(Theme.well, style: .init(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: 0.75 * max(value, 0.004)).stroke(Theme.axis, style: .init(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(135))
            Circle().cap(on).padding(8).overlay { Name(title, on) }
            Capsule().fill(on ? Color.black.opacity(0.6) : Theme.axis).frame(width: 2.5, height: 6).offset(y: -13).rotationEffect(.degrees(-135 + 270 * value))
        }
        .frame(width: 52, height: 52)
        .help(describe(id) + (hasButton ? ", with button \(title)" : "")).accessibilityElement().accessibilityLabel(describe(id)).accessibilityValue(percent(value) + (on ? ", pressed" : ""))
    }
}

/// One of the two big levers in its slot.
private struct Lever: View, Equatable {
    let id: ControlID, title: String, value: Double
    init(_ id: ControlID, _ title: String, _ state: ControlState) { (self.id, self.title, value) = (id, title, state[id] ?? 0) }
    private let way: CGFloat = 200
    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .bottom) {
                Capsule().fill(Theme.well).overlay { Capsule().stroke(Theme.edge, lineWidth: 1) }.frame(width: 12)
                Capsule().fill(Theme.axis).frame(width: 6, height: 20 + value * (way - 6)).padding(.bottom, 3).shadow(color: Theme.axis.opacity(0.6), radius: 5)
                RoundedRectangle(cornerRadius: 10).cap(false, [Color(.sRGB, red: 0.36, green: 0.41, blue: 0.55), Color(.sRGB, red: 0.17, green: 0.20, blue: 0.31)]).frame(width: 52, height: 40)
                    .overlay { VStack(spacing: 5) { ForEach(0..<3, id: \.self) { _ in Capsule().fill(.black.opacity(0.35)).frame(width: 30, height: 2.5) } } }
                    .offset(y: -value * (way - 8))
            }
            .frame(width: 56, height: way + 32)
            VStack(spacing: 1) {
                Text(percent(value)).font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(.white)
                Text(title).font(.system(size: 10, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.7))
            }
        }
        .help(describe(id)).accessibilityElement().accessibilityLabel(describe(id)).accessibilityValue(percent(value))
    }
}

private struct ModeSwitch: View {
    let state: ControlState
    var body: some View {
        HStack(spacing: 3) {
            Name("Mode").padding(.horizontal, 8)
            ForEach(["m1", "m2", "s1"], id: \.self) { way in
                let id = ControlID(rawValue: "throttle.mode.\(way)"), on = isOn(state, id)
                RoundedRectangle(cornerRadius: 7).fill(on ? Theme.pressed : .clear).frame(width: 40, height: 24).overlay { Name(way.uppercased(), on) }
                    .help(describe(id)).accessibilityElement().accessibilityLabel(describe(id)).accessibilityValue(on ? "on" : "off")
            }
        }
        .padding(3).background(Theme.well, in: .rect(cornerRadius: 10))
    }
}

/// An axis that springs back to the middle.
private struct Meter: View, Equatable {
    let id: ControlID, title: String, value: Double
    init(_ id: ControlID, _ title: String, _ state: ControlState) { (self.id, self.title, value) = (id, title, state[id] ?? 0) }
    var body: some View {
        let half = 48.0
        VStack(spacing: 5) {
            ZStack {
                Capsule().fill(Theme.well)
                Capsule().fill(Theme.axis).frame(width: max(abs(value) * half, 4)).offset(x: value * half / 2)
                Rectangle().fill(.white.opacity(0.5)).frame(width: 1, height: 12)
            }
            .frame(width: half * 2, height: 6)
            HStack { Text(title).foregroundStyle(.white.opacity(0.7)); Spacer(minLength: 2); Text(percent(value)).monospacedDigit() }.font(.system(size: 10, weight: .medium, design: .rounded)).frame(width: half * 2 + 6).lineLimit(1)
        }
        .help(describe(id)).accessibilityElement().accessibilityLabel(describe(id)).accessibilityValue(percent(value))
    }
}
