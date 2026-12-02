import Foundation

public struct PlanTreeLine: Equatable, Identifiable, Sendable {
    public let id: Int
    public let depth: Int
    /// Folder names end with "/".
    public let name: String
    public let isFolder: Bool
    /// Planner note for this file (name collision, etc.), if any.
    public let note: String?
}

public struct PlanTreePreview: Equatable, Sendable {
    public let lines: [PlanTreeLine]
    public let totalFolders: Int
    public let shownFolders: Int
    public var hiddenFolders: Int { totalFolders - shownFolders }
}

/// Turns the planned (sorted) paths into an indented folder/file list for the Preview screen.
/// Only the first `maxLines` lines are produced (a folder's lines are never split from its first file),
/// but the total number of folders is always counted.
public enum PlanTree {
    public static func preview(items: [PlannedExport], maxLines: Int = 300) -> PlanTreePreview {
        var lines: [PlanTreeLine] = []
        var previous: [String] = []
        var totalFolders = 0
        var shownFolders = 0

        for item in items {
            let parts = item.relativePath.split(separator: "/").map(String.init)
            guard let file = parts.last else { continue }
            let dirs = Array(parts.dropLast())

            var common = 0
            while common < previous.count, common < dirs.count, previous[common] == dirs[common] { common += 1 }

            let showing = lines.count < maxLines
            for depth in common..<dirs.count {
                totalFolders += 1
                if showing {
                    lines.append(PlanTreeLine(id: lines.count, depth: depth, name: dirs[depth] + "/", isFolder: true, note: nil))
                    shownFolders += 1
                }
            }
            if showing {
                lines.append(PlanTreeLine(id: lines.count, depth: dirs.count, name: file, isFolder: false, note: item.note))
            }
            previous = dirs
        }
        return PlanTreePreview(lines: lines, totalFolders: totalFolders, shownFolders: shownFolders)
    }
}
