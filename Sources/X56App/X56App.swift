import AppKit
import SwiftUI
import X56Core

@main struct X56App: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("X56", id: "main") {
            MainWindow().environment(delegate.model)
        }
        .defaultSize(width: 1040, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .appInfo) { Button("About X56") { About.show() } }
        }

        MenuBarExtra {
            MenuContent().environment(delegate.model)
        } label: {
            Image(systemName: delegate.model.isOn && !delegate.model.connected.isEmpty ? "gamecontroller.fill" : "gamecontroller")
                .accessibilityLabel("X56")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var quitSignal: (any DispatchSourceSignal)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
        // A key that is held when the program is ended from outside would stay down for ever.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { AppDelegate.shared?.quitNow() } }
        source.resume()
        quitSignal = source
        #if DEBUG
        if let folder = UserDefaults.standard.string(forKey: "snapshots") { Snapshots.take(into: URL(filePath: folder)) }
        #endif
    }
    static private(set) weak var shared: AppDelegate?
    override init() { super.init(); Self.shared = self }

    /// `terminate` waits for an open sheet; this does not.
    func quitNow() { model.stop(); exit(0) }
    func applicationWillTerminate(_ notification: Notification) { model.stop() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

struct MenuContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        @Bindable var model = model
        Text(model.connected.isEmpty ? "No X-56 connected" : "Connected: " + Device.allCases.filter(model.connected.contains).map(\.title).joined(separator: ", "))
        if !model.isTrusted { Button("Allow Sending Keys…") { model.askForPermission() } }
        Toggle("Send Keys", isOn: $model.isOn).keyboardShortcut("k")
        Divider()
        Section("Profile") {
            ForEach(model.profiles) { profile in
                Toggle(profile.name, isOn: Binding(get: { model.activeName == profile.name }, set: { _ in model.choose(profile.name) }))
            }
        }
        Toggle("Switch by Application in Front", isOn: $model.followsApps)
        Divider()
        Button("Open X56") { openWindow(id: "main"); NSApp.activate() }.keyboardShortcut("o")
        Button("About X56") { NSApp.activate(); About.show() }
        Button("Quit X56") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

private typealias Binding = SwiftUI.Binding

struct MainWindow: View {
    enum Page: String, CaseIterable, Identifiable {
        case live, mapping, axes, lights, profiles
        var id: String { rawValue }
        var icon: String { switch self { case .live: "dot.radiowaves.left.and.right"; case .mapping: "keyboard"; case .axes: "point.topleft.down.to.point.bottomright.curvepath"; case .lights: "lightbulb"; case .profiles: "square.stack" } }
    }
    @Environment(AppModel.self) private var model
    @AppStorage("page") private var page = Page.live

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(Page.allCases, selection: Binding(get: { page }, set: { page = $0 ?? page })) { page in
                Label(page.rawValue.capitalized, systemImage: page.icon).tag(page)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 200, max: 240)
            .safeAreaInset(edge: .bottom) { StatusView().padding(12) }
        } detail: {
            VStack(spacing: 0) {
                Notices()
                switch page {
                case .live: LivePage()
                case .mapping: MappingPage()
                case .axes: AxesPage()
                case .lights: LightsPage()
                case .profiles: ProfilesPage()
                }
            }
            // Without a least width the split view measures the texts at zero width, one letter to a line, and the page becomes thousands of points high.
            .frame(minWidth: 680)
            .navigationTitle(page.rawValue.capitalized)
            .toolbar {
                if page == .mapping || page == .axes || page == .lights {
                    Picker("Profile", selection: $model.editedName) { ForEach(model.profiles) { Text($0.name).tag($0.name) } }
                        .help("The profile that is shown and changed here")
                }
            }
        }
        .frame(minWidth: 900, minHeight: 620)
        // In the Dock and the application switcher only as long as there is a window.
        .onAppear { NSApp.setActivationPolicy(.regular) }
        .onDisappear { NSApp.setActivationPolicy(.accessory) }
    }
}

/// What the program is doing now, in the corner of every page.
private struct StatusView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Device.allCases) { device in
                let here = model.connected.contains(device)
                Label { Text(here ? device.title : "\(device.title) not connected") } icon: { Image(systemName: "circle.fill").font(.system(size: 7)).foregroundStyle(here ? .green : .secondary) }
            }
            Text("In use: \(model.activeName)").lineLimit(1)
            Toggle("Send keys", isOn: $model.isOn).toggleStyle(.switch).controlSize(.mini)
            if model.isOn, model.isTrusted, model.ownWindowInFront { Text("Paused while this window is in front").foregroundStyle(.secondary) }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Notices: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if !model.isTrusted {
            notice("hand.raised", "macOS has to allow X56 to press keys", "X56 types and moves the pointer for you. macOS permits that only to programs ticked under System Settings → Privacy & Security → Accessibility. Seeing the controls and setting the lights works without it.") {
                Button("Open the Question…") { model.askForPermission() }
            }
        }
        if !model.problems.isEmpty {
            notice("exclamationmark.triangle", "Something did not work", model.problems.joined(separator: "\n")) { Button("Dismiss") { model.clearProblems() } }
        }
    }
    private func notice(_ icon: String, _ title: String, _ text: String, @ViewBuilder button: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title2).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            button()
        }
        .padding(14)
        .background(.orange.opacity(0.10))
        .overlay(alignment: .bottom) { Divider() }
    }
}
