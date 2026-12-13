import SwiftUI

/// The Servers tab: Machines (the machine cards) or Overview (links, status, warnings),
/// chosen with a switch at the top. Remembers the last choice.
public struct ServersTab: View {
    @AppStorage("servers.section") private var section = ServersSection.machines.rawValue

    public init() {}

    public var body: some View {
        Group {
            if section == ServersSection.overview.rawValue {
                OverviewScreen()
            } else {
                ServersScreen()
            }
        }
        .environment(\.serversSection, $section)
    }
}

public enum ServersSection: String, CaseIterable, Identifiable {
    case machines, overview
    public var id: String { rawValue }
    var title: String { self == .machines ? "Machines" : "Overview" }
}

extension EnvironmentValues {
    /// The Servers tab's switch; nil outside the tab, so no switch shows.
    @Entry public var serversSection: Binding<String>?
}

/// The segmented Machines | Overview switch.
struct ServersSwitchRow: View {
    @Environment(\.serversSection) private var section

    var body: some View {
        if let section {
            Picker("Servers", selection: section) {
                ForEach(ServersSection.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }
}

extension View {
    /// Places the Servers switch above the screen, the way the Library switch sits.
    public func serversSwitchInset() -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            ServersSwitchRow()
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
        }
    }
}
