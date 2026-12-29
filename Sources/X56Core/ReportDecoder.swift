/// Turns the raw input reports of the X-56 into values. The layout follows the report descriptors of the devices.
public enum ReportDecoder {
    public static func decode(_ device: Device, _ bytes: [UInt8]) -> ControlState? {
        switch device {
        case .stick: stick(bytes)
        case .throttle: throttle(bytes)
        }
    }

    /// 11 bytes: X 16, Y 16, twist 12, hat 4, 17 buttons, 7 unused, thumb stick 8 + 8.
    static func stick(_ b: [UInt8]) -> ControlState? {
        guard b.count >= 11 else { return nil }
        var state = ControlState(minimumCapacity: 32)
        state["stick.x"] = centred(bits(b, 0, 16), 65535)
        state["stick.y"] = centred(bits(b, 16, 16), 65535)
        state["stick.twist"] = centred(bits(b, 32, 12), 4095)
        state["stick.thumb.x"] = centred(bits(b, 72, 8), 255)
        state["stick.thumb.y"] = centred(bits(b, 80, 8), 255)
        // 1 is up, then clockwise in steps of 45 degrees; anything else is the middle. A diagonal holds two directions.
        let hat = bits(b, 44, 4)
        for (n, control) in Control.stickView.enumerated() {
            let straight = n * 2 + 1
            let near = [straight, straight == 1 ? 8 : straight - 1, straight + 1]
            state[control.id] = near.contains(hat) ? 1 : 0
        }
        for (n, control) in Control.stickButtons.enumerated() { state[control.id] = Double(bits(b, 48 + n, 1)) }
        return state
    }

    /// 13 bytes: levers 10 + 10, 36 buttons, then Z, Rx, Rz, Ry, slider and dial with 8 bits each.
    static func throttle(_ b: [UInt8]) -> ControlState? {
        guard b.count >= 13 else { return nil }
        var state = ControlState(minimumCapacity: 48)
        // A lever sends its highest number when it is pulled back.
        state["throttle.lever1"] = 1 - Double(bits(b, 0, 10)) / 1023
        state["throttle.lever2"] = 1 - Double(bits(b, 10, 10)) / 1023
        for (n, control) in Control.throttleButtons.enumerated() { state[control.id] = Double(bits(b, 20 + n, 1)) }
        state["throttle.rty1"] = Double(b[7]) / 255
        state["throttle.thumb.x"] = centred(Int(b[8]), 255)
        state["throttle.rty2"] = Double(b[9]) / 255
        state["throttle.thumb.y"] = centred(Int(b[10]), 255)
        state["throttle.rty4"] = Double(b[11]) / 255
        state["throttle.rty3"] = Double(b[12]) / 255
        return state
    }

    private static func centred(_ raw: Int, _ top: Int) -> Double { Double(raw) / Double(top) * 2 - 1 }

    /// HID packs its fields from the lowest bit of the first byte upwards.
    static func bits(_ b: [UInt8], _ start: Int, _ count: Int) -> Int {
        (0..<count).reduce(0) { sum, n in
            let at = start + n
            return sum | Int(b[at >> 3] >> UInt8(at & 7) & 1) << n
        }
    }
}
