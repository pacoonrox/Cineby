import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var api: CompanionAPI
    let onSelectItem: (MediaItem) -> Void

    @State private var query = ""
    @State private var movies: [MediaItem] = []
    @State private var series: [MediaItem] = []
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 40) {
                    if isSearching {
                        HStack {
                            Spacer()
                            ProgressView("Searching…")
                                .padding(.top, 80)
                            Spacer()
                        }
                    } else if movies.isEmpty && series.isEmpty {
                        Text(query.isEmpty ? "Search movies and TV shows" : "No results for \"\(query)\"")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 120)
                    } else {
                        if !movies.isEmpty {
                            PosterShelfView(title: "Movies", items: movies, onSelect: onSelectItem)
                        }
                        if !series.isEmpty {
                            PosterShelfView(title: "TV Shows", items: series, onSelect: onSelectItem)
                        }
                    }
                }
                .padding(.top, 24)
                .padding(.bottom, 80)
            }
            .searchable(text: $query, prompt: "Movies, TV shows…")
            .onChange(of: query) { _, newVal in
                searchTask?.cancel()
                let trimmed = newVal.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else {
                    movies = []
                    series = []
                    return
                }
                searchTask = Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    guard !Task.isCancelled else { return }
                    isSearching = true
                    if let resp = try? await api.search(query: trimmed) {
                        movies = resp.movies
                        series = resp.series
                    }
                    isSearching = false
                }
            }
        }
    }
}
