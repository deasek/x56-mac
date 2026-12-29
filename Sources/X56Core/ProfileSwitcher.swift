/// An application, as far as profiles are concerned.
public struct AppIdentity: Hashable, Sendable {
    public let bundleID: String?
    public let name: String?
    public init(bundleID: String?, name: String?) { (self.bundleID, self.name) = (bundleID, name) }
    /// What is written into a profile.
    public var tag: String { bundleID ?? name ?? "" }
    func matches(_ tag: String) -> Bool { [bundleID, name].contains { $0?.lowercased() == tag.lowercased() } }
}

/// Decides which profile is in use: the one of the application in front, else the one chosen by hand.
public struct ProfileSwitcher: Sendable {
    public private(set) var chosen: String
    public var followsApps: Bool
    public private(set) var front: AppIdentity?
    /// A profile chosen by hand while an application has one of its own stays until another application comes to the front.
    private var override = false

    public init(chosen: String, followsApps: Bool = true) { (self.chosen, self.followsApps) = (chosen, followsApps) }

    public mutating func choose(_ name: String) { chosen = name; override = true }
    public mutating func renamed(_ old: String, to new: String) { if chosen == old { chosen = new } }
    public mutating func appCame(_ app: AppIdentity) {
        guard app != front else { return }
        front = app
        override = false
    }

    public func current(in profiles: [Profile]) -> Profile? {
        if followsApps, !override, let front, let own = profiles.first(where: { $0.apps.contains(where: front.matches) }) { return own }
        return profiles.first { $0.name == chosen } ?? profiles.first
    }
}
