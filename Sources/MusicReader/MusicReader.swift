import Foundation
import ExporterCore

public enum MusicReaderError: Error, LocalizedError {
    /// macOS refused the Automation permission (AppleScript error -1743).
    case notAuthorized
    case scriptFailed(status: Int32, message: String)

    public var errorDescription: String? {
        switch self {
        case .notAuthorized:
            return "Not allowed to control Music. Allow it in System Settings > Privacy & Security > Automation, then try again."
        case let .scriptFailed(status, message):
            return "Reading Music failed (exit \(status)): \(message)"
        }
    }
}

/// Reads the whole Music library through its AppleScript interface (read-only: nothing in the
/// script changes Music). It runs `/usr/bin/osascript` as a child process so it never blocks
/// the caller's thread model, and the output is parsed by the pure `MusicLibraryParser`.
/// Holds a result across threads without a data race: written once by one queue, read after `wait()`.
private final class DataBox: @unchecked Sendable {
    var data = Data()
}

public struct MusicReader: Sendable {
    public init() {}

    /// Blocking. Call from a background thread / task, never from the main thread of an app.
    /// `limit` reads only the first N tracks (for quick tests).
    public func readLibraryText(limit: Int? = nil) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        var args = ["-e", Self.script]
        if let n = limit, n > 0 { args.append(String(n)) }
        process.arguments = args

        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        try process.run()

        // Drain stderr on another queue so neither pipe can fill up and stall the child.
        let errBox = DataBox()
        let errDone = DispatchGroup()
        errDone.enter()
        DispatchQueue.global().async {
            errBox.data = err.fileHandleForReading.readDataToEndOfFile()
            errDone.leave()
        }
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        errDone.wait()

        let errText = String(decoding: errBox.data, as: UTF8.self)
        if process.terminationStatus != 0 {
            if errText.contains("-1743") { throw MusicReaderError.notAuthorized }
            throw MusicReaderError.scriptFailed(
                status: process.terminationStatus,
                message: errText.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return String(decoding: outData, as: UTF8.self)
    }

    /// Async wrapper: runs the blocking read off the caller's thread.
    public func readLibrary(limit: Int? = nil) async throws -> MusicLibraryParser.Result {
        let text = try await withCheckedThrowingContinuation { (cont: CheckedContinuation<String, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                do { cont.resume(returning: try readLibraryText(limit: limit)) }
                catch { cont.resume(throwing: error) }
            }
        }
        return MusicLibraryParser.parse(text)
    }

    /// Output format: see `MusicLibraryParser`. Variable names end in "List" on purpose: names such as
    /// `names` collide with Music's scripting dictionary and fail with error -10003 (found in M1).
    static let script = #"""
    on run argv
        set maxN to 0
        if (count of argv) > 0 then set maxN to (item 1 of argv) as integer

        set pidList to {}
        set nameList to {}
        set artistList to {}
        set albumArtistList to {}
        set albumList to {}
        set yearList to {}
        set trackNumList to {}
        set discNumList to {}
        set durationList to {}
        set classList to {}
        set kindList to {}
        set cloudList to {}
        set locList to {}
        set total to 0

        tell application "Music"
            set lib to library playlist 1
            set total to count of tracks of lib
            if maxN > 0 and maxN < total then set total to maxN
            if total = 0 then return ""

            set pidList to my asList(persistent ID of (tracks 1 thru total of lib))
            set nameList to my asList(name of (tracks 1 thru total of lib))
            set artistList to my asList(artist of (tracks 1 thru total of lib))
            set albumArtistList to my asList(album artist of (tracks 1 thru total of lib))
            set albumList to my asList(album of (tracks 1 thru total of lib))
            set yearList to my asList(year of (tracks 1 thru total of lib))
            set trackNumList to my asList(track number of (tracks 1 thru total of lib))
            set discNumList to my asList(disc number of (tracks 1 thru total of lib))
            try
                set durationList to my asList(duration of (tracks 1 thru total of lib))
            end try
            try
                set classList to my asList(class of (tracks 1 thru total of lib))
            end try
            try
                set kindList to my asList(kind of (tracks 1 thru total of lib))
            end try
            try
                set cloudList to my asList(cloud status of (tracks 1 thru total of lib))
            end try

            -- `location` is missing for tracks without a file; try bulk, fall back per track.
            try
                set locList to my asList(location of (tracks 1 thru total of lib))
            on error
                set locList to {}
                repeat with i from 1 to total
                    try
                        set end of locList to (location of track i of lib)
                    on error
                        set end of locList to missing value
                    end try
                end repeat
            end try
        end tell

        set us to character id 31
        set rs to character id 30
        set recordList to {}
        repeat with i from 1 to total
            set pathText to ""
            if (count of locList) ≥ i then
                set loc to item i of locList
                if loc is not missing value then
                    try
                        set pathText to POSIX path of loc
                    on error
                        try
                            set pathText to POSIX path of (loc as alias)
                        on error
                            set pathText to ""
                        end try
                    end try
                end if
            end if

            set end of recordList to (my fieldAt(pidList, i)) & us & (my fieldAt(nameList, i)) & us & (my fieldAt(artistList, i)) & us & (my fieldAt(albumArtistList, i)) & us & (my fieldAt(albumList, i)) & us & (my fieldAt(yearList, i)) & us & (my fieldAt(trackNumList, i)) & us & (my fieldAt(discNumList, i)) & us & (my fieldAt(durationList, i)) & us & (my fieldAt(classList, i)) & us & (my fieldAt(kindList, i)) & us & (my fieldAt(cloudList, i)) & us & pathText
        end repeat

        set AppleScript's text item delimiters to rs
        set outText to recordList as text
        set AppleScript's text item delimiters to ""
        return outText
    end run

    -- A single-element bulk result can come back as a bare value instead of a list.
    on asList(x)
        if class of x is list then return x
        return {x}
    end asList

    -- Item i as text; "" when missing or when the list is shorter than i.
    on fieldAt(theList, i)
        if (count of theList) < i then return ""
        set v to item i of theList
        if v is missing value then return ""
        try
            return v as text
        on error
            return ""
        end try
    end fieldAt
    """#
}
