import XCTest
@testable import ExporterCore

final class MusicLibraryParserTests: XCTestCase {
    private let us = "\u{1F}"
    private let rs = "\u{1E}"

    /// Columns: pid, name, artist, albumArtist, album, year, track, disc, duration, class, kind, cloud, path
    private func row(
        _ pid: String = "P1", name: String = "Song", artist: String = "Art", albumArtist: String = "AA",
        album: String = "Alb", year: String = "2020", track: String = "1", disc: String = "0",
        duration: String = "200.5", cls: String = "file track", kind: String = "MPEG audio file",
        cloud: String = "unknown", path: String = "/lib/a.mp3"
    ) -> String {
        [pid, name, artist, albumArtist, album, year, track, disc, duration, cls, kind, cloud, path].joined(separator: us)
    }

    private func parse(_ rows: [String], existing: Set<String> = ["/lib/a.mp3"]) -> MusicLibraryParser.Result {
        MusicLibraryParser.parse(rows.joined(separator: rs) + "\n", fileExists: { existing.contains($0) })
    }

    func testParsesLocalTrack() {
        let r = parse([row()])
        XCTAssertEqual(r.malformedRecords, 0)
        XCTAssertEqual(r.tracks.count, 1)
        let t = r.tracks[0]
        XCTAssertEqual(t.persistentID, "P1")
        XCTAssertEqual(t.albumArtist, "AA")
        XCTAssertEqual(t.year, 2020)
        XCTAssertEqual(t.trackNumber, 1)
        XCTAssertEqual(t.durationSeconds, 200.5)
        XCTAssertEqual(t.sourcePath, "/lib/a.mp3")
        XCTAssertNil(t.unavailableReason)
    }

    func testEmptyOutputGivesNoTracks() {
        XCTAssertEqual(MusicLibraryParser.parse("\n").tracks.count, 0)
        XCTAssertEqual(MusicLibraryParser.parse("").malformedRecords, 0)
    }

    func testEmptyFieldsAreKeptAndNumbersDefaultToZero() {
        let r = parse([row(artist: "", albumArtist: "", album: "", year: "", track: "", disc: "", duration: "")])
        let t = r.tracks[0]
        XCTAssertEqual(t.artist, "")
        XCTAssertEqual(t.year, 0)
        XCTAssertEqual(t.trackNumber, 0)
        XCTAssertEqual(t.discNumber, 0)
        XCTAssertNil(t.durationSeconds)
    }

    func testLastFieldEmptyDoesNotBreakColumnCount() {
        let r = parse([row(path: "")])
        XCTAssertEqual(r.tracks.count, 1)
        XCTAssertEqual(r.malformedRecords, 0)
        XCTAssertNil(r.tracks[0].sourcePath)
    }

    func testDecimalCommaAndRealNumbers() {
        let r = parse([row(year: "2020.0", duration: "239,5")])
        XCTAssertEqual(r.tracks[0].year, 2020)
        XCTAssertEqual(r.tracks[0].durationSeconds, 239.5)
    }

    func testSpecialCharactersSurvive() {
        let r = parse([row(name: "Caf\u{00E9}, \"quoted\" 'x' \u{1F3B5}", album: "A/B: C")])
        XCTAssertEqual(r.tracks[0].name, "Caf\u{00E9}, \"quoted\" 'x' \u{1F3B5}")
        XCTAssertEqual(r.tracks[0].album, "A/B: C")
    }

    func testMalformedRecordsAreCountedAndSkipped() {
        let r = parse([row(), "only" + us + "three" + us + "fields", row("P2", path: "/lib/a.mp3")])
        XCTAssertEqual(r.tracks.count, 2)
        XCTAssertEqual(r.malformedRecords, 1)
    }

    func testPathButFileMissingOnDisk() {
        let r = parse([row(path: "/lib/gone.mp3")], existing: [])
        XCTAssertNil(r.tracks[0].sourcePath)
        XCTAssertTrue(r.tracks[0].unavailableReason?.contains("/lib/gone.mp3") == true)
    }

    func testFileInTrashIsUnavailable() {
        let trashed = "/Users/me/.Trash/old.mp3"
        let external = "/Volumes/Disk/.Trashes/501/old.mp3"
        let r = parse([row("P1", path: trashed), row("P2", path: external), row("P3", path: "/lib/a.mp3")],
                      existing: [trashed, external, "/lib/a.mp3"])
        XCTAssertNil(r.tracks[0].sourcePath)
        XCTAssertEqual(r.tracks[0].unavailableReason, "File is in the Trash")
        XCTAssertEqual(r.tracks[1].unavailableReason, "File is in the Trash")
        XCTAssertEqual(r.tracks[2].sourcePath, "/lib/a.mp3")
    }

    func testFolderNamedLikeTrashButNotATrashFolderIsKept() {
        let p = "/lib/My.Trash Songs/a.mp3"
        let r = parse([row(path: p)], existing: [p])
        XCTAssertEqual(r.tracks[0].sourcePath, p)
    }

    func testStreamingOnlyReason() {
        let r = parse([row(cls: "URL track", kind: "Apple Music AAC audio file", cloud: "subscription", path: "")])
        XCTAssertTrue(r.tracks[0].unavailableReason?.hasPrefix("Streaming only") == true)
    }

    func testPurchasedNotDownloadedReason() {
        let r = parse([row(kind: "Purchased AAC audio file", cloud: "purchased", path: "")])
        XCTAssertTrue(r.tracks[0].unavailableReason?.contains("iCloud") == true)
    }

    func testNoFileReasonForUnknownCloudStatus() {
        let r = parse([row(cloud: "unknown", path: "")])
        XCTAssertTrue(r.tracks[0].unavailableReason?.hasPrefix("No file in Music") == true)
    }

    func testParsedTracksFeedThePlanner() {
        let r = parse([row(path: "/lib/a.mp3"), row("P2", path: "")])
        let plan = DestinationPlanner().plan(r.tracks)
        XCTAssertEqual(plan.items.count, 1)
        XCTAssertEqual(plan.unavailable.count, 1)
    }
}

final class SourceFoldersTests: XCTestCase {
    private func t(_ id: String, _ path: String?) -> TrackRecord {
        TrackRecord(persistentID: id, name: id, sourcePath: path)
    }

    private let lib = "/Users/me/Documents/iPod Music/Music"

    func testMainFolderIsDeepestDirectoryWithMoreThanHalf() {
        let tracks = [
            t("1", "\(lib)/Artist A/Album 1/01.mp3"),
            t("2", "\(lib)/Artist A/Album 1/02.mp3"),
            t("3", "\(lib)/Artist B/Album 2/01.mp3"),
            t("4", "/Users/me/Downloads/stray.mp3")
        ]
        let f = SourceFolders(tracks: tracks)
        XCTAssertEqual(f.mainRoot, lib)
        XCTAssertEqual(f.folders.map { $0.path }, [lib, "/Users/me/Downloads"])
        XCTAssertEqual(f.folders.map { $0.trackCount }, [3, 1])
        XCTAssertEqual(f.folders.map { $0.isMain }, [true, false])
    }

    func testFileDirectlyInMainFolderBelongsToMain() {
        let tracks = [t("1", "\(lib)/a.mp3"), t("2", "\(lib)/Artist/Album/b.mp3"), t("3", "\(lib)/Artist/Album/c.mp3")]
        let f = SourceFolders(tracks: tracks)
        XCTAssertEqual(f.folders.count, 1)
        XCTAssertEqual(f.folders[0].trackCount, 3)
    }

    func testMainFolderCanBeAnyFolder() {
        let tracks = (1...5).map { t("\($0)", "/Volumes/Big Disk/Tunes/Artist\($0)/x.mp3") }
            + [t("6", "/Users/me/Desktop/Ad campaign/ad.mp3")]
        let f = SourceFolders(tracks: tracks)
        XCTAssertEqual(f.mainRoot, "/Volumes/Big Disk/Tunes")
        XCTAssertEqual(f.folders.first?.path, "/Volumes/Big Disk/Tunes")
        XCTAssertEqual(f.folders.count, 2)
    }

    func testSingleFolderLibrary() {
        let f = SourceFolders(tracks: [t("1", "/m/a.mp3"), t("2", "/m/b.mp3")])
        XCTAssertEqual(f.mainRoot, "/m")
        XCTAssertEqual(f.folders, [SourceFolder(path: "/m", trackCount: 2, isMain: true)])
    }

    func testNoDominantFolderGroupsByContainingFolder() {
        let tracks = [t("1", "/a/x/1.mp3"), t("2", "/a/x/2.mp3"), t("3", "/b/y/1.mp3"), t("4", "/b/y/2.mp3")]
        let f = SourceFolders(tracks: tracks)
        XCTAssertNil(f.mainRoot)
        XCTAssertEqual(f.folders.map { $0.path }, ["/a/x", "/b/y"])
        XCTAssertEqual(f.folders.filter { $0.isMain }.count, 1)
        XCTAssertTrue(f.folders[0].isMain)
    }

    func testTracksWithoutFileAreIgnored() {
        let f = SourceFolders(tracks: [t("1", "/m/a.mp3"), t("2", nil), t("3", "")])
        XCTAssertEqual(f.folders.map { $0.trackCount }, [1])
    }

    func testEmpty() {
        let f = SourceFolders(tracks: [])
        XCTAssertNil(f.mainRoot)
        XCTAssertTrue(f.folders.isEmpty)
    }

    func testExcludingFolders() {
        let tracks = [
            t("1", "\(lib)/Artist A/Album/01.mp3"),
            t("2", "\(lib)/Artist B/Album/01.mp3"),
            t("3", "\(lib)/Artist B/Album/02.mp3"),
            t("4", "/Users/me/Downloads/stray.mp3"),
            t("5", nil)
        ]
        let f = SourceFolders(tracks: tracks)
        XCTAssertEqual(f.mainRoot, lib)
        let kept = f.tracks(tracks, excludingFolders: ["/Users/me/Downloads"])
        XCTAssertEqual(kept.map { $0.persistentID }, ["1", "2", "3", "5"])
        XCTAssertEqual(f.tracks(tracks, excludingFolders: []).count, 5)
        XCTAssertEqual(f.tracks(tracks, excludingFolders: [lib]).map { $0.persistentID }, ["4", "5"])
    }

    /// Known limit (documented): when one artist holds more than half of a tiny set, the
    /// "main folder" is that artist's album folder. Folders stay listed and filterable.
    func testTinyLibraryDominatedByOneAlbumUsesThatAlbumAsMain() {
        let tracks = [t("1", "\(lib)/Artist A/Album/01.mp3"), t("2", "\(lib)/Artist A/Album/02.mp3"),
                      t("3", "/Users/me/Downloads/stray.mp3")]
        let f = SourceFolders(tracks: tracks)
        XCTAssertEqual(f.mainRoot, "\(lib)/Artist A/Album")
        XCTAssertEqual(f.folders.count, 2)
    }

    func testDisplayPath() {
        XCTAssertEqual(SourceFolders.displayPath("/Users/me/Downloads", home: "/Users/me"), "~/Downloads")
        XCTAssertEqual(SourceFolders.displayPath("/Users/me", home: "/Users/me"), "~")
        XCTAssertEqual(SourceFolders.displayPath("/Users/mery/x", home: "/Users/me"), "/Users/mery/x")
        XCTAssertEqual(SourceFolders.displayPath("/Volumes/D", home: "/Users/me/"), "/Volumes/D")
    }
}
