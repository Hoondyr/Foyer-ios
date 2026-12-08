import Core
import Foundation
import Testing
@testable import RadarrCore

@MainActor
@Suite struct MovieLibraryModelTests {
    let fake = FakeRadarr()

    func loadedModel() async -> MovieLibraryModel {
        await fake.set(movies: [Movie(id: 1, title: "A", monitored: true), Movie(id: 2, title: "B")])
        let model = MovieLibraryModel(client: fake)
        await model.load()
        return model
    }

    @Test func toggleMonitoredRevertsOnError() async {
        let model = await loadedModel()
        await fake.set(failure: .unauthorized)
        await model.toggleMonitored(1)
        #expect(model.visible.first { $0.id == 1 }?.monitored == true)
        #expect(model.lastActionError == .unauthorized)
    }

    @Test func toggleMonitoredSucceeds() async {
        let model = await loadedModel()
        await model.toggleMonitored(1)
        #expect(model.visible.first { $0.id == 1 }?.monitored == false)
        #expect(await fake.calls.contains("monitor/1/false"))
    }

    @Test func deleteRemovesFromList() async {
        let model = await loadedModel()
        await model.delete(2, deleteFiles: false)
        #expect(model.visible.map(\.id) == [1])
    }

    @Test func detailToggleAndSearch() async {
        await fake.set(movies: [Movie(id: 7, title: "Dune", monitored: true)])
        let detail = MovieDetailModel(movieID: 7, client: fake)
        await detail.load()
        await detail.toggleMonitored()
        #expect(detail.movie.value?.monitored == false)
        await detail.search()
        #expect(await fake.calls.contains("search/7"))
    }
}
