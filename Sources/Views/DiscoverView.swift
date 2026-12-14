import SwiftUI

struct DiscoverView: View {
    @EnvironmentObject private var api: CompanionAPI
    let onSelectItem: (MediaItem) -> Void

    @State private var filters: DiscoverFiltersResponse?
    @State private var selectedCategory = "Networks"
    @State private var selectedChip = "Apple TV+"
    @State private var selectedSort = "popularity.desc"
    @State private var selectedMinRating: Double = 0
    @State private var items: [MediaItem] = []
    @State private var isLoading = false

    private let categories = ["Networks", "Studios", "Movie Genres", "TV Genres"]
    private let sortOptions: [(label: String, value: String)] = [
        ("Popular", "popularity.desc"),
        ("Top Rated", "vote_average.desc"),
        ("Newest", "newest"),
        ("Most Voted", "vote_count.desc"),
    ]
    private let ratingOptions: [(label: String, value: Double)] = [
        ("Any ★", 0),
        ("7+ ★", 7.0),
        ("8+ ★", 8.0),
    ]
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
            VStack(alignment: .leading, spacing: 26) {
                // High-contrast Vivid Category Header Pills
                HStack(spacing: 16) {
                    ForEach(categories, id: \.self) { cat in
                        Button(cat) {
                            selectedCategory = cat
                            if let first = chipsForCategory.first {
                                selectedChip = first
                                Task { await loadItems() }
                            }
                        }
                        .buttonStyle(VividPillButtonStyle(isSelected: selectedCategory == cat))
                    }
                    Spacer()
                }
                .focusSection()
                .padding(.horizontal, 72)

                // Sub-category filter chips (Networks / Studios / Genres)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(chipsForCategory, id: \.self) { chip in
                            Button(chip) {
                                selectedChip = chip
                                Task { await loadItems() }
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: selectedChip == chip))
                        }
                    }
                    .padding(.horizontal, 72)
                    .padding(.vertical, 8)
                }
                .focusSection()

                // Sort & Rating Filter Bar
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        Text("SORT")
                            .font(.caption.weight(.heavy))
                            .tracking(1.4)
                            .foregroundStyle(.white.opacity(0.55))

                        ForEach(sortOptions, id: \.value) { opt in
                            Button(opt.label) {
                                selectedSort = opt.value
                                Task { await loadItems() }
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: selectedSort == opt.value))
                        }

                        Divider()
                            .frame(height: 28)
                            .background(Color.white.opacity(0.25))
                            .padding(.horizontal, 6)

                        Text("RATING")
                            .font(.caption.weight(.heavy))
                            .tracking(1.4)
                            .foregroundStyle(.white.opacity(0.55))

                        ForEach(ratingOptions, id: \.value) { opt in
                            Button(opt.label) {
                                selectedMinRating = opt.value
                                Task { await loadItems() }
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: selectedMinRating == opt.value))
                        }
                    }
                    .padding(.horizontal, 72)
                    .padding(.vertical, 6)
                }
                .focusSection()

                if isLoading {
                    HStack {
                        Spacer()
                        ProgressView("Loading \(selectedChip)…")
                            .padding(.top, 60)
                        Spacer()
                    }
                } else if items.isEmpty {
                    Text("No titles matched these filters.")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 80)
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
        items = (try? await api.fetchDiscoverItems(
            kind: kind,
            type: type,
            name: selectedChip,
            sortBy: selectedSort,
            minRating: selectedMinRating
        )) ?? []
        isLoading = false
    }
}
