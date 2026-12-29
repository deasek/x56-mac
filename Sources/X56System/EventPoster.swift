import AppKit
import ApplicationServices
import X56Core

/// Sends keys and mouse events to the system as if they came from a keyboard and a mouse. macOS allows this only to programs the user has ticked under Accessibility.
public final class EventPoster {
    /// Where the finished events go: to the system, which hands them to the application in front. Tests and `x56ctl type` put something else here.
    public var deliver: (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }

    private let source = CGEventSource(stateID: .hidSystemState)
    private var held: Set<UInt16> = []                    // modifiers that are down because of us
    private var heldButtons: [MouseButton] = []
    private var pointer: (at: CGPoint, time: TimeInterval)?
    private var lastClick: (button: MouseButton, time: TimeInterval, count: Int64)?

    public init() {
        // Without this the real keyboard and mouse go dead for a moment after each event we send.
        source?.localEventsSuppressionInterval = 0
    }

    public static var isAllowed: Bool { AXIsProcessTrusted() }
    /// Shows the question of the system, which leads to the right page of the settings.
    public static func askForPermission() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    public func post(_ commands: [Command]) {
        for command in commands {
            switch command {
            case .keyDown(let key): send(key, down: true)
            case .keyUp(let key): send(key, down: false)
            case .mouseDown(let button): click(button, down: true)
            case .mouseUp(let button): click(button, down: false)
            case .mouseMove(let dx, let dy): move(dx, dy)
            case .scroll(let dx, let dy):
                let event = CGEvent(scrollWheelEvent2Source: source, units: .line, wheelCount: 2, wheel1: Int32(clamping: dy), wheel2: Int32(clamping: dx), wheel3: 0)
                send(event)
            }
        }
    }

    private func send(_ event: CGEvent?) {
        if let event { deliver(event) }
    }

    /// The general bit of a modifier and the one that tells left from right; games look at the second.
    private static let flags: [UInt16: UInt64] = [
        55: CGEventFlags.maskCommand.rawValue | 0x08, 54: CGEventFlags.maskCommand.rawValue | 0x10,
        56: CGEventFlags.maskShift.rawValue | 0x02, 60: CGEventFlags.maskShift.rawValue | 0x04,
        58: CGEventFlags.maskAlternate.rawValue | 0x20, 61: CGEventFlags.maskAlternate.rawValue | 0x40,
        59: CGEventFlags.maskControl.rawValue | 0x01, 62: CGEventFlags.maskControl.rawValue | 0x2000,
        63: CGEventFlags.maskSecondaryFn.rawValue, 57: CGEventFlags.maskAlphaShift.rawValue,
    ]
    private var heldFlags: UInt64 { held.reduce(0) { $0 | (Self.flags[$1] ?? 0) } }

    private func send(_ key: Key, down: Bool) {
        let event = CGEvent(keyboardEventSource: source, virtualKey: key.code, keyDown: down)
        if key.isModifier {
            if down { held.insert(key.code) } else { held.remove(key.code) }
            // The event carries what the real keyboard holds; the modifier that goes up now may still be counted in it.
            if !down, let own = Self.flags[key.code] { event?.flags.subtract(CGEventFlags(rawValue: own)) }
        }
        event?.flags.insert(CGEventFlags(rawValue: heldFlags))
        send(event)
    }

    private static func numbers(_ button: MouseButton) -> (CGMouseButton, down: CGEventType, up: CGEventType, drag: CGEventType) {
        switch button {
        case .left: (.left, .leftMouseDown, .leftMouseUp, .leftMouseDragged)
        case .right: (.right, .rightMouseDown, .rightMouseUp, .rightMouseDragged)
        case .middle: (.center, .otherMouseDown, .otherMouseUp, .otherMouseDragged)
        case .back: (CGMouseButton(rawValue: 3)!, .otherMouseDown, .otherMouseUp, .otherMouseDragged)
        case .forward: (CGMouseButton(rawValue: 4)!, .otherMouseDown, .otherMouseUp, .otherMouseDragged)
        }
    }

    private func click(_ button: MouseButton, down: Bool) {
        let kind = Self.numbers(button)
        let now = ProcessInfo.processInfo.systemUptime
        if down {
            // Two quick presses are a double click only if the event says so.
            let again = lastClick.map { $0.button == button && now - $0.time < NSEvent.doubleClickInterval } ?? false
            lastClick = (button, now, again ? (lastClick?.count ?? 0) + 1 : 1)
            heldButtons.append(button)
        } else { heldButtons.removeAll { $0 == button } }
        let event = CGEvent(mouseEventSource: source, mouseType: down ? kind.down : kind.up, mouseCursorPosition: position(now), mouseButton: kind.0)
        event?.setIntegerValueField(.mouseEventClickState, value: lastClick?.count ?? 1)
        event?.flags.insert(CGEventFlags(rawValue: heldFlags))
        send(event)
    }

    /// Where the pointer is. Our own last place is newer than what the system says while events are on their way.
    private func position(_ now: TimeInterval) -> CGPoint {
        if let pointer, now - pointer.time < 0.05 { return pointer.at }
        return CGEvent(source: nil)?.location ?? .zero
    }

    private func move(_ dx: Int, _ dy: Int) {
        let now = ProcessInfo.processInfo.systemUptime
        let from = position(now)
        var to = CGPoint(x: from.x + Double(dx), y: from.y + Double(dy))
        if Self.display(at: to) == nil, let screen = Self.display(at: from) {
            to = CGPoint(x: min(max(to.x, screen.minX), screen.maxX - 1), y: min(max(to.y, screen.minY), screen.maxY - 1))
        }
        pointer = (to, now)
        let dragged = heldButtons.last.map(Self.numbers)
        let event = CGEvent(mouseEventSource: source, mouseType: dragged?.drag ?? .mouseMoved, mouseCursorPosition: to, mouseButton: dragged?.0 ?? .left)
        // Games that hold the pointer still read only the way it would have gone.
        event?.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx))
        event?.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy))
        send(event)
    }

    private static func display(at point: CGPoint) -> CGRect? {
        var id = CGDirectDisplayID(), count: UInt32 = 0
        guard CGGetDisplaysWithPoint(point, 1, &id, &count) == .success, count > 0 else { return nil }
        return CGDisplayBounds(id)
    }
}
