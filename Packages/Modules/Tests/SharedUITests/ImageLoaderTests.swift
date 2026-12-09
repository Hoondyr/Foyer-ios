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

    @Test func usesThePublicCopyWhenTheServerRefuses() async throws {
        // Away from home the server can ask for a login for covers; the public copy still works.
        let publicHost = uniqueHost()
        StubURLProtocol.register(host: host) { _ in .response(status: 401, body: Data()) }
        StubURLProtocol.register(host: publicHost) { _ in
            .response(status: 200, body: Self.posterPNG, headers: ["Content-Type": "image/png"])
        }
        let loader = ImageLoader(session: StubURLProtocol.session())
        let withFallback = ImageSource(url: source.url, headers: source.headers, fallback: URL(string: "https://\(publicHost)/p.jpg")!)
        _ = try await loader.image(for: withFallback, maxPixelSize: 300)
        let sent = try #require(StubURLProtocol.requests(for: publicHost).last)
        #expect(sent.value(forHTTPHeaderField: "X-Api-Key") == nil)
    }
}
