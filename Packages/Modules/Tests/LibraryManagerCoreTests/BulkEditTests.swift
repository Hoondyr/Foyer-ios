import Core
import Foundation
import Testing
@testable import LibraryManagerCore

@Suite struct BulkEditTests {
    @Test func promptForOne() throws {
        let prompt = try #require(MediaDeletePrompt(titles: ["Dune"], noun: "movie", nounPlural: "movies", deleteFiles: false))
        #expect(prompt.title == "Delete Dune?")
        #expect(prompt.message == "Dune\n\nFiles stay on disk.")
    }

    @Test func promptListsThreeAndMore() throws {
        let prompt = try #require(MediaDeletePrompt(titles: ["A", "B", "C", "D", "E"], noun: "movie", nounPlural: "movies", deleteFiles: true))
        #expect(prompt.title == "Delete 5 movies?")
        #expect(prompt.message.hasPrefix("A, B, C and 2 more"))
        #expect(prompt.message.hasSuffix("Their files will be deleted from disk."))
    }

    @Test func deletePromptSaysFilesStay() throws {
        let keep = try #require(MediaDeletePrompt(titles: ["A", "B"], noun: "series", nounPlural: "series", deleteFiles: false))
        #expect(keep.title == "Delete 2 series?")
        #expect(keep.message == "A, B\n\nFiles stay on disk.")
        let one = try #require(MediaDeletePrompt(titles: ["A"], noun: "series", nounPlural: "series", deleteFiles: true))
        #expect(one.message == "A\n\nIts files will be deleted from disk.")
    }

    @Test func noTitlesNoPrompt() {
        #expect(MediaDeletePrompt(titles: [], noun: "movie", nounPlural: "movies", deleteFiles: false) == nil)
    }

    @Test func tagModeTitles() {
        #expect(TagMode.allCases.map(\.title) == ["Add", "Remove", "Replace"])
    }

    @Test func editorEndpoints() {
        let put = ManagerAPI.editor("series", .object([:]))
        #expect(put.method == .put)
        #expect(put.path == "api/v3/series/editor")
        let delete = ManagerAPI.deleteEditor("movie", .object([:]))
        #expect(delete.method == .delete)
        #expect(delete.path == "api/v3/movie/editor")
    }
}
