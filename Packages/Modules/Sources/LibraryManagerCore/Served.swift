import Core
import Foundation

/// Which item on which server. The same show on two servers has two of these.
public struct ServedID: Hashable, Sendable {
    public let server: UUID
    public let item: Int

    public init(server: UUID, item: Int) {
        self.server = server
        self.item = item
    }
}

/// A library item with the server it came from.
public struct Served<Item: Identifiable & Sendable>: Identifiable, Sendable where Item.ID == Int {
    public let server: ServerTag
    public var item: Item

    public init(server: ServerTag, item: Item) {
        self.server = server
        self.item = item
    }

    public var id: ServedID { ServedID(server: server.id, item: item.id) }
}

/// One ticked server's client.
public struct ServerClient<Client: Sendable>: Sendable {
    public let tag: ServerTag
    public let client: Client

    public init(tag: ServerTag, client: Client) {
        self.tag = tag
        self.client = client
    }
}
