import Foundation
import CryptoKit
import ExporterCore

public enum ExportOutcome: Equatable, Sendable {
    /// New file written, verified and renamed into place.
    case copied
    /// Destination already held a byte-identical file (same SHA-256). Nothing was written.
    case alreadyPresent
    /// Destination holds a different file. It was NOT overwritten.
    case conflict(String)
    case failed(String)
    /// Cancelled before this file was finished. Nothing is left behind for it.
    case cancelled
}

public struct ExportItemResult: Equatable, Sendable {
    public let persistentID: String
    public let relativePath: String
    public let outcome: ExportOutcome
}

public struct ExportProgress: Equatable, Sendable {
    /// Files handled so far (copied, skipped, conflicted or failed).
    public let completed: Int
    public let total: Int
    public let currentPath: String
    public let bytesCopied: Int64
}

public struct ExportSummary: Equatable, Sendable {
    public var results: [ExportItemResult]
    public var bytesCopied: Int64
    /// Leftover `.musicexporter-partial-*` files from an earlier interrupted run that were removed.
    public var staleFilesRemoved: Int
    /// Hidden `._name` helper files that macOS wrote next to our copies on FAT/exFAT drives, removed at the end.
    public var appleDoubleFilesRemoved: Int = 0
    /// Seconds from the start of the run (after the checks) to the end, including the final tidy-up.
    public var duration: TimeInterval = 0

    public var copied: Int { count { $0 == .copied } }
    public var alreadyPresent: Int { count { $0 == .alreadyPresent } }
    public var conflicts: Int { count { if case .conflict = $0 { return true } else { return false } } }
    public var failed: Int { count { if case .failed = $0 { return true } else { return false } } }
    public var cancelled: Int { count { $0 == .cancelled } }

    private func count(_ match: (ExportOutcome) -> Bool) -> Int {
        results.reduce(0) { match($1.outcome) ? $0 + 1 : $0 }
    }
}

/// Result of the checks that run before anything is copied.
public struct ExportPreflight: Equatable, Sendable {
    public let fileCount: Int
    /// Bytes still to be written (files whose destination already exists are not counted).
    public let bytesNeeded: Int64
    /// Free space at the destination, when it could be read.
    public let bytesAvailable: Int64?
}

public enum DryRunStatus: Equatable, Sendable {
    case willCopy
    /// A file with the same size is already there; a real run will compare SHA-256.
    case existsSameSize
    /// A file with a different size is already there; a real run will report a conflict.
    case conflictDifferentSize
    case sourceMissing
    case unsafePath
}

public struct DryRunEntry: Equatable, Sendable {
    public let persistentID: String
    public let relativePath: String
    public let status: DryRunStatus
}

/// Copies planned files byte for byte. Rules (spec sections 6 and 8):
/// - the source is only ever opened for reading;
/// - nothing is overwritten: a differing file at the destination is a reported conflict;
/// - each file is written to a hidden temp file in the destination folder, optionally read back and
///   compared by SHA-256, then renamed into place, so a half-written file never has the final name;
/// - an individual failure never stops the run; cancellation stops promptly and cleans up.
/// Blocking: call from a background thread or task, never from an app's main thread.
public struct ExportEngine: Sendable {
    public static let partialPrefix = ".musicexporter-partial-"
    /// Extra free space required beyond the bytes to copy.
    public static let spaceMargin: Int64 = 16 * 1024 * 1024

    /// Read each copy back and compare its SHA-256 with the source before the final rename.
    public let verifyAfterCopy: Bool

    /// Quick check for files that are already at the destination: same size and a modification time within
    /// 2 seconds (we copy the original's time onto each copy; FAT stores 2 s steps) count as "already there"
    /// without reading either file. Anything else still gets the full SHA-256 comparison. Off by default;
    /// the app turns it on so repeat exports of a big library do not re-read tens of GB over USB.
    public let quickCompare: Bool

    public init(verifyAfterCopy: Bool = true, quickCompare: Bool = false) {
        self.verifyAfterCopy = verifyAfterCopy
        self.quickCompare = quickCompare
    }

    // MARK: - Preflight and dry run

    /// Validates the destination, checks it does not overlap the library, and checks free space.
    /// - Parameters:
    ///   - protectedFolders: every folder that holds library tracks (from the full scan), not just the
    ///     ones in this plan, so a partial export cannot land inside another part of the library.
    ///   - availableSpace: test hook replacing the real free-space lookup.
    public func preflight(
        plan: ExportPlan,
        destination: URL,
        protectedFolders: [String] = [],
        availableSpace: ((URL) -> Int64?)? = nil
    ) throws -> ExportPreflight {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: destination.path, isDirectory: &isDir), isDir.boolValue else {
            throw ExportError.destinationMissing(destination.path)
        }
        guard fm.isWritableFile(atPath: destination.path) else {
            throw ExportError.destinationNotWritable(destination.path)
        }

        let tracks = plan.items.map { $0.track }
        let folders = SourceFolders(tracks: tracks).folders.map { $0.path } + protectedFolders
        try DestinationGuard.check(destination: destination, sourceFolders: folders)

        var needed: Int64 = 0
        for item in plan.items {
            guard let src = item.track.sourcePath else { continue }
            let srcSize = Self.fileSize(atPath: src) ?? 0
            let destPath = Self.destinationPath(for: item, in: destination)
            if let existing = Self.fileSize(atPath: destPath), existing == srcSize { continue }
            needed += srcSize
        }

        let available = availableSpace?(destination) ?? Self.freeSpace(at: destination)
        if let a = available, a < needed + Self.spaceMargin {
            throw ExportError.notEnoughSpace(needed: needed, available: a)
        }
        return ExportPreflight(fileCount: plan.items.count, bytesNeeded: needed, bytesAvailable: available)
    }

    /// Classifies every planned file without writing anything. Cheap: no hashing.
    public func dryRun(plan: ExportPlan, destination: URL) -> [DryRunEntry] {
        plan.items.map { item in
            let rel = item.relativePath
            guard Self.isSafeRelativePath(rel) else {
                return DryRunEntry(persistentID: item.track.persistentID, relativePath: rel, status: .unsafePath)
            }
            guard let src = item.track.sourcePath, let srcSize = Self.fileSize(atPath: src) else {
                return DryRunEntry(persistentID: item.track.persistentID, relativePath: rel, status: .sourceMissing)
            }
            let status: DryRunStatus
            if let existing = Self.fileSize(atPath: Self.destinationPath(for: item, in: destination)) {
                status = existing == srcSize ? .existsSameSize : .conflictDifferentSize
            } else {
                status = .willCopy
            }
            return DryRunEntry(persistentID: item.track.persistentID, relativePath: rel, status: status)
        }
    }

    // MARK: - Run

    /// Copies every item of the plan. Throws only for problems that make the whole export unsafe
    /// (bad destination, overlap with the library, not enough space).
    public func run(
        plan: ExportPlan,
        destination: URL,
        protectedFolders: [String] = [],
        availableSpace: ((URL) -> Int64?)? = nil,
        progress: ((ExportProgress) -> Void)? = nil,
        isCancelled: () -> Bool = { false }
    ) throws -> ExportSummary {
        _ = try preflight(
            plan: plan, destination: destination, protectedFolders: protectedFolders, availableSpace: availableSpace)
        let startedAt = Date()

        let removed = Self.removeStalePartialFiles(
            in: destination.appendingPathComponent(DestinationGuard.rootFolderName))

        var results: [ExportItemResult] = []
        var bytes: Int64 = 0
        let total = plan.items.count

        for (index, item) in plan.items.enumerated() {
            if isCancelled() {
                for rest in plan.items[index...] {
                    results.append(ExportItemResult(
                        persistentID: rest.track.persistentID, relativePath: rest.relativePath, outcome: .cancelled))
                }
                break
            }
            let (outcome, written) = autoreleasepool { process(item, destination: destination, isCancelled: isCancelled) }
            bytes += written
            results.append(ExportItemResult(
                persistentID: item.track.persistentID, relativePath: item.relativePath, outcome: outcome))
            progress?(ExportProgress(
                completed: index + 1, total: total, currentPath: item.relativePath, bytesCopied: bytes))
        }
        let tidied = Self.removeAppleDoubleFiles(
            in: destination.appendingPathComponent(DestinationGuard.rootFolderName))
        var summary = ExportSummary(
            results: results, bytesCopied: bytes, staleFilesRemoved: removed, appleDoubleFilesRemoved: tidied)
        summary.duration = Date().timeIntervalSince(startedAt)
        return summary
    }

    // MARK: - One file

    private func process(
        _ item: PlannedExport, destination: URL, isCancelled: () -> Bool
    ) -> (ExportOutcome, Int64) {
        let fm = FileManager.default
        guard Self.isSafeRelativePath(item.relativePath) else {
            return (.failed("Unsafe destination path, skipped"), 0)
        }
        guard let sourcePath = item.track.sourcePath, !sourcePath.isEmpty else {
            return (.failed("No source file"), 0)
        }
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: sourcePath, isDirectory: &isDir), !isDir.boolValue,
              fm.isReadableFile(atPath: sourcePath) else {
            return (.failed("Source file is missing or not readable"), 0)
        }

        let source = URL(fileURLWithPath: sourcePath)
        let dest = URL(fileURLWithPath: Self.destinationPath(for: item, in: destination))
        let folder = dest.deletingLastPathComponent()
        let temp = folder.appendingPathComponent(Self.partialPrefix + UUID().uuidString)
        var tempConsumed = false // true once the temp file has been renamed to its final name
        defer { if !tempConsumed { try? fm.removeItem(at: temp) } }

        do {
            if fm.fileExists(atPath: dest.path) {
                return (try compareWithExisting(source: source, dest: dest, isCancelled: isCancelled), 0)
            }
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)

            let (hash, written) = try copyHashing(from: source, to: temp, isCancelled: isCancelled)

            if verifyAfterCopy {
                let readBack = try FileHasher.sha256(of: temp, isCancelled: isCancelled)
                guard readBack == hash else { throw ExportError.verificationFailed }
            }

            do {
                // moveItem fails if the destination exists, so a file that appeared meanwhile is never replaced.
                try fm.moveItem(at: temp, to: dest)
                tempConsumed = true
            } catch {
                if fm.fileExists(atPath: dest.path) {
                    return (.conflict("A different file appeared at the destination during the export"), 0)
                }
                throw error
            }

            // Cosmetic: keep the original modification date. Failure is harmless.
            if let date = (try? fm.attributesOfItem(atPath: sourcePath))?[.modificationDate] as? Date {
                try? fm.setAttributes([.modificationDate: date], ofItemAtPath: dest.path)
            }
            return (.copied, written)
        } catch ExportError.cancelled {
            return (.cancelled, 0)
        } catch {
            return (.failed(error.localizedDescription), 0)
        }
    }

    private func compareWithExisting(source: URL, dest: URL, isCancelled: () -> Bool) throws -> ExportOutcome {
        let a = Self.fileSize(atPath: source.path)
        let b = Self.fileSize(atPath: dest.path)
        guard a == b else {
            return .conflict("A different file with this name already exists (size differs). Not overwritten")
        }
        if quickCompare, let t1 = Self.modificationDate(atPath: source.path),
           let t2 = Self.modificationDate(atPath: dest.path), abs(t1.timeIntervalSince(t2)) <= 2 {
            return .alreadyPresent
        }
        let sourceHash = try FileHasher.sha256(of: source, isCancelled: isCancelled)
        let destHash = try FileHasher.sha256(of: dest, isCancelled: isCancelled)
        return sourceHash == destHash
            ? .alreadyPresent
            : .conflict("A different file with this name already exists (content differs). Not overwritten")
    }

    /// Copies in chunks, hashing the bytes read from the source, and flushes to disk before returning.
    private func copyHashing(from source: URL, to temp: URL, isCancelled: () -> Bool) throws -> (String, Int64) {
        guard FileManager.default.createFile(atPath: temp.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try FileHandle(forWritingTo: temp)
        defer { try? output.close() }

        var hasher = SHA256()
        var written: Int64 = 0
        while true {
            if isCancelled() { throw ExportError.cancelled }
            // Drain the autorelease pool after every chunk, otherwise memory grows to the total size copied.
            let finished: Bool = try autoreleasepool {
                guard let data = try input.read(upToCount: FileHasher.chunkSize), !data.isEmpty else { return true }
                hasher.update(data: data)
                try output.write(contentsOf: data)
                written += Int64(data.count)
                return false
            }
            if finished { break }
        }
        try output.synchronize()
        return (FileHasher.hex(hasher.finalize()), written)
    }

    // MARK: - Helpers

    /// Removes leftovers of an interrupted run (hidden temp files) below `root`. Returns how many.
    @discardableResult
    public static func removeStalePartialFiles(in root: URL) -> Int {
        let fm = FileManager.default
        guard let walker = fm.enumerator(at: root, includingPropertiesForKeys: nil, options: []) else { return 0 }
        var stale: [URL] = []
        for case let url as URL in walker where url.lastPathComponent.hasPrefix(partialPrefix) {
            stale.append(url)
        }
        var removed = 0
        for url in stale where (try? fm.removeItem(at: url)) != nil { removed += 1 }
        return removed
    }

    /// On FAT/exFAT drives macOS stores extra file information in hidden `._name` files next to each file.
    /// They are not music, and some players list them as broken tracks. Removes `._name` only when `name`
    /// itself exists in the same folder, so an unrelated file that happens to start with `._` is left alone.
    /// Only ever looks below `root` (the `Music` folder we write to). Returns how many were removed.
    ///
    /// Reads folders with `readdir` (like `find` does): Foundation's `FileManager` enumerators hide `._` files.
    @discardableResult
    public static func removeAppleDoubleFiles(in root: URL) -> Int {
        var removed = 0
        var pending = [root.path]
        while let folder = pending.popLast() {
            var names: [String] = []
            var subfolders: [String] = []
            for (name, isFolder) in listDirectory(folder) {
                let path = folder + "/" + name
                if isFolder { subfolders.append(path) } else { names.append(name) }
            }
            pending.append(contentsOf: subfolders)
            let present = Set(names)
            for name in names where name.hasPrefix("._") && name.count > 2 {
                guard present.contains(String(name.dropFirst(2))) else { continue }
                if unlink(folder + "/" + name) == 0 { removed += 1 }
            }
        }
        return removed
    }

    /// Entries of one folder as (name, isFolder). Symbolic links count as files, so they are never followed.
    private static func listDirectory(_ path: String) -> [(String, Bool)] {
        guard let dir = opendir(path) else { return [] }
        defer { closedir(dir) }
        var entries: [(String, Bool)] = []
        while let entry = readdir(dir) {
            let name = withUnsafePointer(to: &entry.pointee.d_name) { tuplePointer in
                tuplePointer.withMemoryRebound(to: CChar.self, capacity: MemoryLayout.size(ofValue: tuplePointer.pointee)) {
                    String(cString: $0)
                }
            }
            if name == "." || name == ".." { continue }
            var isFolder = entry.pointee.d_type == UInt8(DT_DIR)
            if entry.pointee.d_type == UInt8(DT_UNKNOWN) {
                var info = stat()
                isFolder = lstat(path + "/" + name, &info) == 0 && (info.st_mode & S_IFMT) == S_IFDIR
            }
            entries.append((name, isFolder))
        }
        return entries
    }

    /// Planned paths must be relative, under `Music/`, and free of `.` / `..` components.
    static func isSafeRelativePath(_ path: String) -> Bool {
        guard !path.hasPrefix("/") else { return false }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count >= 2, parts[0] == Substring(DestinationGuard.rootFolderName) else { return false }
        return !parts.contains { $0.isEmpty || $0 == "." || $0 == ".." }
    }

    static func destinationPath(for item: PlannedExport, in destination: URL) -> String {
        destination.path + "/" + item.relativePath
    }

    static func modificationDate(atPath path: String) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
    }

    static func fileSize(atPath path: String) -> Int64? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let size = attrs[.size] as? NSNumber else { return nil }
        return size.int64Value
    }

    static func freeSpace(at url: URL) -> Int64? {
        guard let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey]),
              let free = values.volumeAvailableCapacity else { return nil }
        return Int64(free)
    }
}
