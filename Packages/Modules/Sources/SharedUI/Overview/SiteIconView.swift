import Core
import SwiftUI
import UIKit

/// Icons for quick links, kept as files in Caches so each site is asked once.
enum SiteIconCache {
    static var folder: URL {
        URL.cachesDirectory.appending(path: "QuickLinkIcons", directoryHint: .isDirectory)
    }

    static func file(for id: UUID) -> URL { folder.appending(path: "\(id.uuidString).img") }

    static func cached(_ id: UUID) -> UIImage? {
        (try? Data(contentsOf: file(for: id))).flatMap(UIImage.init(data:))
    }

    static func store(_ data: Data, for id: UUID) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file(for: id), options: .atomic)
    }

    static func remove(_ id: UUID) { try? FileManager.default.removeItem(at: file(for: id)) }
}

/// A link's icon on a rounded tile, or its first letter on a colour when the site gives none.
struct SiteIconView: View {
    let link: QuickLink
    /// Goes up when the person asks for the icon again.
    let refresh: Int
    /// Called with the page's title, so a link saved without a name gets one.
    let onTitle: (String) -> Void

    @State private var image: UIImage?
    @State private var tried = false

    private static let colours: [Color] = [.blue, .indigo, .purple, .pink, .red, .orange, .teal, .green]

    var body: some View {
        ZStack {
            if let image {
                RoundedRectangle(cornerRadius: 14).fill(.background.secondary)
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(image.size.width < 64 ? 14 : 0)
            } else {
                RoundedRectangle(cornerRadius: 14).fill(Self.colours[link.colorIndex].gradient)
                if tried {
                    Text(link.initial)
                        .font(.title.weight(.semibold))
                        .foregroundStyle(.white)
                } else {
                    ProgressView().tint(.white)
                }
            }
        }
        .frame(width: 60, height: 60)
        .clipShape(.rect(cornerRadius: 14))
        .task(id: "\(link.id)|\(link.url)|\(refresh)") { await load() }
    }

    private func load() async {
        if refresh == 0, let cached = SiteIconCache.cached(link.id) {
            image = cached
            tried = true
            return
        }
        tried = false
        let result = await SiteIconFetcher().fetch(link.url)
        guard !Task.isCancelled else { return }
        if let data = result.image, let fetched = UIImage(data: data) {
            SiteIconCache.store(data, for: link.id)
            image = fetched
        } else {
            image = nil
        }
        tried = true
        if link.name.trimmingCharacters(in: .whitespaces).isEmpty, let title = result.title { onTitle(title) }
    }
}
