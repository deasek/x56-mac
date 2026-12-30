import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers
import X56Core

struct ProfilesPage: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @State private var isDeleting = false
    @State private var startsAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                List(model.profiles, selection: SwiftUI.Binding(get: { model.editedName }, set: { model.editedName = $0 ?? model.editedName })) { profile in
                    HStack(spacing: 10) {
                        sign(profile)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(profile.name).fontWeight(.medium)
                            Text(profile.bindings.isEmpty ? "Nothing mapped" : "\(profile.bindings.count) mapped").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if profile.name == model.activeName { Text("In use").font(.caption.weight(.medium)).foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 2).background(Color(red: 0.10, green: 0.52, blue: 0.25), in: .capsule) }
                    }
                    .padding(.vertical, 4)
                    .tag(profile.name)
                }
                Divider()
                HStack {
                    Button("New", systemImage: "plus") { model.add(Profile(name: "Profile")) }
                    Button("Import…", action: importFile)
                    Spacer()
                    Menu("More") {
                        Button("Add the Text Editor Example") { model.add(.textEditor) }
                        Button("Show the Files in Finder") { NSWorkspace.shared.activateFileViewerSelecting([model.folder.url]) }
                        Button("Read the Files Again") { model.reload() }
                    }.fixedSize()
                }.padding(10)
            }
            .frame(width: 300)
            Divider()
            if let profile = model.edited { details(profile) }
        }
    }

    /// The icon of its first application, or a sign for one that is chosen by hand.
    @ViewBuilder private func sign(_ profile: Profile) -> some View {
        if let icon = profile.apps.lazy.compactMap(Self.icon).first { Image(nsImage: icon).resizable().frame(width: 32, height: 32) } else {
            Image(systemName: profile.bindings.isEmpty ? "circle.dashed" : "hand.tap").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.85)).frame(width: 28, height: 28)
                .background(Theme.gradient([Theme.stageTop, Theme.stageBottom]), in: .rect(cornerRadius: 7)).padding(2)
        }
    }

    private func details(_ profile: Profile) -> some View {
        @Bindable var model = model
        return Form {
            Section {
                TextField("Name", text: $name)
                    .onSubmit { model.rename(profile.name, to: name) }
                    .onChange(of: profile.name, initial: true) { name = profile.name }
                LabeledContent(profile.name == model.activeName ? "This profile is in use" : "Another profile is in use") { Button("Use Now") { model.choose(profile.name) }.disabled(profile.name == model.activeName) }
            }
            Section {
                ForEach(profile.apps, id: \.self) { tag in
                    HStack(spacing: 10) {
                        if let icon = Self.icon(tag) { Image(nsImage: icon).resizable().frame(width: 28, height: 28) } else { Image(systemName: "app.dashed").font(.title2).frame(width: 28, height: 28) }
                        VStack(alignment: .leading, spacing: 1) { Text(Self.title(tag)); Text(tag).font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        Button("Remove", systemImage: "minus.circle") { model.update(profile.name) { $0.apps.removeAll { $0 == tag } } }.labelStyle(.iconOnly).buttonStyle(.borderless).help("Remove this application")
                    }
                }
                if profile.apps.isEmpty { Text("No application. It is used when you choose it.").foregroundStyle(.secondary) }
                HStack {
                    Menu("Add a Running Application") { ForEach(Self.running, id: \.tag) { app in Button(app.name ?? app.tag) { add(app.tag, to: profile) } } }.fixedSize()
                    Button("Choose…") { chooseApp(for: profile) }
                }
                Toggle("Switch by the application in front", isOn: $model.followsApps)
            } header: { Text("Comes into use with") }
            Section {
                HStack {
                    Button("Duplicate") { model.add(profile) }
                    Button("Export…") { exportFile(profile) }
                    Spacer()
                    Button("Delete…", role: .destructive) { isDeleting = true }
                }
                .confirmationDialog("Delete “\(profile.name)”?", isPresented: $isDeleting) { Button("Move to Trash", role: .destructive) { model.delete(profile.name) } } message: { Text("The file goes to the Trash.") }
            }
            Section("X56") {
                Toggle("Start X56 when I log in", isOn: SwiftUI.Binding(get: { startsAtLogin }, set: { on in
                    try? on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
                    startsAtLogin = SMAppService.mainApp.status == .enabled
                }))
            }
        }
        .formStyle(.grouped)
    }

    private static func icon(_ tag: String) -> NSImage? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: tag).map { NSWorkspace.shared.icon(forFile: $0.path) } }
    private static var running: [AppIdentity] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            .map { AppIdentity(bundleID: $0.bundleIdentifier, name: $0.localizedName) }
            .sorted { ($0.name ?? "").localizedStandardCompare($1.name ?? "") == .orderedAscending }
    }
    private static func title(_ tag: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: tag)?.deletingPathExtension().lastPathComponent ?? tag
    }
    private func add(_ tag: String, to profile: Profile) { model.update(profile.name) { if !$0.apps.contains(tag) { $0.apps.append(tag) } } }

    private func chooseApp(for profile: Profile) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        add(Bundle(url: url)?.bundleIdentifier ?? url.deletingPathExtension().lastPathComponent, to: profile)
    }
    private func importFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { panel.urls.forEach(model.importProfile) }
    }
    private func exportFile(_ profile: Profile) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = model.folder.file(profile.name).lastPathComponent
        if panel.runModal() == .OK, let url = panel.url { model.exportProfile(profile, to: url) }
    }
}
