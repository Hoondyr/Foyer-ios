/// Whether a movie has its file, as the list and the cards show it.
public enum MovieFileState: Equatable, Sendable {
    case downloaded, missing, notDownloaded, notReleased

    public init(_ movie: Movie) {
        self = .notReleased
    }

    /// The one word a poster card shows.
    public var cardText: String {
        ""
    }
}
