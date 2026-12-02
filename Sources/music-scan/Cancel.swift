import Foundation

/// Set by Ctrl-C so a running export stops after the current file and cleans up.
nonisolated(unsafe) var cancelRequested = false

func installCancelHandler() {
    signal(SIGINT) { _ in cancelRequested = true }
}
