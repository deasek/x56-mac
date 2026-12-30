#if DEBUG
import AppKit
import ObjectiveC
import X56Core

/// Pictures of every page without anybody at the screen, sharp and with the look of a window in front: `open -g build/debug/X56.app --args -snapshots /tmp/pages -look dark`.
/// The device on them is in the middle of a flight that never took place. The window stays behind the others.
enum Snapshots {
    static func take(into folder: URL) {
        Task {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let defaults = UserDefaults.standard, before = ["page", "look3D"].map { ($0, defaults.string(forKey: $0)) }
            NSApp.appearance = NSAppearance(named: defaults.string(forKey: "look") == "light" ? .aqua : .darkAqua)
            looksActive()
            AppDelegate.shared?.model.showDemo(flight, moved: "stick.trigger")
            // macOS draws nothing in a window that is covered. So it lies on top for these seconds, but cannot be seen, clicked or typed into.
            for window in NSApp.windows where window.canBecomeMain {
                (window.alphaValue, window.ignoresMouseEvents, window.level) = (0.02, true, .floating)
                window.setContentSize(NSSize(width: 1160, height: 760))
                window.orderFrontRegardless()
            }
            defaults.set("Panel", forKey: "look3D"); defaults.set("live", forKey: "page")
            try? await Task.sleep(for: .seconds(0.7))
            save(NSApp.windows.first { $0.isVisible && $0.canBecomeMain }, as: "panel", in: folder)
            defaults.removeObject(forKey: "look3D")
            for page in MainWindow.Page.allCases {
                defaults.set(page.rawValue, forKey: "page")
                try? await Task.sleep(for: .seconds(page == .live ? 1.8 : 0.7))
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
            defaults.removeObject(forKey: "showSheet")
            for (key, value) in before { defaults.set(value, forKey: key) }
            AppDelegate.shared?.quitNow()
        }
    }

    private static let flight: ControlState = {
        var state = Dictionary(uniqueKeysWithValues: Control.all.map { ($0.id, 0.0) })
        for (id, value) in [
            "stick.x": 0.42, "stick.y": -0.28, "stick.twist": 0.18, "stick.thumb.x": -0.4, "stick.thumb.y": -0.55, "stick.trigger": 1, "stick.h1.up": 1,
            "throttle.lever1": 0.78, "throttle.lever2": 0.64, "throttle.rty1": 0.7, "throttle.rty2": 0.35, "throttle.rty3": 0.55, "throttle.rty4": 0.2, "throttle.thumb.x": 0.6, "throttle.thumb.y": -0.3,
            "throttle.sw1": 1, "throttle.tgl1.up": 1, "throttle.e": 1, "throttle.mode.m1": 1, "stick.mode.m1": 1,
        ] { state[ControlID(rawValue: id)] = value }
        return state
    }()

    /// A window that is not in front is drawn in grey. For the pictures every window says that it is.
    private static func looksActive() {
        for name in ["_hasActiveAppearance", "_hasActiveAppearanceIgnoringKeyFocus", "_hasKeyAppearance", "_hasMainAppearance", "isMainWindow", "isKeyWindow"] {
            guard let method = class_getInstanceMethod(NSWindow.self, Selector((name))) else { continue }
            let yes: @convention(block) (AnyObject) -> Bool = { _ in true }
            method_setImplementation(method, imp_implementationWithBlock(yes))
        }
        for window in NSApp.windows {
            NotificationCenter.default.post(name: NSWindow.didBecomeMainNotification, object: window)
            NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        }
    }

    private static func save(_ window: NSWindow?, as name: String, in folder: URL) {
        guard let view = window?.contentView?.superview else { return }
        let size = view.bounds.size
        guard let picture = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                             colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)?.retagging(with: .sRGB) else { return }
        picture.size = size
        view.cacheDisplay(in: view.bounds, to: picture)
        try? picture.representation(using: .png, properties: [:])?.write(to: folder.appending(path: name + ".png"))
    }
}
#endif
