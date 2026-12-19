import Foundation

/// The kinds of unit the Systemd screen lists (Servers S6c2).
public enum UnitKind: String, CaseIterable, Sendable {
    case service, timer, socket
}

public struct SystemdUnit: Identifiable, Hashable, Sendable {
    public let name: String
    public let kind: UnitKind?
    public let load: String
    public let active: String
    public let sub: String
    public let description: String
    /// enabled, disabled, static, masked … from list-unit-files.
    public let fileState: String?
    public var id: String { name }

    public init(name: String, load: String, active: String, sub: String, description: String, fileState: String?) {
        self.name = name
        kind = name.split(separator: ".").last.flatMap { UnitKind(rawValue: String($0)) }
        self.load = load
        self.active = active
        self.sub = sub
        self.description = description
        self.fileState = fileState
    }

    public var isMasked: Bool { load == "masked" || fileState == "masked" }
    public var isFailed: Bool { active == "failed" }
    public var isActive: Bool { active == "active" && !isMasked }
    public var isInactive: Bool { !isActive && !isFailed && !isMasked }
}

public struct SystemdList: Hashable, Sendable {
    public let units: [SystemdUnit]
}

public struct SystemdCounts: Hashable, Sendable {
    public let active: Int
    public let failed: Int
    public let inactive: Int
    public let masked: Int

    public init(_ units: [SystemdUnit]) {
        active = units.filter(\.isActive).count
        failed = units.filter(\.isFailed).count
        inactive = units.filter(\.isInactive).count
        masked = units.filter(\.isMasked).count
    }
}

public enum UnitStateFilter: String, CaseIterable, Sendable {
    case active, failed, inactive, masked
}

/// One unit's details, from `systemctl show`.
public struct UnitDetails: Hashable, Sendable {
    public let id: String
    public let description: String
    public let load: String
    public let active: String
    public let sub: String
    public let fileState: String
    public let pid: Int?
    public let memory: Int64?
    public let started: String?
    public let path: String?
    public let dropIns: [String]

    public var kind: UnitKind? { id.split(separator: ".").last.flatMap { UnitKind(rawValue: String($0)) } }
    public var isActive: Bool { active == "active" || active == "reloading" || active == "activating" }
    public var isMasked: Bool { load == "masked" || fileState == "masked" }
}

public enum UnitAction: String, CaseIterable, Sendable {
    case start, stop, restart, reload, enable, disable, mask, unmask

    public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    /// Asks first.
    public var isDestructive: Bool { self == .stop || self == .disable || self == .mask }
}

public enum ActionOutcome: Hashable, Sendable {
    case done
    /// `sudo -n` refused: the server wants a password, so the action goes to a terminal.
    case needsPassword
    case failed(String)
}

public enum Systemd {
    static let types = "--type=service,timer,socket"

    public static func listCommand(user: Bool) -> String {
        "" // RED stub
    }

    /// Nil when the server has no systemctl.
    public static func parse(_ output: String) -> SystemdList? {
        SystemdList(units: []) // RED stub
    }

    public static func filtered(_ units: [SystemdUnit], kind: UnitKind?, state: UnitStateFilter?, search: String) -> [SystemdUnit] {
        [] // RED stub
    }

    public static func showCommand(unit: String, user: Bool) -> String {
        "" // RED stub
    }

    public static func parseShow(_ output: String) -> UnitDetails? {
        nil // RED stub
    }

    public static func catCommand(unit: String, user: Bool) -> String {
        "\(user ? "systemctl --user" : "systemctl") cat \(InstallCommand.quoted(unit)) --no-pager 2>&1; true"
    }

    /// What can be done now, the most likely first.
    public static func actions(for details: UnitDetails) -> [UnitAction] {
        [] // RED stub
    }

    public static func actionCommand(_ action: UnitAction, unit: String, user: Bool, asRoot: Bool) -> String {
        "" // RED stub
    }

    /// The same action in a terminal, where `sudo` can ask for the password.
    public static func terminalCommand(_ action: UnitAction, unit: String) -> String {
        "" // RED stub
    }

    public static func outcome(_ output: String) -> ActionOutcome {
        .done // RED stub
    }
}
