import Foundation

/// Safety rule (spec section 8 and DEVELOPMENT_LOG): never export into the user's own library.
/// The export folder is `<destination>/Music`. It must not be inside, equal to, or contain any
/// folder where source tracks live, because Music manages those folders and an export there
/// would pollute them (and could collide with real library files).
public enum DestinationGuard {
    public static let rootFolderName = "Music"

    /// Throws `destinationOverlapsSource` when the export folder overlaps any of `sourceFolders`.
    public static func check(destination: URL, sourceFolders: [String]) throws {
        let out = canonical(destination.appendingPathComponent(rootFolderName).path)
        for folder in sourceFolders {
            let src = canonical(folder)
            if isInside(out, src) || isInside(src, out) {
                throw ExportError.destinationOverlapsSource(destination: destination.path, sourceFolder: folder)
            }
        }
    }

    /// Resolves symlinks and `..`, then folds case and Unicode form (APFS is case-insensitive by default).
    static func canonical(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
            .precomposedStringWithCanonicalMapping.lowercased()
    }

    /// True when `child` equals `parent` or lies below it (whole path components only).
    static func isInside(_ child: String, _ parent: String) -> Bool {
        if child == parent { return true }
        let p = parent.hasSuffix("/") ? parent : parent + "/"
        return child.hasPrefix(p)
    }
}
