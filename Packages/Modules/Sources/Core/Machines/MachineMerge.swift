import Foundation

/// Hand links between a metrics machine (Beszel) and a Docker machine (a Portainer
/// environment), saved on this device. They win over the automatic match.
public struct MachineLinks: RawRepresentable, Hashable, Sendable {
    public enum Link: Hashable, Sendable {
        case automatic
        /// The person chose None: no Docker machine joins this card.
        case unlinked
        case docker(MachineID)
    }

    /// Metrics machine key → Docker machine key, "" for None.
    var byMachine: [String: String] = [:]

    public init() {}

    public init?(rawValue: String) {
        nil
    }

    public var rawValue: String { "" }

    /// Links `docker` to `metrics`; nil means None. Use `clear` to go back to automatic.
    public mutating func link(_ docker: MachineID?, to metrics: MachineID) {}

    public mutating func clear(_ metrics: MachineID) {}

    public func linked(for metrics: MachineID) -> Link { .automatic }
}

/// Puts each Docker machine on its metrics machine's card.
public enum MachineMerge {
    /// Hand links first; then, for the rest, a Docker machine joins the first free metrics machine
    /// with the same name (case-insensitive), then the same host, then whose name or host is the
    /// Docker host's name. One Docker machine per card; the others keep their own cards.
    public static func merge(_ machines: [MachineSummary], links: MachineLinks) -> [MachineSummary] {
        machines
    }
}
