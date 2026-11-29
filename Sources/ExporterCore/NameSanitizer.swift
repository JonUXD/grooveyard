import Foundation

/// Makes a single path component safe for macOS *and* typical MP3-player
/// filesystems (FAT32/exFAT). Decision: we replace the Windows-forbidden set
/// as well as "/" and ":", because the destination is usually removable media.
public enum NameSanitizer {
    private static let invalidCharacters: Set<Character> =
        ["/", ":", "\\", "*", "?", "\"", "<", ">", "|"]

    private static let reservedNames: Set<String> = {
        var s: Set<String> = ["CON", "PRN", "AUX", "NUL"]
        for i in 1...9 { s.insert("COM\(i)"); s.insert("LPT\(i)") }
        return s
    }()

    /// - Parameters:
    ///   - raw: the name from metadata.
    ///   - fallback: used when nothing usable remains.
    ///   - maxBytes: UTF-8 byte budget for the component (255 is the HFS+/APFS limit;
    ///     we leave headroom for extension and de-duplication suffixes).
    public static func sanitize(_ raw: String, fallback: String, maxBytes: Int = 180) -> String {
        var s = raw.precomposedStringWithCanonicalMapping

        s = String(s.map { ch -> Character in
            if invalidCharacters.contains(ch) { return "_" }
            if ch.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) { return "_" }
            return ch
        })

        s = trimEdges(s)
        // Leading dots would create hidden items and enable ".." tricks.
        while s.first == "." { s.removeFirst() }
        s = trimEdges(s)

        if s.isEmpty { return fallback }
        if reservedNames.contains(s.uppercased()) { s += "_" }

        if s.utf8.count > maxBytes {
            while s.utf8.count > maxBytes { s.removeLast() }
            s = trimEdges(s)
            if s.isEmpty { return fallback }
        }
        return s
    }

    /// Trims whitespace/newlines at both ends and trailing periods/spaces.
    private static func trimEdges(_ input: String) -> String {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = s.last, last == "." || last == " " { s.removeLast() }
        return s
    }
}
