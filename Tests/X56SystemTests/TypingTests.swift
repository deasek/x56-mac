import AppKit
import Testing
import X56Core
@testable import X56System

/// Everything but the last step, which needs the permission of the user: a report of the device goes in, and what comes out are the characters an application reads from the finished events.
@Suite(.serialized) struct TypingTests {
    /// The report of a stick at rest with some of its buttons down.
    private func report(_ buttons: Int...) -> [UInt8] {
        var b: [UInt8] = [0, 0x80, 0, 0x80, 0xFF, 0x07, 0, 0x40, 0, 0x7F, 0x7F]
        for n in buttons { b[6 + n / 8] |= 1 << UInt8(n % 8) }
        return b
    }

    private func play(_ reports: [[UInt8]]) throws -> (text: String, events: [CGEvent]) {
        var text = ""
        var events: [CGEvent] = []
        let poster = EventPoster()
        poster.deliver = { event in
            events.append(event)
            if event.type == .keyDown { text += NSEvent(cgEvent: event)?.characters ?? "?" }
        }
        var engine = Engine(profile: .textEditor)
        for (n, bytes) in reports.enumerated() {
            let state = try #require(ReportDecoder.decode(.stick, bytes))
            poster.post(engine.handle(state, now: Double(n)))
            poster.post(engine.tick(now: Double(n) + 0.5))
        }
        return (text, events)
    }

    @Test func buttonsTypeText() throws {
        // A, trigger (space), B (shift+b), A, H1 down (delete), D (return), A
        let presses = [1, 0, 2, 1, 8, 4, 1].flatMap { [report($0), report()] }
        let played = try play([report()] + presses)
        #expect(played.text == "a Ba\u{7F}\ra")
        #expect(played.events.filter { $0.type == .keyDown }.count == played.events.filter { $0.type == .keyUp }.count)
    }
    @Test func aModifierHeldOnTheStickCountsForOtherKeys() throws {
        // The pinky lever is shift; A goes down and up while it is held.
        let played = try play([report(), report(5), report(5, 1), report(5), report(), report(1), report()])
        #expect(played.text == "Aa")
        #expect(played.events.map(\.type) == [.flagsChanged, .keyDown, .keyUp, .flagsChanged, .keyDown, .keyUp])
        #expect(played.events.map { $0.flags.contains(.maskShift) } == [true, true, true, false, false, false])
    }
    @Test func theViewHatIsTheArrows() throws {
        var left = report(); left[5] = 0x77                  // the view hat to the left
        #expect(try play([report(), left, report()]).text == "\u{F702}")
    }
    @Test func pointerAndWheel() {
        var events: [CGEvent] = []
        let poster = EventPoster()
        poster.deliver = { events.append($0) }
        poster.post([.mouseMove(dx: 7, dy: -3), .mouseDown(.right), .mouseMove(dx: 1, dy: 0), .mouseUp(.right), .scroll(dx: 0, dy: 2)])
        #expect(events.map(\.type) == [.mouseMoved, .rightMouseDown, .rightMouseDragged, .rightMouseUp, .scrollWheel])
        #expect(events[0].getIntegerValueField(.mouseEventDeltaX) == 7 && events[0].getIntegerValueField(.mouseEventDeltaY) == -3)
        #expect(events[4].getIntegerValueField(.scrollWheelEventDeltaAxis1) == 2)
    }
}
