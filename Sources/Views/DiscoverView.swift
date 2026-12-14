import SwiftUI

struct DiscoverView: View {
    @EnvironmentObject private var api: CompanionAPI
    let onSelectItem: (MediaItem) -> Void

    @State private var filters: DiscoverFiltersResponse?
    @State private var selectedCategory = "Networks"
    @State private var selectedChip = "Apple TV+"
    @State private var items: [MediaItem] = []
    @State private var isLoading = false

    private let categories = ["Networks", "Studios", "Movie Genres", "TV Genres"]
    private let columns = [GridItem(.adaptive(minimum: 220, maximum: 240), spacing: 32)]

    private var chipsForCategory: [String] {
        guard let filters else { return [] }
        switch selectedCategory {
        case "Studios": return filters.studios
        case "Movie Genres": return filters.movieGenres
        case "TV Genres": return filters.tvGenres
        default: return filters.networks
        }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 28) {
                HStack(spacing: 18) {
                    ForEach(categories, id: \.self) { cat in
                        Button(cat) {
                            selectedCategory = cat
                            if let first = chipsForCategory.first {
                                selectedChip = first
                                Task { await loadItems() }
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(selectedCategory == cat ? Color(red: 0.90, green: 0.08, blue: 0.14) : Color.white.opacity(0.12))
                    }
                }
                .padding(.horizontal, 72)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
                        ForEach(chipsForCategory, id: \.self) { chip in
                            Button(chip) {
                                selectedChip = chip
                                Task { await loadItems() }
                            }
                            .buttonStyle(.bordered)
                            .tint(selectedChip == chip ? .white : .secondary)
                        }
                    }
                    .padding(.horizontal, 72)
                    .padding(.vertical, 8)
                }

                if isLoading {
                    HStack {
                        Spacer()
                        ProgressView()
                            .padding(.top, 60)
                        Spacer()
                    }
                } else {
                    LazyVGrid(columns: columns, spacing: 38) {
                        ForEach(items) { item in
                            PosterCardButton(item: item, onSelect: onSelectItem)
                        }
                    }
                    .padding(.horizontal, 72)
                    .padding(.top, 10)
                }
            }
            .padding(.top, 36)
            .padding(.bottom, 80)
        }
        .task {
            if filters == nil {
                filters = try? await api.fetchDiscoverFilters()
                if let first = chipsForCategory.first {
                    selectedChip = first
                    await loadItems()
                }
            }
        }
    }

    private func loadItems() async {
        isLoading = true
        let kind: String
        let type: String
        switch selectedCategory {
        case "Studios":
            kind = "studio"; type = "movie"
        case "Movie Genres":
            kind = "genre"; type = "movie"
        case "TV Genres":
            kind = "genre"; type = "series"
        default:
            kind = "network"; type = "series"
        }
        items = (try? await api.fetchDiscoverItems(kind: kind, type: type, name: selectedChip)) ?? []
        isLoading = false
    }
}
