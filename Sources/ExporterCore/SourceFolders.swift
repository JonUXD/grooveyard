import Foundation

public struct SourceFolder: Equatable, Sendable {
    /// Absolute directory path.
    public let path: String
    public let trackCount: Int
    /// The folder holding the most tracks (the main library folder). Exactly one folder is main.
    public let isMain: Bool
}

/// Groups tracks by where their files live, so the user can leave out stray folders
/// (Downloads, a campaign folder, ...). Pure and deterministic.
///
/// Rule (MVP, documented in SPECIFICATION.md): the *main folder* is the deepest directory that
/// contains more than half of all tracks (the library folder, with its Artist/Album subfolders
/// counted inside it); the search stops early at a directory that holds track files itself. Every track under it belongs to that one group. Any other track belongs to
/// the folder that directly contains its file. If no directory holds more than half, every track
/// is grouped by its containing folder. The group with the most tracks is flagged `isMain`.
public struct SourceFolders: Sendable {
    public let folders: [SourceFolder]
    /// The dominant directory, if one holds more than half of the tracks.
    public let mainRoot: String?
    private let mainRootComponents: [String]

    /// Only tracks with a `sourcePath` are counted.
    public init(tracks: [TrackRecord]) {
        let dirs: [[String]] = tracks.compactMap { t in
            guard let p = t.sourcePath, !p.isEmpty else { return nil }
            return Array(Self.components(p).dropLast())
        }
        let total = dirs.count

        var root: [String] = []
        var candidates = dirs
        while true {
            // A directory that holds files itself is a collection root: do not descend further.
            if !root.isEmpty, candidates.contains(where: { $0.count == root.count }) { break }
            var counts: [String: Int] = [:]
            for d in candidates where d.count > root.count { counts[d[root.count], default: 0] += 1 }
            guard let best = counts.max(by: { $0.value < $1.value }), best.value * 2 > total else { break }
            root.append(best.key)
            let prefix = root
            candidates = candidates.filter { Array($0.prefix(prefix.count)) == prefix }
        }
        self.mainRootComponents = root
        self.mainRoot = root.isEmpty ? nil : "/" + root.joined(separator: "/")

        var counts: [String: Int] = [:]
        for d in dirs {
            let key = (!root.isEmpty && Array(d.prefix(root.count)) == root)
                ? "/" + root.joined(separator: "/")
                : "/" + d.joined(separator: "/")
            counts[key, default: 0] += 1
        }
        let ordered = counts.sorted { a, b in a.value != b.value ? a.value > b.value : a.key < b.key }
        self.folders = ordered.enumerated().map { i, kv in
            SourceFolder(path: kv.key, trackCount: kv.value, isMain: i == 0)
        }
    }

    /// The group (a path from `folders`) that a source file belongs to.
    public func folderPath(forSourcePath p: String) -> String {
        let dir = Array(Self.components(p).dropLast())
        if !mainRootComponents.isEmpty, Array(dir.prefix(mainRootComponents.count)) == mainRootComponents {
            return "/" + mainRootComponents.joined(separator: "/")
        }
        return "/" + dir.joined(separator: "/")
    }

    /// Removes tracks whose file lives in an excluded folder. Tracks without a file are kept
    /// (they stay in the "unavailable" list).
    public func tracks(_ tracks: [TrackRecord], excludingFolders excluded: Set<String>) -> [TrackRecord] {
        guard !excluded.isEmpty else { return tracks }
        return tracks.filter { t in
            guard let p = t.sourcePath, !p.isEmpty else { return true }
            return !excluded.contains(folderPath(forSourcePath: p))
        }
    }

    /// `/Users/me/Downloads` -> `~/Downloads` for display.
    public static func displayPath(_ path: String, home: String) -> String {
        let h = home.hasSuffix("/") ? String(home.dropLast()) : home
        if path == h { return "~" }
        if !h.isEmpty, path.hasPrefix(h + "/") { return "~" + String(path.dropFirst(h.count)) }
        return path
    }

    private static func components(_ path: String) -> [String] {
        path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
    }
}
