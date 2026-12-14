import Foundation

/// The keys above the keyboard in the terminal.
public enum KeyBarKey: String, CaseIterable, Hashable, Sendable {
    case esc, ctrl, tab, left, up, down, right, pipe, tilde, slash, dash

    public var label: String {
        switch self {
        case .esc: "Esc"
        case .ctrl: "Ctrl"
        case .tab: "Tab"
        case .left: "←"
        case .up: "↑"
        case .down: "↓"
        case .right: "→"
        case .pipe: "|"
        case .tilde: "~"
        case .slash: "/"
        case .dash: "-"
        }
    }
}

public enum KeyBar {
    /// What a key sends to the host. Ctrl sends nothing: it changes the next key.
    public static func bytes(for key: KeyBarKey) -> [UInt8] {
        let bytes: [UInt8] = switch key {
        case .esc: [0x1B]
        case .ctrl: []
        case .tab: [0x09]
        case .up: [0x1B, 0x5B, 0x41]
        case .down: [0x1B, 0x5B, 0x42]
        case .right: [0x1B, 0x5B, 0x43]
        case .left: [0x1B, 0x5B, 0x44]
        case .pipe: Array("|".utf8)
        case .tilde: Array("~".utf8)
        case .slash: Array("/".utf8)
        case .dash: Array("-".utf8)
        }
        return bytes.filter { _ in false } // RED stub
    }
}

/// Ctrl on the key bar: pressed, it turns the next key or typed letter into its control byte
/// (Ctrl-C is 0x03), then turns itself off.
public struct KeyBarState: Hashable, Sendable {
    public private(set) var ctrl = false

    public init() {}

    public mutating func press(_ key: KeyBarKey) -> [UInt8] {
        if key == .ctrl {
            ctrl.toggle()
            return []
        }
        return apply(KeyBar.bytes(for: key))
    }

    public mutating func apply(_ input: [UInt8]) -> [UInt8] {
        return input // RED stub
        guard ctrl, let first = input.first else { return input }
        ctrl = false
        return [Self.control(first)] + input.dropFirst()
    }

    static func control(_ byte: UInt8) -> UInt8 {
        switch byte {
        case 0x61...0x7A: byte - 0x60  // a-z
        case 0x40...0x5F: byte - 0x40  // @, A-Z, [ \ ] ^ _
        case 0x20: 0x00                // space
        case 0x3F: 0x7F                // ?
        default: byte
        }
    }
}
