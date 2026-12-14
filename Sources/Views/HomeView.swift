import SwiftUI

struct HomeView<Header: View>: View {
    @EnvironmentObject private var api: CompanionAPI
    let onSelectItem: (MediaItem) -> Void
    let onSelectProgress: (MediaItem, Int?, Int?) -> Void
    let onPlayNow: (PlaybackLaunchRequest) -> Void
    let onSelectCollection: (CollectionBrowseTarget) -> Void
    let header: (@escaping () -> Void) -> Header

    @State private var home: HomeResponse?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @FocusState private var isHeroFocused: Bool

    var body: some View {
        ScrollViewReader { scrollProxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear
                        .frame(height: 1)
                        .id("home_top")

                    header {
                        withAnimation(.easeOut(duration: 0.25)) {
                            scrollProxy.scrollTo("home_top", anchor: .top)
                        }
                    }

                    LazyVStack(alignment: .leading, spacing: 48) {

                    if let hero = home?.hero {
                        HeroBannerView(
                            item: hero,
                            isHeroFocused: $isHeroFocused,
                            onPlay: {
                                onPlayNow(PlaybackLaunchRequest(
                                    contentId: hero.id,
                                    mediaType: hero.isSeries ? "series" : "movie",
                                    title: hero.name,
                                    poster: hero.background ?? hero.poster,
                                    season: hero.isSeries ? 1 : nil,
                                    episode: hero.isSeries ? 1 : nil,
                                    episodeTitle: nil,
                                    nextSeason: hero.isSeries ? 1 : nil,
                                    nextEpisode: hero.isSeries ? 2 : nil
                                ))
                            },
                            onDetails: { onSelectItem(hero) }
                        )
                    }

                    if let cw = home?.continueWatching, !cw.isEmpty {
                        ProgressShelfView(
                            title: "Continue Watching",
                            entries: cw,
                            onOpenOverview: openProgressDetails,
                            onPlay: launchProgress,
                            onRemove: removeProgressEntry
                        )
                    }

                    if let nextUp = home?.nextUp, !nextUp.isEmpty {
                        ProgressShelfView(
                            title: "Next Up",
                            entries: nextUp,
                            onOpenOverview: openProgressDetails,
                            onPlay: launchProgress,
                            onRemove: removeProgressEntry
                        )
                    }

                    // What's Hot (top trending movies & shows — endless horizontal scroll)
                    if let whatsHot = home?.shelves.first(where: { $0.id == "whats_hot" }) {
                        PosterShelfView(title: whatsHot.title, items: whatsHot.items, shelfId: whatsHot.id, onSelect: onSelectItem)
                    }

                    // Lively wide Vivid Networks showcase strip
                    if let networks = home?.networks, !networks.isEmpty {
                        BrandTileStripView(
                            title: "Networks",
                            names: networks,
                            isNetwork: true,
                            onSelect: { name in
                                onSelectCollection(CollectionBrowseTarget(kind: "network", type: "series", name: name))
                            }
                        )
                    }

                    // Lively wide Vivid Studios showcase strip
                    if let studios = home?.studios, !studios.isEmpty {
                        BrandTileStripView(
                            title: "Studios",
                            names: studios,
                            isNetwork: false,
                            onSelect: { name in
                                onSelectCollection(CollectionBrowseTarget(kind: "studio", type: "movie", name: name))
                            }
                        )
                    }

                    if let shelves = home?.shelves {
                        ForEach(shelves.filter { $0.id != "whats_hot" }) { shelf in
                            PosterShelfView(title: shelf.title, items: shelf.items, shelfId: shelf.id, onSelect: onSelectItem)
                        }
                    }

                    if isLoading && home == nil {
                        HStack {
                            Spacer()
                            ProgressView("Loading Vivid…")
                                .padding(.top, 140)
                            Spacer()
                        }
                    } else if let errorMessage, home == nil {
                        VStack(spacing: 16) {
                            Text("Unable to reach companion server")
                                .font(.title3.bold())
                            Text(errorMessage)
                                .foregroundStyle(.secondary)
                            Button("Retry") { Task { await load() } }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 120)
                    }
                    }
                    .padding(.bottom, 80)
                }
            }
            .onChange(of: isHeroFocused) { _, focused in
                if focused {
                    withAnimation(.easeOut(duration: 0.28)) {
                        scrollProxy.scrollTo("home_top", anchor: .top)
                    }
                }
            }
        }
        .task { await load() }
        .onAppear {
            if home != nil {
                Task { await load() }
            }
        }
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            home = try await api.fetchHome()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func removeProgressEntry(_ entry: ProgressEntry) {
        if let current = home {
            home = HomeResponse(
                hero: current.hero,
                continueWatching: current.continueWatching.filter { $0.content_id != entry.content_id },
                nextUp: current.nextUp.filter { $0.content_id != entry.content_id },
                networks: current.networks,
                studios: current.studios,
                shelves: current.shelves
            )
        }
        Task {
            await api.removeProgress(contentId: entry.content_id)
        }
    }

    private func openProgressDetails(_ entry: ProgressEntry) {
        let item = MediaItem(
            id: entry.content_id,
            type: entry.isSeries ? "series" : "movie",
            name: entry.title.isEmpty ? entry.content_id : entry.title,
            tagline: nil,
            certification: nil,
            director: nil,
            poster: entry.poster,
            background: entry.poster,
            releaseInfo: nil,
            releaseDate: nil,
            isUnreleased: false,
            imdbRating: nil,
            voteCount: nil,
            genreIds: nil,
            description: nil,
            runtime: nil,
            genres: nil,
            cast: nil,
            recommendations: nil,
            seasons: nil
        )
        onSelectProgress(item, entry.season > 0 ? entry.season : nil, entry.episode > 0 ? entry.episode : nil)
    }

    private func launchProgress(_ entry: ProgressEntry) {
        onPlayNow(PlaybackLaunchRequest(
            contentId: entry.content_id,
            mediaType: entry.isSeries ? "series" : "movie",
            title: entry.title,
            poster: entry.poster,
            season: entry.season > 0 ? entry.season : nil,
            episode: entry.episode > 0 ? entry.episode : nil,
            episodeTitle: entry.episode_title,
            nextSeason: entry.season > 0 ? entry.season : nil,
            nextEpisode: entry.episode > 0 ? entry.episode + 1 : nil
        ))
    }
}

private struct HeroBannerView: View {
    let item: MediaItem
    var isHeroFocused: FocusState<Bool>.Binding
    let onPlay: () -> Void
    let onDetails: () -> Void

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            AsyncImage(url: URL(string: item.background ?? item.poster ?? "")) { phase in
                if let img = phase.image {
                    img.resizable().aspectRatio(contentMode: .fill)
                } else {
                    Color(white: 0.08)
                }
            }
            .frame(height: 480)
            .frame(maxWidth: .infinity)
            .clipped()
            .overlay(
                LinearGradient(
                    colors: [
                        Color.clear,
                        Color(red: 0.04, green: 0.045, blue: 0.075).opacity(0.45),
                        Color(red: 0.04, green: 0.045, blue: 0.075),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                LinearGradient(
                    colors: [
                        Color(red: 0.04, green: 0.045, blue: 0.075).opacity(0.92),
                        Color(red: 0.04, green: 0.045, blue: 0.075).opacity(0.42),
                        Color.clear,
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Text("FEATURED TONIGHT")
                        .font(.system(size: 12, weight: .heavy))
                        .tracking(1.8)
                        .foregroundStyle(.white.opacity(0.75))

                    if let year = item.releaseInfo, !year.isEmpty {
                        Text("·  \(year)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    if let rating = item.imdbRating, !rating.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "star.fill")
                                .font(.caption2)
                                .foregroundStyle(.yellow)
                            Text(rating)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                    }
                }

                Text(item.name)
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .lineLimit(2)
                    .frame(maxWidth: 780, alignment: .leading)

                if let desc = item.description, !desc.isEmpty {
                    Text(desc)
                        .font(.callout)
                        .foregroundStyle(.white.opacity(0.80))
                        .lineLimit(2)
                        .frame(maxWidth: 680, alignment: .leading)
                }

                // Sleek, compact Apple TV+ style pill controls (zero boxy bezels)
                HStack(spacing: 14) {
                    if !item.isComingSoon {
                        Button(action: onPlay) {
                            HStack(spacing: 8) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 15, weight: .bold))
                                Text("Play")
                            }
                        }
                        .buttonStyle(VividPillButtonStyle(isSelected: true))
                        .focused(isHeroFocused)
                    }

                    Button(action: onDetails) {
                        HStack(spacing: 8) {
                            Image(systemName: "info.circle")
                                .font(.system(size: 16, weight: .semibold))
                            Text("Details")
                        }
                    }
                    .buttonStyle(VividPillButtonStyle(isSelected: false))
                    .focused(isHeroFocused)

                    Spacer()
                }
                .focusSection()
                .padding(.top, 6)
            }
            .padding(.horizontal, 72)
            .padding(.bottom, 34)
        }
    }
}

private struct ProgressShelfView: View {
    @EnvironmentObject private var api: CompanionAPI
    let title: String
    let entries: [ProgressEntry]
    let onOpenOverview: (ProgressEntry) -> Void
    let onPlay: (ProgressEntry) -> Void
    let onRemove: (ProgressEntry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title)
                .font(.title3.weight(.bold))
                .padding(.horizontal, 72)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 34) {
                    ForEach(entries) { entry in
                        let isFav = api.favoriteIds.contains(entry.content_id)
                        Button { onOpenOverview(entry) } label: {
                            ZStack(alignment: .bottomLeading) {
                                AsyncImage(url: URL(string: entry.poster ?? "")) { phase in
                                    if let img = phase.image {
                                        img.resizable().aspectRatio(contentMode: .fill)
                                    } else {
                                        Color(white: 0.12)
                                    }
                                }
                                .frame(width: 420, height: 236)
                                .clipped()
                                .overlay(
                                    LinearGradient(
                                        colors: [
                                            .clear,
                                            .black.opacity(0.28),
                                            .black.opacity(0.86),
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )

                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 8) {
                                        if let code = entry.episodeCode {
                                            Text(code)
                                                .font(.caption2.weight(.bold))
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3)
                                                .background(Color.white.opacity(0.22), in: Capsule())
                                        }
                                        Text(entry.remainingText)
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(.white.opacity(0.78))
                                    }

                                    Text(entry.title.isEmpty ? entry.content_id : entry.title)
                                        .font(.headline.weight(.bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)

                                    if entry.progressFraction > 0.01 {
                                        GeometryReader { geo in
                                            ZStack(alignment: .leading) {
                                                Capsule().fill(Color.white.opacity(0.26))
                                                Capsule()
                                                    .fill(Color.white.opacity(0.92))
                                                    .frame(width: max(8, geo.size.width * entry.progressFraction))
                                            }
                                        }
                                        .frame(height: 4)
                                        .padding(.top, 4)
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.bottom, 16)
                            }
                            .frame(width: 420, height: 236)
                        }
                        .buttonStyle(InfuseFocusStyle(cornerRadius: 20, scale: 1.05))
                        .contextMenu {
                            Button {
                                onPlay(entry)
                            } label: {
                                Label(entry.position_sec > 5 ? "Resume" : "Play", systemImage: "play.fill")
                            }

                            Button {
                                onOpenOverview(entry)
                            } label: {
                                Label("Episode Overview", systemImage: "info.circle")
                            }

                            Button {
                                let item = MediaItem(
                                    id: entry.content_id,
                                    type: entry.isSeries ? "series" : "movie",
                                    name: entry.title.isEmpty ? entry.content_id : entry.title,
                                    tagline: nil, certification: nil, director: nil,
                                    poster: entry.poster, background: entry.poster,
                                    releaseInfo: nil, releaseDate: nil, isUnreleased: false, imdbRating: nil,
                                    voteCount: nil, genreIds: nil, description: nil,
                                    runtime: nil, genres: nil, cast: nil, recommendations: nil, seasons: nil
                                )
                                Task {
                                    if isFav {
                                        await api.removeFavorite(contentId: entry.content_id)
                                    } else {
                                        await api.addFavorite(item)
                                    }
                                }
                            } label: {
                                Label(
                                    isFav ? "Remove from My List" : "Add to My List",
                                    systemImage: isFav ? "heart.slash" : "heart.fill"
                                )
                            }

                            Button(role: .destructive) {
                                onRemove(entry)
                            } label: {
                                Label("Remove from Continue Watching", systemImage: "trash")
                            }
                        }
                    }
                }
                .padding(.horizontal, 72)
                .padding(.vertical, 24)
            }
            .focusSection()
        }
    }
}

struct PosterShelfView: View {
    @EnvironmentObject private var api: CompanionAPI
    let title: String
    let items: [MediaItem]
    var shelfId: String? = nil
    let onSelect: (MediaItem) -> Void

    @State private var loadedItems: [MediaItem] = []
    @State private var currentSkip = 0
    @State private var isLoadingMore = false
    @State private var hasMore = true

    private var displayedItems: [MediaItem] {
        loadedItems.isEmpty ? items : loadedItems
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(title)
                .font(.title3.weight(.bold))
                .padding(.horizontal, 72)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 30) {
                    ForEach(Array(displayedItems.enumerated()), id: \.element.id) { idx, item in
                        PosterCardButton(item: item, onSelect: onSelect)
                            .onAppear {
                                if shelfId != nil && idx >= displayedItems.count - 5 {
                                    Task { await loadMore() }
                                }
                            }
                    }
                    if isLoadingMore {
                        ProgressView()
                            .frame(width: 90, height: 321)
                    }
                }
                .padding(.horizontal, 72)
                .padding(.vertical, 18)
            }
            .focusSection()
        }
        .onAppear {
            if loadedItems.isEmpty {
                loadedItems = items
            }
        }
        .onChange(of: items) { _, newItems in
            if loadedItems.isEmpty || currentSkip == 0 {
                loadedItems = newItems
            }
        }
    }

    private func loadMore() async {
        guard let shelfId, !isLoadingMore, hasMore else { return }
        isLoadingMore = true
        let nextSkip = currentSkip + 20
        let fetched = (try? await api.fetchShelfPage(id: shelfId, skip: nextSkip)) ?? []
        let existingIds = Set(displayedItems.map(\.id))
        let fresh = fetched.filter { !existingIds.contains($0.id) }
        if fresh.isEmpty {
            hasMore = false
        } else {
            if loadedItems.isEmpty { loadedItems = items }
            loadedItems.append(contentsOf: fresh)
            currentSkip = nextSkip
            hasMore = fetched.count >= 15
        }
        isLoadingMore = false
    }
}

struct PosterCardButton: View {
    @EnvironmentObject private var api: CompanionAPI
    let item: MediaItem
    let onSelect: (MediaItem) -> Void

    private var isFavorite: Bool {
        api.favoriteIds.contains(item.id)
    }

    var body: some View {
        Button { onSelect(item) } label: {
            ZStack(alignment: .topLeading) {
                AsyncImage(url: URL(string: item.poster ?? "")) { phase in
                    if let img = phase.image {
                        img.resizable().aspectRatio(contentMode: .fill)
                    } else {
                        ZStack {
                            Color(white: 0.12)
                            Text(item.name)
                                .font(.caption.bold())
                                .multilineTextAlignment(.center)
                                .padding(12)
                        }
                    }
                }
                .frame(width: 214, height: 321)
                .clipped()

                if item.isComingSoon {
                    HStack(spacing: 5) {
                        Image(systemName: "clock.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("COMING SOON")
                            .font(.system(size: 11, weight: .heavy))
                            .tracking(0.6)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.76), in: Capsule())
                    .overlay(
                        Capsule().strokeBorder(Color(red: 1.0, green: 0.42, blue: 0.25).opacity(0.85), lineWidth: 1)
                    )
                    .padding(10)
                }
            }
            .frame(width: 214, height: 321)
        }
        .buttonStyle(InfuseFocusStyle(cornerRadius: 18, scale: 1.07))
        .contextMenu {
            if isFavorite {
                Button(role: .destructive) {
                    Task { await api.removeFavorite(contentId: item.id) }
                } label: {
                    Label("Remove from My List", systemImage: "heart.slash")
                }
            } else {
                Button {
                    Task { await api.addFavorite(item) }
                } label: {
                    Label("Add to My List", systemImage: "heart.fill")
                }
            }

            Button {
                onSelect(item)
            } label: {
                Label("View Details", systemImage: "info.circle")
            }
        }
    }
}

private struct BrandTileStripView: View {
    let title: String
    let names: [String]
    let isNetwork: Bool
    let onSelect: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title)
                .font(.title3.weight(.bold))
                .padding(.horizontal, 72)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 28) {
                    ForEach(names, id: \.self) { name in
                        let glow = BrandPalette.accentGlow(for: name)
                        let symbol = BrandPalette.symbol(for: name, isNetwork: isNetwork)
                        Button { onSelect(name) } label: {
                            ZStack(alignment: .bottomLeading) {
                                // Vibrant multi-stop Vivid gradient canvas
                                LinearGradient(
                                    colors: BrandPalette.gradient(for: name),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )

                                // Luminous radial cinema-aura glow orb
                                RadialGradient(
                                    colors: [glow.opacity(0.45), glow.opacity(0.10), .clear],
                                    center: .topTrailing,
                                    startRadius: 10,
                                    endRadius: 210
                                )

                                // Large subtle watermark symbol on top-right
                                Image(systemName: symbol)
                                    .font(.system(size: 74, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.14))
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                                    .padding(.top, 14)
                                    .padding(.trailing, 20)

                                // Crisp bottom glass vignette + brand name
                                LinearGradient(
                                    colors: [.clear, .black.opacity(0.48)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )

                                VStack(alignment: .leading, spacing: 5) {
                                    Text(isNetwork ? "NETWORK" : "STUDIO")
                                        .font(.system(size: 11, weight: .heavy))
                                        .tracking(1.6)
                                        .foregroundStyle(glow.opacity(0.95))

                                    Text(name)
                                        .font(.title2.weight(.bold))
                                        .tracking(-0.4)
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 24)
                                .padding(.bottom, 20)
                            }
                            .frame(width: 344, height: 152)
                        }
                        .buttonStyle(InfuseFocusStyle(cornerRadius: 22, scale: 1.05))
                    }
                }
                .padding(.horizontal, 72)
                .padding(.vertical, 22)
            }
            .focusSection()
        }
    }
}
