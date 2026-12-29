/// Finds out which control a hand has just moved, among switches that are on all the time and levers that tremble.
public struct Learner: Sendable {
    public struct Found: Equatable, Sendable {
        public let control: ControlID
        /// For an axis: the end it was moved towards.
        public let end: End?
    }
    private var still: ControlState

    public init(_ controls: ControlState) { still = controls }

    public mutating func feed(_ controls: ControlState) -> Found? {
        var axis: (Found, Double)?
        for control in Control.all {
            guard let value = controls[control.id] else { still[control.id] = nil; continue }
            guard let before = still[control.id] else { still[control.id] = value; continue }
            let way = value - before
            switch control.kind {
            case .button:
                if way > 0.5 { return Found(control: control.id, end: nil) }
                if way < -0.5 { still[control.id] = value }       // a switch that was on may be the one that is meant next time
            case .centred, .resting:
                let far = control.kind == .centred ? 0.5 : 0.25
                // Of a stick that is pushed at an angle, the axis that went further is meant.
                if abs(way) >= far, abs(way) / far > axis?.1 ?? 0 { axis = (Found(control: control.id, end: way > 0 ? .plus : .minus), abs(way) / far) }
            }
        }
        return axis?.0
    }
}
