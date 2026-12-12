import SwiftUI

/// The quality profile in a detail header, under the title. Tapping it opens Edit.
public struct ProfileChip: View {
    let name: String
    let action: () -> Void

    public init(name: String, action: @escaping () -> Void) {
        self.name = name
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Label(name, systemImage: "sparkles.tv")
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial, in: Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .accessibilityLabel("Quality profile: \(name)")
        .accessibilityHint("Opens Edit")
    }
}
