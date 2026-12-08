import Foundation
@testable import Core

func makeInstance(_ name: String, kind: String = "sonarr") -> ServiceInstance {
    ServiceInstance(id: UUID(), kindID: kind, name: name, baseURL: URL(string: "http://\(name.lowercased()).test/")!, isEnabled: true)
}

func makeEvent(_ title: String, at iso: String, instance: ServiceInstance) -> CalendarEvent {
    CalendarEvent(
        id: "\(instance.id)-\(title)", date: try! Date(iso, strategy: .iso8601), title: title,
        subtitle: nil, detail: nil, poster: nil, hasFile: false,
        instanceID: instance.id, kindID: instance.kindID
    )
}

func makeItem(_ title: String, _ status: ActivityStatus, timeLeft: Duration? = nil, instance: ServiceInstance) -> ActivityItem {
    ActivityItem(
        id: "\(instance.id)-\(title)", title: title, subtitle: nil, progress: 0.5, status: status,
        timeLeft: timeLeft, sizeBytes: 1_000, message: nil, instanceID: instance.id, kindID: instance.kindID
    )
}

struct FakeCalendarSource: CalendarSource {
    let instance: ServiceInstance
    var events: [CalendarEvent] = []
    var error: APIError?

    func events(in range: DateInterval) async throws(APIError) -> [CalendarEvent] {
        if let error { throw error }
        return events.filter { range.contains($0.date) }
    }
}

struct FakeActivitySource: ActivitySource {
    let instance: ServiceInstance
    var items: [ActivityItem] = []
    var error: APIError?

    func items() async throws(APIError) -> [ActivityItem] {
        if let error { throw error }
        return items
    }

    func remove(itemID: String, blocklist: Bool) async throws(APIError) {}
}
