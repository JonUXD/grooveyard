import XCTest
@testable import ExporterCore

final class NameSanitizerTests: XCTestCase {
    func testReplacesInvalidCharacters() {
        XCTAssertEqual(NameSanitizer.sanitize("AC/DC", fallback: "x"), "AC_DC")
        XCTAssertEqual(NameSanitizer.sanitize("What? Why: Now*", fallback: "x"), "What_ Why_ Now_")
    }

    func testBlocksTraversalAndHiddenNames() {
        XCTAssertEqual(NameSanitizer.sanitize("..", fallback: "fb"), "fb")
        XCTAssertEqual(NameSanitizer.sanitize("../../etc", fallback: "fb"), "_.._etc")
        XCTAssertFalse(NameSanitizer.sanitize(".hidden", fallback: "fb").hasPrefix("."))
    }

    func testTrimsAndFallsBack() {
        XCTAssertEqual(NameSanitizer.sanitize("  Title. ", fallback: "x"), "Title")
        XCTAssertEqual(NameSanitizer.sanitize("   ", fallback: "Untitled"), "Untitled")
        XCTAssertEqual(NameSanitizer.sanitize("", fallback: "Untitled"), "Untitled")
    }

    func testReservedNames() {
        XCTAssertEqual(NameSanitizer.sanitize("CON", fallback: "x"), "CON_")
        XCTAssertEqual(NameSanitizer.sanitize("lpt1", fallback: "x"), "lpt1_")
    }

    func testKeepsUnicodeAndNormalizesToNFC() {
        let decomposed = "Bogota\u{0301}"          // o t a + combining acute
        XCTAssertEqual(NameSanitizer.sanitize(decomposed, fallback: "x"), "Bogot\u{00E1}")
    }

    func testTruncatesByBytes() {
        let long = String(repeating: "é", count: 300)
        XCTAssertLessThanOrEqual(NameSanitizer.sanitize(long, fallback: "x").utf8.count, 180)
    }
}

final class DestinationPlannerTests: XCTestCase {
    private func track(
        _ id: String, name: String = "Song", artist: String = "A", albumArtist: String = "AA",
        album: String = "Album", year: Int = 2020, trk: Int = 1, disc: Int = 0,
        path: String? = nil
    ) -> TrackRecord {
        TrackRecord(persistentID: id, name: name, artist: artist, albumArtist: albumArtist,
                    album: album, year: year, trackNumber: trk, discNumber: disc,
                    sourcePath: path ?? "/lib/\(id).mp3")
    }

    private func paths(_ plan: ExportPlan) -> [String] { plan.items.map { $0.relativePath } }

    func testBasicLayout() {
        let t = track("1", name: "Track Title", albumArtist: "Arde Bogot\u{00E1}", album: "COWBOYS DE LA A3", year: 2023)
        XCTAssertEqual(paths(DestinationPlanner().plan([t])),
                       ["Music/Arde Bogot\u{00E1}/2023 - COWBOYS DE LA A3/01 - Track Title.mp3"])
    }

    func testUsesAlbumArtistNotTrackArtist() {
        let t = track("1", artist: "Someone feat. Other", albumArtist: "Someone")
        XCTAssertTrue(paths(DestinationPlanner().plan([t]))[0].hasPrefix("Music/Someone/"))
    }

    func testPreservesExtension() {
        let a = track("1", path: "/lib/a.m4a"), b = track("2", trk: 2, path: "/lib/b.FLAC")
        let p = paths(DestinationPlanner().plan([a, b]))
        XCTAssertTrue(p[0].hasSuffix("01 - Song.m4a"))
        XCTAssertTrue(p[1].hasSuffix("02 - Song.FLAC"))
    }

    func testUnsetTrackNumberHasNoFakeNumber() {
        let p = paths(DestinationPlanner().plan([track("1", name: "Hidden", trk: 0)]))
        XCTAssertTrue(p[0].hasSuffix("/Hidden.mp3"))
        XCTAssertFalse(p[0].contains("00 - "))
    }

    func testTrackNumberAbove99NotTruncated() {
        let p = paths(DestinationPlanner().plan([track("1", trk: 100)]))
        XCTAssertTrue(p[0].hasSuffix("/100 - Song.mp3"))
    }

    func testFallbacks() {
        let t = TrackRecord(persistentID: "1", name: "", sourcePath: "/lib/x.mp3")
        XCTAssertEqual(paths(DestinationPlanner().plan([t])),
                       ["Music/Unknown Artist/Unknown Year - Unknown Album/Untitled.mp3"])
    }

    func testArtistFallsBackToTrackArtist() {
        let t = track("1", artist: "Solo", albumArtist: "")
        XCTAssertTrue(paths(DestinationPlanner().plan([t]))[0].hasPrefix("Music/Solo/"))
    }

    func testMultiDiscUsesSubfoldersOnlyForRealDiscNumbers() {
        let d1 = track("1", trk: 1, disc: 1), d2 = track("2", trk: 1, disc: 2)
        let single = track("3", album: "Single Disc", trk: 1, disc: 1)
        let p = paths(DestinationPlanner().plan([d1, d2, single]))
        XCTAssertTrue(p.contains("Music/AA/2020 - Album/Disc 1/01 - Song.mp3"))
        XCTAssertTrue(p.contains("Music/AA/2020 - Album/Disc 2/01 - Song.mp3"))
        XCTAssertTrue(p.contains("Music/AA/2020 - Single Disc/01 - Song.mp3"))
        XCTAssertFalse(p.contains { $0.contains("Disc 0") })
    }

    func testUnsetDiscInMultiDiscAlbumStaysInAlbumRoot() {
        let d1 = track("1", trk: 1, disc: 1), d2 = track("2", trk: 1, disc: 2)
        let none = track("3", name: "Bonus", trk: 0, disc: 0)
        let p = paths(DestinationPlanner().plan([d1, d2, none]))
        XCTAssertTrue(p.contains("Music/AA/2020 - Album/Bonus.mp3"))
    }

    func testYearMostCommonThenEarliest() {
        let a = track("1", trk: 1, disc: 0), b = track("2", year: 2012, trk: 2), c = track("3", year: 2005, trk: 3)
        // 2020, 2012, 2005 all appear once -> earliest wins.
        XCTAssertTrue(paths(DestinationPlanner().plan([a, b, c]))[0].contains("2005 - Album"))
        let d = track("4", year: 2012, trk: 4)
        XCTAssertTrue(paths(DestinationPlanner().plan([a, b, c, d]))[0].contains("2012 - Album"))
    }

    func testCollisionAddsArtistThenNumber() {
        let a = track("1", artist: "X"), b = track("2", artist: "Y"), c = track("3", artist: "Y")
        let plan = DestinationPlanner().plan([a, b, c])
        let p = paths(plan)
        XCTAssertEqual(Set(p).count, 3, "no two tracks may share a destination")
        XCTAssertTrue(p.contains("Music/AA/2020 - Album/01 - Song.mp3"))
        XCTAssertTrue(p.contains("Music/AA/2020 - Album/01 - Song (Y).mp3"))
        XCTAssertTrue(p.contains("Music/AA/2020 - Album/01 - Song (2).mp3"))
    }

    func testCollisionIsCaseInsensitiveAndDeterministic() {
        let a = track("1", name: "song"), b = track("2", name: "SONG")
        let p1 = paths(DestinationPlanner().plan([a, b]))
        let p2 = paths(DestinationPlanner().plan([b, a]))
        XCTAssertEqual(p1, p2)
        XCTAssertEqual(Set(p1.map { $0.lowercased() }).count, 2)
    }

    func testUnavailableAndDuplicateSources() {
        let ok = track("1")
        let cloud = TrackRecord(persistentID: "2", name: "Cloud", unavailableReason: "Not downloaded")
        let dup = track("3", trk: 2, path: "/lib/1.mp3")
        let plan = DestinationPlanner().plan([ok, cloud, dup])
        XCTAssertEqual(plan.items.count, 1)
        XCTAssertEqual(plan.unavailable.first?.reason, "Not downloaded")
        XCTAssertEqual(plan.duplicateSources.map { $0.persistentID }, ["3"])
    }
}
