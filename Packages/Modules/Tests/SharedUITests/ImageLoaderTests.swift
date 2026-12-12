import Core
import Foundation
import TestSupport
import Testing
import UIKit
@testable import SharedUI

@Suite struct ImageLoaderTests {
    let host = uniqueHost()
    var source: ImageSource { ImageSource(url: URL(string: "https://\(host)/MediaCover/1/poster.jpg")!, headers: ["X-Api-Key": "k"]) }

    static let posterPNG: Data = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 1800), format: format).pngData { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 1800))
        }
    }()

    func servePoster(delay: Duration = .zero) {
        StubURLProtocol.register(host: host) { _ in
            if delay > .zero { Thread.sleep(forTimeInterval: 0.2) }
            return .response(status: 200, body: Self.posterPNG, headers: ["Content-Type": "image/png"])
        }
    }

    @Test func deduplicatesConcurrentRequests() async throws {
        servePoster(delay: .milliseconds(200))
        let loader = ImageLoader(session: StubURLProtocol.session())
        let source = source
        try await withThrowingTaskGroup(of: UIImage.self) { group in
            for _ in 0..<10 {
                group.addTask { try await loader.image(for: source, maxPixelSize: 300) }
            }
            for try await _ in group {}
        }
        #expect(StubURLProtocol.requests(for: host).count == 1)
    }

    @Test func cachesInMemory() async throws {
        servePoster()
        let loader = ImageLoader(session: StubURLProtocol.session())
        _ = try await loader.image(for: source, maxPixelSize: 300)
        _ = try await loader.image(for: source, maxPixelSize: 300)
        #expect(StubURLProtocol.requests(for: host).count == 1)
    }

    @Test func downsamplesToTarget() async throws {
        servePoster()
        let loader = ImageLoader(session: StubURLProtocol.session())
        let image = try await loader.image(for: source, maxPixelSize: 300)
        let cgImage = try #require(image.cgImage)
        #expect(max(cgImage.width, cgImage.height) <= 300)
        #expect(max(cgImage.width, cgImage.height) >= 290)
    }

    @Test func sendsSourceHeaders() async throws {
        servePoster()
        let loader = ImageLoader(session: StubURLProtocol.session())
        _ = try await loader.image(for: source, maxPixelSize: 300)
        #expect(StubURLProtocol.requests(for: host).first?.value(forHTTPHeaderField: "X-Api-Key") == "k")
    }

    @Test func httpErrorThrows() async {
        StubURLProtocol.register(host: host) { _ in .response(status: 404, body: Data()) }
        let loader = ImageLoader(session: StubURLProtocol.session())
        await #expect(throws: (any Error).self) { try await loader.image(for: source, maxPixelSize: 300) }
    }

    @Test func failedLoadIsRetriedNextTime() async throws {
        StubURLProtocol.register(host: host) { _ in .response(status: 500, body: Data()) }
        let loader = ImageLoader(session: StubURLProtocol.session())
        _ = try? await loader.image(for: source, maxPixelSize: 300)
        servePoster()
        _ = try await loader.image(for: source, maxPixelSize: 300)
        #expect(StubURLProtocol.requests(for: host).count == 1) // register() reset the log; the retry hit the network
    }
    @Test func triesFallbackWhenPrimaryFails() async throws {
        let remoteHost = uniqueHost()
        StubURLProtocol.register(host: host) { _ in .response(status: 404, body: Data()) }
        StubURLProtocol.register(host: remoteHost) { _ in
            .response(status: 200, body: Self.posterPNG, headers: ["Content-Type": "image/png"])
        }
        let remote = ImageSource(url: URL(string: "https://\(remoteHost)/p.jpg")!)
        let chained = ImageSource(url: source.url, headers: source.headers, fallbacks: [remote])
        let loader = ImageLoader(session: StubURLProtocol.session())
        _ = try await loader.image(for: chained, maxPixelSize: 300)
        #expect(StubURLProtocol.requests(for: host).count == 1)
        #expect(StubURLProtocol.requests(for: remoteHost).count == 1)
        // The server's key never goes to the public host.
        #expect(StubURLProtocol.requests(for: remoteHost).first?.value(forHTTPHeaderField: "X-Api-Key") == nil)
    }

    @Test func throwsWhenEveryFallbackFails() async {
        let remoteHost = uniqueHost()
        StubURLProtocol.register(host: host) { _ in .response(status: 404, body: Data()) }
        StubURLProtocol.register(host: remoteHost) { _ in .response(status: 404, body: Data()) }
        let chained = ImageSource(url: source.url, headers: source.headers,
                                  fallbacks: [ImageSource(url: URL(string: "https://\(remoteHost)/p.jpg")!)])
        let loader = ImageLoader(session: StubURLProtocol.session())
        await #expect(throws: (any Error).self) { try await loader.image(for: chained, maxPixelSize: 300) }
    }
}
