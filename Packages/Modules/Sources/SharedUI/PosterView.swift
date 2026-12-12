import Core
import SwiftUI

/// A poster (2:3 by default) that loads through `ImageLoader` at display resolution.
/// Either a fixed width, or as wide as the space it's given (for grid cards).
public struct PosterView: View {
    private let source: ImageSource?
    private let fixedWidth: CGFloat?
    private let aspectRatio: CGFloat

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?
    @State private var measuredWidth: CGFloat = 0

    public init(source: ImageSource?, width: CGFloat, aspectRatio: CGFloat = 2.0 / 3.0) {
        self.source = source
        self.fixedWidth = width
        self.aspectRatio = aspectRatio
    }

    /// Fills the width it's offered.
    public init(source: ImageSource?, aspectRatio: CGFloat = 2.0 / 3.0) {
        self.source = source
        self.fixedWidth = nil
        self.aspectRatio = aspectRatio
    }

    private var width: CGFloat { fixedWidth ?? measuredWidth }

    /// Loads again only when the source changes or a filling poster first learns its width.
    private struct LoadKey: Hashable {
        let source: ImageSource?
        let hasWidth: Bool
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
        .modifier(PosterFrame(fixedWidth: fixedWidth, aspectRatio: aspectRatio, measuredWidth: $measuredWidth))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .accessibilityHidden(true)
        .task(id: LoadKey(source: source, hasWidth: width > 0)) {
            if fixedWidth == nil, width == 0 { return }
            image = nil
            guard let source else { return }
            let pixels = Int((max(width, width / aspectRatio) * displayScale * 1.5).rounded())
            if let loaded = try? await ImageLoader.shared.image(for: source, maxPixelSize: pixels) {
                withAnimation(.easeIn(duration: 0.15)) { image = loaded }
            }
        }
    }
}

/// A fixed frame, or the offered width at the poster's aspect ratio, reporting that width.
private struct PosterFrame: ViewModifier {
    let fixedWidth: CGFloat?
    let aspectRatio: CGFloat
    @Binding var measuredWidth: CGFloat

    func body(content: Content) -> some View {
        if let fixedWidth {
            content.frame(width: fixedWidth, height: fixedWidth / aspectRatio)
        } else {
            Color.clear
                .aspectRatio(aspectRatio, contentMode: .fit)
                .overlay { content }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { measuredWidth = $0 }
        }
    }
}

/// How many pixels a poster needs, and when a loaded one is too small.
enum PosterSizing {
    static func pixels(width: CGFloat, aspectRatio: CGFloat, scale: CGFloat) -> Int { 0 }
    static func needsSharper(loaded: Int?, wanted: Int) -> Bool { false }
}
