import Foundation
import ExporterCore
import MusicReader
import ExporterEngine

// music-scan: read-only command line check of the real library (Milestone 3).
// It never copies, moves or changes any music file and never writes inside a source folder.

func usage() -> Never {
    let presets = NamingScheme.presets.map { "    \($0.id)  \($0.scheme.pattern)" }.joined(separator: "\n")
    print("""
    Usage: swift run music-scan [options]

      --limit N              read only the first N tracks (quick test)
      --scheme ID            folder style preset (default: year-first). Presets:
    \(presets)
      --no-disc-folders      do not create "Disc N" subfolders
      --exclude-folder PATH  leave out tracks stored in this folder (repeatable; use the path
                             printed under "Where the files are")
      --plan-out FILE        write the full plan as TSV (default: /tmp/music-scan-plan.tsv)
      --export-to FOLDER     check where the plan would be written (DRY RUN: nothing is copied).
                             FOLDER must be outside your music folders; files go to FOLDER/Music/...
      --copy                 with --export-to: really copy the files (never overwrites)
      --max-files N          with --export-to: use only the first N planned files (small test batch)
      --quick                with --copy: skip files already there with the same size and date
                             (default: compare checksums, slow over USB)
      --no-verify            with --copy: do not read each new copy back (faster, less safe)
      --help
    """)
    exit(2)
}

var limit: Int? = nil
var schemeID = "year-first"
var noDiscFolders = false
var excluded = Set<String>()
var planOut = "/tmp/music-scan-plan.tsv"
var exportTo: String? = nil
var doCopy = false
var maxFiles: Int? = nil
var quick = false
var noVerify = false

var args = Array(CommandLine.arguments.dropFirst())
while !args.isEmpty {
    let a = args.removeFirst()
    func value() -> String {
        if args.isEmpty { usage() }
        return args.removeFirst()
    }
    switch a {
    case "--limit": limit = Int(value())
    case "--scheme": schemeID = value()
    case "--no-disc-folders": noDiscFolders = true
    case "--exclude-folder": excluded.insert(value())
    case "--plan-out": planOut = value()
    case "--export-to": exportTo = value()
    case "--copy": doCopy = true
    case "--max-files": maxFiles = Int(value())
    case "--quick": quick = true
    case "--no-verify": noVerify = true
    default: usage()
    }
}

if doCopy && exportTo == nil {
    print("--copy needs --export-to FOLDER.")
    usage()
}

guard let preset = NamingScheme.presets.first(where: { $0.id == schemeID }) else {
    print("Unknown scheme '\(schemeID)'.")
    usage()
}
var scheme = preset.scheme
if noDiscFolders { scheme.discFolders = false }

let home = NSHomeDirectory()
func pct(_ n: Int, _ d: Int) -> String { d == 0 ? "0%" : "\(n * 100 / d)%" }

// 1. Read
let started = Date()
let text: String
do {
    text = try MusicReader().readLibraryText(limit: limit)
} catch {
    print("ERROR: \(error.localizedDescription)")
    exit(1)
}
let readSeconds = Date().timeIntervalSince(started)
let parsed = MusicLibraryParser.parse(text)
let all = parsed.tracks

let withFile = all.filter { $0.sourcePath != nil }
let unavailable = all.filter { $0.sourcePath == nil }

print("== Read ==")
print("Tracks read:        \(all.count)  (\(String(format: "%.1f", readSeconds)) s)")
print("With a file:        \(withFile.count)")
print("Unavailable:        \(unavailable.count)")
if parsed.malformedRecords > 0 { print("Malformed records:  \(parsed.malformedRecords) (skipped)") }

if !unavailable.isEmpty {
    print("\n== Unavailable (not exported) ==")
    let byReason = Dictionary(grouping: unavailable, by: { $0.unavailableReason ?? "Unknown" })
    for (reason, list) in byReason.sorted(by: { $0.value.count > $1.value.count }) {
        print("\(list.count) x \(reason)")
        for t in list.prefix(10) { print("    \(t.artist) - \(t.name)  [\(t.album)]") }
        if list.count > 10 { print("    ... and \(list.count - 10) more") }
    }
}

// 2. Where the files are
let folders = SourceFolders(tracks: all)
print("\n== Where the files are ==")
for f in folders.folders.prefix(30) {
    let label = f.isMain ? "  <- main folder" : ""
    let n = String(f.trackCount)
    print(String(repeating: " ", count: max(0, 6 - n.count)) + n + "  " + SourceFolders.displayPath(f.path, home: home) + label)
}
if folders.folders.count > 30 { print("... and \(folders.folders.count - 30) more folders") }

for e in excluded where !folders.folders.contains(where: { $0.path == e }) {
    print("WARNING: --exclude-folder \(e) matches no folder above (use the full path, not ~).")
}

// 3. Plan
let selected = folders.tracks(all, excludingFolders: excluded)
if !excluded.isEmpty { print("\nExcluded folders remove \(all.count - selected.count) tracks.") }

let plan = DestinationPlanner(scheme: scheme).plan(selected)
print("\n== Plan (\(preset.id): \(scheme.pattern)) ==")
print("Files to export:    \(plan.items.count)")
print("Adjusted names:     \(plan.items.filter { $0.note != nil }.count)")
print("Duplicate sources:  \(plan.duplicateSources.count)")
let albums = Set(plan.items.map { ($0.relativePath as NSString).deletingLastPathComponent })
print("Folders:            \(albums.count)")

print("\nFirst planned paths:")
for item in plan.items.prefix(12) { print("  \(item.relativePath)") }

let noted = plan.items.filter { $0.note != nil }
if !noted.isEmpty {
    print("\nAdjusted (first 15):")
    for item in noted.prefix(15) { print("  \(item.relativePath)   [\(item.note ?? "")]") }
}

// 4. Albums that may be split because Album Artist is blank
func isBlank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
let noAlbumArtist = selected.filter { $0.sourcePath != nil && isBlank($0.albumArtist) && !isBlank($0.album) }
let byAlbumTitle = Dictionary(grouping: noAlbumArtist, by: { $0.album.lowercased() })
var splitCandidates: [(album: String, tracks: Int, artists: [String])] = []
for (_, list) in byAlbumTitle {
    let artists = Array(Set(list.map { $0.artist })).sorted()
    if artists.count > 1 { splitCandidates.append((list[0].album, list.count, artists)) }
}
splitCandidates.sort { $0.album.lowercased() < $1.album.lowercased() }
if !splitCandidates.isEmpty {
    print("\n== Albums with no Album Artist and several track artists (may be split) ==")
    print("Fix: set the Album Artist in Music for these albums, then scan again.")
    for c in splitCandidates.prefix(40) {
        print("  \(c.album)  [\(c.tracks) tracks, \(c.artists.count) artists: \(c.artists.prefix(4).joined(separator: "; "))]")
    }
    if splitCandidates.count > 40 { print("  ... and \(splitCandidates.count - 40) more") }
}

// 5. Full plan file (outside any music folder)
var tsv = "persistentID\tsource\tdestination\tnote\n"
func clean(_ s: String) -> String { s.replacingOccurrences(of: "\t", with: " ") }
for item in plan.items {
    tsv += [item.track.persistentID, clean(item.track.sourcePath ?? ""), clean(item.relativePath), clean(item.note ?? "")]
        .joined(separator: "\t") + "\n"
}
do {
    try tsv.write(toFile: planOut, atomically: true, encoding: .utf8)
    print("\nFull plan written to \(planOut)")
} catch {
    print("\nCould not write \(planOut): \(error.localizedDescription)")
}

// 6. Export check / copy (only with --export-to; copying only with --copy)
if let target = exportTo {
    func megabytes(_ b: Int64) -> String { String(format: "%.1f MB", Double(b) / 1_048_576) }

    var exportPlan = plan
    if let n = maxFiles { exportPlan.items = Array(plan.items.prefix(max(0, n))) }

    let destination = URL(fileURLWithPath: (target as NSString).expandingTildeInPath)
    let engine = ExportEngine(verifyAfterCopy: !noVerify, quickCompare: quick)
    print("\n== Export \(doCopy ? "COPY" : "dry run") to \(destination.path)/Music ==")

    do {
        let libraryFolders = folders.folders.map { $0.path } // whole library, even folders left out of this export
        let pre = try engine.preflight(plan: exportPlan, destination: destination, protectedFolders: libraryFolders)
        print("Files in this export:   \(pre.fileCount)")
        print("Space needed:           \(megabytes(pre.bytesNeeded))")
        if let free = pre.bytesAvailable { print("Space available:        \(megabytes(free))") }

        if !doCopy {
            let entries = engine.dryRun(plan: exportPlan, destination: destination)
            func n(_ s: DryRunStatus) -> Int { entries.filter { $0.status == s }.count }
            print("Would copy:             \(n(.willCopy))")
            print("Already there (same size): \(n(.existsSameSize))")
            print("Would conflict (differs):  \(n(.conflictDifferentSize))")
            print("Source missing:         \(n(.sourceMissing))")
            print("Unsafe path:            \(n(.unsafePath))")
            print("\nDry run only. Nothing was copied. Add --copy to copy these files.")
        } else {
            installCancelHandler()
            let started = Date()
            let summary = try engine.run(
                plan: exportPlan,
                destination: destination,
                protectedFolders: libraryFolders,
                progress: { p in
                    if p.completed % 100 == 0 || p.completed == p.total {
                        print("  \(p.completed)/\(p.total)  \(megabytes(p.bytesCopied)) copied")
                    }
                },
                isCancelled: { cancelRequested })
            let seconds = Date().timeIntervalSince(started)

            print("\nCopied:           \(summary.copied)  (\(megabytes(summary.bytesCopied)), \(String(format: "%.1f", seconds)) s)")
            print("Already present:  \(summary.alreadyPresent)")
            print("Conflicts:        \(summary.conflicts)  (not overwritten)")
            print("Failed:           \(summary.failed)")
            print("Cancelled:        \(summary.cancelled)")
            if summary.staleFilesRemoved > 0 { print("Old partial files removed: \(summary.staleFilesRemoved)") }
            print(String(format: "Took %.0f s, %.2f GB written", summary.duration, Double(summary.bytesCopied) / 1_073_741_824))
            if summary.appleDoubleFilesRemoved > 0 { print("Hidden ._ helper files removed: \(summary.appleDoubleFilesRemoved)") }

            var report = "persistentID\tdestination\toutcome\tdetail\n"
            for r in summary.results {
                let outcome: String
                var detail = ""
                switch r.outcome {
                case .copied: outcome = "copied"
                case .alreadyPresent: outcome = "already-present"
                case .conflict(let m): outcome = "conflict"; detail = m
                case .failed(let m): outcome = "failed"; detail = m
                case .cancelled: outcome = "cancelled"
                }
                report += [r.persistentID, clean(r.relativePath), outcome, clean(detail)].joined(separator: "\t") + "\n"
            }
            let reportPath = "/tmp/music-scan-export-report.tsv"
            try? report.write(toFile: reportPath, atomically: true, encoding: .utf8)
            print("Report written to \(reportPath)")
            for r in summary.results {
                switch r.outcome {
                case .conflict(let m), .failed(let m): print("  \(r.relativePath): \(m)")
                default: break
                }
            }
        }
    } catch {
        print("ERROR: \(error.localizedDescription)")
        exit(1)
    }
}
