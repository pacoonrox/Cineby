import Foundation
import UIKit

@MainActor
final class CompanionAPI: ObservableObject {
    static let shared = CompanionAPI()
    static let baseURLKey = "cineby.companion.baseURL"
    static let defaultBaseURL = "http://192.168.1.237:7080"

    @Published var baseURLString: String {
        didSet {
            let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleaned = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
            UserDefaults.standard.set(cleaned.isEmpty ? Self.defaultBaseURL : cleaned, forKey: Self.baseURLKey)
        }
    }

    @Published var favoriteIds: Set<String> = []

    private let session: URLSession

    private init() {
        let saved = UserDefaults.standard.string(forKey: Self.baseURLKey) ?? Self.defaultBaseURL
        self.baseURLString = saved.isEmpty ? Self.defaultBaseURL : saved

        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 25
        cfg.timeoutIntervalForResource = 35
        self.session = URLSession(configuration: cfg)

        Task { await self.refreshFavorites() }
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

    func fetchHome() async throws -> HomeResponse {
        try await get("/api/home")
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
        minVotes: Int = 0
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
        var items: [URLQueryItem] = []
        if let season { items.append(URLQueryItem(name: "season", value: String(season))) }
        return try await get("/api/details/\(type)/\(encoded)", query: items)
    }

    func fetchPlayableStreams(type: String, id: String, season: Int? = nil, episode: Int? = nil) async throws -> PlayResponse {
        let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        var items: [URLQueryItem] = []
        if let season { items.append(URLQueryItem(name: "season", value: String(season))) }
        if let episode { items.append(URLQueryItem(name: "episode", value: String(episode))) }
        return try await get("/api/play/\(type)/\(encoded)", query: items)
    }

    func fetchCalendar() async throws -> [CalendarEvent] {
        let resp: CalendarResponse = try await get("/api/calendar/upcoming")
        return resp.events
    }

    func fetchFavorites() async throws -> [MediaItem] {
        let resp: FavoritesResponse = try await get("/api/favorites")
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
            "profileId": "default",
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
        guard let url = URL(string: "\(baseURLString)/api/favorites/\(encoded)") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        _ = try? await session.data(for: req)
    }

    func removeProgress(contentId: String) async {
        let encoded = contentId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? contentId
        guard let url = URL(string: "\(baseURLString)/api/progress/\(encoded)") else { return }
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
            "profileId": "default",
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
