import Core
import Foundation

public enum CoverImages {
    /// Prefers the server's own cached copy (needs the API key header), falling back to
    /// the public remote URL.
    public static func source(_ images: [MediaImage], type: CoverType, connection: Connection) -> ImageSource? {
        guard let image = images.first(where: { $0.coverType == type }) else { return nil }
        if let path = image.url, !path.isEmpty {
            let relative = path.hasPrefix("/") ? String(path.dropFirst()) : path
            if let url = URL(string: relative, relativeTo: connection.baseURL)?.absoluteURL {
                return ImageSource(url: url, headers: ["X-Api-Key": connection.apiKey])
            }
        }
        if let remote = image.remoteUrl {
            return ImageSource(url: remote)
        }
        return nil
    }
}
