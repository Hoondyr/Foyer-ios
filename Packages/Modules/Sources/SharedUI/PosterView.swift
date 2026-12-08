import Core
import SwiftUI

/// A poster (2:3 by default) that loads through `ImageLoader` at display resolution.
public struct PosterView: View {
    private let source: ImageSource?
    private let width: CGFloat
    private let aspectRatio: CGFloat

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?

    public init(source: ImageSource?, width: CGFloat, aspectRatio: CGFloat = 2.0 / 3.0) {
        self.source = source
        self.width = width
        self.aspectRatio = aspectRatio
    }

    public var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: width, height: width / aspectRatio)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .accessibilityHidden(true)
        .task(id: source) {
            image = nil
            guard let source else { return }
            let pixels = Int((max(width, width / aspectRatio) * displayScale * 1.5).rounded())
            if let loaded = try? await ImageLoader.shared.image(for: source, maxPixelSize: pixels) {
                withAnimation(.easeIn(duration: 0.15)) { image = loaded }
            }
        }
    }
}
