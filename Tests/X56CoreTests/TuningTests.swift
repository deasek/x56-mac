import Testing
@testable import X56Core

struct TuningTests {
    @Test func deadZoneAndFull() {
        let t = AxisTuning(deadZone: 0.2, full: 0.8)
        #expect(t.apply(0.2, kind: .centred) == 0)
        #expect(t.apply(-0.1, kind: .centred) == 0)
        #expect(abs(t.apply(0.5, kind: .centred) - 0.5) < 1e-9)
        #expect(t.apply(0.8, kind: .centred) == 1)
        #expect(t.apply(-1, kind: .centred) == -1)
    }
    @Test(arguments: [-1.0, -0.5, 0, 0.5, 1])
    func curveKeepsItsEndsAndNeverGoesBack(curve: Double) {
        let t = AxisTuning(deadZone: 0, curve: curve)
        #expect(t.apply(0, kind: .resting) == 0)
        #expect(abs(t.apply(1, kind: .resting) - 1) < 1e-9)
        let line = (0...200).map { t.apply(Double($0) / 200, kind: .resting) }
        #expect(zip(line, line.dropFirst()).allSatisfy { $0 <= $1 + 1e-12 })
    }
    @Test func curveBendsTheRightWay() {
        #expect(AxisTuning(deadZone: 0, curve: 0.6).apply(0.4, kind: .centred) < 0.4)
        #expect(AxisTuning(deadZone: 0, curve: -0.6).apply(0.4, kind: .centred) > 0.4)
        #expect(AxisTuning(deadZone: 0, curve: 0.6).apply(-0.4, kind: .centred) == -AxisTuning(deadZone: 0, curve: 0.6).apply(0.4, kind: .centred))
    }
    @Test func inversion() {
        let t = AxisTuning(deadZone: 0, invert: true)
        #expect(t.apply(0.3, kind: .centred) == -0.3)
        #expect(abs(t.apply(0.3, kind: .resting) - 0.7) < 1e-9)
    }
    @Test func wildNumbersAreBroughtIntoRange() {
        let t = AxisTuning(deadZone: 9, full: -3, curve: .nan)
        #expect(t == AxisTuning(deadZone: 0.5, full: 0.5, curve: -1))
        #expect((0...1).contains(t.apply(0.7, kind: .resting)))
    }
}
