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
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(profile.name)
                            Text("\(profile.bindings.count) mapped").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if profile.name == model.activeName { Text("In use").font(.caption).foregroundStyle(.tint) }
                    }
                    .tag(profile.name)
                }
                Divider()
                HStack {
                    Button("New") { model.add(Profile(name: "Profile")) }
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
            if let profile = model.edited { details(profile).padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
        }
    }

    private func details(_ profile: Profile) -> some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 20) {
            HStack {
                TextField("Name", text: $name).textFieldStyle(.roundedBorder).font(.title3).frame(maxWidth: 260)
                    .onSubmit { model.rename(profile.name, to: name) }
                    .onChange(of: profile.name, initial: true) { name = profile.name }
                Button("Use Now") { model.choose(profile.name) }.disabled(profile.name == model.activeName)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Comes into use with").font(.headline)
                if profile.apps.isEmpty { Text("No application. It is used when you choose it.").foregroundStyle(.secondary) }
                ForEach(profile.apps, id: \.self) { tag in
                    HStack {
                        Text(Self.title(tag))
                        Text(tag).font(.caption.monospaced()).foregroundStyle(.secondary)
                        Button("Remove", systemImage: "minus.circle") { model.update(profile.name) { $0.apps.removeAll { $0 == tag } } }.labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
                HStack {
                    Menu("Add a Running Application") {
                        ForEach(Self.running, id: \.tag) { app in Button(app.name ?? app.tag) { add(app.tag, to: profile) } }
                    }.fixedSize()
                    Button("Choose…") { chooseApp(for: profile) }
                }
                Toggle("Switch by the application in front", isOn: $model.followsApps)
            }
            HStack {
                Button("Duplicate") { model.add(profile) }
                Button("Export…") { exportFile(profile) }
                Button("Delete…", role: .destructive) { isDeleting = true }
            }
            .confirmationDialog("Delete “\(profile.name)”?", isPresented: $isDeleting) { Button("Move to Trash", role: .destructive) { model.delete(profile.name) } } message: { Text("The file goes to the Trash.") }
            Spacer()
            Toggle("Start X56 when I log in", isOn: SwiftUI.Binding(get: { startsAtLogin }, set: { on in
                try? on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
                startsAtLogin = SMAppService.mainApp.status == .enabled
            }))
        }
    }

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
