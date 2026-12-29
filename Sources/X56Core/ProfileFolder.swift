import Foundation

/// The profiles on the disk: one readable JSON file each.
public struct ProfileFolder: Sendable {
    public let url: URL
    public init(url: URL) { self.url = url }

    public struct Loaded: Sendable {
        public var profiles: [Profile] = []
        /// Files that could not be read, with the reason. They are left alone.
        public var problems: [String] = []
    }

    public func load() throws -> Loaded {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let files = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        var out = Loaded()
        for file in files {
            do {
                let profile = try Self.read(file)
                // Saving goes by the name, so the name has to lead back to this file.
                if self.file(profile.name).lastPathComponent != file.lastPathComponent {
                    out.problems.append("\(file.lastPathComponent): the profile in it is called “\(profile.name)”, so the file has to be called \(self.file(profile.name).lastPathComponent)")
                } else { out.profiles.append(profile) }
            } catch { out.problems.append("\(file.lastPathComponent): \(Self.explain(error))") }
        }
        return out
    }

    public func save(_ profile: Profile) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try profile.json().write(to: file(profile.name), options: .atomic)
    }

    public func file(_ name: String) -> URL {
        // Two characters a file name cannot hold on a Mac; a dot in front would hide the file.
        var safe = name.replacing("/", with: "-").replacing(":", with: "-")
        if safe.hasPrefix(".") { safe = "_" + safe }
        return url.appending(path: safe + ".json")
    }

    public static func read(_ file: URL) throws -> Profile { try Profile(json: Data(contentsOf: file)) }

    /// A name that is not taken yet: “Flight 2”.
    public static func freeName(_ wish: String, among taken: [String]) -> String {
        let wish = wish.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Profile" : wish.trimmingCharacters(in: .whitespacesAndNewlines)
        let used = Set(taken.map { $0.lowercased() })        // the disk does not tell big letters from small ones
        guard used.contains(wish.lowercased()) else { return wish }
        return (2...).lazy.map { "\(wish) \($0)" }.first { !used.contains($0.lowercased()) }!
    }

    /// What is wrong with a file, in words that help to mend it.
    public static func explain(_ error: any Error) -> String {
        func at(_ path: [any CodingKey]) -> String {
            path.isEmpty ? "" : " (at " + path.map { $0.intValue.map { "number \($0 + 1)" } ?? $0.stringValue }.joined(separator: ", ") + ")"
        }
        return switch error {
        case DecodingError.dataCorrupted(let c): c.debugDescription + at(c.codingPath)
        case DecodingError.keyNotFound(let key, let c): "“\(key.stringValue)” is missing" + at(c.codingPath)
        case DecodingError.typeMismatch(_, let c), DecodingError.valueNotFound(_, let c): c.debugDescription + at(c.codingPath)
        default: error.localizedDescription
        }
    }
}
