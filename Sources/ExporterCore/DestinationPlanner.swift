import Foundation

public struct PlannedExport: Equatable, Sendable {
    public let track: TrackRecord
    /// Path relative to the user-chosen destination, always starting with "Music/".
    public let relativePath: String
    /// Human-readable note when the path was adjusted (folder or file collision).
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
/// Layout is driven by a `NamingScheme` (structure, album format, number format,
/// song content, disc folders). See `SPECIFICATION.md` §5.
public struct DestinationPlanner {
    public static let rootFolderName = "Music"
    public static let unknownArtist = "Unknown Artist"
    public static let unknownAlbum = "Unknown Album"
    public static let unknownYear = "Unknown Year"
    public static let untitled = "Untitled"

    private let scheme: NamingScheme
    private let yearSelector: AlbumYearSelecting

    public init(scheme: NamingScheme = NamingScheme(),
                yearSelector: AlbumYearSelecting = MusicYearSelector()) {
        self.scheme = scheme
        self.yearSelector = yearSelector
    }

    private struct AlbumKey: Hashable {
        let artist: String
        let album: String
    }

    private struct AlbumPlacement {
        /// "Music", plus artist folder, plus (possibly adjusted) album folder.
        let folderParts: [String]
        /// Note to attach to every track in this album when the folder name was adjusted.
        let folderNote: String?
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

        // Group into albums by (sanitized Album Artist fallback, sanitized album title),
        // both folded for case-insensitive grouping.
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

        // Deterministic order regardless of input order.
        let orderedKeys = groups.keys.sorted { ($0.artist, $0.album) < ($1.artist, $1.album) }

        // Decide the full folder path for each album, resolving folder-name collisions
        // only when they would produce the same full path (i.e. no artist level).
        var placements: [AlbumKey: AlbumPlacement] = [:]
        var usedFolderFolds: Set<String> = []

        for key in orderedKeys {
            guard let group = groups[key], let names = displayNames[key] else { continue }
            let yearText = yearSelector.year(for: group).map { String($0) } ?? Self.unknownYear

            var parts = [Self.rootFolderName]
            if scheme.hasArtistFolder { parts.append(names.artist) }

            var folderNote: String? = nil
            if scheme.hasAlbumFolder {
                let natural = Self.albumFolderName(
                    albumFormat: scheme.albumFormat,
                    artist: names.artist,
                    album: names.album,
                    yearText: yearText)
                parts.append(natural)

                let fullPath = parts.joined(separator: "/")
                if usedFolderFolds.contains(Self.fold(fullPath)) {
                    let alt = NameSanitizer.sanitize(
                        "\(natural) (\(names.artist))",
                        fallback: "\(natural) (\(Self.unknownArtist))")
                    var candidate = parts
                    candidate[candidate.count - 1] = alt
                    var candidatePath = candidate.joined(separator: "/")
                    if !usedFolderFolds.contains(Self.fold(candidatePath)) {
                        parts = candidate
                        folderNote = "Folder collision: album artist added to folder name"
                    } else {
                        var n = 2
                        while true {
                            candidate[candidate.count - 1] = "\(alt) (\(n))"
                            candidatePath = candidate.joined(separator: "/")
                            if !usedFolderFolds.contains(Self.fold(candidatePath)) { break }
                            n += 1
                        }
                        parts = candidate
                        folderNote = "Folder collision: album artist added to folder name"
                    }
                }
                usedFolderFolds.insert(Self.fold(parts.joined(separator: "/")))
            }

            placements[key] = AlbumPlacement(folderParts: parts, folderNote: folderNote)
        }

        // Build file paths, resolving file-name collisions per album.
        var usedFilePaths = Set<String>()
        var items: [PlannedExport] = []

        for key in orderedKeys {
            guard let group = groups[key], let placement = placements[key] else { continue }

            let discs = Set(group.map { $0.discNumber }.filter { $0 > 0 })
            let multiDisc = scheme.discFolders && scheme.hasAlbumFolder && discs.count > 1

            let ordered = group.sorted { Self.sortKey($0) < Self.sortKey($1) }
            for t in ordered {
                var dir = placement.folderParts
                if multiDisc && t.discNumber > 0 { dir.append("Disc \(t.discNumber)") }
                let dirPath = dir.joined(separator: "/")

                let base = Self.baseName(for: t, scheme: scheme)
                let ext = Self.fileExtension(of: t)
                func full(_ b: String) -> String { dirPath + "/" + b + ext }

                var chosen = full(base)
                var note: String? = placement.folderNote

                if usedFilePaths.contains(Self.fold(chosen)) {
                    var resolved = false
                    let artist = t.artist.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !artist.isEmpty {
                        let alt = NameSanitizer.sanitize("\(base) (\(artist))", fallback: base)
                        if !usedFilePaths.contains(Self.fold(full(alt))) {
                            chosen = full(alt)
                            note = "Name collision: track artist added to filename"
                            resolved = true
                        }
                    }
                    var n = 2
                    while !resolved {
                        let alt = "\(base) (\(n))"
                        if !usedFilePaths.contains(Self.fold(full(alt))) {
                            chosen = full(alt)
                            note = "Name collision: numeric suffix added"
                            resolved = true
                        }
                        n += 1
                    }
                }
                usedFilePaths.insert(Self.fold(chosen))
                items.append(PlannedExport(track: t, relativePath: chosen, note: note))
            }
        }

        items.sort { $0.relativePath < $1.relativePath }
        return ExportPlan(items: items, unavailable: unavailable, duplicateSources: duplicates)
    }

    // MARK: - Naming rules (each isolated so it is easy to change)

    /// Album Artist, else track Artist, else "Unknown Artist". Sanitized.
    static func artistFolder(for t: TrackRecord) -> String {
        let pick = [t.albumArtist, t.artist]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? unknownArtist
        return NameSanitizer.sanitize(pick, fallback: unknownArtist)
    }

    /// Album title with "Unknown Album" fallback (NOT yet sanitized; folder builders sanitize).
    static func albumTitle(for t: TrackRecord) -> String {
        let a = t.album.trimmingCharacters(in: .whitespacesAndNewlines)
        return a.isEmpty ? unknownAlbum : a
    }

    /// Builds the album folder name for one of the five formats, then sanitizes it.
    static func albumFolderName(albumFormat: NamingScheme.AlbumFormat,
                                artist: String,
                                album: String,
                                yearText: String) -> String {
        let sanitizedAlbum = NameSanitizer.sanitize(album, fallback: unknownAlbum)
        let raw: String
        switch albumFormat {
        case .yearDashName:   raw = "\(yearText) - \(sanitizedAlbum)"
        case .parenYearName:  raw = "(\(yearText)) \(sanitizedAlbum)"
        case .nameParenYear:  raw = "\(sanitizedAlbum) (\(yearText))"
        case .name:           raw = sanitizedAlbum
        case .artistDashName: raw = "\(artist) - \(sanitizedAlbum)"
        }
        return NameSanitizer.sanitize(raw, fallback: unknownAlbum)
    }

    /// File stem from number format + song content. Unset track number never yields a fake "00".
    static func baseName(for t: TrackRecord, scheme: NamingScheme) -> String {
        let title = NameSanitizer.sanitize(t.name, fallback: untitled)

        let artistName: String = {
            let a = t.artist.trimmingCharacters(in: .whitespacesAndNewlines)
            if !a.isEmpty { return NameSanitizer.sanitize(a, fallback: unknownArtist) }
            let aa = t.albumArtist.trimmingCharacters(in: .whitespacesAndNewlines)
            if !aa.isEmpty { return NameSanitizer.sanitize(aa, fallback: unknownArtist) }
            return unknownArtist
        }()
        let albumName = NameSanitizer.sanitize(albumTitle(for: t), fallback: unknownAlbum)

        let content: String
        switch scheme.songContent {
        case .title:            content = title
        case .artistTitle:      content = "\(artistName) - \(title)"
        case .albumTitle:       content = "\(albumName) - \(title)"
        case .artistAlbumTitle: content = "\(artistName) - \(albumName) - \(title)"
        }

        let numberText: String? = {
            guard t.trackNumber > 0 else { return nil }
            let n = String(t.trackNumber)
            return n.count < 2 ? "0" + n : n
        }()

        switch scheme.numberFormat {
        case .dash:  return numberText.map { "\($0) - \(content)" } ?? content
        case .space: return numberText.map { "\($0) \(content)" } ?? content
        case .dot:   return numberText.map { "\($0). \(content)" } ?? content
        case .none:  return content
        }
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