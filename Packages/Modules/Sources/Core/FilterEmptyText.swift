import Foundation

/// The words for a list that a filter has left empty, such as Library on "Unmonitored".
public enum FilterEmptyText {
    public static let title = ""

    public static func description(items: String, filter: String) -> String { "" }
}
