import Foundation
import UIKit

@MainActor
final class CompanionAPI: ObservableObject {
    static let shared = CompanionAPI()
    static let baseURLKey = "cineby.companion.baseURL"
    static let profileIdKey = "vivid.activeProfileId"
    static let autoplayKey = "vivid.autoplayEnabled"
    static let defaultBaseURL = "http://192.168.1.237:7080"

    @Published var baseURLString: String {
        didSet {
            let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleaned = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
            UserDefaults.standard.set(cleaned.isEmpty ? Self.defaultBaseURL : cleaned, forKey: Self.baseURLKey)
        }
    }

    @Published var profiles: [UserProfile] = []
    @Published var activeProfileId: String {
        didSet {
            UserDefaults.standard.set(activeProfileId, forKey: Self.profileIdKey)
        }
    }
    @Published var autoplayEnabled: Bool {
        didSet {
            UserDefaults.standard.set(autoplayEnabled, forKey: Self.autoplayKey)
        }
    }

    @Published var favoriteIds: Set<String> = []

    var activeProfile: UserProfile? {
        profiles.first(where: { $0.id == activeProfileId }) ?? profiles.first
    }

    private let session: URLSession

    private init() {
        let saved = UserDefaults.standard.string(forKey: Self.baseURLKey) ?? Self.defaultBaseURL
        self.baseURLString = saved.isEmpty ? Self.defaultBaseURL : saved
        let savedProfile = UserDefaults.standard.string(forKey: Self.profileIdKey) ?? "default"
        self.activeProfileId = savedProfile.isEmpty ? "default" : savedProfile
        if UserDefaults.standard.object(forKey: Self.autoplayKey) == nil {
            self.autoplayEnabled = true
        } else {
            self.autoplayEnabled = UserDefaults.standard.bool(forKey: Self.autoplayKey)
        }

        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 25
        cfg.timeoutIntervalForResource = 35
        self.session = URLSession(configuration: cfg)

        Task {
            _ = await self.fetchProfiles()
            await self.refreshFavorites()
        }
    }

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        guard var comps = URLComponents(string: "\(baseURLString)\(path)") else {
            throw URLError(.badURL)
        }
        if !query.isEmpty {
            comps.queryItems = query
            // URLComponents leaves '+' unencoded in query items, which Express decodes as a space
            // (breaking "Apple TV+", "Disney+", "Paramount+"). Percent-encode '+' explicitly.
            comps.percentEncodedQuery = comps.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = comps.url else { throw URLError(.badURL) }
        let (data, resp) = try await session.data(from: url)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func fetchProfiles() async -> [UserProfile] {
        if let resp: ProfilesResponse = try? await get("/api/profiles") {
            profiles = resp.profiles
            if !profiles.contains(where: { $0.id == activeProfileId }), let first = profiles.first {
                activeProfileId = first.id
            }
            return resp.profiles
        }
        return profiles
    }

    func selectProfile(_ id: String) async {
        activeProfileId = id
        favoriteIds = []
        await refreshFavorites()
    }

    func fetchAvatarCatalog() async -> [AvatarGroup] {
        if let resp: AvatarCatalogResponse = try? await get("/api/profiles/avatars") {
            return resp.groups
        }
        return []
    }

    func fetchShelfPage(id: String, skip: Int) async throws -> [MediaItem] {
        let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        let resp: ShelfPageResponse = try await get("/api/shelf/\(encoded)", query: [
            URLQueryItem(name: "skip", value: String(skip)),
        ])
        return resp.items
    }

    func createProfile(name: String, avatarColor: String, avatarUrl: String = "") async -> UserProfile? {
        guard let url = URL(string: "\(baseURLString)/api/profiles"),
              let body = try? JSONSerialization.data(withJSONObject: [
                "name": name,
                "avatarColor": avatarColor,
                "avatarUrl": avatarUrl,
              ]) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        guard let (data, _) = try? await session.data(for: req),
              let resp = try? JSONDecoder().decode(ProfileMutationResponse.self, from: data) else { return nil }
        profiles = resp.profiles
        return resp.profile
    }

    func updateProfile(id: String, name: String? = nil, avatarColor: String? = nil, avatarUrl: String? = nil) async {
        let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        guard let url = URL(string: "\(baseURLString)/api/profiles/\(encoded)") else { return }
        var payload: [String: Any] = [:]
        if let name { payload["name"] = name }
        if let avatarColor { payload["avatarColor"] = avatarColor }
        if let avatarUrl { payload["avatarUrl"] = avatarUrl }
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "PATCH"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        if let (data, _) = try? await session.data(for: req),
           let resp = try? JSONDecoder().decode(ProfileMutationResponse.self, from: data) {
            profiles = resp.profiles
        }
    }

    func deleteProfile(id: String) async {
        let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        guard let url = URL(string: "\(baseURLString)/api/profiles/\(encoded)") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        if let (data, _) = try? await session.data(for: req),
           let resp = try? JSONDecoder().decode(ProfileMutationResponse.self, from: data) {
            profiles = resp.profiles
            if activeProfileId == id, let first = profiles.first {
                await selectProfile(first.id)
            }
        }
    }

    func fetchHome() async throws -> HomeResponse {
        try await get("/api/home", query: [URLQueryItem(name: "profileId", value: activeProfileId)])
    }

    func fetchDiscoverFilters() async throws -> DiscoverFiltersResponse {
        try await get("/api/discover/filters")
    }

    func fetchDiscoverItems(
        kind: String = "discover",
        type: String = "movie",
        name: String = "",
        network: String = "",
        studio: String = "",
        genres: [String] = [],
        sortBy: String = "popularity.desc",
        minRating: Double = 0,
        minVotes: Int = 0,
        skip: Int = 0
    ) async throws -> [MediaItem] {
        var q: [URLQueryItem] = [
            URLQueryItem(name: "kind", value: kind),
            URLQueryItem(name: "type", value: type),
            URLQueryItem(name: "sortBy", value: sortBy),
        ]
        if !name.isEmpty { q.append(URLQueryItem(name: "name", value: name)) }
        if !network.isEmpty && network != "Any" { q.append(URLQueryItem(name: "network", value: network)) }
        if !studio.isEmpty && studio != "Any" { q.append(URLQueryItem(name: "studio", value: studio)) }
        let cleanGenres = genres.filter { !$0.isEmpty && $0 != "All" }
        if !cleanGenres.isEmpty { q.append(URLQueryItem(name: "genres", value: cleanGenres.joined(separator: ","))) }
        if minRating > 0 { q.append(URLQueryItem(name: "minRating", value: String(minRating))) }
        if minVotes > 0 { q.append(URLQueryItem(name: "minVotes", value: String(minVotes))) }
        if skip > 0 { q.append(URLQueryItem(name: "skip", value: String(skip))) }
        let resp: DiscoverItemsResponse = try await get("/api/discover/items", query: q)
        return resp.items
    }

    func search(
        query: String,
        minRating: Double = 0,
        minVotes: Int = 0,
        genres: [String] = [],
        sortBy: String = "relevance"
    ) async throws -> SearchResponse {
        var q: [URLQueryItem] = [URLQueryItem(name: "q", value: query)]
        if minRating > 0 { q.append(URLQueryItem(name: "minRating", value: String(minRating))) }
        if minVotes > 0 { q.append(URLQueryItem(name: "minVotes", value: String(minVotes))) }
        let cleanGenres = genres.filter { !$0.isEmpty && $0 != "All" }
        if !cleanGenres.isEmpty { q.append(URLQueryItem(name: "genres", value: cleanGenres.joined(separator: ","))) }
        if sortBy != "relevance" { q.append(URLQueryItem(name: "sortBy", value: sortBy)) }
        return try await get("/api/search", query: q)
    }

    func fetchDetails(type: String, id: String, season: Int? = nil) async throws -> DetailsResponse {
        let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        var items: [URLQueryItem] = [URLQueryItem(name: "profileId", value: activeProfileId)]
        if let season { items.append(URLQueryItem(name: "season", value: String(season))) }
        return try await get("/api/details/\(type)/\(encoded)", query: items)
    }

    func fetchPlayableStreams(type: String, id: String, season: Int? = nil, episode: Int? = nil) async throws -> PlayResponse {
        let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        var items: [URLQueryItem] = [URLQueryItem(name: "profileId", value: activeProfileId)]
        if let season { items.append(URLQueryItem(name: "season", value: String(season))) }
        if let episode { items.append(URLQueryItem(name: "episode", value: String(episode))) }
        return try await get("/api/play/\(type)/\(encoded)", query: items)
    }

    func fetchCalendar() async throws -> [CalendarEvent] {
        let resp: CalendarResponse = try await get("/api/calendar/upcoming", query: [
            URLQueryItem(name: "profileId", value: activeProfileId),
        ])
        return resp.events
    }

    func fetchFavorites() async throws -> [MediaItem] {
        let resp: FavoritesResponse = try await get("/api/favorites", query: [
            URLQueryItem(name: "profileId", value: activeProfileId),
        ])
        favoriteIds = Set(resp.items.map(\.id))
        return resp.items
    }

    func refreshFavorites() async {
        _ = try? await fetchFavorites()
    }

    func addFavorite(_ item: MediaItem) async {
        favoriteIds.insert(item.id)
        guard let url = URL(string: "\(baseURLString)/api/favorites") else { return }
        let payload: [String: Any] = [
            "profileId": activeProfileId,
            "contentId": item.id,
            "contentType": item.isSeries ? "series" : "movie",
            "title": item.name,
            "poster": item.poster ?? "",
            "background": item.background ?? "",
            "releaseInfo": item.releaseInfo ?? "",
            "imdbRating": item.imdbRating ?? "",
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        _ = try? await session.data(for: req)
    }

    func removeFavorite(contentId: String) async {
        favoriteIds.remove(contentId)
        let encoded = contentId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? contentId
        guard var comps = URLComponents(string: "\(baseURLString)/api/favorites/\(encoded)") else { return }
        comps.queryItems = [URLQueryItem(name: "profileId", value: activeProfileId)]
        guard let url = comps.url else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        _ = try? await session.data(for: req)
    }

    func removeProgress(contentId: String) async {
        let encoded = contentId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? contentId
        guard var comps = URLComponents(string: "\(baseURLString)/api/progress/\(encoded)") else { return }
        comps.queryItems = [URLQueryItem(name: "profileId", value: activeProfileId)]
        guard let url = comps.url else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        _ = try? await session.data(for: req)
    }

    func fetchProviders() async throws -> [ProviderSummary] {
        let resp: ProvidersResponse = try await get("/api/providers")
        return resp.providers
    }

    func scavengeMirrors() async {
        guard let url = URL(string: "\(baseURLString)/api/providers/cineby/scavenge") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        _ = try? await session.data(for: req)
    }

    func reportStreamFailure(url streamUrl: String) {
        guard let url = URL(string: "\(baseURLString)/api/streams/report-failure"),
              let body = try? JSONSerialization.data(withJSONObject: ["url": streamUrl]) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        Task.detached { [session] in _ = try? await session.data(for: req) }
    }

    func sendHeartbeat(
        contentId: String,
        contentType: String,
        title: String,
        poster: String?,
        season: Int?,
        episode: Int?,
        episodeTitle: String?,
        nextSeason: Int?,
        nextEpisode: Int?,
        positionSec: Double,
        durationSec: Double,
        state: String
    ) {
        guard let url = URL(string: "\(baseURLString)/api/playback/heartbeat") else { return }
        let payload: [String: Any] = [
            "profileId": activeProfileId,
            "contentId": contentId,
            "contentType": (season ?? 0) > 0 || (episode ?? 0) > 0 ? "series" : contentType,
            "title": title,
            "poster": poster ?? "",
            "season": season ?? 0,
            "episode": episode ?? 0,
            "episodeTitle": episodeTitle ?? "",
            "nextSeason": nextSeason ?? 0,
            "nextEpisode": nextEpisode ?? 0,
            "positionSec": max(0, positionSec),
            "durationSec": max(0, durationSec),
            "state": state,
            "deviceName": UIDevice.current.name,
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        Task.detached { [session] in _ = try? await session.data(for: req) }
    }
}
