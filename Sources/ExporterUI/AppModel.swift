import SwiftUI
import AppKit
import ExporterCore
import MusicReader
import ExporterEngine

enum Step: Int, CaseIterable, Identifiable {
    case scan, select, preview, export
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .scan: return "Scan"
        case .select: return "Select"
        case .preview: return "Preview"
        case .export: return "Export"
        }
    }
    var subtitle: String {
        switch self {
        case .scan: return "Read your library"
        case .select: return "Choose music and options"
        case .preview: return "Check the folders"
        case .export: return "Copy to your player"
        }
    }
}

enum ScanPhase: Equatable {
    case idle
    case scanning
    case done
    case failed(message: String, needsPermission: Bool)
}

enum ExportPhase: Equatable {
    case idle
    case running
    case done
    case failed(String)
}

struct UnavailableGroup: Identifiable, Equatable, Sendable {
    let reason: String
    let count: Int
    var id: String { reason }
}

/// Lets the UI stop an export that runs on a background thread.
final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled
    }
    func cancel() {
        lock.lock(); cancelled = true; lock.unlock()
    }
}

/// Everything the four screens show and do. Reading Music, planning and copying run off the main
/// thread; results are published back here.
@MainActor
public final class AppModel: ObservableObject {
    // Navigation
    @Published var step: Step = .scan

    // Scan
    @Published private(set) var scanPhase: ScanPhase = .idle
    @Published private(set) var totalTracks = 0
    @Published private(set) var withFileCount = 0
    @Published private(set) var unavailableGroups: [UnavailableGroup] = []
    @Published private(set) var folders: [SourceFolder] = []
    @Published var excludedFolders: Set<String> = [] { didSet { selectionChanged() } }
    private var allTracks: [TrackRecord] = []
    private var sourceFolders = SourceFolders(tracks: [])

    // Select
    @Published private(set) var artists: [ArtistEntry] = []
    @Published var deselectedArtists: Set<String> = [] { didSet { selectionChanged() } }
    @Published var artistSearch = ""
    @Published var scheme = NamingScheme.yearFirst { didSet { selectionChanged() } }

    // Preview
    @Published private(set) var plan: ExportPlan?
    @Published private(set) var tree: PlanTreePreview?
    @Published private(set) var planning = false
    @Published var destination: URL? { didSet { checkDestination() } }
    @Published private(set) var preflight: ExportPreflight?
    @Published private(set) var destinationError: String?

    // Export
    /// Read every new copy back and compare checksums (safer, slower).
    @Published var verifyCopies = true
    /// Treat files already on the drive with the same size and time as done, without re-reading them.
    @Published var quickCheck = true
    @Published private(set) var exportPhase: ExportPhase = .idle
    @Published private(set) var progress: ExportProgress?
    @Published private(set) var summary: ExportSummary?
    private var cancelFlag: CancelFlag?
    private var planTask: Task<Void, Never>?
    private var preflightTask: Task<Void, Never>?

    public init() {}

    // MARK: - Derived values for the screens

    var unavailableCount: Int { unavailableGroups.reduce(0) { $0 + $1.count } }

    /// Tracks with a file that are not left out by a folder (before the artist selection).
    var readyCount: Int {
        sourceFolders.tracks(allTracks, excludingFolders: excludedFolders).filter { $0.sourcePath != nil }.count
    }

    var selectedFileCount: Int { plan?.items.count ?? 0 }

    var filteredArtists: [ArtistEntry] {
        let q = artistSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return artists }
        return artists.filter { $0.name.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    func isFolderIncluded(_ path: String) -> Bool { !excludedFolders.contains(path) }

    func setFolder(_ path: String, included: Bool) {
        if included { excludedFolders.remove(path) } else { excludedFolders.insert(path) }
    }

    func isArtistSelected(_ key: String) -> Bool { !deselectedArtists.contains(key) }

    func setArtist(_ key: String, selected: Bool) {
        if selected { deselectedArtists.remove(key) } else { deselectedArtists.insert(key) }
    }

    func selectAllArtists() { deselectedArtists = [] }

    func selectNoArtists() { deselectedArtists = Set(artists.map { $0.key }) }

    var canGoToSelect: Bool { scanPhase == .done }
    var canGoToPreview: Bool { scanPhase == .done && plan != nil }
    var canGoToExport: Bool { canGoToPreview && destination != nil && destinationError == nil && preflight != nil }

    func canGo(to step: Step) -> Bool {
        switch step {
        case .scan: return true
        case .select: return canGoToSelect
        case .preview: return canGoToPreview
        case .export: return canGoToExport
        }
    }

    func isDone(_ step: Step) -> Bool {
        switch step {
        case .scan: return scanPhase == .done
        case .select: return scanPhase == .done && self.step.rawValue > Step.select.rawValue
        case .preview: return canGoToExport && self.step.rawValue > Step.preview.rawValue
        case .export: return exportPhase == .done
        }
    }

    // MARK: - Scan

    func scan() {
        guard scanPhase != .scanning else { return }
        scanPhase = .scanning
        Task {
            do {
                let result = try await MusicReader().readLibrary()
                let prepared = await Task.detached(priority: .userInitiated) { Prepared(tracks: result.tracks) }.value
                apply(prepared)
            } catch let error as MusicReaderError {
                if case .notAuthorized = error {
                    scanPhase = .failed(message: error.localizedDescription, needsPermission: true)
                } else {
                    scanPhase = .failed(message: error.localizedDescription, needsPermission: false)
                }
            } catch {
                scanPhase = .failed(message: error.localizedDescription, needsPermission: false)
            }
        }
    }

    private struct Prepared: Sendable {
        let tracks: [TrackRecord]
        let sourceFolders: SourceFolders
        let artists: [ArtistEntry]
        let unavailable: [UnavailableGroup]
        let withFile: Int

        init(tracks: [TrackRecord]) {
            self.tracks = tracks
            self.sourceFolders = SourceFolders(tracks: tracks)
            let withFileTracks = tracks.filter { $0.sourcePath != nil }
            self.withFile = withFileTracks.count
            self.artists = LibrarySelection.artists(in: withFileTracks)
            let missing = tracks.filter { $0.sourcePath == nil }
            let grouped = Dictionary(grouping: missing, by: { $0.unavailableReason ?? "No file in Music" })
            self.unavailable = grouped
                .map { UnavailableGroup(reason: $0.key, count: $0.value.count) }
                .sorted { $0.count != $1.count ? $0.count > $1.count : $0.reason < $1.reason }
        }
    }

    private func apply(_ p: Prepared) {
        allTracks = p.tracks
        sourceFolders = p.sourceFolders
        folders = p.sourceFolders.folders
        artists = p.artists
        unavailableGroups = p.unavailable
        totalTracks = p.tracks.count
        withFileCount = p.withFile
        excludedFolders = []
        deselectedArtists = []
        artistSearch = ""
        plan = nil
        tree = nil
        exportPhase = .idle
        summary = nil
        scanPhase = .done
        recompute()
    }

    func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Planning (Select and Preview)

    private func selectionChanged() {
        guard scanPhase == .done else { return }
        recompute()
    }

    private func recompute() {
        planTask?.cancel()
        planning = true
        let tracks = allTracks
        let folders = sourceFolders
        let excluded = excludedFolders
        let deselected = deselectedArtists
        let chosenScheme = scheme
        planTask = Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) { () -> (ExportPlan, PlanTreePreview) in
                let selected = LibrarySelection.apply(
                    tracks: tracks, sourceFolders: folders, excludedFolders: excluded, deselectedArtists: deselected)
                let plan = DestinationPlanner(scheme: chosenScheme).plan(selected)
                return (plan, PlanTree.preview(items: plan.items))
            }.value
            guard !Task.isCancelled, let self else { return }
            self.plan = result.0
            self.tree = result.1
            self.planning = false
            self.checkDestination()
        }
    }

    // MARK: - Destination

    func chooseDestination() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.message = "Choose the folder or drive for your MP3 player. Your music goes into a Music folder inside it."
        if panel.runModal() == .OK, let url = panel.url { destination = url }
    }

    private func checkDestination() {
        preflightTask?.cancel()
        guard let destination, let plan else {
            preflight = nil
            destinationError = nil
            return
        }
        let protected = folders.map { $0.path }
        preflightTask = Task { [weak self] in
            let outcome: Result<ExportPreflight, Error> = await Task.detached(priority: .userInitiated) {
                Result { try ExportEngine().preflight(plan: plan, destination: destination, protectedFolders: protected) }
            }.value
            guard !Task.isCancelled, let self else { return }
            switch outcome {
            case .success(let pre):
                self.preflight = pre
                self.destinationError = nil
            case .failure(let error):
                self.preflight = nil
                self.destinationError = error.localizedDescription
            }
        }
    }

    // MARK: - Export

    func startExport() {
        guard let plan, let destination, exportPhase != .running else { return }
        exportPhase = .running
        progress = nil
        summary = nil
        let flag = CancelFlag()
        cancelFlag = flag
        let protected = folders.map { $0.path }
        let engine = ExportEngine(verifyAfterCopy: verifyCopies, quickCompare: quickCheck)

        Task.detached(priority: .userInitiated) { [weak self] in
            var lastUpdate = Date.distantPast
            do {
                let result = try engine.run(
                    plan: plan,
                    destination: destination,
                    protectedFolders: protected,
                    progress: { p in
                        let now = Date()
                        if p.completed == p.total || now.timeIntervalSince(lastUpdate) > 0.1 {
                            lastUpdate = now
                            Task { @MainActor in self?.progress = p }
                        }
                    },
                    isCancelled: { flag.isCancelled })
                await MainActor.run {
                    self?.summary = result
                    self?.exportPhase = .done
                    self?.cancelFlag = nil
                }
            } catch {
                await MainActor.run {
                    self?.exportPhase = .failed(error.localizedDescription)
                    self?.cancelFlag = nil
                }
            }
        }
    }

    func cancelExport() { cancelFlag?.cancel() }

    func resetExport() {
        exportPhase = .idle
        progress = nil
        summary = nil
        checkDestination()
    }

    func showInFinder() {
        guard let destination else { return }
        let music = destination.appendingPathComponent("Music")
        NSWorkspace.shared.activateFileViewerSelecting([FileManager.default.fileExists(atPath: music.path) ? music : destination])
    }
}

/// When run from Terminal (`swift run MusicExporterApp`) the process is not a normal app bundle yet;
/// this makes it show a window with a Dock icon and come to the front.
@MainActor
public func activateAsRegularApp() {
    NSApplication.shared.setActivationPolicy(.regular)
    NSApplication.shared.activate(ignoringOtherApps: true)
}
