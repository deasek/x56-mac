import Foundation

/// A key by its place on the keyboard (the virtual key code of macOS), as games read it.
public struct Key: Hashable, Sendable {
    public let code: UInt16
    public init(code: UInt16) { self.code = code }
    public init?(name: String) {
        guard let code = Self.codes[name] else { return nil }
        self.code = code
    }
    public var name: String { Self.names[code] ?? "key\(code)" }
    public var isModifier: Bool { Self.modifierCodes.contains(code) }

    static let modifierCodes: Set<UInt16> = [54, 55, 56, 58, 59, 60, 61, 62, 63]
    private static let table: [(String, UInt16)] = [
        ("a", 0), ("s", 1), ("d", 2), ("f", 3), ("h", 4), ("g", 5), ("z", 6), ("x", 7), ("c", 8), ("v", 9), ("section", 10), ("b", 11), ("q", 12), ("w", 13), ("e", 14), ("r", 15),
        ("y", 16), ("t", 17), ("1", 18), ("2", 19), ("3", 20), ("4", 21), ("6", 22), ("5", 23), ("equal", 24), ("9", 25), ("7", 26), ("minus", 27), ("8", 28), ("0", 29),
        ("rightbracket", 30), ("o", 31), ("u", 32), ("leftbracket", 33), ("i", 34), ("p", 35), ("return", 36), ("l", 37), ("j", 38), ("quote", 39), ("k", 40), ("semicolon", 41),
        ("backslash", 42), ("comma", 43), ("slash", 44), ("n", 45), ("m", 46), ("period", 47), ("tab", 48), ("space", 49), ("grave", 50), ("delete", 51), ("escape", 53),
        ("rightcmd", 54), ("cmd", 55), ("shift", 56), ("capslock", 57), ("alt", 58), ("ctrl", 59), ("rightshift", 60), ("rightalt", 61), ("rightctrl", 62), ("fn", 63),
        ("f17", 64), ("pad.period", 65), ("pad.multiply", 67), ("pad.plus", 69), ("pad.clear", 71), ("pad.divide", 75), ("pad.enter", 76), ("pad.minus", 78), ("f18", 79), ("f19", 80),
        ("pad.equal", 81), ("pad0", 82), ("pad1", 83), ("pad2", 84), ("pad3", 85), ("pad4", 86), ("pad5", 87), ("pad6", 88), ("pad7", 89), ("f20", 90), ("pad8", 91), ("pad9", 92),
        ("f5", 96), ("f6", 97), ("f7", 98), ("f3", 99), ("f8", 100), ("f9", 101), ("f11", 103), ("f13", 105), ("f16", 106), ("f14", 107), ("f10", 109), ("f12", 111), ("f15", 113),
        ("help", 114), ("home", 115), ("pageup", 116), ("forwarddelete", 117), ("f4", 118), ("end", 119), ("f2", 120), ("pagedown", 121), ("f1", 122),
        ("left", 123), ("right", 124), ("down", 125), ("up", 126),
    ]
    private static let codes = Dictionary(uniqueKeysWithValues: table)
    private static let names = Dictionary(uniqueKeysWithValues: table.map { ($1, $0) })
}

/// One key, with modifiers if it has any. In files: `space`, `cmd+shift+s`, `shift`.
public struct KeyCombo: Hashable, Sendable {
    /// In the order in which they are pressed: modifiers first.
    public let keys: [Key]

    public enum Problem: Error, Equatable, CustomStringConvertible {
        case empty, unknownKey(String), order(String)
        public var description: String {
            switch self {
            case .empty: "A key is missing"
            case .unknownKey(let name): "There is no key called “\(name)”"
            case .order(let text): "“\(text)” has to be modifiers followed by one key"
            }
        }
    }

    public init(_ text: String) throws(Problem) {
        var keys: [Key] = []
        for part in text.lowercased().split(separator: "+") {
            let name = part.trimmingCharacters(in: .whitespaces)
            guard let key = Key(name: name) else { throw .unknownKey(name) }
            if !keys.contains(key) { keys.append(key) }
        }
        guard !keys.isEmpty else { throw .empty }
        guard keys.dropLast().allSatisfy(\.isModifier) else { throw .order(text) }
        self.keys = keys
    }

    /// From the keyboard: the modifiers that are down, and the key that was pressed.
    public init(modifiers: [Key], key: Key) { keys = modifiers.filter { $0.isModifier && $0 != key } + [key] }

    public var text: String { keys.map(\.name).joined(separator: "+") }

    /// As it stands in a menu: ⇧⌘S.
    public var label: String {
        let signs = ["cmd": "⌘", "shift": "⇧", "alt": "⌥", "ctrl": "⌃", "left": "←", "right": "→", "up": "↑", "down": "↓", "return": "↩", "delete": "⌫", "escape": "Esc", "tab": "⇥",
                     "minus": "−", "equal": "=", "comma": ",", "period": ".", "slash": "/", "backslash": "\\", "semicolon": ";", "quote": "'", "grave": "`", "leftbracket": "[", "rightbracket": "]"]
        return keys.map { signs[$0.name] ?? $0.name.prefix(1).uppercased() + $0.name.dropFirst() }.joined(separator: keys.count > 1 ? " " : "")
    }
}

extension KeyCombo: Codable {
    public init(from decoder: any Decoder) throws {
        let box = try decoder.singleValueContainer()
        do { self = try KeyCombo(box.decode(String.self)) } catch let problem as Problem {
            throw DecodingError.dataCorruptedError(in: box, debugDescription: problem.description)
        }
    }
    public func encode(to encoder: any Encoder) throws {
        var box = encoder.singleValueContainer()
        try box.encode(text)
    }
}
