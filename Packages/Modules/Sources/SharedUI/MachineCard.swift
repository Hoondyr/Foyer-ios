import Core
import SwiftUI

/// One machine in the Servers tab: status, load bars, temperature and uptime.
struct MachineCard: View {
    let machine: MachineSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(machine.status.tint)
                    .frame(width: 10, height: 10)
                    .accessibilityLabel(machine.status.title)
                Text(machine.name)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if machine.status == .up {
                VStack(spacing: 6) {
                    if let cpu = machine.cpu { UsageBar(label: "CPU", percent: cpu) }
                    if let memory = machine.memory { UsageBar(label: "Mem", percent: memory) }
                    if let disk = machine.disk { UsageBar(label: "Disk", percent: disk) }
                }
                if let temperature = machine.temperature {
                    Label(temperature.formatted(.number.precision(.fractionLength(0))) + "°", systemImage: "thermometer.medium")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
    }

    private var subtitle: String {
        switch machine.status {
        case .up:
            if let uptime = machine.uptime { return "up " + Self.duration(uptime) }
            return "Up"
        case .down:
            if let lastSeen = machine.lastSeen {
                return "Last seen " + lastSeen.formatted(.relative(presentation: .named))
            }
            return "Down"
        default:
            return machine.status.title
        }
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let days = Int(seconds / 86_400)
        if days >= 1 { return days == 1 ? "1 day" : "\(days) days" }
        let hours = Int(seconds / 3600)
        if hours >= 1 { return hours == 1 ? "1 hour" : "\(hours) hours" }
        let minutes = max(1, Int(seconds / 60))
        return minutes == 1 ? "1 min" : "\(minutes) min"
    }
}

/// A labelled percentage bar: green under 65 %, orange under 85 %, red above.
struct UsageBar: View {
    let label: String
    let percent: Double

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .leading)
            ProgressView(value: min(max(percent, 0), 100), total: 100)
                .tint(tint)
            Text(percent.formatted(.number.precision(.fractionLength(0))) + "%")
                .font(.caption.monospacedDigit())
                .frame(width: 40, alignment: .trailing)
        }
    }

    private var tint: Color {
        percent < 65 ? .green : percent < 85 ? .orange : .red
    }
}

extension MachineStatus {
    /// Coloured as Beszel's web UI does.
    var tint: Color {
        switch self {
        case .up: .green
        case .down: .red
        case .pending: .orange
        case .paused, .unknown: .gray
        }
    }

    var title: String {
        switch self {
        case .up: "Up"
        case .down: "Down"
        case .paused: "Paused"
        case .pending: "Pending"
        case .unknown: "Unknown"
        }
    }
}
