import XCTest
@testable import ExporterCore
@testable import ExporterEngine

/// These tests use real files in a temporary folder: `library/Music` plays the role of the user's
/// Music folder (sources), `player` plays the role of the MP3 player (destination).
final class ExportEngineTests: XCTestCase {
    private var root: URL!
    private var library: URL!
    private var player: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        root = fm.temporaryDirectory.appendingPathComponent("exporter-tests-" + UUID().uuidString)
        library = root.appendingPathComponent("library/Music")
        player = root.appendingPathComponent("player")
        try fm.createDirectory(at: library, withIntermediateDirectories: true)
        try fm.createDirectory(at: player, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? fm.removeItem(at: root)
    }

    // MARK: helpers

    @discardableResult
    private func makeTrack(_ id: String, name: String? = nil, trk: Int = 1, bytes: Int = 50_000, seed: Int = 1) throws -> TrackRecord {
        let url = library.appendingPathComponent("\(id).mp3")
        let salt = seed &+ id.hashValue
        var data = Data(count: bytes)
        for i in 0..<bytes { data[i] = UInt8(truncatingIfNeeded: i &* 31 &+ salt) }
        try data.write(to: url)
        return TrackRecord(persistentID: id, name: name ?? "Song \(id)", artist: "A", albumArtist: "AA",
                           album: "Alb", year: 2020, trackNumber: trk, sourcePath: url.path)
    }

    private func plan(_ tracks: [TrackRecord]) -> ExportPlan {
        DestinationPlanner().plan(tracks)
    }

    private func destURL(_ item: PlannedExport) -> URL {
        player.appendingPathComponent(item.relativePath)
    }

    private func partialFiles(under url: URL) -> [String] {
        let walker = fm.enumerator(at: url, includingPropertiesForKeys: nil)
        var found: [String] = []
        while let u = walker?.nextObject() as? URL {
            if u.lastPathComponent.hasPrefix(ExportEngine.partialPrefix) { found.append(u.path) }
        }
        return found
    }

    // MARK: copying

    func testCopiesByteForByteAndLeavesSourceUntouched() throws {
        let a = try makeTrack("a", trk: 1), b = try makeTrack("b", trk: 2, seed: 7)
        let beforeA = try FileHasher.sha256(of: URL(fileURLWithPath: a.sourcePath!))
        let beforeB = try FileHasher.sha256(of: URL(fileURLWithPath: b.sourcePath!))
        let p = plan([a, b])

        let summary = try ExportEngine().run(plan: p, destination: player)

        XCTAssertEqual(summary.copied, 2)
        XCTAssertEqual(summary.failed + summary.conflicts + summary.cancelled, 0)
        for item in p.items {
            let src = URL(fileURLWithPath: item.track.sourcePath!)
            XCTAssertEqual(try FileHasher.sha256(of: destURL(item)), try FileHasher.sha256(of: src))
        }
        XCTAssertEqual(try FileHasher.sha256(of: URL(fileURLWithPath: a.sourcePath!)), beforeA)
        XCTAssertEqual(try FileHasher.sha256(of: URL(fileURLWithPath: b.sourcePath!)), beforeB)
        XCTAssertEqual(summary.bytesCopied, 100_000)
        XCTAssertTrue(partialFiles(under: player).isEmpty)
    }

    func testDestinationIsAnIndependentCopyNotALink() throws {
        let a = try makeTrack("a")
        let p = plan([a])
        _ = try ExportEngine().run(plan: p, destination: player)
        let attrs = try fm.attributesOfItem(atPath: destURL(p.items[0]).path)
        XCTAssertEqual(attrs[.type] as? FileAttributeType, .typeRegular)
        XCTAssertNotEqual(attrs[.referenceCount] as? Int, 2, "must not be a hard link to the source")
    }

    func testLargeFileSpanningSeveralChunks() throws {
        let big = try makeTrack("big", bytes: 2_500_000)
        let p = plan([big])
        let summary = try ExportEngine().run(plan: p, destination: player)
        XCTAssertEqual(summary.copied, 1)
        XCTAssertEqual(try FileHasher.sha256(of: destURL(p.items[0])),
                       try FileHasher.sha256(of: URL(fileURLWithPath: big.sourcePath!)))
    }

    func testWorksWithVerificationOff() throws {
        let a = try makeTrack("a")
        let summary = try ExportEngine(verifyAfterCopy: false).run(plan: plan([a]), destination: player)
        XCTAssertEqual(summary.copied, 1)
    }

    func testProgressReportsEveryFile() throws {
        let tracks = [try makeTrack("a", trk: 1), try makeTrack("b", trk: 2), try makeTrack("c", trk: 3)]
        var seen: [Int] = []
        _ = try ExportEngine().run(plan: plan(tracks), destination: player,
                                   progress: { seen.append($0.completed) })
        XCTAssertEqual(seen, [1, 2, 3])
    }

    // MARK: repeated exports and conflicts

    func testSecondRunSkipsIdenticalFiles() throws {
        let p = plan([try makeTrack("a"), try makeTrack("b", trk: 2)])
        _ = try ExportEngine().run(plan: p, destination: player)
        let again = try ExportEngine().run(plan: p, destination: player)
        XCTAssertEqual(again.copied, 0)
        XCTAssertEqual(again.alreadyPresent, 2)
        XCTAssertEqual(again.bytesCopied, 0)
    }

    func testDifferentFileAtDestinationIsAConflictAndNeverOverwritten() throws {
        let p = plan([try makeTrack("a"), try makeTrack("b", trk: 2)])
        let first = destURL(p.items[0]), second = destURL(p.items[1])
        try fm.createDirectory(at: first.deletingLastPathComponent(), withIntermediateDirectories: true)
        let differentSize = Data("not the song".utf8)
        let sameSizeOtherBytes = Data(repeating: 0xAB, count: 50_000)
        try differentSize.write(to: first)
        try sameSizeOtherBytes.write(to: second)

        let summary = try ExportEngine().run(plan: p, destination: player)

        XCTAssertEqual(summary.conflicts, 2)
        XCTAssertEqual(summary.copied, 0)
        XCTAssertEqual(try Data(contentsOf: first), differentSize)
        XCTAssertEqual(try Data(contentsOf: second), sameSizeOtherBytes)
        XCTAssertTrue(partialFiles(under: player).isEmpty)
    }

    // MARK: failures and cancellation

    func testMissingSourceFailsOneFileAndContinues() throws {
        let a = try makeTrack("a", trk: 1), b = try makeTrack("b", trk: 2)
        let p = plan([a, b])
        try fm.removeItem(atPath: a.sourcePath!)
        let summary = try ExportEngine().run(plan: p, destination: player)
        XCTAssertEqual(summary.failed, 1)
        XCTAssertEqual(summary.copied, 1)
    }

    func testCancellationStopsAndLeavesNoPartialFiles() throws {
        let tracks = [try makeTrack("a", trk: 1), try makeTrack("b", trk: 2), try makeTrack("c", trk: 3)]
        var cancel = false
        let summary = try ExportEngine().run(
            plan: plan(tracks), destination: player,
            progress: { _ in cancel = true },
            isCancelled: { cancel })
        XCTAssertEqual(summary.copied, 1)
        XCTAssertEqual(summary.cancelled, 2)
        XCTAssertTrue(partialFiles(under: player).isEmpty)
    }

    func testCancellationBeforeStartCopiesNothing() throws {
        let p = plan([try makeTrack("a"), try makeTrack("b", trk: 2)])
        let summary = try ExportEngine().run(plan: p, destination: player, isCancelled: { true })
        XCTAssertEqual(summary.cancelled, 2)
        XCTAssertFalse(fm.fileExists(atPath: player.appendingPathComponent("Music").path))
    }

    func testUnsafeRelativePathsAreRefused() throws {
        let a = try makeTrack("a")
        let evil = ["Music/../evil.mp3", "/tmp/evil.mp3", "evil.mp3", "Music//x.mp3"]
        let items = evil.map { PlannedExport(track: a, relativePath: $0, note: nil) }
        let summary = try ExportEngine().run(
            plan: ExportPlan(items: items, unavailable: [], duplicateSources: []), destination: player)
        XCTAssertEqual(summary.failed, 4)
        XCTAssertFalse(fm.fileExists(atPath: root.appendingPathComponent("evil.mp3").path))
        XCTAssertFalse(fm.fileExists(atPath: "/tmp/evil.mp3"))
    }

    func testStalePartialFilesFromAnEarlierRunAreRemoved() throws {
        let stale = player.appendingPathComponent("Music/X")
        try fm.createDirectory(at: stale, withIntermediateDirectories: true)
        try Data("half".utf8).write(to: stale.appendingPathComponent(ExportEngine.partialPrefix + "123"))
        try Data("keep".utf8).write(to: stale.appendingPathComponent("real.mp3"))
        let summary = try ExportEngine().run(plan: plan([try makeTrack("a")]), destination: player)
        XCTAssertEqual(summary.staleFilesRemoved, 1)
        XCTAssertTrue(fm.fileExists(atPath: stale.appendingPathComponent("real.mp3").path))
        XCTAssertTrue(partialFiles(under: player).isEmpty)
    }

    func testAppleDoubleHelperFilesAreRemovedOnlyNextToARealFile() throws {
        let folder = player.appendingPathComponent("Music/Artist/2020 - Album")
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("song".utf8).write(to: folder.appendingPathComponent("01 - Song.mp3"))
        try Data("meta".utf8).write(to: folder.appendingPathComponent("._01 - Song.mp3"))
        try Data("odd".utf8).write(to: folder.appendingPathComponent("._lonely.txt")) // no twin: kept
        let outside = player.appendingPathComponent("._outside.mp3")                  // not below Music: kept
        try Data("x".utf8).write(to: outside)
        try Data("x".utf8).write(to: player.appendingPathComponent("outside.mp3"))

        let removed = ExportEngine.removeAppleDoubleFiles(in: player.appendingPathComponent("Music"))

        XCTAssertEqual(removed, 1)
        XCTAssertTrue(fm.fileExists(atPath: folder.appendingPathComponent("01 - Song.mp3").path))
        XCTAssertFalse(fm.fileExists(atPath: folder.appendingPathComponent("._01 - Song.mp3").path))
        XCTAssertTrue(fm.fileExists(atPath: folder.appendingPathComponent("._lonely.txt").path))
        XCTAssertTrue(fm.fileExists(atPath: outside.path))
    }

    func testQuickCompareTrustsSizeAndModificationTime() throws {
        let track = try makeTrack("q")
        let p = plan([track])
        _ = try ExportEngine().run(plan: p, destination: player)
        let dest = URL(fileURLWithPath: ExportEngine.destinationPath(for: p.items[0], in: player))
        let size = Int(ExportEngine.fileSize(atPath: dest.path) ?? 0)
        // Same size, different content, same modification time as the source.
        let date = Date(timeIntervalSince1970: 1_600_000_000)
        try Data(repeating: 0x41, count: size).write(to: dest)
        try fm.setAttributes([.modificationDate: date], ofItemAtPath: dest.path)
        try fm.setAttributes([.modificationDate: date], ofItemAtPath: track.sourcePath!)

        let quick = try ExportEngine(quickCompare: true).run(plan: p, destination: player)
        XCTAssertEqual(quick.alreadyPresent, 1)
        let full = try ExportEngine().run(plan: p, destination: player)
        XCTAssertEqual(full.conflicts, 1) // the full check still catches it, and nothing is overwritten
    }

    func testQuickCompareFallsBackToContentWhenTimesDiffer() throws {
        let track = try makeTrack("r")
        let p = plan([track])
        _ = try ExportEngine().run(plan: p, destination: player)
        let dest = URL(fileURLWithPath: ExportEngine.destinationPath(for: p.items[0], in: player))
        try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000_000_000)], ofItemAtPath: dest.path)
        let same = try ExportEngine(quickCompare: true).run(plan: p, destination: player)
        XCTAssertEqual(same.alreadyPresent, 1) // identical content is still recognised
        let size = Int(ExportEngine.fileSize(atPath: dest.path) ?? 0)
        try Data(repeating: 0x42, count: size).write(to: dest)
        try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000_000_000)], ofItemAtPath: dest.path)
        let different = try ExportEngine(quickCompare: true).run(plan: p, destination: player)
        XCTAssertEqual(different.conflicts, 1) // times differ, so content is compared and the difference is found
    }

    // MARK: safety checks

    func testDestinationInsideTheLibraryIsRefused() throws {
        let p = plan([try makeTrack("a")])
        let inside = library.appendingPathComponent("export")
        try fm.createDirectory(at: inside, withIntermediateDirectories: true)
        XCTAssertThrowsError(try ExportEngine().run(plan: p, destination: inside)) { error in
            guard case ExportError.destinationOverlapsSource = error else { return XCTFail("\(error)") }
        }
        XCTAssertFalse(fm.fileExists(atPath: inside.appendingPathComponent("Music").path))
    }

    func testDestinationWhoseMusicFolderIsTheLibraryIsRefused() throws {
        // library/Music is the source folder; destination = library, so destination/Music == the library itself.
        let p = plan([try makeTrack("a")])
        XCTAssertThrowsError(try ExportEngine().run(plan: p, destination: library.deletingLastPathComponent())) { error in
            guard case ExportError.destinationOverlapsSource = error else { return XCTFail("\(error)") }
        }
    }

    func testProtectedFoldersCoverPartsOfTheLibraryNotInThePlan() throws {
        let p = plan([try makeTrack("a")])
        let otherPart = root.appendingPathComponent("elsewhere")
        let insideOtherPart = otherPart.appendingPathComponent("player")
        try fm.createDirectory(at: insideOtherPart, withIntermediateDirectories: true)
        XCTAssertNoThrow(try ExportEngine().preflight(plan: p, destination: insideOtherPart))
        XCTAssertThrowsError(try ExportEngine().preflight(
            plan: p, destination: insideOtherPart, protectedFolders: [otherPart.path]))
    }

    func testMissingDestinationThrows() throws {
        let p = plan([try makeTrack("a")])
        XCTAssertThrowsError(try ExportEngine().run(plan: p, destination: root.appendingPathComponent("nope"))) { error in
            guard case ExportError.destinationMissing = error else { return XCTFail("\(error)") }
        }
    }

    func testNotEnoughSpaceThrowsBeforeCopyingAnything() throws {
        let p = plan([try makeTrack("a")])
        XCTAssertThrowsError(try ExportEngine().run(plan: p, destination: player, availableSpace: { _ in 10 })) { error in
            guard case ExportError.notEnoughSpace = error else { return XCTFail("\(error)") }
        }
        XCTAssertFalse(fm.fileExists(atPath: player.appendingPathComponent("Music").path))
    }

    // MARK: preflight and dry run

    func testPreflightCountsOnlyBytesStillToWrite() throws {
        let p = plan([try makeTrack("a", bytes: 1000), try makeTrack("b", trk: 2, bytes: 2000)])
        XCTAssertEqual(try ExportEngine().preflight(plan: p, destination: player).bytesNeeded, 3000)
        let onlyFirst = ExportPlan(items: [p.items[0]], unavailable: [], duplicateSources: [])
        _ = try ExportEngine().run(plan: onlyFirst, destination: player)
        let pre = try ExportEngine().preflight(plan: p, destination: player)
        XCTAssertEqual(pre.bytesNeeded, 2000)
        XCTAssertEqual(pre.fileCount, 2)
    }

    func testDryRunClassifiesAndWritesNothing() throws {
        let tracks = [try makeTrack("a", trk: 1), try makeTrack("b", trk: 2),
                      try makeTrack("c", trk: 3), try makeTrack("d", trk: 4)]
        let p = plan(tracks)
        // b: same size already there; c: different size already there; d: source vanishes.
        for index in [1, 2] {
            let url = destURL(p.items[index])
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        try Data(repeating: 1, count: 50_000).write(to: destURL(p.items[1]))
        try Data(repeating: 1, count: 10).write(to: destURL(p.items[2]))
        try fm.removeItem(atPath: p.items[3].track.sourcePath!)

        let entries = ExportEngine().dryRun(plan: p, destination: player)
        XCTAssertEqual(entries.map { $0.status },
                       [.willCopy, .existsSameSize, .conflictDifferentSize, .sourceMissing])
        XCTAssertFalse(fm.fileExists(atPath: destURL(p.items[0]).path))
    }

    // MARK: pure helpers

    func testSafeRelativePathRules() {
        XCTAssertTrue(ExportEngine.isSafeRelativePath("Music/A/B/01 - C.mp3"))
        XCTAssertFalse(ExportEngine.isSafeRelativePath("A/B.mp3"))
        XCTAssertFalse(ExportEngine.isSafeRelativePath("/Music/A.mp3"))
        XCTAssertFalse(ExportEngine.isSafeRelativePath("Music/../A.mp3"))
        XCTAssertFalse(ExportEngine.isSafeRelativePath("Music/./A.mp3"))
        XCTAssertFalse(ExportEngine.isSafeRelativePath("Music//A.mp3"))
        XCTAssertFalse(ExportEngine.isSafeRelativePath("Music"))
    }
}

final class DestinationGuardTests: XCTestCase {
    private func overlaps(_ destination: String, _ source: String) -> Bool {
        do {
            try DestinationGuard.check(destination: URL(fileURLWithPath: destination), sourceFolders: [source])
            return false
        } catch ExportError.destinationOverlapsSource {
            return true
        } catch {
            XCTFail("unexpected error \(error)")
            return false
        }
    }

    func testDisjointFoldersAreAllowed() {
        XCTAssertFalse(overlaps("/Volumes/IPOD", "/Users/me/Music/Media"))
    }

    func testDestinationInsideSourceIsRefused() {
        XCTAssertTrue(overlaps("/Users/me/Music/Media/export", "/Users/me/Music/Media"))
    }

    func testDestinationMusicFolderEqualToSourceIsRefused() {
        XCTAssertTrue(overlaps("/Users/me/iPod Music", "/Users/me/iPod Music/Music"))
    }

    func testSourceInsideDestinationMusicFolderIsRefused() {
        XCTAssertTrue(overlaps("/Users/me/lib", "/Users/me/lib/Music/Artist"))
    }

    func testComparisonIsCaseInsensitive() {
        XCTAssertTrue(overlaps("/Users/me/LIB", "/users/me/lib/music/artist"))
    }

    func testSiblingWithSamePrefixIsNotAnOverlap() {
        XCTAssertFalse(overlaps("/Users/me/lib", "/Users/me/lib/Music2"))
    }
}
