import Foundation

/// Select mode on a file list.
public struct FileSelection: Hashable, Sendable {
    public var isSelecting: Bool
    public var ids: Set<Int>

    public init(isSelecting: Bool = false, ids: Set<Int> = []) {
        self.isSelecting = isSelecting
        self.ids = ids
    }

    public mutating func toggle(_ id: Int) {
        if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }
    }

    public mutating func selectAll(_ all: [Int]) { ids = Set(all) }

    public mutating func end() {
        ids = []
        isSelecting = false
    }

    /// Drops ids for files that are gone after a reload.
    public mutating func prune(to existing: Set<Int>) { ids.formIntersection(existing) }
}

/// The confirmation shown before files are deleted from disk. It names every file, up to 10.
public struct FileDeletePrompt: Hashable, Sendable, Identifiable {
    public let title: String
    public let message: String
    public let ids: [Int]
    public var id: [Int] { ids }

    static let listedLimit = 10

    public init?(files: [MediaFile]) {
        guard !files.isEmpty else { return nil }
        ids = files.map(\.id)
        title = files.count == 1 ? "Delete this file from disk?" : "Delete \(files.count) files from disk?"
        var lines = files.prefix(Self.listedLimit).map { $0.relativePath ?? $0.path ?? "File \($0.id)" }
        if files.count > Self.listedLimit { lines.append("and \(files.count - Self.listedLimit) more") }
        message = lines.joined(separator: "\n")
    }
}
