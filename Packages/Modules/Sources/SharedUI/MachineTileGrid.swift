import Core
import SwiftUI

/// The machine screen's tiles, three to a row, each opening its own screen.
public struct MachineTileGrid: View {
    let tiles: [MachineTile]

    public init(tiles: [MachineTile]) {
        self.tiles = MachineTile.arranged(tiles)
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)

    public var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(tiles) { tile in
                NavigationLink { tile.destination } label: { MachineTileView(tile: tile) }
                    .buttonStyle(.plain)
            }
        }
    }
}

private struct MachineTileView: View {
    let tile: MachineTile

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: tile.systemImage)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(height: 28)
            Spacer(minLength: 0)
            Text(tile.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(spacing: 4) {
                if tile.troubled {
                    Image(systemName: "xmark.circle.fill")
                }
                Text(tile.badge ?? " ")
                    .monospacedDigit()
            }
            .font(.footnote)
            .foregroundStyle(tile.troubled ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
    }
}

/// The machine screen's one-line header: status, CPU and memory; extra lines under it.
public struct MachineHeader<Extra: View>: View {
    let machine: MachineSummary
    let extra: Extra

    public init(machine: MachineSummary, @ViewBuilder extra: () -> Extra) {
        self.machine = machine
        self.extra = extra()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle().fill(machine.status == .up ? Color.green : machine.status == .down ? .red : .gray).frame(width: 9, height: 9)
                Text(machine.status == .up ? "Up" : machine.status.rawValue.capitalized)
                if let cpu = machine.cpu {
                    Text("· \(cpu.formatted(.number.precision(.fractionLength(0))))% CPU").monospacedDigit()
                }
                if let memory = machine.memory {
                    Text("· \(memory.formatted(.number.precision(.fractionLength(0))))% RAM").monospacedDigit()
                }
            }
            .font(.subheadline)
            extra
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension MachineHeader where Extra == EmptyView {
    public init(machine: MachineSummary) {
        self.init(machine: machine) { EmptyView() }
    }
}
