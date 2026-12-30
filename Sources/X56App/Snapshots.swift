#if DEBUG
import AppKit

/// Pictures of every page without anybody at the screen: `open -g build/debug/X56.app --args -snapshots /tmp/pages`. The window stays behind the others.
enum Snapshots {
    static func take(into folder: URL) {
        Task {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let defaults = UserDefaults.standard
            // macOS draws nothing in a window that is covered. So it lies on top for these seconds, but cannot be seen, clicked or typed into.
            for window in NSApp.windows where window.canBecomeMain {
                (window.alphaValue, window.ignoresMouseEvents, window.level) = (0.02, true, .floating)
                window.orderFrontRegardless()
            }
            for page in MainWindow.Page.allCases {
                defaults.set(page.rawValue, forKey: "page")
                try? await Task.sleep(for: .seconds(0.8))
                save(NSApp.windows.first { $0.isVisible && $0.canBecomeMain }, as: page.rawValue, in: folder)
            }
            defaults.set(true, forKey: "showSheet")
            defaults.set("mapping", forKey: "page")
            try? await Task.sleep(for: .seconds(1.2))
            save(NSApp.windows.first { $0.isSheet }, as: "sheet", in: folder)
            let known = Set(NSApp.windows.map(ObjectIdentifier.init))
            About.show()
            let about = NSApp.windows.first { !known.contains(ObjectIdentifier($0)) && $0.isVisible }
            if let about { (about.alphaValue, about.ignoresMouseEvents, about.level) = (0.02, true, .floating) }
            try? await Task.sleep(for: .seconds(0.5))
            save(about, as: "about", in: folder)
            for key in ["page", "showSheet"] { defaults.removeObject(forKey: key) }
            AppDelegate.shared?.quitNow()
        }
    }
    private static func save(_ window: NSWindow?, as name: String, in folder: URL) {
        guard let view = window?.contentView?.superview, let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: picture)
        print(name, "seen:", window?.occlusionState.contains(.visible) ?? false)
        try? picture.representation(using: .png, properties: [:])?.write(to: folder.appending(path: name + ".png"))
    }
}
#endif
