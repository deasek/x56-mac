/// A colour of the lights in a device. In files: `#FF8000`.
public struct LightColour: Hashable, Sendable {
    public var red, green, blue: UInt8
    public init(red: UInt8, green: UInt8, blue: UInt8) { (self.red, self.green, self.blue) = (red, green, blue) }
    public init?(hex: String) {
        let digits = hex.hasPrefix("#") ? hex.dropFirst() : hex[...]
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let n = UInt32(digits, radix: 16) else { return nil }
        self.init(red: UInt8(n >> 16 & 255), green: UInt8(n >> 8 & 255), blue: UInt8(n & 255))
    }
    public var hex: String {
        "#" + [red, green, blue].map { ($0 < 16 ? "0" : "") + String($0, radix: 16, uppercase: true) }.joined()
    }

    /// The only report this program ever sends: feature report 9, the colour that is shown now. It is not saved in the device.
    /// Report 1 (save to the memory of the device) and report 11 (calibration of the axes) must never be sent; that is why the sending code takes a `LightColour` and not bytes.
    public static let reportID: UInt8 = 9
    public var report: [UInt8] { [Self.reportID, 0, 3, red, green, blue] + [UInt8](repeating: 0, count: 58) }
}

extension LightColour: Codable {
    public init(from decoder: any Decoder) throws {
        let box = try decoder.singleValueContainer()
        let text = try box.decode(String.self)
        guard let colour = LightColour(hex: text) else { throw DecodingError.dataCorruptedError(in: box, debugDescription: "“\(text)” is not a colour like #FF8000") }
        self = colour
    }
    public func encode(to encoder: any Encoder) throws {
        var box = encoder.singleValueContainer()
        try box.encode(hex)
    }
}
