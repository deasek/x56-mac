/// What has to be sent to the system.
public enum Command: Equatable, Sendable {
    case keyDown(Key), keyUp(Key)
    case mouseDown(MouseButton), mouseUp(MouseButton)
    /// Whole points; y grows downwards.
    case mouseMove(dx: Int, dy: Int)
    /// Whole lines, positive: up and left.
    case scroll(dx: Int, dy: Int)
}

/// Turns the movements of the controls into keys and mouse. Knows nothing about the device or the system, so it can be tested.
///
/// Two rules keep surprises away. A control has to be seen at rest before it can press anything: a switch that was already on when the profile came does not fire. And whatever is
/// pressed is released again, whichever way the profile goes away.
public struct Engine: Sendable {
    /// Games look at the keys once per frame, so a tap has to last longer than a slow frame.
    static let tapLength = 0.05
    /// An axis lets go a little below the point where it pressed, or it would chatter there.
    static let slack = 0.08
    /// The play in which a resting lever may tremble, as part of its way.
    static let tremble = 0.012

    public private(set) var profile: Profile
    private var states: [State]
    private var keys: [Key: Int] = [:]
    private var buttons: [MouseButton: Int] = [:]
    private var lastTick: Double?

    private struct State: Sendable {
        var ready = false
        var isOn = false
        var isDown = false            // the key or button of this binding is down
        var tapEnds: Double?
        var rate = 0.0                // units per second, signed
        var rest = 0.0                // the part of a unit that is not sent yet
        var anchor: Double?
    }

    public init(profile: Profile) {
        self.profile = profile
        states = Array(repeating: State(), count: profile.bindings.count)
    }

    /// Something goes on that needs `tick` although the controls stand still.
    public var needsTicks: Bool { states.contains { $0.rate != 0 || $0.tapEnds != nil } }

    /// Another profile, or the same one after a change.
    public mutating func load(_ next: Profile) -> [Command] {
        let out = releaseAll()
        profile = next
        states = Array(repeating: State(), count: next.bindings.count)
        return out
    }

    public mutating func releaseAll() -> [Command] {
        var out: [Command] = []
        for n in states.indices {
            if states[n].isDown { release(profile.bindings[n].action, &out) }
            states[n] = State()
        }
        lastTick = nil
        return out
    }

    public mutating func handle(_ controls: ControlState, now: Double) -> [Command] {
        var out: [Command] = []
        for (n, binding) in profile.bindings.enumerated() {
            guard let control = Control.byID[binding.control], let raw = controls[binding.control] else {
                // Unplugged: let go, and start from the beginning when it comes back.
                if states[n].isDown { release(binding.action, &out) }
                states[n] = State()
                continue
            }
            let value = profile.tuned(control, raw)
            if binding.action.isPress { press(n, binding, strength(binding, control, value), now, &out) } else { move(n, binding, control, value, &out) }
        }
        return out + tick(now: now)
    }

    /// How far a control is towards the end that counts, 0...1 (below zero on the other side of the middle).
    private func strength(_ binding: Binding, _ control: Control, _ value: Double) -> Double {
        guard binding.end == .minus else { return value }
        return control.kind == .resting ? 1 - value : -value
    }

    private mutating func press(_ n: Int, _ binding: Binding, _ strength: Double, _ now: Double, _ out: inout [Command]) {
        let on = strength >= (states[n].isOn ? binding.threshold - Self.slack : binding.threshold)
        guard states[n].ready else { states[n].ready = !on; return }
        guard on != states[n].isOn else { return }
        states[n].isOn = on
        switch (binding.press, on) {
        case (.hold, _): on ? down(n, &out) : up(n, &out)
        case (.tap, true):
            up(n, &out)               // a second press during a tap is a press of its own
            down(n, &out)
            states[n].tapEnds = now + Self.tapLength
        case (.toggle, true): states[n].isDown ? up(n, &out) : down(n, &out)
        case (.tap, false), (.toggle, false): break
        }
    }

    private mutating func move(_ n: Int, _ binding: Binding, _ control: Control, _ value: Double, _ out: inout [Command]) {
        let speed = switch binding.action { case .mouseMove(_, let speed), .scroll(_, let speed): speed; default: 0.0 }
        switch control.kind {
        case .resting:
            // A lever has no middle to spring back to, so what counts is its movement and not its place.
            let before = states[n].anchor ?? value
            let way = value - before
            states[n].anchor = states[n].anchor ?? value
            guard abs(way) > Self.tremble else { return }
            let step = way - (way > 0 ? Self.tremble : -Self.tremble)
            states[n].anchor = before + step
            states[n].rest += step * speed * (binding.end == .minus ? -1 : 1)
            // Whatever is due goes out with the next tick; a rate is not needed for it.
        case .centred:
            let v = binding.end == nil ? value : max(0, strength(binding, control, value))
            if !states[n].ready { states[n].ready = abs(v) < 0.2 }
            states[n].rate = states[n].ready ? v * speed : 0
            if states[n].rate == 0 { states[n].rest = 0 }
        case .button:
            let on = value > 0.5
            guard states[n].ready else { states[n].ready = !on; return }
            // The first line of a wheel comes at once, so that a short push does something.
            if on, !states[n].isOn, case .scroll = binding.action { states[n].rest = 1 }
            states[n].isOn = on
            states[n].rate = on ? speed : 0
        }
    }

    /// Time goes on: movement of the pointer and the wheel, ends of taps.
    public mutating func tick(now: Double) -> [Command] {
        let dt = lastTick.map { (now - $0).clamped(0, 0.05) } ?? 0
        lastTick = needsTicks ? now : nil
        var out: [Command] = []
        var pointer = (x: 0, y: 0), wheel = (x: 0, y: 0)
        for (n, binding) in profile.bindings.enumerated() {
            if let end = states[n].tapEnds, now >= end { up(n, &out) }
            states[n].rest += states[n].rate * dt
            let whole = Int(states[n].rest)
            guard whole != 0 else { continue }
            states[n].rest -= Double(whole)
            switch binding.action {
            case .mouseMove(let way, _): pointer.x += Int(way.vector.x) * whole; pointer.y += Int(way.vector.y) * whole
            case .scroll(let way, _): wheel.x -= Int(way.vector.x) * whole; wheel.y -= Int(way.vector.y) * whole
            default: break
            }
        }
        if pointer != (0, 0) { out.append(.mouseMove(dx: pointer.x, dy: pointer.y)) }
        if wheel != (0, 0) { out.append(.scroll(dx: wheel.x, dy: wheel.y)) }
        return out
    }

    private mutating func down(_ n: Int, _ out: inout [Command]) {
        guard !states[n].isDown else { return }
        states[n].isDown = true
        switch profile.bindings[n].action {
        case .key(let combo): for key in combo.keys { keys[key, default: 0] += 1; if keys[key] == 1 { out.append(.keyDown(key)) } }
        case .mouseButton(let button): buttons[button, default: 0] += 1; if buttons[button] == 1 { out.append(.mouseDown(button)) }
        case .mouseMove, .scroll: break
        }
    }
    private mutating func up(_ n: Int, _ out: inout [Command]) {
        states[n].tapEnds = nil
        guard states[n].isDown else { return }
        states[n].isDown = false
        release(profile.bindings[n].action, &out)
    }
    /// Two controls may hold the same key; it goes up with the last of them.
    private mutating func release(_ action: Action, _ out: inout [Command]) {
        switch action {
        case .key(let combo): for key in combo.keys.reversed() { keys[key, default: 1] -= 1; if keys[key] == 0 { keys[key] = nil; out.append(.keyUp(key)) } }
        case .mouseButton(let button): buttons[button, default: 1] -= 1; if buttons[button] == 0 { buttons[button] = nil; out.append(.mouseUp(button)) }
        case .mouseMove, .scroll: break
        }
    }
}
