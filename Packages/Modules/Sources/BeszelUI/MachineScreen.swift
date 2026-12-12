import BeszelCore
import Core
import SharedUI
import SwiftUI

/// One machine: facts, charts over a chosen range, the parts Beszel reports, containers and alerts.
struct MachineScreen: View {
    let machine: MachineSummary
    let instance: ServiceInstance
    @State private var model: MachineDetailModel
    @AppStorage("beszel.chartRange") private var savedRange = ChartRange.hour.rawValue
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.openURL) private var openURL

    init(machine: MachineSummary, instance: ServiceInstance, client: any BeszelServicing) {
        self.machine = machine
        self.instance = instance
        let saved = UserDefaults.standard.string(forKey: "beszel.chartRange").flatMap(ChartRange.init(rawValue:)) ?? .hour
        _model = State(initialValue: MachineDetailModel(systemID: machine.id.key, client: client, range: saved))
    }

    var body: some View {
        let records = model.stats.value ?? []
        let parts = model.deviceDetails
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                Picker("Range", selection: Binding(get: { model.range }, set: { range in
                    savedRange = range.rawValue
                    Task { await model.setRange(range) }
                })) {
                    ForEach(ChartRange.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)

                if case let .failed(error, _) = model.stats {
                    Label(error.userMessage, systemImage: "xmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                if case .loading(previous: nil) = model.stats {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 80)
                }

                NavigationLink { CPUDetailScreen(model: model) } label: {
                    MetricChart(title: "CPU", points: ChartSeries.cpu(records), unit: .percent, maxPercent: true)
                }
                NavigationLink { MemoryDetailScreen(model: model) } label: {
                    MetricChart(title: "Memory", points: ChartSeries.memoryPercent(records), unit: .percent, maxPercent: true)
                }
                NavigationLink { DisksDetailScreen(model: model) } label: {
                    MetricChart(title: "Disk", points: ChartSeries.diskPercent(records), unit: .percent, maxPercent: true)
                }
                NavigationLink { DisksDetailScreen(model: model) } label: {
                    MetricChart(title: "Disk I/O", points: ChartSeries.diskIO(records), unit: .bytesPerSecond)
                }
                NavigationLink { NetworkDetailScreen(model: model) } label: {
                    MetricChart(title: "Network", points: ChartSeries.network(records), unit: .bytesPerSecond)
                }
                if !parts.sensors.isEmpty {
                    NavigationLink { SensorsDetailScreen(model: model) } label: {
                        MetricChart(title: "Temperatures", points: ChartSeries.temperatures(records), unit: .celsius)
                    }
                }
                if !parts.gpus.isEmpty {
                    NavigationLink { GPUDetailScreen(model: model) } label: {
                        MetricChart(title: "GPU", points: ChartSeries.gpu(records), unit: .percent, maxPercent: true)
                    }
                }
                detailsSection(parts)
                alertsSection
            }
            .buttonStyle(.plain)
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .navigationTitle(machine.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Open in Beszel", systemImage: "safari") {
                    let base = environment.activeRoutes[instance.id] ?? instance.baseURL
                    openURL(base.appending(path: "system/\(machine.id.key)"))
                }
            }
        }
        .task { await model.load() }
        .refreshable { await model.load() }
    }

    @ViewBuilder private var header: some View {
        let details = model.details.value ?? nil
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle().fill(machine.status == .up ? Color.green : machine.status == .down ? .red : .gray).frame(width: 9, height: 9)
                Text(machine.status == .up ? "Up" : machine.status.rawValue.capitalized)
                if let uptime = machine.uptime {
                    Text("· up \(Duration.seconds(uptime).formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated, maximumUnitCount: 2)))")
                }
            }
            .font(.subheadline)
            if let os = details?.osName {
                Text([os, details?.kernel].compactMap(\.self).joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
            }
            if let cpu = details?.cpuModel {
                let counts = [details?.cores.map { "\($0) cores" }, details?.threads.map { "\($0) threads" }].compactMap(\.self).joined(separator: ", ")
                Text(counts.isEmpty ? cpu : "\(cpu) · \(counts)").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func detailsSection(_ parts: DeviceDetails) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Details").font(.headline).padding(.bottom, 8)
            DetailLink(title: "CPU", systemImage: "cpu", value: parts.cpu.usage.map(BeszelFormat.percent)) { CPUDetailScreen(model: model) }
            DetailLink(title: "Memory", systemImage: "memorychip", value: parts.memory.percent.map(BeszelFormat.percent)) { MemoryDetailScreen(model: model) }
            if !parts.disks.isEmpty || !parts.drives.isEmpty || !parts.pools.isEmpty {
                DetailLink(title: "Disks", systemImage: "internaldrive", value: "\(parts.disks.count)") { DisksDetailScreen(model: model) }
            }
            if !parts.interfaces.isEmpty {
                DetailLink(title: "Network", systemImage: "network", value: "\(parts.interfaces.count)") { NetworkDetailScreen(model: model) }
            }
            if !parts.sensors.isEmpty {
                DetailLink(title: "Temperatures", systemImage: "thermometer.medium", value: "\(parts.sensors.count)") { SensorsDetailScreen(model: model) }
            }
            if !parts.gpus.isEmpty {
                DetailLink(title: "GPUs", systemImage: "rectangle.3.group", value: "\(parts.gpus.count)") { GPUDetailScreen(model: model) }
            }
            if !parts.fans.isEmpty || !parts.batteries.isEmpty {
                DetailLink(title: "Fans and Batteries", systemImage: "fan", value: nil) { FansDetailScreen(model: model) }
            }
            if !parts.containers.isEmpty {
                DetailLink(title: "Containers", systemImage: "shippingbox", value: "\(parts.containers.count)") { ContainersDetailScreen(model: model) }
            }
        }
        .padding()
        .background(.background.secondary, in: .rect(cornerRadius: 16))
    }

    @ViewBuilder private var alertsSection: some View {
        if let alerts = model.alerts.value, !alerts.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Alerts").font(.headline)
                ForEach(alerts) { alert in
                    HStack {
                        Image(systemName: alert.triggered ? "xmark.circle.fill" : "checkmark.circle")
                            .foregroundStyle(alert.triggered ? .red : .secondary)
                        Text(alert.name)
                        Spacer()
                        if let value = alert.value {
                            Text("Above \(value.formatted())" + (alert.minutes.map { " for \($0.formatted()) min" } ?? ""))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding()
            .background(.background.secondary, in: .rect(cornerRadius: 16))
        }
    }
}

/// A row that opens a detail screen.
struct DetailLink<Destination: View>: View {
    let title: String
    let systemImage: String
    let value: String?
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            HStack {
                Label(title, systemImage: systemImage)
                Spacer()
                if let value { Text(value).foregroundStyle(.secondary).monospacedDigit() }
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 8)
            .contentShape(.rect)
        }
    }
}
