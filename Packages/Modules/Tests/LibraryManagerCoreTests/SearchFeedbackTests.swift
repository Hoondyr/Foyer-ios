import Testing
@testable import LibraryManagerCore

@Suite struct SearchFeedbackTests {
    @Test func texts() {
        #expect(SearchFeedback.working(for: "Season 2") == "Searching Season 2…")
        #expect(SearchFeedback.result(nil) == .init(text: "Search started", isFailure: false))
        #expect(SearchFeedback.result(.finished) == .init(text: "Search finished", isFailure: false))
        #expect(SearchFeedback.result(.failed("No indexers")) == .init(text: "Search failed: No indexers", isFailure: true))
        #expect(SearchFeedback.result(.stillRunning) == .init(text: "Search is still running on the server", isFailure: false))
    }
}
