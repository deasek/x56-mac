import AppKit
import Observation
import X56Core
import X56System
import os

/// Holds everything together: device, engine, output, profiles. Lives as long as the program, with or without a window.
@Observable final class AppModel {
    private(set) var profiles: [Profile] = []
    /// Files that could not be read and other things the user should know.
    private(set) var problems: [String] = []
    private(set) var connected: Set<Device> = []
    private(set) var isTrusted = EventPoster.isAllowed
    /// The control that was moved last.
    private(set) var lastMoved: ControlID?
    private(set) var activeName = ""
    private(set) var ownWindowInFront = false
    /// The profile that the window shows and changes; the one in use may be another.
    var editedName = "" 

    var isOn: Bool { didSet { UserDefaults.standard.set(!isOn, forKey: "off"); refresh() } }
    var followsApps: Bool {
        get { switcher.followsApps }
        set { switcher.followsApps = newValue; UserDefaults.standard.set(!newValue, forKey: "ignoresApps"); refresh() }
    }
    /// Keys go out only when all of this is true.
    var isSending: Bool { isOn && isTrusted && !ownWindowInFront && !connected.isEmpty }

    let folder: ProfileFolder
    private var switcher: ProfileSwitcher
    @ObservationIgnored private let sticks = Sticks()
    @ObservationIgnored private let poster = EventPoster()
    @ObservationIgnored private var engine = Engine(profile: .empty)
    @ObservationIgnored private var movement = Learner([:])
    @ObservationIgnored private var learner: (Learner, (Learner.Found) -> Void)?
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var unsaved: Set<String> = []
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var lastLight: [Device: ContinuousClock.Instant] = [:]
    @ObservationIgnored private var awake: (any NSObjectProtocol)?
    @ObservationIgnored private let log = Logger(subsystem: "pl.upcode.x56", category: "app")

    init() {
        let defaults = UserDefaults.standard
        let place = defaults.string(forKey: "profilesFolder").map { URL(filePath: $0) } ?? URL.applicationSupportDirectory.appending(path: "X56/Profiles")
        folder = ProfileFolder(url: place)
        isOn = !defaults.bool(forKey: "off")
        switcher = ProfileSwitcher(chosen: defaults.string(forKey: "chosen") ?? Profile.empty.name, followsApps: !defaults.bool(forKey: "ignoresApps"))
        reload()
        if profiles.isEmpty, problems.isEmpty { add(.empty); add(.textEditor); switcher.choose(Profile.empty.name) }
        editedName = profiles.first { !$0.bindings.isEmpty }?.name ?? profiles.first?.name ?? ""
    }

    func start() {
        #if DEBUG
        // A run for pictures leaves the device and the keys alone.
        if UserDefaults.standard.string(forKey: "snapshots") != nil { activeName = "Flight"; return }
        #endif
        sticks.onChange = { [unowned self] in stickMoved() }
        sticks.onLightsReady = { [unowned self] device in if let colour = active.lights[device] { sticks.setLight(colour, on: device) } }
        sticks.start()
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [unowned self] _ in MainActor.assumeIsolated { frontChanged() } }
        // The system does not tell when the permission is given or taken away.
        let watch = Timer(timeInterval: 2, repeats: true) { [unowned self] _ in
            MainActor.assumeIsolated { let now = EventPoster.isAllowed; if now != isTrusted { isTrusted = now; refresh() } }
        }
        RunLoop.main.add(watch, forMode: .common)
        frontChanged()
        refresh()
    }

    func stop() {
        poster.post(engine.releaseAll())
        saveNow()
        sticks.finishLights()
    }

    // MARK: input

    /// Read by the live view at its own pace; not observed, because it changes hundreds of times a second.
    var controls: ControlState {
        #if DEBUG
        if let demo { return demo }
        #endif
        return sticks.state
    }
    #if DEBUG
    /// For pictures: what the window shows instead of the real device. Nothing is sent from it.
    @ObservationIgnored private(set) var demo: ControlState?
    func showDemo(_ state: ControlState, moved: ControlID) { (demo, lastMoved, connected, isTrusted) = (state, moved, Set(Device.allCases), true) }
    #endif

    private func stickMoved() {
        if connected != sticks.connected { connected = sticks.connected; refresh() }
        let state = sticks.state
        if let found = movement.feed(state) {
            movement = Learner(state)
            if lastMoved != found.control { lastMoved = found.control }
        }
        if learner != nil, let found = learner!.0.feed(state) {
            let done = learner!.1
            learner = nil
            done(found)
        }
        guard isSending else { return }
        poster.post(engine.handle(state, now: ProcessInfo.processInfo.systemUptime))
        setTicker()
    }

    /// Calls back once, with the next control that the hand moves.
    func learn(_ done: @escaping (Learner.Found) -> Void) { learner = (Learner(sticks.state), done) }
    func stopLearning() { learner = nil }

    private func setTicker() {
        guard engine.needsTicks != (ticker != nil) else { return }
        ticker?.invalidate()
        ticker = nil
        guard engine.needsTicks else { return }
        let timer = Timer(timeInterval: 1 / 120, repeats: true) { [unowned self] _ in
            MainActor.assumeIsolated { poster.post(engine.tick(now: ProcessInfo.processInfo.systemUptime)); setTicker() }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    func askForPermission() { EventPoster.askForPermission() }

    // MARK: which profile

    var active: Profile {
        #if DEBUG
        if demo != nil, let shown = profiles.first(where: { $0.name == activeName }) { return shown }
        #endif
        return switcher.current(in: profiles) ?? .empty
    }
    var edited: Profile? { profiles.first { $0.name == editedName } }

    func choose(_ name: String) {
        switcher.choose(name)
        UserDefaults.standard.set(name, forKey: "chosen")
        refresh()
    }

    private func frontChanged() {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        ownWindowInFront = app.processIdentifier == ProcessInfo.processInfo.processIdentifier
        if !ownWindowInFront { switcher.appCame(AppIdentity(bundleID: app.bundleIdentifier, name: app.localizedName)) }
        refresh()
    }

    /// Brings the engine to the profile that is due now, and lets go of everything the old one held.
    private func refresh(contentChanged: Bool = false) {
        let next = active
        if next.name != activeName || contentChanged {
            let isOther = next.name != activeName
            activeName = next.name
            poster.post(engine.load(next))
            if isOther {
                log.info("Profile in use: \(next.name, privacy: .public)")
                for device in Device.allCases { if let colour = next.lights[device] { sticks.setLight(colour, on: device) } }
            }
        } else if !isSending { poster.post(engine.releaseAll()) }
        setTicker()
        // Without this macOS slows down a program that has no window in front, and keys come late.
        if isSending, !next.bindings.isEmpty {
            if awake == nil { awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Turning the stick into keys") }
        } else if let activity = awake { ProcessInfo.processInfo.endActivity(activity); awake = nil }
    }

    // MARK: profiles

    func reload() {
        saveNow()
        do {
            let loaded = try folder.load()
            profiles = loaded.profiles
            problems = loaded.problems
        } catch { problems = ["The folder with the profiles cannot be read: \(error.localizedDescription)"] }
        if !profiles.contains(where: { $0.name == editedName }) { editedName = profiles.first?.name ?? "" }
        refresh(contentChanged: true)
    }

    func update(_ name: String, _ change: (inout Profile) -> Void) {
        guard let n = profiles.firstIndex(where: { $0.name == name }) else { return }
        change(&profiles[n])
        unsaved.insert(name)
        if name == activeName { refresh(contentChanged: true) }
        // A slider changes the profile many times a second; the disk gets the last state.
        saving?.cancel()
        saving = Task { try? await Task.sleep(for: .seconds(0.4)); if !Task.isCancelled { saveNow() } }
    }

    private func saveNow() {
        for profile in profiles where unsaved.contains(profile.name) { save(profile) }
        unsaved = []
    }
    private func save(_ profile: Profile) {
        do { try folder.save(profile) } catch { problems.append("“\(profile.name)” was not saved: \(error.localizedDescription)") }
    }

    /// Adds a profile under a name that is still free, and shows it.
    func add(_ profile: Profile) {
        var profile = profile
        profile.name = ProfileFolder.freeName(profile.name, among: profiles.map(\.name))
        profiles.append(profile)
        save(profile)
        editedName = profile.name
        refresh()
    }

    func rename(_ old: String, to wish: String) {
        guard let n = profiles.firstIndex(where: { $0.name == old }) else { return }
        let new = ProfileFolder.freeName(wish, among: profiles.map(\.name).filter { $0 != old })
        guard new != old else { return }
        saveNow()
        let before = folder.file(old)
        profiles[n].name = new
        // The old file goes first: on a disk that takes “flight” and “Flight” for the same name it would delete the new one.
        do { try FileManager.default.trashItem(at: before, resultingItemURL: nil) } catch { log.error("\(error.localizedDescription, privacy: .public)") }
        save(profiles[n])
        switcher.renamed(old, to: new)
        if UserDefaults.standard.string(forKey: "chosen") == old { UserDefaults.standard.set(new, forKey: "chosen") }
        if editedName == old { editedName = new }
        refresh()
    }

    /// The file goes to the Trash.
    func delete(_ name: String) {
        unsaved.remove(name)
        do {
            try FileManager.default.trashItem(at: folder.file(name), resultingItemURL: nil)
            profiles.removeAll { $0.name == name }
        } catch { problems.append("“\(name)” was not deleted: \(error.localizedDescription)") }
        if profiles.isEmpty { add(.empty) }
        if editedName == name { editedName = profiles[0].name }
        refresh()
    }

    func importProfile(_ file: URL) {
        do { add(try ProfileFolder.read(file)) } catch { problems.append("\(file.lastPathComponent): \(ProfileFolder.explain(error))") }
    }
    func exportProfile(_ profile: Profile, to file: URL) {
        do { try profile.json().write(to: file, options: .atomic) } catch { problems.append("The export failed: \(error.localizedDescription)") }
    }
    func clearProblems() { problems = [] }

    // MARK: lights

    /// Changes the colour in the profile and shows it on the device at once.
    func setLight(_ colour: LightColour?, on device: Device, in name: String) {
        update(name) { $0.lights[device] = colour }
        guard let colour else { return }
        // The colour wheel sends more colours than the device can take.
        let now = ContinuousClock.now
        if let last = lastLight[device], now - last < .milliseconds(40) {
            Task { try? await Task.sleep(for: .milliseconds(60)); if edited?.lights[device] == colour { sticks.setLight(colour, on: device) } }
        } else {
            lastLight[device] = now
            sticks.setLight(colour, on: device)
        }
    }
}
