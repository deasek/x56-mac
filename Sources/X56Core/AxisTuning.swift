import Foundation

/// How an axis answers the hand: what is ignored, where it counts as fully moved, and how it bends in between.
public struct AxisTuning: Hashable, Sendable, Codable {
    /// Part of the way that does nothing, 0...0.5: around the middle, or at the low end of a lever.
    public var deadZone: Double
    /// Part of the way at which the axis already counts as fully moved, 0.5...1.
    public var full: Double
    /// -1...1. Above zero the axis begins gently and gets quick at the end, below zero the other way round.
    public var curve: Double
    public var invert: Bool

    public init(deadZone: Double = 0.05, full: Double = 1, curve: Double = 0, invert: Bool = false) {
        self.deadZone = deadZone.clamped(0, 0.5)
        self.full = full.clamped(0.5, 1)
        self.curve = curve.clamped(-1, 1)
        self.invert = invert
    }

    /// Hands shake on a stick; a lever stays where it is and needs no dead zone.
    public static func standard(for kind: Control.Kind) -> AxisTuning { AxisTuning(deadZone: kind == .centred ? 0.05 : 0) }

    enum CodingKeys: String, CodingKey { case deadZone, full, curve, invert }
    /// Everything may be left out of a file, and everything is brought into its range.
    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            deadZone: try box.decodeIfPresent(Double.self, forKey: .deadZone) ?? 0.05,
            full: try box.decodeIfPresent(Double.self, forKey: .full) ?? 1,
            curve: try box.decodeIfPresent(Double.self, forKey: .curve) ?? 0,
            invert: try box.decodeIfPresent(Bool.self, forKey: .invert) ?? false)
    }

    public func apply(_ value: Double, kind: Control.Kind) -> Double {
        switch kind {
        case .button: return value
        case .resting: return shape((invert ? 1 - value : value).clamped(0, 1))
        case .centred:
            let v = (invert ? -value : value).clamped(-1, 1)
            return v < 0 ? -shape(-v) : shape(v)
        }
    }

    /// 0...1 to 0...1; never goes back, and both ends stay where they are.
    func shape(_ x: Double) -> Double {
        let t = ((x - deadZone) / max(full - deadZone, 0.05)).clamped(0, 1)
        return curve >= 0 ? bend(t, curve) : 1 - bend(1 - t, -curve)
    }
    private func bend(_ t: Double, _ c: Double) -> Double { t * (1 - c) + t * t * t * c }
}

extension Double {
    public func clamped(_ low: Double, _ high: Double) -> Double { isNaN ? low : Swift.min(Swift.max(self, low), high) }
}
