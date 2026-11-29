import Foundation

public struct PlannedExport: Equatable, Sendable {
    public let track: TrackRecord
    /// Path relative to the user-chosen destination, always starting with "Music/".
    public let relativePath: String
    /// Human-readable note when the path was adjusted (collision handling).
    public let note: String?
}

public struct UnavailableTrack: Equatable, Sendable {
    public let track: TrackRecord
    public let reason: String
}

public struct ExportPlan: Equatable, Sendable {
    public var items: [PlannedExport]
    public var unavailable: [UnavailableTrack]
    /// Tracks whose source file is the same file as an earlier track (listed twice in Music).
    public var duplicateSources: [TrackRecord]
}

/// Turns normalized track records into destination paths. Pure and deterministic:
/// the same input set always yields the same plan, regardless of input order.
///
/// Layout: Music/<Album Artist>/<YYYY - Album>/[Disc N/]<NN - Title>.<ext>
public struct DestinationPlanner {
    public static let rootFolderName = "Music"
    public static let unknownArtist = "Unknown Artist"
    public static let unknownAlbum = "Unknown Album"
    public static let unknownYear = "Unknown Year"
    public static let untitled = "Untitled"

    private let yearSelector: AlbumYearSelecting

    public init(yearSelector: AlbumYearSelecting = MusicYearSelector()) {
        self.yearSelector = yearSelector
    }

    private struct AlbumKey: Hashable {
        let artist: String
        let album: String
    }

    public func plan(_ tracks: [TrackRecord]) -> ExportPlan {
        var unavailable: [UnavailableTrack] = []
        var candidates: [TrackRecord] = []

        for t in tracks.sorted(by: { $0.persistentID < $1.persistentID }) {
            if let p = t.sourcePath, !p.isEmpty {
                candidates.append(t)
            } else {
                unavailable.append(UnavailableTrack(
                    track: t,
                    reason: t.unavailableReason ?? "Music reports no local file for this track"))
            }
        }

        // Same physical file listed twice in Music: export once.
        var seenSources = Set<String>()
        var unique: [TrackRecord] = []
        var duplicates: [TrackRecord] = []
        for t in candidates {
            if seenSources.insert(t.sourcePath ?? "").inserted { unique.append(t) } else { duplicates.append(t) }
        }

        // Group into albums (by case-insensitive sanitized artist folder + album title).
        var groups: [AlbumKey: [TrackRecord]] = [:]
        var displayNames: [AlbumKey: (artist: String, album: String)] = [:]
        for t in unique {
            let artist = Self.artistFolder(for: t)
            let album = Self.albumTitle(for: t)
            let key = AlbumKey(
                artist: Self.fold(artist),
                album: Self.fold(NameSanitizer.sanitize(album, fallback: Self.unknownAlbum)))
            groups[key, default: []].append(t)
            if displayNames[key] == nil { displayNames[key] = (artist, album) }
        }

        var used = Set<String>()
        var items: [PlannedExport] = []

        let orderedKeys = groups.keys.sorted { ($0.artist, $0.album) < ($1.artist, $1.album) }
        for key in orderedKeys {
            guard let group = groups[key], let names = displayNames[key] else { continue }

            let yearText = yearSelector.year(for: group).map { String($0) } ?? Self.unknownYear
            let albumFolder = NameSanitizer.sanitize(
                "\(yearText) - \(names.album)",
                fallback: "\(Self.unknownYear) - \(Self.unknownAlbum)")

            let discs = Set(group.map { $0.discNumber }.filter { $0 > 0 })
            let multiDisc = discs.count > 1

            let ordered = group.sorted { Self.sortKey($0) < Self.sortKey($1) }
            for t in ordered {
                var dir = [Self.rootFolderName, names.artist, albumFolder]
                if multiDisc && t.discNumber > 0 { dir.append("Disc \(t.discNumber)") }
                let dirPath = dir.joined(separator: "/")

                let base = Self.baseName(for: t)
                let ext = Self.fileExtension(of: t)
                func full(_ b: String) -> String { dirPath + "/" + b + ext }

                var chosen = full(base)
                var note: String? = nil

                if used.contains(Self.fold(chosen)) {
                    var resolved = false
                    let artist = t.artist.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !artist.isEmpty {
                        let alt = NameSanitizer.sanitize("\(base) (\(artist))", fallback: base)
                        if !used.contains(Self.fold(full(alt))) {
                            chosen = full(alt)
                            note = "Name collision: track artist added to filename"
                            resolved = true
                        }
                    }
                    var n = 2
                    while !resolved {
                        let alt = "\(base) (\(n))"
                        if !used.contains(Self.fold(full(alt))) {
                            chosen = full(alt)
                            note = "Name collision: numeric suffix added"
                            resolved = true
                        }
                        n += 1
                    }
                }
                used.insert(Self.fold(chosen))
                items.append(PlannedExport(track: t, relativePath: chosen, note: note))
            }
        }

        items.sort { $0.relativePath < $1.relativePath }
        return ExportPlan(items: items, unavailable: unavailable, duplicateSources: duplicates)
    }

    // MARK: - Naming rules (each isolated so it is easy to change)

    /// Album Artist, else track Artist, else "Unknown Artist".
    static func artistFolder(for t: TrackRecord) -> String {
        let pick = [t.albumArtist, t.artist]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? unknownArtist
        return NameSanitizer.sanitize(pick, fallback: unknownArtist)
    }

    static func albumTitle(for t: TrackRecord) -> String {
        let a = t.album.trimmingCharacters(in: .whitespacesAndNewlines)
        return a.isEmpty ? unknownAlbum : a
    }

    /// "01 - Title", or just "Title" when the track number is unset (never "00 - ").
    static func baseName(for t: TrackRecord) -> String {
        let title = NameSanitizer.sanitize(t.name, fallback: untitled)
        guard t.trackNumber > 0 else { return title }
        let n = String(t.trackNumber)
        return (n.count < 2 ? "0" + n : n) + " - " + title
    }

    /// Source extension, restricted to letters/digits, original case kept.
    static func fileExtension(of t: TrackRecord) -> String {
        let e = t.sourceExtension.filter { $0.isLetter || $0.isNumber }
        return e.isEmpty ? "" : "." + e
    }

    /// Unset track numbers sort after numbered ones.
    private static func sortKey(_ t: TrackRecord) -> (Int, Int, String, String) {
        (t.discNumber, t.trackNumber > 0 ? t.trackNumber : Int.max, t.name.lowercased(), t.persistentID)
    }

    /// Key for collision checks: case-insensitive (APFS default, FAT) and NFC-normalized.
    static func fold(_ s: String) -> String {
        s.precomposedStringWithCanonicalMapping.lowercased()
    }
}
