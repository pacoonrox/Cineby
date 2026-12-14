import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var api: CompanionAPI
    let onSelectItem: (MediaItem) -> Void

    @State private var query = ""
    @State private var mediaFilter = "All" // All | Movies | TV Shows
    @State private var minRating: Double = 0
    @State private var minVotes: Int = 0
    @State private var selectedGenre = "All"
    @State private var sortBy = "relevance"

    @State private var movies: [MediaItem] = []
    @State private var series: [MediaItem] = []
    @State private var trendingFallback: [MediaItem] = []
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?

    private let mediaTypes = ["All", "Movies", "TV Shows"]
    private let ratingOptions: [(label: String, value: Double)] = [
        ("Any ★", 0), ("6+ ★", 6.0), ("7+ ★", 7.0), ("8+ ★", 8.0),
    ]
    private let voteOptions: [(label: String, value: Int)] = [
        ("Any Votes", 0), ("100+ Votes", 100), ("1K+ Votes", 1000), ("5K+ Votes", 5000),
    ]
    private let sortOptions: [(label: String, value: String)] = [
        ("Best Match", "relevance"),
        ("Top Rated", "rating"),
        ("Most Voted", "votes"),
        ("Newest", "newest"),
    ]
    private let quickGenres = ["All", "Action", "Comedy", "Drama", "Sci-Fi", "Thriller", "Horror", "Animation", "Crime", "Mystery"]

    private var filteredMovies: [MediaItem] {
        mediaFilter == "TV Shows" ? [] : movies
    }

    private var filteredSeries: [MediaItem] {
        mediaFilter == "Movies" ? [] : series
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 26) {
                    // Polished Vivid Filter Strip
                    VStack(alignment: .leading, spacing: 14) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                ForEach(mediaTypes, id: \.self) { t in
                                    Button(t) {
                                        mediaFilter = t
                                    }
                                    .buttonStyle(VividPillButtonStyle(isSelected: mediaFilter == t))
                                }

                                Divider()
                                    .frame(height: 26)
                                    .background(Color.white.opacity(0.25))
                                    .padding(.horizontal, 4)

                                ForEach(ratingOptions, id: \.value) { opt in
                                    Button(opt.label) {
                                        minRating = opt.value
                                        triggerSearch()
                                    }
                                    .buttonStyle(VividPillButtonStyle(isSelected: minRating == opt.value))
                                }

                                Divider()
                                    .frame(height: 26)
                                    .background(Color.white.opacity(0.25))
                                    .padding(.horizontal, 4)

                                ForEach(voteOptions, id: \.value) { opt in
                                    Button(opt.label) {
                                        minVotes = opt.value
                                        triggerSearch()
                                    }
                                    .buttonStyle(VividPillButtonStyle(isSelected: minVotes == opt.value))
                                }
                            }
                            .padding(.horizontal, 72)
                            .padding(.vertical, 6)
                        }
                        .focusSection()

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                Text("SORT")
                                    .font(.caption.weight(.heavy))
                                    .tracking(1.4)
                                    .foregroundStyle(.white.opacity(0.55))

                                ForEach(sortOptions, id: \.value) { opt in
                                    Button(opt.label) {
                                        sortBy = opt.value
                                        triggerSearch()
                                    }
                                    .buttonStyle(VividPillButtonStyle(isSelected: sortBy == opt.value))
                                }

                                Divider()
                                    .frame(height: 26)
                                    .background(Color.white.opacity(0.25))
                                    .padding(.horizontal, 4)

                                Text("GENRE")
                                    .font(.caption.weight(.heavy))
                                    .tracking(1.4)
                                    .foregroundStyle(.white.opacity(0.55))

                                ForEach(quickGenres, id: \.self) { g in
                                    Button(g) {
                                        selectedGenre = g
                                        triggerSearch()
                                    }
                                    .buttonStyle(VividPillButtonStyle(isSelected: selectedGenre == g))
                                }
                            }
                            .padding(.horizontal, 72)
                            .padding(.vertical, 6)
                        }
                        .focusSection()
                    }

                    if isSearching {
                        HStack {
                            Spacer()
                            ProgressView("Searching Vivid…")
                                .padding(.top, 70)
                            Spacer()
                        }
                    } else if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        if !trendingFallback.isEmpty {
                            PosterShelfView(
                                title: "Trending Searches",
                                items: trendingFallback,
                                onSelect: onSelectItem
                            )
                            .padding(.top, 12)
                        } else {
                            Text("Search movies and TV shows — refine by rating, votes, genre, or sort order.")
                                .font(.title3)
                                .foregroundStyle(.white.opacity(0.72))
                                .frame(maxWidth: .infinity)
                                .padding(.top, 90)
                        }
                    } else if filteredMovies.isEmpty && filteredSeries.isEmpty {
                        VStack(spacing: 12) {
                            Text("No matches for \"\(query)\"")
                                .font(.title3.bold())
                            Text("Try broadening your rating, votes, or genre filter.")
                                .foregroundStyle(.white.opacity(0.68))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 90)
                    } else {
                        if !filteredMovies.isEmpty {
                            PosterShelfView(title: "Movies (\(filteredMovies.count))", items: filteredMovies, onSelect: onSelectItem)
                        }
                        if !filteredSeries.isEmpty {
                            PosterShelfView(title: "TV Shows (\(filteredSeries.count))", items: filteredSeries, onSelect: onSelectItem)
                        }
                    }
                }
                .padding(.top, 20)
                .padding(.bottom, 80)
            }
            .searchable(text: $query, prompt: "Search movies, TV shows…")
            .onChange(of: query) { _, _ in
                triggerSearch()
            }
            .task {
                if trendingFallback.isEmpty, let home = try? await api.fetchHome() {
                    trendingFallback = home.shelves.first?.items ?? []
                }
            }
        }
    }

    private func triggerSearch() {
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            movies = []
            series = []
            return
        }
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            isSearching = true
            if let resp = try? await api.search(
                query: trimmed,
                minRating: minRating,
                minVotes: minVotes,
                genre: selectedGenre,
                sortBy: sortBy
            ) {
                movies = resp.movies
                series = resp.series
            }
            isSearching = false
        }
    }
}
