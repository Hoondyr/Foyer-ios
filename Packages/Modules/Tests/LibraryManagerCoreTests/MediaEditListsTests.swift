import Core
import Foundation
import Testing
@testable import LibraryManagerCore

@MainActor
@Suite struct MediaEditListsTests {
    let profiles = [QualityProfile(id: 1, name: "HD")]
    let roots = [RootFolder(id: 1, path: "/tv", freeSpace: 1, accessible: true)]

    func lists(tags: @escaping @Sendable () async throws(APIError) -> [MediaTag]) -> MediaEditLists {
        let profiles = profiles, roots = roots
        return MediaEditLists(
            profiles: { () async throws(APIError) in profiles },
            roots: { () async throws(APIError) in roots },
            tags: tags
        )
    }

    @Test func oneFailingListKeepsTheOthers() async {
        let model = lists(tags: { () async throws(APIError) -> [MediaTag] in throw .server(status: 500, message: nil) })
        await model.load()
        #expect(model.profiles.map(\.id) == [1])
        #expect(model.roots.map(\.id) == [1])
        #expect(model.tags.isEmpty)
        #expect(model.error == .server(status: 500, message: nil))
    }

    @Test func createdTagIsNotListedTwice() async {
        let model = lists(tags: { () async throws(APIError) in [MediaTag(id: 1, label: "old"), MediaTag(id: 9, label: "new")] })
        model.added(MediaTag(id: 9, label: "new"))
        await model.load()
        #expect(model.tags.map(\.id).sorted() == [1, 9])
        model.added(MediaTag(id: 9, label: "new"))
        #expect(model.tags.count == 2)
    }

    @Test func tagAddedBeforeListArrivesIsKept() async {
        let model = lists(tags: { () async throws(APIError) in [MediaTag(id: 1, label: "old")] })
        model.added(MediaTag(id: 9, label: "new"))
        await model.load()
        #expect(model.tags.map(\.id).sorted() == [1, 9])
    }

    @Test func cancelledLoadIsNotAnError() async {
        let model = lists(tags: { () async throws(APIError) -> [MediaTag] in throw .cancelled })
        await model.load()
        #expect(model.error == nil)
        #expect(model.profiles.map(\.id) == [1])
    }
}
