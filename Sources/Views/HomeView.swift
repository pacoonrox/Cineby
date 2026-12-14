import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var api: CompanionAPI
    let onSelectItem: (MediaItem) -> Void
    let onPlayNow: (PlaybackLaunchRequest) -> Void
    let onSelectCollection: (CollectionBrowseTarget) -> Void

    @State private var home: HomeResponse?
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 48) {
                if let hero = home?.hero {
                    HeroBannerView(
                        item: hero,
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
                        onPlay: launchProgress,
                        onDetails: openProgressDetails,
                        onRemove: removeProgressEntry
                    )
                }

                if let nextUp = home?.nextUp, !nextUp.isEmpty {
                    ProgressShelfView(
                        title: "Next Up",
                        entries: nextUp,
                        onPlay: launchProgress,
                        onDetails: openProgressDetails,
                        onRemove: removeProgressEntry
                    )
                }

                // What's Hot (top trending movies & shows)
                if let whatsHot = home?.shelves.first(where: { $0.id == "whats_hot" }) {
                    PosterShelfView(title: whatsHot.title, items: whatsHot.items, onSelect: onSelectItem)
                }

                // Clickable Networks strip (thumb right through every network, click into its catalog)
                if let networks = home?.networks, !networks.isEmpty {
                    BrandTileStripView(
                        title: "Networks",
                        names: networks,
                        accent: Color(red: 0.14, green: 0.18, blue: 0.28),
                        onSelect: { name in
                            onSelectCollection(CollectionBrowseTarget(kind: "network", type: "series", name: name))
                        }
                    )
                }

                // Clickable Studios strip
                if let studios = home?.studios, !studios.isEmpty {
                    BrandTileStripView(
                        title: "Studios",
                        names: studios,
                        accent: Color(red: 0.20, green: 0.14, blue: 0.22),
                        onSelect: { name in
                            onSelectCollection(CollectionBrowseTarget(kind: "studio", type: "movie", name: name))
                        }
                    )
                }

                if let shelves = home?.shelves {
                    ForEach(shelves.filter { $0.id != "whats_hot" }) { shelf in
                        PosterShelfView(title: shelf.title, items: shelf.items, onSelect: onSelectItem)
                    }
                }

                if isLoading && home == nil {
                    HStack {
                        Spacer()
                        ProgressView("Loading Cineby…")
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
            description: nil,
            runtime: nil,
            genres: nil,
            cast: nil,
            recommendations: nil,
            seasons: nil
        )
        onSelectItem(item)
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
            .frame(height: 460)
            .frame(maxWidth: .infinity)
            .clipped()
            .overlay(
                LinearGradient(
                    colors: [
                        Color.clear,
                        Color(red: 0.04, green: 0.045, blue: 0.065).opacity(0.65),
                        Color(red: 0.04, green: 0.045, blue: 0.065),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                LinearGradient(
                    colors: [
                        Color(red: 0.04, green: 0.045, blue: 0.065).opacity(0.88),
                        Color.clear,
                    ],
                    startPoint: .leading,
                    endPoint: .center
                )
            )

            VStack(alignment: .leading, spacing: 18) {
                Text("PICK OF THE DAY")
                    .font(.caption.weight(.bold))
                    .tracking(2.0)
                    .foregroundStyle(Color(red: 1.0, green: 0.25, blue: 0.30))

                Text(item.name)
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .lineLimit(2)
                    .frame(maxWidth: 860, alignment: .leading)

                HStack(spacing: 16) {
                    if let year = item.releaseInfo, !year.isEmpty {
                        Text(year).foregroundStyle(.secondary)
                    }
                    if let rating = item.imdbRating, !rating.isEmpty {
                        Label(rating, systemImage: "star.fill")
                            .foregroundStyle(.yellow)
                    }
                }
                .font(.callout.weight(.semibold))

                if let desc = item.description, !desc.isEmpty {
                    Text(desc)
                        .font(.body)
                        .foregroundStyle(.white.opacity(0.82))
                        .lineLimit(3)
                        .frame(maxWidth: 780, alignment: .leading)
                }

                HStack(spacing: 20) {
                    if item.isComingSoon {
                        Label(
                            item.formattedReleaseDate.map { "Coming \($0)" } ?? "Coming Soon",
                            systemImage: "calendar.badge.clock"
                        )
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 22)
                        .padding(.vertical, 14)
                        .background(Color.white.opacity(0.16), in: Capsule())
                    } else {
                        Button(action: onPlay) {
                            Label("Play Now", systemImage: "play.fill")
                                .font(.headline)
                                .padding(.horizontal, 26)
                                .padding(.vertical, 14)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.90, green: 0.08, blue: 0.14))
                    }

                    Button(action: onDetails) {
                        Label("Details", systemImage: "info.circle")
                            .font(.headline)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.bordered)

                    Spacer()
                }
                .focusSection()
                .padding(.top, 6)
            }
            .padding(.horizontal, 72)
            .padding(.bottom, 44)
        }
    }
}

private struct ProgressShelfView: View {
    @EnvironmentObject private var api: CompanionAPI
    let title: String
    let entries: [ProgressEntry]
    let onPlay: (ProgressEntry) -> Void
    let onDetails: (ProgressEntry) -> Void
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
                        Button { onPlay(entry) } label: {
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
                                                    .fill(Color(red: 0.95, green: 0.12, blue: 0.18))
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
                                onDetails(entry)
                            } label: {
                                Label("View Details", systemImage: "info.circle")
                            }

                            Button {
                                let item = MediaItem(
                                    id: entry.content_id,
                                    type: entry.isSeries ? "series" : "movie",
                                    name: entry.title.isEmpty ? entry.content_id : entry.title,
                                    tagline: nil, certification: nil, director: nil,
                                    poster: entry.poster, background: entry.poster,
                                    releaseInfo: nil, releaseDate: nil, isUnreleased: false, imdbRating: nil, description: nil,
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
    let title: String
    let items: [MediaItem]
    let onSelect: (MediaItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(title)
                .font(.title3.weight(.bold))
                .padding(.horizontal, 72)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 30) {
                    ForEach(items) { item in
                        PosterCardButton(item: item, onSelect: onSelect)
                    }
                }
                .padding(.horizontal, 72)
                .padding(.vertical, 18)
            }
            .focusSection()
        }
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
    let accent: Color
    let onSelect: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title)
                .font(.title3.weight(.bold))
                .padding(.horizontal, 72)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 26) {
                    ForEach(names, id: \.self) { name in
                        Button { onSelect(name) } label: {
                            ZStack {
                                LinearGradient(
                                    colors: BrandPalette.gradient(for: name),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                Text(name)
                                    .font(.title3.weight(.bold))
                                    .tracking(-0.3)
                                    .foregroundStyle(.white)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 18)
                            }
                            .frame(width: 256, height: 108)
                        }
                        .buttonStyle(InfuseFocusStyle(cornerRadius: 20, scale: 1.06))
                    }
                }
                .padding(.horizontal, 72)
                .padding(.vertical, 20)
            }
            .focusSection()
        }
    }
}
