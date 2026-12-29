import Foundation
import X56Core
import X56System

// A small tool for trying the device without the window.
let usage = """
x56ctl watch [seconds]            print every control that moves
x56ctl light <stick|throttle|both> <RRGGBB>
x56ctl type <pid> <key> [key...]  send keys to one process only, e.g. "shift+a" (needs Accessibility)
"""
let arguments = Array(CommandLine.arguments.dropFirst())
let sticks = Sticks()

func run(_ seconds: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) }
func fail(_ text: String) -> Never { FileHandle.standardError.write(Data((text + "\n").utf8)); exit(1) }

switch arguments.first {
case "watch":
    var shown = ControlState()
    var reports = 0
    sticks.onChange = {
        reports += 1
        for control in Control.all {
            guard let value = sticks.state[control.id] else { continue }
            if let before = shown[control.id], abs(before - value) < (control.isAxis ? 0.05 : 0.5) { continue }
            shown[control.id] = value
            print(control.id.rawValue.padding(toLength: 26, withPad: " ", startingAt: 0), String(format: "%6.2f", value), " ", control.name, "-", control.place)
        }
    }
    sticks.start()
    run(arguments.dropFirst().first.flatMap(Double.init) ?? 3600)
    print("connected: \(sticks.connected.map(\.rawValue).sorted()), reports: \(reports)")
case "light":
    guard arguments.count == 3, let colour = LightColour(hex: arguments[2]) else { fail(usage) }
    let wanted = arguments[1] == "both" ? Device.allCases : Device(rawValue: arguments[1]).map { [$0] } ?? []
    guard !wanted.isEmpty else { fail(usage) }
    var done = 0
    sticks.onLightsReady = { if wanted.contains($0) { sticks.setLight(colour, on: $0); done += 1 } }
    sticks.start()
    run(0.5)
    sticks.finishLights()
    print("sent to \(done) of \(wanted.count)")
case "type":
    guard arguments.count >= 3, let pid = pid_t(arguments[1]) else { fail(usage) }
    guard EventPoster.isAllowed else { fail("Not allowed to send keys: tick the program that runs this under System Settings > Privacy & Security > Accessibility") }
    let poster = EventPoster()
    poster.deliver = { $0.postToPid(pid) }
    for text in arguments.dropFirst(2) {
        guard let combo = try? KeyCombo(text) else { fail("No such key: \(text)") }
        poster.post(combo.keys.map { .keyDown($0) }); run(0.03)
        poster.post(combo.keys.reversed().map { .keyUp($0) }); run(0.03)
    }
default: fail(usage)
}
