import Foundation

/// Parses the text produced by `MusicReader`'s AppleScript into `TrackRecord`s.
/// Pure (no AppleScript, no UI): the file-existence check is injected so tests do not need real files.
///
/// Wire format: records are separated by ASCII RS (0x1E), fields by ASCII US (0x1F). These control
/// characters cannot appear in metadata, so no escaping is needed. Columns, in order:
/// persistentID, name, artist, albumArtist, album, year, track, disc, duration,
/// trackClass, kind, cloudStatus, posixPath
public enum MusicLibraryParser {
    public static let fieldSeparator: Character = "\u{1F}"
    public static let recordSeparator: Character = "\u{1E}"
    public static let columnCount = 13

    public struct Result: Equatable, Sendable {
        public var tracks: [TrackRecord]
        /// Records that did not have the expected number of columns (skipped).
        public var malformedRecords: Int
    }

    public static func parse(
        _ output: String,
        fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) -> Result {
        let text = output.trimmingCharacters(in: .newlines)
        guard !text.isEmpty else { return Result(tracks: [], malformedRecords: 0) }

        var tracks: [TrackRecord] = []
        var malformed = 0

        for record in text.split(separator: recordSeparator, omittingEmptySubsequences: true) {
            let f = record.split(separator: fieldSeparator, omittingEmptySubsequences: false).map(String.init)
            guard f.count == columnCount, !f[0].isEmpty else { malformed += 1; continue }

            let path = f[12]
            var sourcePath: String? = nil
            var reason: String? = nil
            if path.isEmpty {
                reason = unavailableReason(trackClass: f[9], kind: f[10], cloudStatus: f[11])
            } else if isInTrash(path) {
                reason = "File is in the Trash"
            } else if fileExists(path) {
                sourcePath = path
            } else {
                reason = "File not found where Music says it is: \(path)"
            }

            tracks.append(TrackRecord(
                persistentID: f[0],
                name: f[1],
                artist: f[2],
                albumArtist: f[3],
                album: f[4],
                year: intValue(f[5]),
                trackNumber: intValue(f[6]),
                discNumber: intValue(f[7]),
                durationSeconds: doubleValue(f[8]),
                sourcePath: sourcePath,
                unavailableReason: reason))
        }
        return Result(tracks: tracks, malformedRecords: malformed)
    }

    /// True when any folder in the path is a Trash folder (`~/.Trash`, or `.Trashes` on external drives).
    /// Music keeps listing a track whose file was moved to the Trash; such files are not exported.
    static func isInTrash(_ path: String) -> Bool {
        path.split(separator: "/").contains { $0 == ".Trash" || $0 == ".Trashes" }
    }

    /// Why a track with no `location` cannot be exported. Music's own wording is lowercase.
    static func unavailableReason(trackClass: String, kind: String, cloudStatus: String) -> String {
        let cls = trackClass.lowercased()
        let k = kind.lowercased()
        let cloud = cloudStatus.lowercased()

        if cloud == "purchased" {
            return "Purchased, not downloaded from iCloud. Download it in Music first"
        }
        if cloud == "matched" || cloud == "uploaded" {
            return "In iCloud Music Library, not downloaded. Download it in Music first"
        }
        if cloud == "subscription" || cls == "url track" || k.contains("apple music") {
            return "Streaming only (Apple Music catalog), no file to export"
        }
        if cloud == "no longer available" || cloud == "removed" {
            return "No longer available in iCloud"
        }
        return "No file in Music. Locate it in Music, or ignore"
    }

    private static func intValue(_ s: String) -> Int {
        let t = s.trimmingCharacters(in: .whitespaces)
        if let i = Int(t) { return i }
        if let d = doubleValue(t) { return Int(d) }
        return 0
    }

    private static func doubleValue(_ s: String) -> Double? {
        let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        return t.isEmpty ? nil : Double(t)
    }
}
