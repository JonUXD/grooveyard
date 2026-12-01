import XCTest
@testable import ExporterCore

final class NamingSchemeTests: XCTestCase {
    private func track(
        _ id: String, name: String = "Song", artist: String = "A", albumArtist: String = "AA",
        album: String = "Album", year: Int = 2020, trk: Int = 1, disc: Int = 0,
        path: String? = nil
    ) -> TrackRecord {
        TrackRecord(persistentID: id, name: name, artist: artist, albumArtist: albumArtist,
                    album: album, year: year, trackNumber: trk, discNumber: disc,
                    sourcePath: path ?? "/lib/\(id).mp3")
    }

    private func paths(_ scheme: NamingScheme, _ tracks: [TrackRecord]) -> [String] {
        DestinationPlanner(scheme: scheme).plan(tracks).items.map { $0.relativePath }
    }

    // MARK: presets and patterns

    func testPresetPatterns() {
        let expected: [String: String] = [
            "year-first": "{albumartist}/{year} - {album}/{track} - {title}",
            "album-only": "{year} - {album}/{track} - {title}",
            "classic": "{albumartist}/{album}/{track} {title}",
            "plex": "{albumartist}/{album}/{track} - {title}",
            "jellyfin": "{albumartist}/{album} ({year})/{track} - {title}",
            "picard": "{albumartist}/({year}) {album}/{track} - {title}",
            "single-folder": "{albumartist} - {album}/{track} - {title}"
        ]
        XCTAssertEqual(NamingScheme.presets.count, expected.count)
        for preset in NamingScheme.presets {
            XCTAssertEqual(preset.scheme.pattern, expected[preset.id], preset.id)
        }
        XCTAssertEqual(NamingScheme.presets.first?.scheme, NamingScheme())
    }

    func testMatchingPresetAndCustom() {
        XCTAssertEqual(NamingScheme.plex.matchingPreset?.id, "plex")
        var noDiscFolders = NamingScheme.plex
        noDiscFolders.discFolders = false
        XCTAssertEqual(noDiscFolders.matchingPreset?.id, "plex")
        let custom = NamingScheme(structure: .albumSong, albumFormat: .nameParenYear, numberFormat: .dot, songContent: .artistTitle)
        XCTAssertNil(custom.matchingPreset)
    }

    func testSchemeIsCodable() throws {
        let s = NamingScheme(structure: .songOnly, albumFormat: .name, numberFormat: .none,
                             songContent: .artistAlbumTitle, discFolders: false)
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(NamingScheme.self, from: data), s)
    }

    // MARK: layouts

    func testAlbumOnlyLayoutMatchesUserExample() {
        let t = track("1", name: "Title", album: "COWBOYS DE LA A3", year: 2023)
        XCTAssertEqual(paths(.albumOnly, [t]), ["Music/2023 - COWBOYS DE LA A3/01 - Title.mp3"])
    }

    func testAlbumFormats() {
        let t = track("1", album: "Alb", year: 2001)
        func p(_ f: NamingScheme.AlbumFormat) -> String {
            paths(NamingScheme(structure: .albumSong, albumFormat: f), [t])[0]
        }
        XCTAssertEqual(p(.yearDashName), "Music/2001 - Alb/01 - Song.mp3")
        XCTAssertEqual(p(.parenYearName), "Music/(2001) Alb/01 - Song.mp3")
        XCTAssertEqual(p(.nameParenYear), "Music/Alb (2001)/01 - Song.mp3")
        XCTAssertEqual(p(.name), "Music/Alb/01 - Song.mp3")
        XCTAssertEqual(p(.artistDashName), "Music/AA - Alb/01 - Song.mp3")
    }

    func testUnknownYearInYearFormats() {
        let t = track("1", album: "Alb", year: 0)
        XCTAssertEqual(paths(NamingScheme(albumFormat: .nameParenYear), [t]),
                       ["Music/AA/Alb (Unknown Year)/01 - Song.mp3"])
        XCTAssertEqual(paths(NamingScheme(albumFormat: .name), [t]),
                       ["Music/AA/Alb/01 - Song.mp3"])
    }

    func testNumberFormats() {
        let t = track("1", name: "S", trk: 7)
        func p(_ f: NamingScheme.NumberFormat) -> String {
            paths(NamingScheme(numberFormat: f), [t])[0]
        }
        XCTAssertTrue(p(.dash).hasSuffix("/07 - S.mp3"))
        XCTAssertTrue(p(.space).hasSuffix("/07 S.mp3"))
        XCTAssertTrue(p(.dot).hasSuffix("/07. S.mp3"))
        XCTAssertTrue(p(.none).hasSuffix("/S.mp3"))
    }

    func testSongContentOptions() {
        let t = track("1", name: "S", artist: "Art", albumArtist: "AA", album: "Alb")
        func p(_ c: NamingScheme.SongContent) -> String {
            paths(NamingScheme(songContent: c), [t])[0]
        }
        XCTAssertTrue(p(.title).hasSuffix("/01 - S.mp3"))
        XCTAssertTrue(p(.artistTitle).hasSuffix("/01 - Art - S.mp3"))
        XCTAssertTrue(p(.albumTitle).hasSuffix("/01 - Alb - S.mp3"))
        XCTAssertTrue(p(.artistAlbumTitle).hasSuffix("/01 - Art - Alb - S.mp3"))
    }

    func testArtistInNameFallsBackToAlbumArtistWhenTrackArtistEmpty() {
        let t = track("1", name: "S", artist: "", albumArtist: "AA")
        XCTAssertTrue(paths(NamingScheme(songContent: .artistTitle), [t])[0].hasSuffix("/01 - AA - S.mp3"))
    }

    func testSongOnlyIsFlat() {
        let a = track("1", name: "One", artist: "X", album: "Alb1")
        let b = track("2", name: "Two", artist: "Y", album: "Alb2")
        let s = NamingScheme(structure: .songOnly, numberFormat: .none, songContent: .artistTitle)
        XCTAssertEqual(paths(s, [a, b]), ["Music/X - One.mp3", "Music/Y - Two.mp3"])
    }

    func testSongOnlyCollisionAddsArtistThenNumber() {
        let a = track("1", name: "Same", artist: "X", albumArtist: "AA1", album: "A1")
        let b = track("2", name: "Same", artist: "Y", albumArtist: "AA2", album: "A2")
        let c = track("3", name: "Same", artist: "Y", albumArtist: "AA3", album: "A3")
        let s = NamingScheme(structure: .songOnly, numberFormat: .none, songContent: .title)
        let p = paths(s, [a, b, c])
        XCTAssertEqual(Set(p).count, 3)
        XCTAssertTrue(p.contains("Music/Same.mp3"))
        XCTAssertTrue(p.contains("Music/Same (Y).mp3"))
        XCTAssertTrue(p.contains("Music/Same (2).mp3"))
    }

    // MARK: disc folders

    func testDiscFoldersCanBeTurnedOff() {
        let d1 = track("1", name: "One", trk: 1, disc: 1), d2 = track("2", name: "Two", trk: 1, disc: 2)
        var s = NamingScheme()
        s.discFolders = false
        let p = paths(s, [d1, d2])
        XCTAssertEqual(p, ["Music/AA/2020 - Album/01 - One.mp3", "Music/AA/2020 - Album/01 - Two.mp3"])
    }

    func testDiscFoldersWorkWithoutArtistLevel() {
        let d1 = track("1", trk: 1, disc: 1), d2 = track("2", trk: 1, disc: 2)
        let p = paths(.albumOnly, [d1, d2])
        XCTAssertTrue(p.contains("Music/2020 - Album/Disc 1/01 - Song.mp3"))
        XCTAssertTrue(p.contains("Music/2020 - Album/Disc 2/01 - Song.mp3"))
    }

    func testSongOnlyIgnoresDiscFolders() {
        let d1 = track("1", name: "One", trk: 1, disc: 1), d2 = track("2", name: "Two", trk: 1, disc: 2)
        let p = paths(NamingScheme(structure: .songOnly), [d1, d2])
        XCTAssertFalse(p.contains { $0.contains("Disc") })
    }

    // MARK: folder-level collisions (no artist level)

    func testAlbumOnlySameAlbumNameDifferentArtistsGetArtistSuffix() {
        let a = track("1", albumArtist: "AA", album: "Greatest Hits")
        let b = track("2", albumArtist: "BB", album: "Greatest Hits")
        let plan = DestinationPlanner(scheme: .albumOnly).plan([a, b])
        let p = plan.items.map { $0.relativePath }
        XCTAssertEqual(p, ["Music/2020 - Greatest Hits (BB)/01 - Song.mp3",
                           "Music/2020 - Greatest Hits/01 - Song.mp3"].sorted())
        let adjusted = plan.items.first { $0.relativePath.contains("(BB)") }
        XCTAssertEqual(adjusted?.note, "Folder collision: album artist added to folder name")
    }

    func testFolderCollisionIsDeterministicAcrossInputOrder() {
        let a = track("1", albumArtist: "AA", album: "Greatest Hits")
        let b = track("2", albumArtist: "BB", album: "Greatest Hits")
        XCTAssertEqual(paths(.albumOnly, [a, b]), paths(.albumOnly, [b, a]))
    }

    func testFolderCollisionFallsBackToNumber() {
        let a = track("1", albumArtist: "AA", album: "Greatest Hits")
        let b = track("2", albumArtist: "AA", album: "Greatest Hits (BB)")
        let c = track("3", albumArtist: "BB", album: "Greatest Hits")
        let p = paths(.albumOnly, [a, b, c])
        XCTAssertEqual(Set(p).count, 3)
        XCTAssertTrue(p.contains("Music/2020 - Greatest Hits/01 - Song.mp3"))
        XCTAssertTrue(p.contains("Music/2020 - Greatest Hits (BB)/01 - Song.mp3"))
        XCTAssertTrue(p.contains("Music/2020 - Greatest Hits (BB) (2)/01 - Song.mp3"))
    }

    func testNoFolderCollisionWhenArtistLevelExists() {
        let a = track("1", albumArtist: "AA", album: "Greatest Hits")
        let b = track("2", albumArtist: "BB", album: "Greatest Hits")
        let p = paths(NamingScheme(), [a, b])
        XCTAssertTrue(p.contains("Music/AA/2020 - Greatest Hits/01 - Song.mp3"))
        XCTAssertTrue(p.contains("Music/BB/2020 - Greatest Hits/01 - Song.mp3"))
    }

    func testAlbumsWithDifferentYearsDoNotCollide() {
        let a = track("1", albumArtist: "AA", album: "Greatest Hits", year: 2010)
        let b = track("2", albumArtist: "BB", album: "Greatest Hits", year: 2015)
        let p = paths(.albumOnly, [a, b])
        XCTAssertTrue(p.contains("Music/2010 - Greatest Hits/01 - Song.mp3"))
        XCTAssertTrue(p.contains("Music/2015 - Greatest Hits/01 - Song.mp3"))
    }

    func testUnknownAlbumFromDifferentArtistsStaysSeparate() {
        let a = TrackRecord(persistentID: "1", name: "A", artist: "X", sourcePath: "/lib/1.mp3")
        let b = TrackRecord(persistentID: "2", name: "B", artist: "Y", sourcePath: "/lib/2.mp3")
        let p = paths(NamingScheme(structure: .albumSong, albumFormat: .name), [a, b])
        XCTAssertEqual(Set(p.map { ($0 as NSString).deletingLastPathComponent }).count, 2)
    }
}
