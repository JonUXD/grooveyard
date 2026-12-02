import Foundation

/// Problems that stop an export before or during the run. Per-file problems are not errors:
/// they are reported in `ExportSummary` and the export continues.
public enum ExportError: Error, LocalizedError, Equatable {
    case cancelled
    case destinationMissing(String)
    case destinationNotWritable(String)
    /// The export folder (`<destination>/Music`) overlaps a folder that holds source tracks.
    case destinationOverlapsSource(destination: String, sourceFolder: String)
    case notEnoughSpace(needed: Int64, available: Int64)
    case verificationFailed

    public var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Export cancelled."
        case let .destinationMissing(p):
            return "The destination folder does not exist: \(p)"
        case let .destinationNotWritable(p):
            return "The destination folder is not writable: \(p)"
        case let .destinationOverlapsSource(d, s):
            return "The destination (\(d)) overlaps a folder that holds your music (\(s)). Choose a folder outside your library, for example an external drive."
        case let .notEnoughSpace(needed, available):
            let f = ByteCountFormatter()
            return "Not enough free space: \(f.string(fromByteCount: needed)) needed, \(f.string(fromByteCount: available)) available."
        case .verificationFailed:
            return "The copied file did not match the original and was removed."
        }
    }
}
