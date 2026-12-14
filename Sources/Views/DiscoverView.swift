import SwiftUI

struct DiscoverView<Header: View>: View {
    @EnvironmentObject private var api: CompanionAPI
    let onSelectItem: (MediaItem) -> Void
    @ViewBuilder let header: () -> Header

    @State private var filters: DiscoverFiltersResponse?
    @State private var mediaType: String = "series" // "series" | "movie"
    @State private var selectedNetwork: String = "Any"
    @State private var selectedStudio: String = "Any"
    @State private var selectedGenres: Set<String> = []
    @State private var selectedSort: String = "popularity.desc"
    @State private var selectedMinRating: Double = 0
    @State private var selectedMinVotes: Int = 0
    @State private var showGenrePicker = false

    @State private var items: [MediaItem] = []
    @State private var isLoading = false
    @State private var isLoadingMore = false
    @State private var currentSkip = 0
    @State private var hasMore = true

    private let sortOptions: [(label: String, value: String)] = [
        ("Most Popular", "popularity.desc"),
        ("Top Rated", "vote_average.desc"),
        ("Newest", "newest"),
        ("Most Voted", "vote_count.desc"),
    ]
    private let ratingOptions: [(label: String, value: Double)] = [
        ("Any ★", 0), ("6+ ★", 6.0), ("7+ ★", 7.0), ("8+ ★", 8.0),
    ]
    private let voteOptions: [(label: String, value: Int)] = [
        ("Any Votes", 0), ("100+ Votes", 100), ("1K+ Votes", 1000), ("5K+ Votes", 5000),
    ]
    private let columns = [GridItem(.adaptive(minimum: 220, maximum: 240), spacing: 32)]

    private var availableGenres: [String] {
        guard let filters else { return [] }
        return mediaType == "series" ? filters.tvGenres : filters.movieGenres
    }

    private var sortLabel: String {
        sortOptions.first(where: { $0.value == selectedSort })?.label ?? "Most Popular"
    }

    private var ratingLabel: String {
        ratingOptions.first(where: { $0.value == selectedMinRating })?.label ?? "Any ★"
    }

    private var votesLabel: String {
        voteOptions.first(where: { $0.value == selectedMinVotes })?.label ?? "Any Votes"
    }

    private var genreButtonLabel: String {
        if selectedGenres.isEmpty { return "Genres: All" }
        if selectedGenres.count == 1, let only = selectedGenres.first { return "Genre: \(only)" }
        return "Genres (\(selectedGenres.count))"
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 26) {
                header()

                // Clean, combinable Dropdown Filter Bar
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        // Type Dropdown (TV Shows / Movies)
                        Menu {
                            Button {
                                if mediaType != "series" {
                                    mediaType = "series"
                                    selectedStudio = "Any"
                                    selectedGenres.removeAll()
                                    Task { await loadItems() }
                                }
                            } label: {
                                Label("TV Shows", systemImage: mediaType == "series" ? "checkmark" : "tv")
                            }
                            Button {
                                if mediaType != "movie" {
                                    mediaType = "movie"
                                    selectedNetwork = "Any"
                                    selectedGenres.removeAll()
                                    Task { await loadItems() }
                                }
                            } label: {
                                Label("Movies", systemImage: mediaType == "movie" ? "checkmark" : "film")
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Text(mediaType == "series" ? "TV Shows" : "Movies")
                                Image(systemName: "chevron.down").font(.caption.weight(.bold))
                            }
                        }
                        .buttonStyle(VividPillButtonStyle(isSelected: true))

                        // Network (TV) or Studio (Movie) Single-Select Dropdown
                        if mediaType == "series" {
                            Menu {
                                Button {
                                    selectedNetwork = "Any"
                                    Task { await loadItems() }
                                } label: {
                                    Label("Any Network", systemImage: selectedNetwork == "Any" ? "checkmark" : "circle")
                                }
                                ForEach(filters?.networks ?? [], id: \.self) { net in
                                    Button {
                                        selectedNetwork = net
                                        Task { await loadItems() }
                                    } label: {
                                        Label(net, systemImage: selectedNetwork == net ? "checkmark" : "tv")
                                    }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Text(selectedNetwork == "Any" ? "Network: Any" : selectedNetwork)
                                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                                }
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: selectedNetwork != "Any"))
                        } else {
                            Menu {
                                Button {
                                    selectedStudio = "Any"
                                    Task { await loadItems() }
                                } label: {
                                    Label("Any Studio", systemImage: selectedStudio == "Any" ? "checkmark" : "circle")
                                }
                                ForEach(filters?.studios ?? [], id: \.self) { st in
                                    Button {
                                        selectedStudio = st
                                        Task { await loadItems() }
                                    } label: {
                                        Label(st, systemImage: selectedStudio == st ? "checkmark" : "film")
                                    }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Text(selectedStudio == "Any" ? "Studio: Any" : selectedStudio)
                                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                                }
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: selectedStudio != "Any"))
                        }

                        // Multi-Select Genres Picker (combinable!)
                        Button {
                            showGenrePicker = true
                        } label: {
                            HStack(spacing: 8) {
                                Text(genreButtonLabel)
                                Image(systemName: "chevron.down").font(.caption.weight(.bold))
                            }
                        }
                        .buttonStyle(VividPillButtonStyle(isSelected: !selectedGenres.isEmpty))

                        // Sort Dropdown
                        Menu {
                            ForEach(sortOptions, id: \.value) { opt in
                                Button {
                                    selectedSort = opt.value
                                    Task { await loadItems() }
                                } label: {
                                    Label(opt.label, systemImage: selectedSort == opt.value ? "checkmark" : "arrow.up.arrow.down")
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Text("Sort: \(sortLabel)")
                                Image(systemName: "chevron.down").font(.caption.weight(.bold))
                            }
                        }
                        .buttonStyle(VividPillButtonStyle(isSelected: selectedSort != "popularity.desc"))

                        // Min Rating Dropdown
                        Menu {
                            ForEach(ratingOptions, id: \.value) { opt in
                                Button {
                                    selectedMinRating = opt.value
                                    Task { await loadItems() }
                                } label: {
                                    Label(opt.label, systemImage: selectedMinRating == opt.value ? "checkmark" : "star")
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Text(ratingLabel)
                                Image(systemName: "chevron.down").font(.caption.weight(.bold))
                            }
                        }
                        .buttonStyle(VividPillButtonStyle(isSelected: selectedMinRating > 0))

                        // Min Votes Dropdown
                        Menu {
                            ForEach(voteOptions, id: \.value) { opt in
                                Button {
                                    selectedMinVotes = opt.value
                                    Task { await loadItems() }
                                } label: {
                                    Label(opt.label, systemImage: selectedMinVotes == opt.value ? "checkmark" : "person.2")
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Text(votesLabel)
                                Image(systemName: "chevron.down").font(.caption.weight(.bold))
                            }
                        }
                        .buttonStyle(VividPillButtonStyle(isSelected: selectedMinVotes > 0))
                    }
                    .padding(.horizontal, 72)
                    .padding(.vertical, 10)
                }
                .focusSection()

                // Active multi-genre tags (click to remove)
                if !selectedGenres.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(selectedGenres.sorted(), id: \.self) { g in
                                Button {
                                    selectedGenres.remove(g)
                                    Task { await loadItems() }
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
                                Task { await loadItems() }
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: false))
                        }
                        .padding(.horizontal, 72)
                        .padding(.vertical, 4)
                    }
                    .focusSection()
                }

                if isLoading {
                    HStack {
                        Spacer()
                        ProgressView("Loading Discover…")
                            .padding(.top, 60)
                        Spacer()
                    }
                } else if items.isEmpty {
                    VStack(spacing: 12) {
                        Text("No titles matched these combined filters.")
                            .font(.title3.bold())
                        Text("Try removing one of your active filters.")
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 80)
                } else {
                    LazyVGrid(columns: columns, spacing: 38) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                            PosterCardButton(item: item, onSelect: onSelectItem)
                                .onAppear {
                                    if idx >= items.count - 4 {
                                        Task { await loadMore() }
                                    }
                                }
                        }
                    }
                    .padding(.horizontal, 72)
                    .padding(.top, 10)

                    if isLoadingMore {
                        HStack {
                            Spacer()
                            ProgressView("Loading more…")
                                .padding(.vertical, 28)
                            Spacer()
                        }
                    }
                }
            }
            .padding(.top, 36)
            .padding(.bottom, 80)
        }
        .sheet(isPresented: $showGenrePicker, onDismiss: { Task { await loadItems() } }) {
            MultiGenrePickerSheet(
                title: "Select Genres (Combinable)",
                allGenres: availableGenres,
                selectedGenres: $selectedGenres
            )
        }
        .task {
            if filters == nil {
                filters = try? await api.fetchDiscoverFilters()
                await loadItems()
            }
        }
    }

    private func loadItems() async {
        isLoading = true
        currentSkip = 0
        hasMore = true
        let fetched = (try? await api.fetchDiscoverItems(
            kind: "discover",
            type: mediaType,
            network: mediaType == "series" ? selectedNetwork : "",
            studio: mediaType == "movie" ? selectedStudio : "",
            genres: Array(selectedGenres),
            sortBy: selectedSort,
            minRating: selectedMinRating,
            minVotes: selectedMinVotes,
            skip: 0
        )) ?? []
        items = fetched
        hasMore = fetched.count >= 15
        isLoading = false
    }

    private func loadMore() async {
        guard !isLoading, !isLoadingMore, hasMore else { return }
        isLoadingMore = true
        let nextSkip = currentSkip + 20
        let fetched = (try? await api.fetchDiscoverItems(
            kind: "discover",
            type: mediaType,
            network: mediaType == "series" ? selectedNetwork : "",
            studio: mediaType == "movie" ? selectedStudio : "",
            genres: Array(selectedGenres),
            sortBy: selectedSort,
            minRating: selectedMinRating,
            minVotes: selectedMinVotes,
            skip: nextSkip
        )) ?? []
        let existingIds = Set(items.map(\.id))
        let fresh = fetched.filter { !existingIds.contains($0.id) }
        if fresh.isEmpty {
            hasMore = false
        } else {
            items.append(contentsOf: fresh)
            currentSkip = nextSkip
            hasMore = fetched.count >= 15
        }
        isLoadingMore = false
    }
}

struct MultiGenrePickerSheet: View {
    let title: String
    let allGenres: [String]
    @Binding var selectedGenres: Set<String>
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        selectedGenres.removeAll()
                    } label: {
                        HStack {
                            Text("All Genres (Clear Selection)")
                            Spacer()
                            if selectedGenres.isEmpty {
                                Image(systemName: "checkmark").foregroundStyle(.white)
                            }
                        }
                    }
                }

                Section("Combine Multiple Genres") {
                    ForEach(allGenres, id: \.self) { g in
                        let active = selectedGenres.contains(g)
                        Button {
                            if active {
                                selectedGenres.remove(g)
                            } else {
                                selectedGenres.insert(g)
                            }
                        } label: {
                            HStack {
                                Text(g)
                                Spacer()
                                if active {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.white)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
