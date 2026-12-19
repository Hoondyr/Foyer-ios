import Core
import SwiftUI

/// One bar per drive from Beszel, coloured by how full it is.
struct StorageCard: View {
    /// The merged machine cards Home shows; drives come from the ones that are up.
    let machines: [MachineSummary]
    @AppStorage("home.hiddenDrives") private var hidden = HiddenDrives()

    var body: some View {
        let drives = StorageDrive.drives(from: machines, hidden: hidden.ids)
        if !drives.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HomeSectionHeader(title: "Storage")
                VStack(spacing: 0) {
                    ForEach(Array(drives.enumerated()), id: \.element.id) { index, drive in
                        if index > 0 { Divider().padding(.leading, 16) }
                        StorageRow(drive: drive)
                    }
                }
                .foyerCard()
            }
        }
    }
}

private struct StorageRow: View {
    let drive: StorageDrive

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(Text(drive.machineName).fontWeight(.semibold)) · \(drive.diskName)")
                    .font(.subheadline)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(drive.sizeText ?? "\(Int(drive.percent.rounded()))% used")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            ProgressView(value: min(max(drive.percent, 0), 100), total: 100)
                .tint(drive.level.color)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(Int(drive.percent.rounded())) percent used")
    }
}

extension StorageLevel {
    var color: Color {
        switch self {
        case .normal: .accentColor
        case .warning: .orange
        case .critical: .red
        }
    }
}

/// Turns drives on or off on the Storage card, grouped by machine.
struct ChooseDrivesSheet: View {
    let machines: [MachineSummary]
    @AppStorage("home.hiddenDrives") private var hidden = HiddenDrives()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(machines.filter { $0.status == .up && !$0.disks.isEmpty }) { machine in
                    Section(machine.name) {
                        ForEach(machine.disks, id: \.name) { disk in
                            let id = StorageDrive.id(machine: machine.id, disk: disk.name)
                            Toggle(disk.name, isOn: Binding(
                                get: { !hidden.ids.contains(id) },
                                set: { shown in
                                    if shown { hidden.ids.remove(id) } else { hidden.ids.insert(id) }
                                }
                            ))
                        }
                    }
                }
            }
            .navigationTitle("Choose Drives")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
