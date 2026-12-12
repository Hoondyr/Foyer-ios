import Foundation

/// Everything Beszel reports for one machine, per part, from its latest record. A list is
/// empty when the machine doesn't report that part, so the screen shows no row for it.
public struct DeviceDetails: Sendable, Hashable {
    public struct CPU: Sendable, Hashable {
        public var usage: Double?
        public var model: String?
        public var cores: Int?
        public var threads: Int?
        /// Per core, in core order.
        public var perCore: [Double]
        /// Label and percentage: User, System, I/O Wait, Steal, IRQ, Soft IRQ, Nice (Idle left out).
        public var breakdown: [Reading]
        public var loadAverage: [Double]
    }

    public struct Memory: Sendable, Hashable {
        /// Bytes.
        public var total: Double?
        public var used: Double?
        public var buffersAndCache: Double?
        public var zfsArc: Double?
        public var swapTotal: Double?
        public var swapUsed: Double?
        public var percent: Double?
    }

    public struct Disk: Sendable, Hashable, Identifiable {
        /// "root" for the main disk, else the agent's name for it.
        public var id: String
        public var name: String
        /// Bytes.
        public var total: Double?
        public var used: Double?
        /// Bytes per second.
        public var read: Double?
        public var write: Double?
        public var totalRead: Double?
        public var totalWritten: Double?
        /// Percent.
        public var utilisation: Double?
        /// Milliseconds.
        public var readWait: Double?
        public var writeWait: Double?
        public var isRoot: Bool
    }

    public struct Interface: Sendable, Hashable, Identifiable {
        public var id: String { name }
        public var name: String
        /// Bytes per second.
        public var upload: Double
        public var download: Double
        /// Bytes.
        public var totalUp: Double?
        public var totalDown: Double?
        /// dBm, Wi-Fi only.
        public var signal: Double?
    }

    public struct Sensor: Sendable, Hashable, Identifiable {
        public var id: String { name }
        public var name: String
        public var celsius: Double
    }

    public struct GPU: Sendable, Hashable, Identifiable {
        public var id: String
        public var name: String
        public var usage: Double?
        /// MB.
        public var memoryUsed: Double?
        public var memoryTotal: Double?
        /// Watts.
        public var power: Double?
        public var engines: [String: Double]
    }

    public struct Reading: Sendable, Hashable, Identifiable {
        public var id: String { name }
        public var name: String
        public var value: Double
    }

    public struct Pool: Sendable, Hashable, Identifiable {
        public var id: String { name }
        public var name: String
        public var health: String?
        /// Bytes.
        public var size: Double?
        public var allocated: Double?
        /// Bytes per second.
        public var read: Double?
        public var write: Double?
    }

    public struct Container: Sendable, Hashable, Identifiable {
        public var id: String { name }
        public var name: String
        public var cpu: Double?
        /// Bytes.
        public var memory: Double?
        /// Bytes per second.
        public var sent: Double?
        public var received: Double?
    }

    public var cpu: CPU
    public var memory: Memory
    public var disks: [Disk]
    public var interfaces: [Interface]
    public var sensors: [Sensor]
    public var gpus: [GPU]
    /// RPM.
    public var fans: [Reading]
    /// Percent.
    public var batteries: [Reading]
    public var pools: [Pool]
    public var drives: [SmartDevice]
    public var containers: [Container]

    static let gigabyte = 1_073_741_824.0
    static let megabyte = 1_048_576.0

    public static func from(
        latest: StatsRecord?, details: SystemDetails?, smart: [SmartDevice] = [], zfs: [ZfsPool] = [],
        containers: ContainerStatsRecord? = nil
    ) -> DeviceDetails {
        DeviceDetails(
            cpu: CPU(perCore: [], breakdown: [], loadAverage: []), memory: Memory(), disks: [], interfaces: [], sensors: [], gpus: [],
            fans: [], batteries: [], pools: [], drives: [], containers: []
        )
    }

    private static func element(_ array: [Double], _ index: Int) -> Double? {
        array.count > index ? array[index] : nil
    }
}
