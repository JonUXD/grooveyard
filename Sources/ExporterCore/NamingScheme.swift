import Foundation

/// How exported files are laid out. A scheme is plain data: the planner reads it,
/// the UI edits it. It is built from three independent choices (see SPECIFICATION.md):
///
/// 1. `structure`   - which folder levels exist (Artist > Album > Song, Album > Song, Song only)
/// 2. `albumFormat` - how the album folder is named (only when an album level exists)
/// 3. `numberFormat` + `songContent` - how the song file is named
///
/// The artist folder is always the Album Artist (falling back to the track artist), so it has no options.
public struct NamingScheme: Equatable, Hashable, Codable, Sendable {
    public enum Structure: String, CaseIterable, Codable, Sendable {
        case artistAlbumSong
        case albumSong
        case songOnly
    }

    public enum AlbumFormat: String, CaseIterable, Codable, Sendable {
        /// `2023 - Album`
        case yearDashName
        /// `(2023) Album`
        case parenYearName
        /// `Album (2023)`
        case nameParenYear
        /// `Album`
        case name
        /// `Artist - Album`
        case artistDashName
    }

    public enum NumberFormat: String, CaseIterable, Codable, Sendable {
        /// `01 - Title`
        case dash
        /// `01 Title`
        case space
        /// `01. Title`
        case dot
        /// `Title`
        case none
    }

    public enum SongContent: String, CaseIterable, Codable, Sendable {
        /// `Title`
        case title
        /// `Artist - Title`
        case artistTitle
        /// `Album - Title`
        case albumTitle
        /// `Artist - Album - Title`
        case artistAlbumTitle
    }

    public var structure: Structure
    public var albumFormat: AlbumFormat
    public var numberFormat: NumberFormat
    public var songContent: SongContent
    /// Put discs of a multi-disc album into `Disc N` subfolders. Ignored for `songOnly`.
    public var discFolders: Bool

    public init(
        structure: Structure = .artistAlbumSong,
        albumFormat: AlbumFormat = .yearDashName,
        numberFormat: NumberFormat = .dash,
        songContent: SongContent = .title,
        discFolders: Bool = true
    ) {
        self.structure = structure
        self.albumFormat = albumFormat
        self.numberFormat = numberFormat
        self.songContent = songContent
        self.discFolders = discFolders
    }

    public var hasArtistFolder: Bool { structure == .artistAlbumSong }
    public var hasAlbumFolder: Bool { structure != .songOnly }

    /// Token pattern for display, e.g. `{albumartist}/{year} - {album}/{track} - {title}`.
    /// Informational only: the planner works from the enums, not from this string.
    public var pattern: String {
        var parts: [String] = []
        if hasArtistFolder { parts.append("{albumartist}") }
        if hasAlbumFolder {
            switch albumFormat {
            case .yearDashName: parts.append("{year} - {album}")
            case .parenYearName: parts.append("({year}) {album}")
            case .nameParenYear: parts.append("{album} ({year})")
            case .name: parts.append("{album}")
            case .artistDashName: parts.append("{albumartist} - {album}")
            }
        }
        let number: String
        switch numberFormat {
        case .dash: number = "{track} - "
        case .space: number = "{track} "
        case .dot: number = "{track}. "
        case .none: number = ""
        }
        let content: String
        switch songContent {
        case .title: content = "{title}"
        case .artistTitle: content = "{artist} - {title}"
        case .albumTitle: content = "{album} - {title}"
        case .artistAlbumTitle: content = "{artist} - {album} - {title}"
        }
        parts.append(number + content)
        return parts.joined(separator: "/")
    }

    // MARK: - Named presets (common conventions, not formal standards)

    public struct Preset: Equatable, Sendable {
        public let id: String
        public let title: String
        public let scheme: NamingScheme
    }

    public static let yearFirst = NamingScheme()
    public static let albumOnly = NamingScheme(structure: .albumSong)
    public static let classic = NamingScheme(albumFormat: .name, numberFormat: .space)
    public static let plex = NamingScheme(albumFormat: .name)
    public static let jellyfin = NamingScheme(albumFormat: .nameParenYear)
    public static let picard = NamingScheme(albumFormat: .parenYearName)
    public static let singleFolder = NamingScheme(structure: .albumSong, albumFormat: .artistDashName)

    /// In display order. The first entry is the app default.
    public static let presets: [Preset] = [
        Preset(id: "year-first", title: "Year first (default)", scheme: yearFirst),
        Preset(id: "album-only", title: "Album only, no artist folder", scheme: albumOnly),
        Preset(id: "classic", title: "Classic (Music, beets)", scheme: classic),
        Preset(id: "plex", title: "Plex style", scheme: plex),
        Preset(id: "jellyfin", title: "Jellyfin style", scheme: jellyfin),
        Preset(id: "picard", title: "Picard style", scheme: picard),
        Preset(id: "single-folder", title: "Single folder: Artist - Album", scheme: singleFolder)
    ]

    /// The preset this scheme equals, or nil for a custom mix.
    /// `discFolders` is not part of a preset, so it is ignored here.
    public var matchingPreset: Preset? {
        var probe = self
        probe.discFolders = true
        return Self.presets.first { $0.scheme == probe }
    }
}
