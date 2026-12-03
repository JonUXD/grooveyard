import Foundation
import CryptoKit

/// Streaming SHA-256 so large files never have to fit in memory.
public enum FileHasher {
    public static let chunkSize = 1 << 20

    public static func hex(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    /// SHA-256 of a file as lowercase hex. Throws `ExportError.cancelled` if `isCancelled` turns true.
    public static func sha256(of url: URL, isCancelled: () -> Bool = { false }) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            if isCancelled() { throw ExportError.cancelled }
            // The pool is drained after every chunk. Without it, each chunk read stays allocated until the
            // whole (long, synchronous) export ends, so memory grows to the size of all files copied.
            let finished: Bool = try autoreleasepool {
                guard let data = try handle.read(upToCount: chunkSize), !data.isEmpty else { return true }
                hasher.update(data: data)
                return false
            }
            if finished { break }
        }
        return hex(hasher.finalize())
    }
}
