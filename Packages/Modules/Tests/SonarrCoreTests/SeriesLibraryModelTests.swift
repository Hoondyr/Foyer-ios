import Core
import Foundation
import Testing
@testable import SonarrCore

@MainActor
@Suite struct SeriesLibraryModelTests {
    let fake = FakeSonarr()
    let a = Series(id: 1, title: "A", monitored: true)
    let b = Series(id: 2, title: "B", monitored: true)

    func loadedModel() async -> SeriesLibraryModel {
        await fake.set(series: [a, b])
        let model = SeriesLibraryModel(client: fake)
        await model.load()
        return model
    }

    @Test func loadPublishesSeries() async {
        let model = await loadedModel()
        #expect(model.visible.map(\.id) == [1, 2])
    }

    @Test func loadKeepsPreviousValueOnFailure() async {
        let model = await loadedModel()
        await fake.set(failure: .timedOut)
        await model.load()
        guard case let .failed(error, previous) = model.state else { Issue.record("expected failure"); return }
        #expect(error == .timedOut)
        #expect(previous?.map(\.id) == [1, 2])
        #expect(model.visible.map(\.id) == [1, 2])
    }

    @Test func toggleMonitoredIsOptimistic() async {
        let model = await loadedModel()
        await fake.set(holdMonitorCalls: true)
        let task = Task { await model.toggleMonitored(1) }
        while await !fake.hasHeldMonitorCall { await Task.yield() }
        #expect(model.visible.first { $0.id == 1 }?.monitored == false)
        await fake.releaseMonitorCall()
        await task.value
        #expect(model.visible.first { $0.id == 1 }?.monitored == false)
        #expect(await fake.calls.contains("monitor-series/1/false"))
    }

    @Test func toggleMonitoredRevertsOnError() async {
        let model = await loadedModel()
        await fake.set(failure: .unauthorized)
        await model.toggleMonitored(1)
        #expect(model.visible.first { $0.id == 1 }?.monitored == true)
        #expect(model.lastActionError == .unauthorized)
    }

    @Test func deleteRemovesFromList() async {
        let model = await loadedModel()
        await model.delete(1, deleteFiles: true)
        #expect(model.visible.map(\.id) == [2])
        #expect(await fake.calls.contains("delete/1/true"))
    }

    @Test func searchCallsCommand() async {
        let model = await loadedModel()
        await model.search(2)
        #expect(await fake.calls.contains("search-series/2"))
        #expect(model.lastActionError == nil)
    }

    @Test func visibleAppliesQueryAndFilter() async {
        let model = await loadedModel()
        model.query = "b"
        #expect(model.visible.map(\.id) == [2])
    }
}
