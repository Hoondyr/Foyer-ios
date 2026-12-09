import Core
import Foundation
import LibraryManagerCore
@testable import RadarrCore

actor FakeRadarr: RadarrServicing {
    var movieList: [Movie] = []
    var failure: APIError?
    private(set) var calls: [String] = []

    func set(movies: [Movie]) { movieList = movies }
    func set(failure: APIError?) { self.failure = failure }

    private func record(_ call: String) throws(APIError) {
        calls.append(call)
        if let failure { throw failure }
    }

    func movies() async throws(APIError) -> [Movie] { try record("movies"); return movieList }
    func movie(id: Int) async throws(APIError) -> Movie {
        try record("movie/\(id)")
        guard let match = movieList.first(where: { $0.id == id }) else { throw .notFound }
        return match
    }
    func setMovieMonitored(id: Int, _ monitored: Bool) async throws(APIError) { try record("monitor/\(id)/\(monitored)") }
    func searchMovie(id: Int) async throws(APIError) -> Int? { try record("search/\(id)"); return nil }
    func deleteMovie(id: Int, deleteFiles: Bool) async throws(APIError) { try record("delete/\(id)/\(deleteFiles)") }
    func lookup(term: String) async throws(APIError) -> [MovieLookup] { try record("lookup"); return [] }
    func add(_ lookup: MovieLookup, qualityProfileID: Int, rootFolderPath: String, monitored: Bool, minimumAvailability: MinimumAvailability, searchNow: Bool) async throws(APIError) -> Movie {
        try record("add"); return Movie(id: 99, title: lookup.title)
    }
    func calendar(start: Date, end: Date) async throws(APIError) -> [Movie] { try record("calendar"); return [] }
    func queue() async throws(APIError) -> [RadarrQueueRecord] { try record("queue"); return [] }
    func removeQueueItem(id: Int, blocklist: Bool) async throws(APIError) { try record("remove") }
    func qualityProfiles() async throws(APIError) -> [QualityProfile] { try record("profiles"); return [] }
    func rootFolders() async throws(APIError) -> [RootFolder] { try record("folders"); return [] }
    func status() async throws(APIError) -> SystemStatus { try record("status"); throw .notFound }
    func commandStatus(id: Int) async throws(APIError) -> CommandStatus { try record("command/\(id)"); return CommandStatus(id: id, state: .completed, message: nil) }
    func releases(movieID: Int) async throws(APIError) -> [Release] { try record("releases/\(movieID)"); return [] }
    func grab(_ release: Release) async throws(APIError) { try record("grab/\(release.guid)") }
}
