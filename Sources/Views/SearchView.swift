import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var api: CompanionAPI
    let onSelectItem: (MediaItem) -> Void

    @State private var query = ""
    @State private var mediaFilter = "All" // All | Movies | TV Shows
    @State private var minRating: Double = 0
    @State private var minVotes: Int = 0
    @State private var selectedGenres: Set<String> = []
    @State private var sortBy = "relevance"
    @State private var showGenrePicker = false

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
    private let allGenres = ["Action", "Adventure", "Animation", "Comedy", "Crime", "Documentary", "Drama", "Fantasy", "Horror", "Mystery", "Romance", "Sci-Fi", "Thriller"]

    private var filteredMovies: [MediaItem] {
        mediaFilter == "TV Shows" ? [] : movies
    }

    private var filteredSeries: [MediaItem] {
        mediaFilter == "Movies" ? [] : series
    }

    private var ratingLabel: String {
        ratingOptions.first(where: { $0.value == minRating })?.label ?? "Any ★"
    }

    private var votesLabel: String {
        voteOptions.first(where: { $0.value == minVotes })?.label ?? "Any Votes"
    }

    private var sortLabel: String {
        sortOptions.first(where: { $0.value == sortBy })?.label ?? "Best Match"
    }

    private var genreButtonLabel: String {
        if selectedGenres.isEmpty { return "Genres: All" }
        if selectedGenres.count == 1, let only = selectedGenres.first { return "Genre: \(only)" }
        return "Genres (\(selectedGenres.count))"
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    // Clean, combinable Dropdown Filter Bar
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            Menu {
                                ForEach(mediaTypes, id: \.self) { t in
                                    Button {
                                        mediaFilter = t
                                    } label: {
                                        Label(t, systemImage: mediaFilter == t ? "checkmark" : "film")
                                    }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Text("Type: \(mediaFilter)")
                                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                                }
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: mediaFilter != "All"))

                            Button {
                                showGenrePicker = true
                            } label: {
                                HStack(spacing: 8) {
                                    Text(genreButtonLabel)
                                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                                }
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: !selectedGenres.isEmpty))

                            Menu {
                                ForEach(ratingOptions, id: \.value) { opt in
                                    Button {
                                        minRating = opt.value
                                        triggerSearch()
                                    } label: {
                                        Label(opt.label, systemImage: minRating == opt.value ? "checkmark" : "star")
                                    }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Text(ratingLabel)
                                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                                }
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: minRating > 0))

                            Menu {
                                ForEach(voteOptions, id: \.value) { opt in
                                    Button {
                                        minVotes = opt.value
                                        triggerSearch()
                                    } label: {
                                        Label(opt.label, systemImage: minVotes == opt.value ? "checkmark" : "person.2")
                                    }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Text(votesLabel)
                                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                                }
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: minVotes > 0))

                            Menu {
                                ForEach(sortOptions, id: \.value) { opt in
                                    Button {
                                        sortBy = opt.value
                                        triggerSearch()
                                    } label: {
                                        Label(opt.label, systemImage: sortBy == opt.value ? "checkmark" : "arrow.up.arrow.down")
                                    }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Text("Sort: \(sortLabel)")
                                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                                }
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: sortBy != "relevance"))
                        }
                        .padding(.horizontal, 72)
                        .padding(.vertical, 8)
                    }
                    .focusSection()

                    if !selectedGenres.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(selectedGenres.sorted(), id: \.self) { g in
                                    Button {
                                        selectedGenres.remove(g)
                                        triggerSearch()
                                    } label: {
                                        HStack(spacing: 6) {
                                            Text(g)
                                            Image(systemName: "xmark").font(.caption2.weight(.bold))
                                        }
                                    }
                                    .buttonStyle(VividPillButtonStyle(isSelected: true))
                                }
                                Button("Clear Genres") {
                                    selectedGenres.removeAll()
                                    triggerSearch()
                                }
                                .buttonStyle(VividPillButtonStyle(isSelected: false))
                            }
                            .padding(.horizontal, 72)
                            .padding(.vertical, 4)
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
                            Text("Search movies and TV shows — combine genre, rating, votes, and sort filters.")
                                .font(.title3)
                                .foregroundStyle(.white.opacity(0.72))
                                .frame(maxWidth: .infinity)
                                .padding(.top, 90)
                        }
                    } else if filteredMovies.isEmpty && filteredSeries.isEmpty {
                        VStack(spacing: 12) {
                            Text("No matches for \"\(query)\"")
                                .font(.title3.bold())
                            Text("Try broadening your rating, votes, or genre filters.")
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
            .sheet(isPresented: $showGenrePicker, onDismiss: { triggerSearch() }) {
                MultiGenrePickerSheet(
                    title: "Filter by Genres (Combinable)",
                    allGenres: allGenres,
                    selectedGenres: $selectedGenres
                )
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
                genres: Array(selectedGenres),
                sortBy: sortBy
            ) {
                movies = resp.movies
                series = resp.series
            }
            isSearching = false
        }
    }
}
