import Core
import Foundation
import Testing
import TestSupport
@testable import LibraryManagerCore

@Suite struct ManualImportModelTests {
    func model() throws -> ManualImportModel {
        ManualImportModel(kind: .series, files: try importFiles("manualimport-sonarr"))
    }

    var mainPath: String { "/downloads/The.Expanse.S01E05E06.1080p/The.Expanse.S01E05E06.1080p.mkv" }
    var samplePath: String { "/downloads/The.Expanse.S01E05E06.1080p/sample.mkv" }

    @Test func cleanFilesStartSelected() throws {
        let model = try model()
        #expect(model.selection == [mainPath])
        #expect(model.mode == nil)
    }

    @Test func importWaitsForAModeChoice() throws {
        var model = try model()
        #expect(!model.canImport)
        #expect(model.blockReason == "Choose Move or Hardlink/Copy")
        model.mode = .copy
        #expect(model.canImport)
        #expect(model.blockReason == nil)
    }

    @Test func matchProblemsComeBeforeTheModeReminder() throws {
        var model = try model()
        model.selectAll()
        #expect(model.blockReason == "Pick episodes for 1 file")
    }

    @Test func importFailureDropsTheServerExceptionName() {
        let raw = "NzbDrone.Core.MediaFiles.MovieImport.Aggregation.AugmentingFailedException: Unable to parse movie info from path: /data/a.mkv"
        #expect(ImportFeedback.result(.failed(raw), count: 1)
            == .init(text: "Import failed: Unable to parse movie info from path: /data/a.mkv", isFailure: true))
        #expect(ImportFeedback.result(.failed("Disk full: try later"), count: 1)
            == .init(text: "Import failed: Disk full: try later", isFailure: true))
    }

    @Test func importTitleCounts() throws {
        var model = try model()
        model.mode = .move
        #expect(model.importTitle == "Import 1 File")
        #expect(model.canImport)
        model.selectAll()
        #expect(model.importTitle == "Import 2 Files")
        model.selectNone()
        #expect(model.importTitle == "Import Files")
        #expect(!model.canImport)
    }

    @Test func emptyModelCannotImport() {
        let model = ManualImportModel(kind: .series, files: [])
        #expect(!model.canImport)
        #expect(model.selectedFiles.isEmpty)
    }

    @Test func toggleAndSelectedFilesKeepListOrder() throws {
        var model = try model()
        model.toggle(samplePath)
        #expect(model.selectedFiles.map(\.path) == [mainPath, samplePath])
        model.toggle(mainPath)
        #expect(model.selectedFiles.map(\.path) == [samplePath])
    }

    @Test func selectedWithProblemsListsOnlySelected() throws {
        var model = try model()
        #expect(model.selectedWithProblems.isEmpty)
        model.selectAll()
        #expect(model.selectedWithProblems.map(\.path) == [samplePath])
    }

    @Test func changingSeriesClearsSeasonAndEpisodes() throws {
        var model = try model()
        let changed = model.apply(.media(id: 9, title: "Foundation", year: 2021), to: [mainPath, samplePath])
        #expect(changed.map(\.path) == [mainPath, samplePath])
        for file in model.files {
            #expect(file.mediaID == 9)
            #expect(file.mediaTitle == "Foundation")
            #expect(file.mediaYear == 2021)
            #expect(file.seasonNumber == nil)
            #expect(file.episodes.isEmpty)
        }
        // The selection is untouched until the re-check comes back.
        #expect(model.selection == [mainPath])
    }

    @Test func movieChangeKeepsNoSeason() throws {
        var model = ManualImportModel(kind: .movie, files: try importFiles("manualimport-radarr"))
        let path = model.files[0].path
        model.apply(.media(id: 8, title: "Arrival", year: 2016), to: [path])
        #expect(model.files[0].matchLine(.movie) == "Arrival (2016)")
    }

    @Test func changingSeasonClearsEpisodes() throws {
        var model = try model()
        model.apply(.season(2), to: [mainPath])
        #expect(model.files[0].seasonNumber == 2)
        #expect(model.files[0].episodes.isEmpty)
        #expect(model.files[1].seasonNumber == 1)
    }

    @Test func settingEpisodes() throws {
        var model = try model()
        model.apply(.episodes([episode(107, 7)]), to: [samplePath])
        #expect(model.files[1].episodes.map(\.id) == [107])
    }

    @Test func newQualityUsesModelJSON() throws {
        var model = try model()
        let option = QualityOption(id: 7, name: "Bluray-1080p", raw: .object(["id": .number(7), "name": .string("Bluray-1080p")]))
        model.apply(.quality(option), to: [mainPath])
        #expect(model.files[0].quality == option.modelJSON)
        #expect(model.files[0].qualityName == "Bluray-1080p")
    }

    @Test func languagesBecomeIdNameArray() throws {
        var model = try model()
        model.apply(.languages([LanguageOption(id: 2, name: "French"), LanguageOption(id: 1, name: "English")]), to: [mainPath])
        #expect(model.files[0].languages == .array([
            .object(["id": .number(2), "name": .string("French")]),
            .object(["id": .number(1), "name": .string("English")]),
        ]))
    }

    @Test func emptyReleaseGroupBecomesNil() throws {
        var model = try model()
        model.apply(.releaseGroup("  "), to: [mainPath])
        #expect(model.files[0].releaseGroup == nil)
        model.apply(.releaseGroup("FLUX"), to: [mainPath])
        #expect(model.files[0].releaseGroup == "FLUX")
    }

    @Test func applyIgnoresUnknownIDs() throws {
        var model = try model()
        let changed = model.apply(.season(3), to: ["/nope"])
        #expect(changed.isEmpty)
        #expect(model.files.map(\.seasonNumber) == [1, 1])
    }

    @Test func cleanRecheckSelectsFile() throws {
        var model = try model()
        let reply = try importFiles("manualimport-reprocess-sonarr")
        model.merge(rechecked: reply)
        #expect(model.selection == [mainPath, samplePath])
        #expect(model.files[1].rejections.isEmpty)
    }

    @Test func problemRecheckKeepsSelection() throws {
        var model = try model()
        var stillBroken = model.files
        stillBroken[0].rejections = ["Not an upgrade"]
        stillBroken[1].rejections = ["Sample"]
        model.merge(rechecked: stillBroken)
        #expect(model.selection == [mainPath])
        #expect(model.files[0].rejections == ["Not an upgrade"])
    }

    @Test func mergeKeepsPersonChoices() throws {
        var model = try model()
        model.apply(.episodes([episode(105, 5)]), to: [samplePath])
        model.apply(.releaseGroup("Mine"), to: [samplePath])
        let reply = try importFiles("manualimport-reprocess-sonarr")
        model.merge(rechecked: reply)
        let sample = model.files[1]
        #expect(sample.mediaTitle == "The Expanse")
        #expect(sample.episodes.map(\.id) == [105])
        #expect(sample.releaseGroup == "Mine")
        #expect(sample.size == 10_485_760)
        #expect(sample.relativePath == "sample.mkv")
    }

    @Test func mergeFillsWhatThePersonLeftEmpty() throws {
        var model = try model()
        let reply = try importFiles("manualimport-reprocess-sonarr")
        model.merge(rechecked: reply)
        #expect(model.files[1].episodes.map(\.id) == [107])
    }

    @Test func mergeIgnoresUnknownPaths() throws {
        var model = try model()
        let before = model.files
        let other = try importFiles("manualimport-radarr")
        model.merge(rechecked: other)
        #expect(model.files == before)
        #expect(model.selection == [mainPath])
    }

    @Test func failedRecheckChangesNothingElse() throws {
        var model = try model()
        model.apply(.season(2), to: [samplePath])
        #expect(model.files[1].seasonNumber == 2)
        #expect(model.files[1].rejections == ["Sample"])
        #expect(model.selection == [mainPath])
    }

    @Test func importFeedbackTexts() {
        #expect(ImportFeedback.working(count: 1) == "Importing 1 file…")
        #expect(ImportFeedback.working(count: 2) == "Importing 2 files…")
        #expect(ImportFeedback.result(.finished(message: nil), count: 1) == .init(text: "Imported 1 file", isFailure: false))
        #expect(ImportFeedback.result(.finished(message: "Completed"), count: 3) == .init(text: "Imported 3 files", isFailure: false))
        #expect(ImportFeedback.result(.failed("Disk full"), count: 3) == .init(text: "Import failed: Disk full", isFailure: true))
        #expect(ImportFeedback.result(.stillRunning, count: 3) == .init(text: "Still importing on the server", isFailure: false))
        #expect(ImportFeedback.result(nil, count: 3) == .init(text: "Import started", isFailure: false))
    }

    @Test func fileWithoutEpisodesBlocksImport() throws {
        var model = try model()
        model.mode = .move
        model.selectAll()
        #expect(model.blockedFiles.map(\.path) == [samplePath])
        #expect(!model.canImport)
        #expect(model.blockReason == "Pick episodes for 1 file")
        model.toggle(samplePath)
        #expect(model.blockedFiles.isEmpty)
        #expect(model.blockReason == nil)
        #expect(model.canImport)
    }

    @Test func fileWithoutSeriesBlocksImport() throws {
        var model = try model()
        var files = model.files
        files[0].mediaID = nil
        model = ManualImportModel(kind: .series, files: files)
        model.selectAll()
        #expect(model.blockedFiles.count == 2)
        #expect(model.blockReason == "Pick episodes for 2 files")
    }

    @Test func movieWithoutMatchBlocksImport() throws {
        var files = try importFiles("manualimport-radarr")
        files[0].mediaID = nil
        files[0].rejections = []
        let model = ManualImportModel(kind: .movie, files: files)
        #expect(!model.canImport)
        #expect(model.blockReason == "Pick a movie for 1 file")
    }
}
