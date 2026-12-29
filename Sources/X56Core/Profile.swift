import Foundation

public enum MouseButton: String, Codable, CaseIterable, Sendable { case left, right, middle, back, forward }
public enum Direction: String, Codable, CaseIterable, Sendable {
    case left, right, up, down
    public var opposite: Direction { switch self { case .left: .right; case .right: .left; case .up: .down; case .down: .up } }
    /// Screen coordinates: y grows downwards.
    var vector: (x: Double, y: Double) { switch self { case .left: (-1, 0); case .right: (1, 0); case .up: (0, -1); case .down: (0, 1) } }
}

/// What a control does.
public enum Action: Hashable, Sendable {
    case key(KeyCombo)
    case mouseButton(MouseButton)
    /// Points per second at full deflection; for a lever or a dial, points over its whole way.
    case mouseMove(Direction, speed: Double)
    /// Lines per second at full deflection; for a lever or a dial, lines over its whole way.
    case scroll(Direction, speed: Double)

    /// It is either on or off, as a key is. The others follow how far an axis is moved.
    public var isPress: Bool { switch self { case .key, .mouseButton: true; case .mouseMove, .scroll: false } }
}

public enum PressStyle: String, Codable, CaseIterable, Sendable {
    /// Down as long as the control is.
    case hold
    /// One short press, however long the control is held.
    case tap
    /// The first press switches it on, the next one off.
    case toggle
}

/// An end of an axis.
public enum End: String, Codable, Sendable { case minus, plus }

public struct Binding: Identifiable, Sendable {
    /// Only for lists in the window; not part of the file.
    public let id = UUID()
    public var control: ControlID
    /// The end of an axis that counts. None: the whole axis, for actions that follow it both ways.
    public var end: End?
    public var action: Action
    public var press: PressStyle
    /// How far towards that end the axis has to be to count as pressed, 0.1...1.
    public var threshold: Double

    public static let standardThreshold = 0.5
    public init(control: ControlID, end: End? = nil, action: Action, press: PressStyle = .hold, threshold: Double = standardThreshold) {
        self.control = control
        self.action = action
        self.press = press
        self.threshold = threshold.clamped(0.1, 1)
        // A press needs an end to go to, a button has none.
        let isAxis = Control.byID[control]?.isAxis ?? false
        self.end = isAxis ? (action.isPress ? end ?? .plus : end) : nil
    }

    /// “Stick: Stick left/right → right”
    public var controlName: String {
        guard let c = Control.byID[control] else { return control.rawValue }
        return switch end { case nil: c.fullName; case .minus: "\(c.fullName) → \(c.minus)"; case .plus: "\(c.fullName) → \(c.plus)" }
    }
}

extension Binding: Codable {
    enum CodingKeys: String, CodingKey { case control, end, key, mouseButton, mouseMove, scroll, speed, press, threshold }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        let speed = { (standard: Double) in try box.decodeIfPresent(Double.self, forKey: .speed)?.clamped(0, 20000) ?? standard }
        let action: Action
        if let combo = try box.decodeIfPresent(KeyCombo.self, forKey: .key) { action = .key(combo) }
        else if let button = try box.decodeIfPresent(MouseButton.self, forKey: .mouseButton) { action = .mouseButton(button) }
        else if let way = try box.decodeIfPresent(Direction.self, forKey: .mouseMove) { action = .mouseMove(way, speed: try speed(900)) }
        else if let way = try box.decodeIfPresent(Direction.self, forKey: .scroll) { action = .scroll(way, speed: try speed(15)) }
        else { throw DecodingError.dataCorrupted(.init(codingPath: box.codingPath, debugDescription: "A binding needs one of: key, mouseButton, mouseMove, scroll")) }
        self.init(
            control: try box.decode(ControlID.self, forKey: .control),
            end: try box.decodeIfPresent(End.self, forKey: .end),
            action: action,
            press: try box.decodeIfPresent(PressStyle.self, forKey: .press) ?? .hold,
            threshold: try box.decodeIfPresent(Double.self, forKey: .threshold) ?? Self.standardThreshold)
    }

    /// Only what is not the usual value is written, to keep the files short.
    public func encode(to encoder: any Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(control, forKey: .control)
        try box.encodeIfPresent(end, forKey: .end)
        switch action {
        case .key(let combo): try box.encode(combo, forKey: .key)
        case .mouseButton(let button): try box.encode(button, forKey: .mouseButton)
        case .mouseMove(let way, let speed): try box.encode(way, forKey: .mouseMove); try box.encode(speed, forKey: .speed)
        case .scroll(let way, let speed): try box.encode(way, forKey: .scroll); try box.encode(speed, forKey: .speed)
        }
        guard action.isPress else { return }
        if press != .hold { try box.encode(press, forKey: .press) }
        if end != nil, threshold != Self.standardThreshold { try box.encode(threshold, forKey: .threshold) }
    }
}

public struct Lights: Hashable, Codable, Sendable {
    /// None: the colour of this device is left alone.
    public var stick: LightColour?
    public var throttle: LightColour?
    public init(stick: LightColour? = nil, throttle: LightColour? = nil) { (self.stick, self.throttle) = (stick, throttle) }
    public subscript(device: Device) -> LightColour? {
        get { device == .stick ? stick : throttle }
        set { if device == .stick { stick = newValue } else { throttle = newValue } }
    }
}

public struct Profile: Identifiable, Sendable, Codable {
    public var name: String
    /// Applications that switch to this profile when they come to the front: bundle identifiers, or names for programs without one.
    public var apps: [String]
    public var lights: Lights
    public var axes: [ControlID: AxisTuning]
    public var bindings: [Binding]
    public var id: String { name }

    public init(name: String, apps: [String] = [], lights: Lights = Lights(), axes: [ControlID: AxisTuning] = [:], bindings: [Binding] = []) {
        self.name = name; self.apps = apps; self.lights = lights; self.axes = axes; self.bindings = bindings
    }
    enum CodingKeys: String, CodingKey { case name, apps, lights, axes, bindings }
    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            name: try box.decode(String.self, forKey: .name),
            apps: try box.decodeIfPresent([String].self, forKey: .apps) ?? [],
            lights: try box.decodeIfPresent(Lights.self, forKey: .lights) ?? Lights(),
            axes: try box.decodeIfPresent([ControlID: AxisTuning].self, forKey: .axes) ?? [:],
            bindings: try box.decodeIfPresent([Binding].self, forKey: .bindings) ?? [])
        if let stranger = axes.keys.first(where: { Control.byID[$0]?.isAxis != true }) {
            throw DecodingError.dataCorruptedError(forKey: .axes, in: box, debugDescription: "There is no axis called “\(stranger)”")
        }
    }

    public func tuning(of control: Control) -> AxisTuning { axes[control.id] ?? .standard(for: control.kind) }

    /// The value of a control after the settings of its axis.
    public func tuned(_ control: Control, _ raw: Double) -> Double { control.isAxis ? tuning(of: control).apply(raw, kind: control.kind) : raw }

    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
    public init(json: Data) throws { self = try JSONDecoder().decode(Profile.self, from: json) }
}

extension Profile {
    /// Does nothing; for games that read the stick by themselves.
    public static let empty = Profile(name: "Nothing mapped")

    /// Shows what can be done, in any text editor.
    public static let textEditor = Profile(
        name: "Text editor",
        apps: ["com.apple.TextEdit"],
        bindings: [
            Binding(control: "stick.pov.up", action: .key(try! KeyCombo("up"))),
            Binding(control: "stick.pov.down", action: .key(try! KeyCombo("down"))),
            Binding(control: "stick.pov.left", action: .key(try! KeyCombo("left"))),
            Binding(control: "stick.pov.right", action: .key(try! KeyCombo("right"))),
            Binding(control: "stick.trigger", action: .key(try! KeyCombo("space"))),
            Binding(control: "stick.a", action: .key(try! KeyCombo("a"))),
            Binding(control: "stick.b", action: .key(try! KeyCombo("shift+b"))),
            Binding(control: "stick.d", action: .key(try! KeyCombo("return"))),
            Binding(control: "stick.pinky", action: .key(try! KeyCombo("shift"))),
            Binding(control: "stick.h1.left", action: .key(try! KeyCombo("cmd+z")), press: .tap),
            Binding(control: "stick.h1.right", action: .key(try! KeyCombo("cmd+shift+z")), press: .tap),
            Binding(control: "stick.h1.down", action: .key(try! KeyCombo("delete")), press: .tap),
            Binding(control: "stick.thumb.x", action: .mouseMove(.right, speed: 900)),
            Binding(control: "stick.thumb.y", action: .mouseMove(.down, speed: 900)),
            Binding(control: "stick.c", action: .mouseButton(.left)),
            Binding(control: "throttle.scroll.forward", action: .scroll(.up, speed: 15)),
            Binding(control: "throttle.scroll.back", action: .scroll(.down, speed: 15)),
        ])
}
