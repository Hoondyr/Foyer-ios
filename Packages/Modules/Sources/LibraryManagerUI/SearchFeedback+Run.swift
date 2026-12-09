import Core
import LibraryManagerCore
import SharedUI

extension FeedbackCenter {
    /// Starts a server search command and follows it until it ends, updating the banner.
    public func search(
        _ label: String,
        start: () async throws(APIError) -> Int?,
        status: @escaping @Sendable (Int) async throws(APIError) -> CommandStatus
    ) async {
        begin(SearchFeedback.working(for: label))
        let id: Int?
        do throws(APIError) {
            id = try await start()
        } catch {
            fail(error)
            return
        }
        var outcome: CommandOutcome?
        if let id { outcome = await CommandTracker().wait(for: id, status: status) }
        let result = SearchFeedback.result(outcome, for: label)
        if result.isFailure { fail(result.text) } else { succeed(result.text) }
    }
}
