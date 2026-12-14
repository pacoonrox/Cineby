import Foundation

struct CastMember: Identifiable, Codable, Hashable {
    let id: Int
    let name: String
    let character: String
    let profile: String?
}

struct MediaItem: Identifiable, Codable, Hashable {
    let id: String
    let type: String
    let name: String
    let tagline: String?
    let certification: String?
    let director: String?
    let poster: String?
    let background: String?
    let releaseInfo: String?
    let releaseDate: String?
    let isUnreleased: Bool?
    let imdbRating: String?
    let voteCount: Int?
    let genreIds: [Int]?
    let description: String?
    let runtime: String?
    let genres: [String]?
    let cast: [CastMember]?
    let recommendations: [MediaItem]?
    let seasons: [SeasonSummary]?

    var isSeries: Bool { type == "series" || type == "tv" }

    var isComingSoon: Bool {
        if let flag = isUnreleased { return flag }
        guard let rd = releaseDate, rd.count >= 10 else { return false }
        return rd > Self.todayISO
    }

    var formattedReleaseDate: String? {
        guard let rd = releaseDate, rd.count >= 10 else { return nil }
        let inFmt = DateFormatter()
        inFmt.dateFormat = "yyyy-MM-dd"
        inFmt.locale = Locale(identifier: "en_US_POSIX")
        guard let date = inFmt.date(from: String(rd.prefix(10))) else { return rd }
        let outFmt = DateFormatter()
        outFmt.dateFormat = "MMM d, yyyy"
        return outFmt.string(from: date)
    }

    private static var todayISO: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: Date())
    }

    var tmdbNumericId: String {
        let parts = id.split(separator: ":")
        if parts.count >= 3 { return String(parts[2]) }
        if parts.count == 2 { return String(parts[1]) }
        return id
    }
}

struct SeasonSummary: Identifiable, Codable, Hashable {
    let seasonNumber: Int
    let name: String
    let episodeCount: Int
    let poster: String?
    var id: Int { seasonNumber }
}

struct EpisodeItem: Identifiable, Codable, Hashable {
    let season: Int
    let episode: Int
    let title: String
    let overview: String
    let still: String?
    let airDate: String
    let isUnreleased: Bool?
    let runtime: Int
    let rating: String?

    var id: String { "S\(season)E\(episode)" }
    var code: String { String(format: "S%02dE%02d", season, episode) }
    var isComingSoon: Bool {
        if let flag = isUnreleased { return flag }
        guard airDate.count >= 10 else { return false }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return airDate > f.string(from: Date())
    }
}

struct ProgressEntry: Identifiable, Codable, Hashable {
    let content_id: String
    let content_type: String
    let title: String
    let poster: String?
    let season: Int
    let episode: Int
    let episode_title: String?
    let position_sec: Double
    let duration_sec: Double
    let completed: Int?
    let device_name: String?
    let updated_at: Double?

    var id: String { "\(content_id):\(season):\(episode)" }
    var isSeries: Bool { content_type == "series" || season > 0 || episode > 0 }
    var progressFraction: Double {
        guard duration_sec > 0 else { return 0 }
        return min(1.0, max(0.0, position_sec / duration_sec))
    }
    var episodeCode: String? {
        guard season > 0 || episode > 0 else { return nil }
        return String(format: "S%02dE%02d", season, episode)
    }
    var remainingText: String {
        if position_sec <= 5 {
            if let code = episodeCode { return "Up Next · \(code)" }
            return "Ready to Play"
        }
        if duration_sec > position_sec {
            let mins = max(1, Int((duration_sec - position_sec) / 60))
            return "\(mins)m left"
        }
        let mins = max(1, Int(position_sec / 60))
        return "Resume at \(mins)m"
    }
}

struct CatalogShelf: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let items: [MediaItem]
}

struct HomeResponse: Codable {
    let hero: MediaItem?
    let continueWatching: [ProgressEntry]
    let nextUp: [ProgressEntry]
    let networks: [String]?
    let studios: [String]?
    let shelves: [CatalogShelf]
}

struct DiscoverFiltersResponse: Codable {
    let studios: [String]
    let networks: [String]
    let movieGenres: [String]
    let tvGenres: [String]
}

struct DiscoverItemsResponse: Codable {
    let items: [MediaItem]
}

struct SearchResponse: Codable {
    let query: String
    let movies: [MediaItem]
    let series: [MediaItem]
}

struct SeriesProgressSummary: Codable {
    let episodes: [ProgressEntry]?
}

struct DetailsResponse: Codable {
    let meta: MediaItem
    let episodes: [EpisodeItem]
    let resume: ProgressEntry?
    let seriesProgress: SeriesProgressSummary?
    let isFavorite: Bool?
}

struct FavoritesResponse: Codable {
    let items: [MediaItem]
}

struct CollectionBrowseTarget: Identifiable, Hashable {
    let id = UUID()
    let kind: String // "network" | "studio"
    let type: String // "series" | "movie"
    let name: String
}

struct StreamOption: Identifiable, Codable, Hashable {
    let server: String?
    let name: String
    let title: String?
    let url: String
    let directUrl: String?
    let quality: String?
    let isHls: Bool?
    let headers: [String: String]?

    var id: String { url }
}

struct PlayResponse: Codable {
    let contentId: String
    let type: String
    let season: Int
    let episode: Int
    let resumePositionSec: Double
    let streams: [StreamOption]
}

struct CalendarEvent: Identifiable, Codable, Hashable {
    let contentId: String
    let type: String
    let title: String
    let poster: String?
    let releaseDate: String
    let season: Int?
    let episode: Int?
    let episodeTitle: String?
    let label: String

    var id: String { "\(contentId)-\(releaseDate)-\(season ?? 0)-\(episode ?? 0)" }
}

struct CalendarResponse: Codable {
    let events: [CalendarEvent]
}

struct ProviderSummary: Identifiable, Codable {
    let id: String
    let name: String
    let enabled: Bool
    let activeDomain: String?
    let healthyDomains: [String]?
    let domains: [String]
}

struct ProvidersResponse: Codable {
    let providers: [ProviderSummary]
}

struct PlaybackLaunchRequest: Identifiable, Hashable {
    let id = UUID()
    let contentId: String
    let mediaType: String
    let title: String
    let poster: String?
    let season: Int?
    let episode: Int?
    let episodeTitle: String?
    let nextSeason: Int?
    let nextEpisode: Int?
    let startFromBeginning: Bool

    init(
        contentId: String,
        mediaType: String,
        title: String,
        poster: String?,
        season: Int?,
        episode: Int?,
        episodeTitle: String?,
        nextSeason: Int?,
        nextEpisode: Int?,
        startFromBeginning: Bool = false
    ) {
        self.contentId = contentId
        self.mediaType = mediaType
        self.title = title
        self.poster = poster
        self.season = season
        self.episode = episode
        self.episodeTitle = episodeTitle
        self.nextSeason = nextSeason
        self.nextEpisode = nextEpisode
        self.startFromBeginning = startFromBeginning
    }
}

struct UserProfile: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let avatar_color: String?
    let avatar_url: String?
    let created_at: Double?

    var initials: String {
        let parts = name.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ")
        if parts.count >= 2 {
            return String(parts[0].prefix(1) + parts[1].prefix(1)).uppercased()
        }
        return String(name.prefix(2)).uppercased()
    }
}

struct AvatarOption: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let url: String
}

struct AvatarGroup: Identifiable, Codable, Hashable {
    let category: String
    let items: [AvatarOption]
    var id: String { category }
}

struct AvatarCatalogResponse: Codable {
    let groups: [AvatarGroup]
}

struct ShelfPageResponse: Codable {
    let id: String
    let items: [MediaItem]
}

struct ProfilesResponse: Codable {
    let profiles: [UserProfile]
}

struct ProfileMutationResponse: Codable {
    let profile: UserProfile?
    let profiles: [UserProfile]
}

enum NavDestination: Identifiable, Hashable {
    case collection(CollectionBrowseTarget)
    case detail(MediaItem, initialSeason: Int? = nil, initialEpisode: Int? = nil)
    case accounts

    var id: String {
        switch self {
        case .collection(let t): return "col-\(t.id.uuidString)"
        case .detail(let m, let s, let e): return "det-\(m.id)-\(s ?? 0)-\(e ?? 0)"
        case .accounts: return "accounts"
        }
    }
}
