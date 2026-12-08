import Core
import Testing
@testable import LibraryManagerCore

@Suite struct ActivityStatusTests {
    @Test func mapsServerStates() {
        #expect(activityStatus(status: "downloading", trackedDownloadState: "downloading") == .downloading)
        #expect(activityStatus(status: "completed", trackedDownloadState: "importPending") == .importing)
        #expect(activityStatus(status: "completed", trackedDownloadState: "importing") == .importing)
        #expect(activityStatus(status: "completed", trackedDownloadState: "imported") == .completed)
        #expect(activityStatus(status: "warning", trackedDownloadState: nil) == .warning)
        #expect(activityStatus(status: "warning", trackedDownloadState: "importPending") == .warning)
        #expect(activityStatus(status: "failed", trackedDownloadState: nil) == .failed)
        #expect(activityStatus(status: "downloading", trackedDownloadState: "failedPending") == .failed)
        #expect(activityStatus(status: "paused", trackedDownloadState: nil) == .paused)
        #expect(activityStatus(status: "queued", trackedDownloadState: nil) == .queued)
        #expect(activityStatus(status: "delay", trackedDownloadState: nil) == .queued)
        #expect(activityStatus(status: "weird", trackedDownloadState: nil) == .unknown)
        #expect(activityStatus(status: nil, trackedDownloadState: nil) == .unknown)
    }
}
