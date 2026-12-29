import Testing
@testable import X56Core

private func bytes(_ hex: String) -> [UInt8] { hex.split(separator: " ").map { UInt8($0, radix: 16)! } }

struct DecoderTests {
    /// Reports read from a real X-56 lying untouched on a desk.
    @Test func stickAtRest() throws {
        let s = try #require(ReportDecoder.decode(.stick, bytes("c1 80 79 81 fe 07 00 40 00 7f 7f")))
        for id: ControlID in ["stick.x", "stick.y", "stick.twist", "stick.thumb.x", "stick.thumb.y"] { #expect(abs(s[id]!) < 0.02, "\(id)") }
        let on = Control.all.filter { $0.kind == .button && s[$0.id] == 1 }.map(\.id)
        #expect(on == ["stick.mode.m1"])
    }
    @Test func throttleAtRest() throws {
        let s = try #require(ReportDecoder.decode(.throttle, bytes("ff ff 0f 00 00 00 20 ff 7f 6d 7f 00 ff")))
        #expect(s["throttle.lever1"] == 0)
        #expect(s["throttle.lever2"] == 0)
        #expect(abs(s["throttle.thumb.x"]!) < 0.02 && abs(s["throttle.thumb.y"]!) < 0.02)
        #expect(s["throttle.rty1"] == 1 && s["throttle.rty3"] == 1 && s["throttle.rty4"] == 0)
        #expect(Control.all.filter { $0.kind == .button && s[$0.id] == 1 }.map(\.id) == ["throttle.mode.m1"])
    }
    @Test func leversAreSeparate() throws {
        var b = bytes("ff ff 0f 00 00 00 20 ff 7f 6d 7f 00 ff")
        b[0] = 0; b[1] = 0xfc                                  // the ten bits of the left lever
        let s = try #require(ReportDecoder.decode(.throttle, b))
        #expect(s["throttle.lever1"] == 1 && s["throttle.lever2"] == 0)
    }
    @Test func everyButtonHasItsBit() throws {
        for (n, c) in Control.stickButtons.enumerated() {
            var b = [UInt8](repeating: 0, count: 11); b[6 + n / 8] = 1 << UInt8(n % 8)
            let s = try #require(ReportDecoder.decode(.stick, b))
            #expect(Control.stickButtons.filter { s[$0.id] == 1 }.map(\.id) == [c.id])
        }
        for (n, c) in Control.throttleButtons.enumerated() {
            var b = [UInt8](repeating: 0, count: 13); b[(20 + n) / 8] = 1 << UInt8((20 + n) % 8)
            let s = try #require(ReportDecoder.decode(.throttle, b))
            #expect(Control.throttleButtons.filter { s[$0.id] == 1 }.map(\.id) == [c.id])
        }
        #expect(Control.stickButtons.count == 17)
        #expect(Control.throttleButtons.count == 36)
    }
    static let hatPositions: [(UInt8, [String])] = [
        (0, []), (1, ["up"]), (2, ["up", "right"]), (3, ["right"]), (4, ["right", "down"]), (5, ["down"]),
        (6, ["down", "left"]), (7, ["left"]), (8, ["up", "left"]), (15, []),
    ]
    @Test(arguments: hatPositions)
    func hat(value: UInt8, held: [String]) throws {
        var b = [UInt8](repeating: 0, count: 11); b[5] = value << 4
        let s = try #require(ReportDecoder.decode(.stick, b))
        #expect(Set(["up", "right", "down", "left"].filter { s[ControlID(rawValue: "stick.pov.\($0)")] == 1 }) == Set(held))
    }
    @Test func shortReportsAreRefused() {
        #expect(ReportDecoder.decode(.stick, [1, 2, 3]) == nil)
        #expect(ReportDecoder.decode(.throttle, []) == nil)
    }
    @Test func aStateHoldsEveryControl() throws {
        let s = try #require(ReportDecoder.decode(.stick, [UInt8](repeating: 0, count: 11)))
        let t = try #require(ReportDecoder.decode(.throttle, [UInt8](repeating: 0, count: 13)))
        #expect(Set(s.keys).union(t.keys) == Set(Control.all.map(\.id)))
    }
    @Test func theOnlyReportEverSentIsNine() {
        let r = LightColour(red: 1, green: 2, blue: 3).report
        #expect(r.count == 64)
        #expect(Array(r.prefix(6)) == [9, 0, 3, 1, 2, 3])
        #expect(r.dropFirst(6).allSatisfy { $0 == 0 })
        #expect(LightColour(hex: "#ff8000")?.hex == "#FF8000")
        #expect(LightColour(hex: "+12345") == nil)
    }
}
