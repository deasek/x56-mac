import Foundation
import Testing
@testable import X56Core

struct ProfileTests {
    @Test func aProfileSurvivesTheFile() throws {
        var p = Profile.textEditor
        p.lights = Lights(stick: LightColour(hex: "#00FF80"))
        p.axes["stick.x"] = AxisTuning(deadZone: 0.1, full: 0.9, curve: 0.4, invert: true)
        p.bindings.append(Binding(control: "stick.x", end: .minus, action: .key(try KeyCombo("left")), press: .toggle, threshold: 0.7))
        let again = try Profile(json: p.json())
        #expect(try again.json() == p.json())
        #expect(again.bindings.count == p.bindings.count)
        #expect(again.bindings.last?.threshold == 0.7 && again.bindings.last?.end == .minus && again.bindings.last?.press == .toggle)
        #expect(again.axes["stick.x"] == p.axes["stick.x"])
    }
    @Test func aFileWrittenByHand() throws {
        let p = try Profile(json: Data(#"{"name": "Mine", "bindings": [{"control": "stick.trigger", "key": "Cmd + S"}, {"control": "stick.x", "mouseMove": "right"}]}"#.utf8))
        #expect(p.bindings[0].action == .key(try KeyCombo("cmd+s")))
        #expect(p.bindings[1].action == .mouseMove(.right, speed: 900) && p.bindings[1].end == nil)
    }
    @Test(arguments: [
        (#"{"name": "x", "bindings": [{"control": "stick.triger", "key": "a"}]}"#, "stick.triger"),
        (#"{"name": "x", "bindings": [{"control": "stick.trigger", "key": "cmd+wurst"}]}"#, "wurst"),
        (#"{"name": "x", "bindings": [{"control": "stick.trigger"}]}"#, "needs one of"),
        (#"{"name": "x", "axes": {"stick.trigger": {}}}"#, "no axis"),
        (#"{"bindings": []}"#, "name"),
    ])
    func mistakesAreNamed(json: String, word: String) {
        do { _ = try Profile(json: Data(json.utf8)); Issue.record("was accepted") } catch { #expect(ProfileFolder.explain(error).contains(word)) }
    }
    @Test func keys() throws {
        #expect(try KeyCombo("cmd+shift+s").text == "cmd+shift+s")
        #expect(throws: KeyCombo.Problem.empty) { try KeyCombo("") }
        #expect(throws: KeyCombo.Problem.order("a+b")) { try KeyCombo("a+b") }
        #expect(try KeyCombo("shift").keys == [Key(name: "shift")!])
    }
    @Test func theAppInFrontDecides() {
        let list = [Profile(name: "Base"), Profile(name: "Edit", apps: ["com.apple.TextEdit"]), Profile(name: "Game", apps: ["SomeGame"])]
        var s = ProfileSwitcher(chosen: "Base")
        #expect(s.current(in: list)?.name == "Base")
        s.appCame(AppIdentity(bundleID: "com.apple.TextEdit", name: "TextEdit")); #expect(s.current(in: list)?.name == "Edit")
        s.appCame(AppIdentity(bundleID: nil, name: "somegame")); #expect(s.current(in: list)?.name == "Game")
        s.choose("Edit"); #expect(s.current(in: list)?.name == "Edit")                    // by hand wins
        s.appCame(AppIdentity(bundleID: "x", name: "X")); #expect(s.current(in: list)?.name == "Edit")
        s.appCame(AppIdentity(bundleID: nil, name: "SomeGame")); #expect(s.current(in: list)?.name == "Game")
        s.followsApps = false; #expect(s.current(in: list)?.name == "Edit")
    }
    @Test func theFolder() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "x56-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: url) }
        let folder = ProfileFolder(url: url)
        try folder.save(.textEditor); try folder.save(Profile(name: "a/b: c"))
        try Data("{".utf8).write(to: url.appending(path: "broken.json"))
        let loaded = try folder.load()
        #expect(Set(loaded.profiles.map(\.name)) == ["Text editor", "a/b: c"])
        #expect(loaded.problems.count == 1 && loaded.problems[0].hasPrefix("broken.json"))
        #expect(ProfileFolder.freeName("flight", among: ["Flight", "Flight 2"]) == "flight 3")
    }
}
