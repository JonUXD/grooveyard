import Foundation

/// Isolated on purpose (spec section 4): a better "original release year"
/// source can be swapped in later without touching the planner.
public protocol AlbumYearSelecting {
    /// Returns the album year for all tracks of one album, or nil if unknown.
    func year(for tracks: [TrackRecord]) -> Int?
}

/// MVP behaviour: use the year recorded in Music. If tracks of the same album
/// disagree, take the most common positive year; ties go to the earliest year.
/// No web lookups and no inference from song dates.
public struct MusicYearSelector: AlbumYearSelecting {
    public init() {}

    public func year(for tracks: [TrackRecord]) -> Int? {
        var counts: [Int: Int] = [:]
        for t in tracks where t.year > 0 && t.year < 10_000 {
            counts[t.year, default: 0] += 1
        }
        return counts.max { a, b in
            a.value != b.value ? a.value < b.value : a.key > b.key
        }?.key
    }
}
