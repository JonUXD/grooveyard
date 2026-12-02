import Foundation

/// One row of the artist list on the Select screen.
public struct ArtistEntry: Equatable, Identifiable, Sendable {
    /// Case- and Unicode-form-insensitive key; selection state is stored by key.
    public let key: String
    /// Most common spelling among the artist's tracks.
    public let name: String
    public let trackCount: Int
    public let albumCount: Int
    public var id: String { key }
}

/// Which tracks are part of an export. Pure and deterministic (used by the app and tested directly).
public enum LibrarySelection {
    /// The artist a track is filed under: Album Artist, else Artist, else "Unknown Artist".
    /// Same rule as the planner's artist folder, before filename sanitizing.
    public static func artistName(for t: TrackRecord) -> String {
        let pick = [t.albumArtist, t.artist]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        return pick ?? DestinationPlanner.unknownArtist
    }

    public static func artistKey(_ name: String) -> String {
        name.precomposedStringWithCanonicalMapping.lowercased()
    }

    /// Artists with their track and album counts, sorted by name.
    public static func artists(in tracks: [TrackRecord]) -> [ArtistEntry] {
        var spellings: [String: [String: Int]] = [:]
        var albums: [String: Set<String>] = [:]
        var counts: [String: Int] = [:]
        for t in tracks {
            let name = artistName(for: t)
            let key = artistKey(name)
            spellings[key, default: [:]][name, default: 0] += 1
            counts[key, default: 0] += 1
            albums[key, default: []].insert(artistKey(DestinationPlanner.albumTitle(for: t)))
        }
        let entries: [ArtistEntry] = counts.map { key, count in
            let best = spellings[key]?.max { a, b in
                a.value != b.value ? a.value < b.value : a.key > b.key
            }?.key ?? key
            return ArtistEntry(key: key, name: best, trackCount: count, albumCount: albums[key]?.count ?? 0)
        }
        return entries.sorted { a, b in
            let order = a.name.localizedStandardCompare(b.name)
            return order == .orderedSame ? a.key < b.key : order == .orderedAscending
        }
    }

    /// The tracks to export: only tracks with a file, minus excluded source folders and
    /// deselected artists (by `artistKey`).
    public static func apply(
        tracks: [TrackRecord],
        sourceFolders: SourceFolders,
        excludedFolders: Set<String>,
        deselectedArtists: Set<String>
    ) -> [TrackRecord] {
        sourceFolders.tracks(tracks, excludingFolders: excludedFolders).filter { t in
            guard let p = t.sourcePath, !p.isEmpty else { return false }
            return !deselectedArtists.contains(artistKey(artistName(for: t)))
        }
    }
}
