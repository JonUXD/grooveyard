import ExporterCore

extension NamingScheme.Structure {
    var label: String {
        switch self {
        case .artistAlbumSong: return "Artist > Album > Song"
        case .albumSong: return "Album > Song"
        case .songOnly: return "Song only"
        }
    }
    var sample: String {
        switch self {
        case .artistAlbumSong: return "Artist/2023 - Album/01 - Song"
        case .albumSong: return "2023 - Album/01 - Song"
        case .songOnly: return "Song"
        }
    }
}

extension NamingScheme.AlbumFormat {
    var label: String {
        switch self {
        case .yearDashName: return "2023 - Album"
        case .parenYearName: return "(2023) Album"
        case .nameParenYear: return "Album (2023)"
        case .name: return "Album"
        case .artistDashName: return "Artist - Album"
        }
    }
}

extension NamingScheme.NumberFormat {
    var label: String {
        switch self {
        case .dash: return "01 - Title"
        case .space: return "01 Title"
        case .dot: return "01. Title"
        case .none: return "No number"
        }
    }
}

extension NamingScheme.SongContent {
    var label: String {
        switch self {
        case .title: return "Title"
        case .artistTitle: return "Artist - Title"
        case .albumTitle: return "Album - Title"
        case .artistAlbumTitle: return "Artist - Album - Title"
        }
    }
}

extension NamingScheme {
    /// A made-up example path for the current choices, shown under the pickers.
    var exampleLine: String {
        var parts: [String] = []
        if hasArtistFolder { parts.append("Daft Punk") }
        if hasAlbumFolder {
            switch albumFormat {
            case .yearDashName: parts.append("2001 - Discovery")
            case .parenYearName: parts.append("(2001) Discovery")
            case .nameParenYear: parts.append("Discovery (2001)")
            case .name: parts.append("Discovery")
            case .artistDashName: parts.append("Daft Punk - Discovery")
            }
        }
        let number: String
        switch numberFormat {
        case .dash: number = "01 - "
        case .space: number = "01 "
        case .dot: number = "01. "
        case .none: number = ""
        }
        let content: String
        switch songContent {
        case .title: content = "One More Time"
        case .artistTitle: content = "Daft Punk - One More Time"
        case .albumTitle: content = "Discovery - One More Time"
        case .artistAlbumTitle: content = "Daft Punk - Discovery - One More Time"
        }
        parts.append(number + content + ".mp3")
        return parts.joined(separator: "/")
    }
}
