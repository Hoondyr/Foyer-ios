import Core
import Foundation
import Testing
@testable import LibraryManagerCore

@Suite struct CoverImagesTests {
    let connection = Connection(baseURL: URL(string: "https://h/sonarr/")!, apiKey: "k")

    @Test func prefersLocalURLWithApiKeyHeader() throws {
        let images = [MediaImage(coverType: .poster, url: "/MediaCover/1/poster.jpg?lastWrite=1", remoteUrl: URL(string: "https://r/p.jpg"))]
        let source = try #require(CoverImages.source(images, type: .poster, connection: connection))
        #expect(source.url.absoluteString == "https://h/sonarr/MediaCover/1/poster.jpg?lastWrite=1")
        #expect(source.headers == ["X-Api-Key": "k"])
        #expect(source.fallback?.absoluteString == "https://r/p.jpg")
    }

    @Test func fallsBackToRemoteURL() throws {
        let images = [MediaImage(coverType: .poster, url: nil, remoteUrl: URL(string: "https://r/p.jpg"))]
        let source = try #require(CoverImages.source(images, type: .poster, connection: connection))
        #expect(source.url.absoluteString == "https://r/p.jpg")
        #expect(source.headers.isEmpty)
    }

    @Test func returnsNilWhenNoImageOfType() {
        let images = [MediaImage(coverType: .fanart, url: "/f.jpg", remoteUrl: nil)]
        #expect(CoverImages.source(images, type: .poster, connection: connection) == nil)
    }

    @Test func unknownCoverTypeDecodes() throws {
        let image = try JSONDecoder().decode(MediaImage.self, from: Data(#"{"coverType":"clearlogo","url":"/x.png"}"#.utf8))
        #expect(image.coverType == .unknown)
    }
}
