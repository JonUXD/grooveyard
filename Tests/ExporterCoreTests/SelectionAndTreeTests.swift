import XCTest
@testable import ExporterCore

final class LibrarySelectionTests: XCTestCase {
    private func t(_ id: String, artist: String = "", albumArtist: String = "", album: String = "Alb", path: String? = "/m/x.mp3") -> TrackRecord {
        TrackRecord(persistentID: id, name: id, artist: artist, albumArtist: albumArtist, album: album, sourcePath: path)
    }

    func testArtistNamePrefersAlbumArtistThenArtistThenUnknown() {
        XCTAssertEqual(LibrarySelection.artistName(for: t("1", artist: "A", albumArtist: "AA")), "AA")
        XCTAssertEqual(LibrarySelection.artistName(for: t("2", artist: "A")), "A")
        XCTAssertEqual(LibrarySelection.artistName(for: t("3", artist: "  ", albumArtist: " ")), "Unknown Artist")
    }

    func testArtistsAreGroupedIgnoringCaseWithCounts() {
        let tracks = [
            t("1", albumArtist: "AURORA", album: "One"),
            t("2", albumArtist: "Aurora", album: "one"),
            t("3", albumArtist: "AURORA", album: "Two"),
            t("4", albumArtist: "Beatles", album: "Abbey Road")
        ]
        let list = LibrarySelection.artists(in: tracks)
        XCTAssertEqual(list.map { $0.name }, ["AURORA", "Beatles"])
        XCTAssertEqual(list[0].trackCount, 3)
        XCTAssertEqual(list[0].albumCount, 2)
        XCTAssertEqual(list[1].trackCount, 1)
    }

    func testMissingArtistsGoUnderUnknownArtist() {
        let list = LibrarySelection.artists(in: [t("1"), t("2")])
        XCTAssertEqual(list.map { $0.name }, ["Unknown Artist"])
        XCTAssertEqual(list[0].trackCount, 2)
    }

    func testArtistsAreSortedByName() {
        let list = LibrarySelection.artists(in: [t("1", albumArtist: "zebra"), t("2", albumArtist: "Apple"), t("3", albumArtist: "mango")])
        XCTAssertEqual(list.map { $0.name }, ["Apple", "mango", "zebra"])
    }

    func testApplyDropsExcludedFoldersDeselectedArtistsAndTracksWithoutFile() {
        let main = [
            t("1", albumArtist: "A", path: "/lib/Music/A/Alb/1.mp3"),
            t("2", albumArtist: "B", path: "/lib/Music/B/Alb/2.mp3"),
            t("3", albumArtist: "A", path: "/lib/Music/A/Alb/3.mp3")
        ]
        let all = main + [t("4", albumArtist: "A", path: "/Users/me/Downloads/4.mp3"), t("5", albumArtist: "A", path: nil)]
        let folders = SourceFolders(tracks: all)

        XCTAssertEqual(LibrarySelection.apply(tracks: all, sourceFolders: folders, excludedFolders: [], deselectedArtists: []).map { $0.persistentID },
                       ["1", "2", "3", "4"])
        XCTAssertEqual(LibrarySelection.apply(tracks: all, sourceFolders: folders, excludedFolders: ["/Users/me/Downloads"], deselectedArtists: []).map { $0.persistentID },
                       ["1", "2", "3"])
        XCTAssertEqual(LibrarySelection.apply(tracks: all, sourceFolders: folders, excludedFolders: [],
                                              deselectedArtists: [LibrarySelection.artistKey("a")]).map { $0.persistentID },
                       ["2"])
    }
}

final class PlanTreeTests: XCTestCase {
    private func item(_ path: String, note: String? = nil) -> PlannedExport {
        PlannedExport(track: TrackRecord(persistentID: path, name: "n", sourcePath: "/x.mp3"), relativePath: path, note: note)
    }

    func testIndentedFolderAndFileLines() {
        let items = [item("Music/A/Alb/01.mp3"), item("Music/A/Alb/02.mp3"), item("Music/B/Alb/01.mp3")]
        let tree = PlanTree.preview(items: items)
        XCTAssertEqual(tree.lines.map { $0.name },
                       ["Music/", "A/", "Alb/", "01.mp3", "02.mp3", "B/", "Alb/", "01.mp3"])
        XCTAssertEqual(tree.lines.map { $0.depth }, [0, 1, 2, 3, 3, 1, 2, 3])
        XCTAssertEqual(tree.lines.map { $0.isFolder }, [true, true, true, false, false, true, true, false])
        XCTAssertEqual(tree.totalFolders, 5)
        XCTAssertEqual(tree.hiddenFolders, 0)
    }

    func testNotesAreKept() {
        let tree = PlanTree.preview(items: [item("Music/A/Alb/01.mp3", note: "Name collision")])
        XCTAssertEqual(tree.lines.last?.note, "Name collision")
    }

    func testLineLimitStillCountsAllFolders() {
        let items = [item("Music/A/Alb/01.mp3"), item("Music/A/Alb/02.mp3"), item("Music/B/Alb/01.mp3")]
        let tree = PlanTree.preview(items: items, maxLines: 4)
        XCTAssertEqual(tree.lines.count, 4)
        XCTAssertEqual(tree.totalFolders, 5)
        XCTAssertEqual(tree.shownFolders, 3)
        XCTAssertEqual(tree.hiddenFolders, 2)
    }

    func testFlatSongOnlyLayout() {
        let tree = PlanTree.preview(items: [item("Music/One.mp3"), item("Music/Two.mp3")])
        XCTAssertEqual(tree.lines.map { $0.name }, ["Music/", "One.mp3", "Two.mp3"])
        XCTAssertEqual(tree.totalFolders, 1)
    }

    func testEmpty() {
        let tree = PlanTree.preview(items: [])
        XCTAssertTrue(tree.lines.isEmpty)
        XCTAssertEqual(tree.totalFolders, 0)
    }
}
