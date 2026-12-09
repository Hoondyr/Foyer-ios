/// The words the feedback banner uses for automatic searches.
public enum SearchFeedback {
    public struct Result: Equatable, Sendable {
        public let text: String
        public let isFailure: Bool

        public init(text: String, isFailure: Bool) {
            self.text = text
            self.isFailure = isFailure
        }
    }

    public static func working(for label: String) -> String { "Searching \(label)…" }

    /// `nil` means the server gave no command id to follow.
    public static func result(_ outcome: CommandOutcome?) -> Result {
        switch outcome {
        case nil: Result(text: "Search started", isFailure: false)
        case .finished: Result(text: "Search finished", isFailure: false)
        case let .failed(message): Result(text: "Search failed: \(message)", isFailure: true)
        case .stillRunning: Result(text: "Search is still running on the server", isFailure: false)
        }
    }
}
