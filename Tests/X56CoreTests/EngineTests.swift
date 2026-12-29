import Testing
@testable import X56Core

private func key(_ name: String) -> Key { Key(name: name)! }
private func combo(_ text: String) -> KeyCombo { try! KeyCombo(text) }
private func engine(_ bindings: Binding..., axes: [ControlID: AxisTuning] = [:]) -> Engine { Engine(profile: Profile(name: "t", axes: axes, bindings: bindings)) }

struct EngineTests {
    @Test func aKeyIsHeldAsLongAsTheButton() {
        var e = engine(Binding(control: "stick.trigger", action: .key(combo("space"))))
        #expect(e.handle(["stick.trigger": 0], now: 0) == [])
        #expect(e.handle(["stick.trigger": 1], now: 0.01) == [.keyDown(key("space"))])
        #expect(e.handle(["stick.trigger": 1], now: 0.02) == [])
        #expect(e.handle(["stick.trigger": 0], now: 0.03) == [.keyUp(key("space"))])
    }
    @Test func aCombinationGoesDownInOrderAndUpBackwards() {
        var e = engine(Binding(control: "stick.a", action: .key(combo("cmd+shift+z"))))
        _ = e.handle(["stick.a": 0], now: 0)
        #expect(e.handle(["stick.a": 1], now: 0.1) == [.keyDown(key("cmd")), .keyDown(key("shift")), .keyDown(key("z"))])
        #expect(e.handle(["stick.a": 0], now: 0.2) == [.keyUp(key("z")), .keyUp(key("shift")), .keyUp(key("cmd"))])
    }
    @Test func aSwitchThatIsAlreadyOnDoesNotFire() {
        var e = engine(Binding(control: "throttle.tgl1.up", action: .key(combo("g"))))
        #expect(e.handle(["throttle.tgl1.up": 1], now: 0) == [])
        #expect(e.handle(["throttle.tgl1.up": 0], now: 1) == [])
        #expect(e.handle(["throttle.tgl1.up": 1], now: 2) == [.keyDown(key("g"))])
    }
    @Test func aTapIsShortHoweverLongTheButtonIsHeld() {
        var e = engine(Binding(control: "stick.a", action: .key(combo("a")), press: .tap))
        _ = e.handle(["stick.a": 0], now: 0)
        #expect(e.handle(["stick.a": 1], now: 1) == [.keyDown(key("a"))])
        #expect(e.needsTicks)
        #expect(e.tick(now: 1.02) == [])
        #expect(e.tick(now: 1.06) == [.keyUp(key("a"))])
        #expect(!e.needsTicks)
        #expect(e.handle(["stick.a": 0], now: 2) == [])
    }
    @Test func toggleStaysOnUntilTheNextPress() {
        var e = engine(Binding(control: "stick.a", action: .mouseButton(.right), press: .toggle))
        var out: [Command] = []
        for (n, v) in [0.0, 1, 0, 1, 0].enumerated() { out += e.handle(["stick.a": v], now: Double(n)) }
        #expect(out == [.mouseDown(.right), .mouseUp(.right)])
    }
    @Test func anAxisPressesAtItsThresholdWithoutChatter() {
        var e = engine(Binding(control: "stick.x", end: .minus, action: .key(combo("a")), threshold: 0.6), axes: ["stick.x": AxisTuning(deadZone: 0)])
        _ = e.handle(["stick.x": 0], now: 0)
        #expect(e.handle(["stick.x": 0.9], now: 1) == [])
        #expect(e.handle(["stick.x": -0.59], now: 2) == [])
        #expect(e.handle(["stick.x": -0.61], now: 3) == [.keyDown(key("a"))])
        #expect(e.handle(["stick.x": -0.58], now: 4) == [])
        #expect(e.handle(["stick.x": -0.5], now: 5) == [.keyUp(key("a"))])
    }
    @Test func aLeverCanPressAtItsLowerEnd() {
        var e = engine(Binding(control: "throttle.lever1", end: .minus, action: .key(combo("x")), threshold: 0.9))
        _ = e.handle(["throttle.lever1": 0.5], now: 0)
        #expect(e.handle(["throttle.lever1": 0.05], now: 1) == [.keyDown(key("x"))])
    }
    @Test func aSharedKeyGoesUpWithTheLastControl() {
        var e = engine(Binding(control: "stick.a", action: .key(combo("shift"))), Binding(control: "stick.b", action: .key(combo("shift+b"))))
        _ = e.handle(["stick.a": 0, "stick.b": 0], now: 0)
        #expect(e.handle(["stick.a": 1, "stick.b": 0], now: 1) == [.keyDown(key("shift"))])
        #expect(e.handle(["stick.a": 1, "stick.b": 1], now: 2) == [.keyDown(key("b"))])
        #expect(e.handle(["stick.a": 0, "stick.b": 1], now: 3) == [])
        #expect(e.handle(["stick.a": 0, "stick.b": 0], now: 4) == [.keyUp(key("b")), .keyUp(key("shift"))])
    }
    @Test func unpluggingAndSwitchingLetGo() {
        let b = Binding(control: "stick.a", action: .key(combo("w")))
        var e = engine(b)
        _ = e.handle(["stick.a": 0], now: 0); _ = e.handle(["stick.a": 1], now: 1)
        #expect(e.handle([:], now: 2) == [.keyUp(key("w"))])
        #expect(e.handle(["stick.a": 1], now: 3) == [])          // plugged in again with the button down
        _ = e.handle(["stick.a": 0], now: 4); _ = e.handle(["stick.a": 1], now: 5)
        #expect(e.load(.empty) == [.keyUp(key("w"))])
        #expect(e.releaseAll() == [])
    }
    @Test func aThumbStickMovesThePointerAtItsSpeed() {
        var e = engine(Binding(control: "stick.thumb.x", action: .mouseMove(.right, speed: 1000)), Binding(control: "stick.thumb.y", action: .mouseMove(.down, speed: 1000)))
        _ = e.handle(["stick.thumb.x": 0, "stick.thumb.y": 0], now: 0)
        #expect(!e.needsTicks)
        _ = e.handle(["stick.thumb.x": 1, "stick.thumb.y": -1], now: 0)
        var x = 0, y = 0
        for n in 1...100 { for case .mouseMove(let dx, let dy) in e.tick(now: Double(n) / 100) { x += dx; y += dy } }
        #expect((998...1000).contains(x) && (-1000 ... -998).contains(y))
        _ = e.handle(["stick.thumb.x": 0, "stick.thumb.y": 0], now: 1.01)
        #expect(!e.needsTicks)
    }
    @Test func halfAnAxisMovesOneWayOnly() {
        var e = engine(Binding(control: "stick.x", end: .minus, action: .scroll(.up, speed: 100)))
        _ = e.handle(["stick.x": 0], now: 0)
        _ = e.handle(["stick.x": 1], now: 0.01)
        #expect(!e.needsTicks)
        _ = e.handle(["stick.x": -1], now: 0.02)
        #expect(e.tick(now: 0.07) == [.scroll(dx: 0, dy: 5)])
    }
    @Test func aDialScrollsByItsMovementAndNotByItsPlace() {
        var e = engine(Binding(control: "throttle.rty3", action: .scroll(.down, speed: 100)))
        #expect(e.handle(["throttle.rty3": 0.8], now: 0) == [])
        #expect(e.handle(["throttle.rty3": 0.808], now: 1) == [])            // trembles
        #expect(e.handle(["throttle.rty3": 0.792], now: 2) == [])
        #expect(e.handle(["throttle.rty3": 0.6], now: 3) == [.scroll(dx: 0, dy: 18)])
        #expect(!e.needsTicks)
    }
    @Test func aShortPushOfAWheelButtonIsOneLine() {
        var e = engine(Binding(control: "throttle.scroll.forward", action: .scroll(.up, speed: 10)))
        _ = e.handle(["throttle.scroll.forward": 0], now: 0)
        #expect(e.handle(["throttle.scroll.forward": 1], now: 1) == [.scroll(dx: 0, dy: 1)])
        #expect(e.handle(["throttle.scroll.forward": 0], now: 1.02) == [])
    }
}

struct LearnerTests {
    @Test func aSwitchThatIsOnIsNotTheAnswer() {
        var l = Learner(["stick.mode.m1": 1, "stick.trigger": 0, "stick.x": 0.01])
        #expect(l.feed(["stick.mode.m1": 1, "stick.trigger": 0, "stick.x": 0.05]) == nil)
        #expect(l.feed(["stick.mode.m1": 1, "stick.trigger": 1, "stick.x": 0.7]) == .init(control: "stick.trigger", end: nil))
    }
    @Test func axesTellTheirEnd() {
        var l = Learner(["stick.x": 0, "stick.y": 0, "throttle.lever1": 1])
        #expect(l.feed(["stick.x": -0.8, "stick.y": 0.6, "throttle.lever1": 1]) == .init(control: "stick.x", end: .minus))
        #expect(l.feed(["stick.x": 0, "stick.y": 0, "throttle.lever1": 0.7]) == .init(control: "throttle.lever1", end: .minus))
    }
    @Test func aSwitchTurnedOffCountsWhenItComesOnAgain() {
        var l = Learner(["throttle.sw1": 1])
        #expect(l.feed(["throttle.sw1": 0]) == nil)
        #expect(l.feed(["throttle.sw1": 1])?.control == "throttle.sw1")
    }
    @Test func aDevicePluggedInMeanwhileIsNotAnAnswer() {
        var l = Learner([:])
        #expect(l.feed(["stick.mode.m1": 1, "throttle.lever1": 1]) == nil)
    }
}
