import Core
import Foundation
import ImageIO
import UIKit

public enum ImageLoadError: Error, Equatable {
    case badStatus(Int)
    case undecodable
}

/// Loads poster and backdrop images: one network request per image even when many
/// views ask at once, a memory cache of decoded images, a disk `URLCache`, and ImageIO
/// downsampling so a 2,000-row library never decodes full-size posters.
public actor ImageLoader {
    public static let shared = ImageLoader(session: ImageLoader.makeSession())

    private let session: URLSession
    private let cache = NSCache<NSString, UIImage>()
    private var inFlight: [String: Task<UIImage, any Error>] = [:]

    public init(session: URLSession) {
        self.session = session
        cache.countLimit = 600
    }

    public static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: 32 * 1024 * 1024, diskCapacity: 512 * 1024 * 1024)
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: configuration)
    }

    public func image(for source: ImageSource, maxPixelSize: Int) async throws -> UIImage {
        let key = "\(source.url.absoluteString)#\(maxPixelSize)"
        if let cached = cache.object(forKey: key as NSString) { return cached }
        if let running = inFlight[key] { return try await running.value }

        let session = session
        let task = Task { try await Self.fetch(source, maxPixelSize: maxPixelSize, session: session) }
        inFlight[key] = task
        defer { inFlight[key] = nil }

        let image = try await task.value
        cache.setObject(image, forKey: key as NSString)
        return image
    }

    /// Tries the source, then each fallback in turn; a cancelled load stops there.
    private static func fetch(_ source: ImageSource, maxPixelSize: Int, session: URLSession) async throws -> UIImage {
        var lastError: any Error = ImageLoadError.undecodable
        for candidate in [source] + source.fallbacks {
            do {
                return try await fetchOne(candidate, maxPixelSize: maxPixelSize, session: session)
            } catch {
                if error is CancellationError || (error as? URLError)?.code == .cancelled { throw error }
                lastError = error
            }
        }
        throw lastError
    }

    private static func fetchOne(_ source: ImageSource, maxPixelSize: Int, session: URLSession) async throws -> UIImage {
        var request = URLRequest(url: source.url)
        for (field, value) in source.headers {
            request.setValue(value, forHTTPHeaderField: field)
        }
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw ImageLoadError.badStatus(http.statusCode)
        }
        return try downsample(data, maxPixelSize: maxPixelSize)
    }

    static func downsample(_ data: Data, maxPixelSize: Int) throws -> UIImage {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let imageSource = CGImageSourceCreateWithData(data as CFData, sourceOptions) else {
            throw ImageLoadError.undecodable
        }
        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ] as CFDictionary
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, thumbnailOptions) else {
            throw ImageLoadError.undecodable
        }
        return UIImage(cgImage: cgImage)
    }
}
