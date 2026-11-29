import Foundation

/// One track as read from Music, before any destination-path logic.
/// Numeric fields use 0 for "unset" (Music reports 0 for missing values);
/// 0 is never treated as a real track/disc number or year.
public struct TrackRecord: Equatable, Sendable {
    public var persistentID: String
    public var name: String
    public var artist: String
    public var albumArtist: String
    public var album: String
    public var year: Int
    public var trackNumber: Int
    public var discNumber: Int
    public var durationSeconds: Double?
    /// POSIX path of the actual source file as reported by Music. nil if unavailable.
    /// Never reconstructed from metadata.
    public var sourcePath: String?
    /// Why `sourcePath` is nil (e.g. cloud-only), if known.
    public var unavailableReason: String?

    public init(
        persistentID: String,
        name: String = "",
        artist: String = "",
        albumArtist: String = "",
        album: String = "",
        year: Int = 0,
        trackNumber: Int = 0,
        discNumber: Int = 0,
        durationSeconds: Double? = nil,
        sourcePath: String? = nil,
        unavailableReason: String? = nil
    ) {
        self.persistentID = persistentID
        self.name = name
        self.artist = artist
        self.albumArtist = albumArtist
        self.album = album
        self.year = year
        self.trackNumber = trackNumber
        self.discNumber = discNumber
        self.durationSeconds = durationSeconds
        self.sourcePath = sourcePath
        self.unavailableReason = unavailableReason
    }

    /// Extension of the real source file, without the dot (case preserved).
    public var sourceExtension: String {
        guard let p = sourcePath, !p.isEmpty else { return "" }
        return URL(fileURLWithPath: p).pathExtension
    }
}
