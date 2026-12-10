import Core
import Foundation

/// How a bulk tag change combines with each item's existing tags.
public enum TagMode: String, CaseIterable, Sendable {
    case add, remove, replace

    public var title: String { rawValue.capitalized }
}

/// The confirmation before series or movies are deleted from the library. It names up to three
/// and says whether their files go too.
public struct MediaDeletePrompt: Hashable, Sendable {
    public let title: String
    public let message: String

    static let listedLimit = 3

    public init?(titles: [String], noun: String, nounPlural: String, deleteFiles: Bool) {
        guard let first = titles.first else { return nil }
        title = titles.count == 1 ? "Delete \(first)?" : "Delete \(titles.count) \(nounPlural)?"
        var names = titles.prefix(Self.listedLimit).joined(separator: ", ")
        if titles.count > Self.listedLimit { names += " and \(titles.count - Self.listedLimit) more" }
        let files = deleteFiles
            ? (titles.count == 1 ? "Its files will be deleted from disk." : "Their files will be deleted from disk.")
            : "Files stay on disk."
        message = names + "\n\n" + files
        _ = noun
    }
}

extension ManagerAPI {
    /// PUT api/v3/{series|movie}/editor: changes the same fields on many items at once.
    public static func editor(_ kind: String, _ body: JSONValue) -> Endpoint<JSONValue> {
        .raw(.put, "api/v3/\(kind)/editor", body: body)
    }

    /// DELETE api/v3/{series|movie}/editor: removes many items from the library at once.
    public static func deleteEditor(_ kind: String, _ body: JSONValue) -> Endpoint<EmptyResponse> {
        .empty(.delete, "api/v3/\(kind)/editor", body: body)
    }
}
