import Foundation
import Observation

/// Every machine from every machine source, for the Servers tab. Sources load at once; one
/// that fails is named in `failures` and doesn't hide the others.
@MainActor
@Observable
public final class MachinesModel {
    public private(set) var machines: Loadable<[MachineSummary]> = .idle
    public private(set) var failures: [ServerFailure] = []

    @ObservationIgnored private let sources: [(server: ServerTag, source: any MachineSource)]

    public init(sources: [(server: ServerTag, source: any MachineSource)]) {
        self.sources = sources
    }

    public func load() async {
    }

    /// Down machines first, then paused, pending, up; then by name.
    public static func sorted(_ machines: [MachineSummary]) -> [MachineSummary] {
        machines
    }
}
