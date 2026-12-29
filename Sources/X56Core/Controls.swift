/// The two halves of an X-56. They are separate USB devices.
public enum Device: String, CaseIterable, Codable, Sendable, Identifiable {
    case stick, throttle
    public var id: String { rawValue }
    public static let vendorID = 0x0738
    public var productID: Int { self == .stick ? 0x2221 : 0xA221 }
    public var title: String { self == .stick ? "Stick" : "Throttle" }
    public init?(vendorID: Int, productID: Int) {
        guard vendorID == Self.vendorID, let match = Self.allCases.first(where: { $0.productID == productID }) else { return nil }
        self = match
    }
}

/// The stable name of a control, as it is written in profile files: `stick.trigger`, `throttle.lever1`.
public struct ControlID: RawRepresentable, Hashable, Sendable, CodingKeyRepresentable, ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public var description: String { rawValue }
}

extension ControlID: Codable {
    /// A name nobody knows is an error, so that a typing mistake in a file does not become a binding that silently does nothing.
    public init(from decoder: any Decoder) throws {
        let box = try decoder.singleValueContainer()
        let name = try box.decode(String.self)
        guard Control.byID[ControlID(rawValue: name)] != nil else {
            throw DecodingError.dataCorruptedError(in: box, debugDescription: "There is no control called “\(name)”")
        }
        rawValue = name
    }
    public func encode(to encoder: any Encoder) throws {
        var box = encoder.singleValueContainer()
        try box.encode(rawValue)
    }
}

/// One thing on the device that a hand can move.
public struct Control: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// 0 or 1.
        case button
        /// Springs back to the middle: -1...1.
        case centred
        /// Stays where it is left (levers and dials): 0...1.
        case resting
    }
    public let id: ControlID
    public let device: Device
    public let kind: Kind
    public let name: String
    /// Where it sits on the device.
    public let place: String
    /// The names of the two ends of an axis.
    public let minus: String
    public let plus: String
    /// True when the plus end points down or back, so that it moves a pointer down and not to the right.
    public let isVertical: Bool

    public var isAxis: Bool { kind != .button }
    public var fullName: String { "\(device.title): \(name)" }
}

extension Control {
    private static func button(_ device: Device, _ id: String, _ name: String, _ place: String) -> Control {
        Control(id: ControlID(rawValue: "\(device.rawValue).\(id)"), device: device, kind: .button, name: name, place: place, minus: "", plus: "", isVertical: false)
    }
    private static func axis(_ device: Device, _ id: String, _ kind: Kind, _ name: String, _ place: String, _ minus: String, _ plus: String, vertical: Bool = false) -> Control {
        Control(id: ControlID(rawValue: "\(device.rawValue).\(id)"), device: device, kind: kind, name: name, place: place, minus: minus, plus: plus, isVertical: vertical)
    }
    private static func hat(_ device: Device, _ id: String, _ name: String, _ place: String) -> [Control] {
        ["up", "right", "down", "left"].map { button(device, "\(id).\($0)", "\(name) \($0)", place) }
    }

    /// The buttons of the stick in the order of the bits in its report.
    static let stickButtons: [Control] = [
        button(.stick, "trigger", "Trigger", "Front of the grip, index finger"),
        button(.stick, "a", "Button A", "Head of the grip, between the view hat and H1"),
        button(.stick, "b", "Button B", "Right side of the head"),
        button(.stick, "c", "Button C", "Press on the thumb stick of the grip"),
        button(.stick, "d", "Button D", "Low on the front of the grip, little finger"),
        button(.stick, "pinky", "Pinky lever", "Lever at the foot of the grip, little finger"),
    ] + hat(.stick, "h1", "Hat H1", "Head of the grip, upper right")
        + hat(.stick, "h2", "Hat H2", "Head of the grip, below H1")
        + modes(.stick)

    static let stickView: [Control] = hat(.stick, "pov", "View hat", "Head of the grip, upper left, silver")

    /// The buttons of the throttle in the order of the bits in its report.
    static let throttleButtons: [Control] = [
        button(.throttle, "e", "Button E", "Thumb side of the right lever"),
        button(.throttle, "f", "Button F", "In the middle of wheel F"),
        button(.throttle, "g", "Button G", "In the middle of wheel G"),
        button(.throttle, "i", "Button I", "Thumb side of the right lever"),
        button(.throttle, "h", "Button H", "Thumb side of the right lever"),
    ] + (1...6).map { button(.throttle, "sw\($0)", "SW\($0)", "Base, wide switches on the left, \($0 % 2 == 1 ? "pushed up" : "pushed down")") }
        + (1...4).flatMap { n in
            ["up", "down"].map { button(.throttle, "tgl\(n).\($0)", "TGL\(n) \($0)", "Base, small switches on the right, number \(n)") }
        }
        + hat(.throttle, "h3", "Hat H3", "Thumb side of the right lever")
        + hat(.throttle, "h4", "Hat H4", "Thumb side of the right lever")
        + [
            button(.throttle, "k1.up", "K1 up", "Switch K1 on the levers"),
            button(.throttle, "k1.down", "K1 down", "Switch K1 on the levers"),
            button(.throttle, "scroll.forward", "Scroll wheel forward", "Small wheel on the levers"),
            button(.throttle, "scroll.back", "Scroll wheel back", "Small wheel on the levers"),
            button(.throttle, "thumb.press", "Thumb stick press", "Thumb side of the right lever"),
            button(.throttle, "sld", "Slider SLD", "Two-position slider next to wheel G"),
        ] + modes(.throttle)

    /// One rotary switch on the throttle; both devices report it.
    private static func modes(_ device: Device) -> [Control] {
        ["M1", "M2", "S1"].map { button(device, "mode.\($0.lowercased())", "Mode \($0)", "Mode switch on the base of the throttle") }
    }

    static let axes: [Control] = [
        axis(.stick, "x", .centred, "Stick left/right", "The whole grip", "left", "right"),
        axis(.stick, "y", .centred, "Stick forward/back", "The whole grip", "forward", "back", vertical: true),
        axis(.stick, "twist", .centred, "Twist", "The whole grip, turned", "left", "right"),
        axis(.stick, "thumb.x", .centred, "Thumb stick left/right", "Left side of the grip", "left", "right"),
        axis(.stick, "thumb.y", .centred, "Thumb stick up/down", "Left side of the grip", "up", "down", vertical: true),
        axis(.throttle, "lever1", .resting, "Left lever", "The two big levers", "back", "forward"),
        axis(.throttle, "lever2", .resting, "Right lever", "The two big levers", "back", "forward"),
        axis(.throttle, "thumb.x", .centred, "Thumb stick left/right", "Thumb side of the right lever", "left", "right"),
        axis(.throttle, "thumb.y", .centred, "Thumb stick up/down", "Thumb side of the right lever", "up", "down", vertical: true),
        axis(.throttle, "rty1", .resting, "Wheel F (RTY1)", "Upper wheel on the right lever", "low", "high"),
        axis(.throttle, "rty2", .resting, "Wheel G (RTY2)", "Lower wheel on the right lever", "low", "high"),
        axis(.throttle, "rty3", .resting, "Dial RTY3", "Base, left dial", "low", "high"),
        axis(.throttle, "rty4", .resting, "Dial RTY4", "Base, right dial", "low", "high"),
    ]

    public static let all: [Control] = axes.filter { $0.device == .stick } + stickView + stickButtons + axes.filter { $0.device == .throttle } + throttleButtons
    public static let byID: [ControlID: Control] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}

/// Where every known control stands. A control of a device that is not plugged in is missing.
public typealias ControlState = [ControlID: Double]
