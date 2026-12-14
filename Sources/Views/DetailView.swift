import SwiftUI

struct DetailView: View {
    @EnvironmentObject private var api: CompanionAPI
    let item: MediaItem
    let onPlay: (PlaybackLaunchRequest) -> Void
    let onDismiss: () -> Void

    @State private var details: DetailsResponse?
    @State private var selectedSeason: Int = 1
    @State private var episodes: [EpisodeItem] = []
    @State private var isLoadingSeason = false

    private var meta: MediaItem { details?.meta ?? item }

    private var primaryButtonTitle: String {
        if let resume = details?.resume {
            if let code = resume.episodeCode {
                return resume.position_sec > 5 ? "Resume \(code)" : "Play \(code)"
            }
            if resume.position_sec > 5 {
                return "Resume"
            }
        }
        return meta.isSeries ? "Play S01E01" : "Play"
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 40) {
                // Infuse-style full-bleed backdrop hero
                ZStack(alignment: .bottomLeading) {
                    AsyncImage(url: URL(string: meta.background ?? meta.poster ?? "")) { phase in
                        if let img = phase.image {
                            img.resizable().aspectRatio(contentMode: .fill)
                        } else {
                            Color(white: 0.08)
                        }
                    }
                    .frame(height: 600)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .overlay(
                        LinearGradient(
                            colors: [.clear, Color(red: 0.04, green: 0.045, blue: 0.065).opacity(0.7), Color(red: 0.04, green: 0.045, blue: 0.065)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        LinearGradient(
                            colors: [Color(red: 0.04, green: 0.045, blue: 0.065).opacity(0.9), .clear],
                            startPoint: .leading,
                            endPoint: .center
                        )
                    )

                    VStack(alignment: .leading, spacing: 18) {
                        Text(meta.name)
                            .font(.system(size: 56, weight: .bold, design: .rounded))
                            .lineLimit(2)
                            .frame(maxWidth: 960, alignment: .leading)

                        HStack(spacing: 18) {
                            if let year = meta.releaseInfo, !year.isEmpty { Text(year) }
                            if let runtime = meta.runtime, !runtime.isEmpty { Text(runtime) }
                            if let rating = meta.imdbRating, !rating.isEmpty {
                                Label(rating, systemImage: "star.fill").foregroundStyle(.yellow)
                            }
                            if let genres = meta.genres, !genres.isEmpty {
                                Text(genres.prefix(3).joined(separator: " · "))
                            }
                        }
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.secondary)

                        if let desc = meta.description, !desc.isEmpty {
                            Text(desc)
                                .font(.body)
                                .foregroundStyle(.white.opacity(0.86))
                                .lineLimit(4)
                                .frame(maxWidth: 880, alignment: .leading)
                        }

                        HStack(spacing: 22) {
                            Button { launchPrimary() } label: {
                                Label(primaryButtonTitle, systemImage: "play.fill")
                                    .font(.headline)
                                    .padding(.horizontal, 30)
                                    .padding(.vertical, 16)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color(red: 0.90, green: 0.08, blue: 0.14))

                            Button("Back", action: onDismiss)
                                .buttonStyle(.bordered)
                        }
                        .padding(.top, 8)
                    }
                    .padding(.horizontal, 80)
                    .padding(.bottom, 44)
                }

                // Series Seasons & Episodes
                if meta.isSeries, let seasons = meta.seasons, !seasons.isEmpty {
                    VStack(alignment: .leading, spacing: 24) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 16) {
                                ForEach(seasons) { s in
                                    Button(s.name) {
                                        selectedSeason = s.seasonNumber
                                        Task { await loadSeason(s.seasonNumber) }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(selectedSeason == s.seasonNumber ? Color(red: 0.90, green: 0.08, blue: 0.14) : Color.white.opacity(0.12))
                                }
                            }
                            .padding(.horizontal, 80)
                        }

                        if isLoadingSeason {
                            ProgressView()
                                .padding(.horizontal, 80)
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 30) {
                                    ForEach(episodes) { ep in
                                        Button { launchEpisode(ep) } label: {
                                            VStack(alignment: .leading, spacing: 10) {
                                                AsyncImage(url: URL(string: ep.still ?? meta.background ?? "")) { phase in
                                                    if let img = phase.image {
                                                        img.resizable().aspectRatio(contentMode: .fill)
                                                    } else {
                                                        Color(white: 0.14)
                                                    }
                                                }
                                                .frame(width: 380, height: 214)
                                                .clipped()
                                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                                                Text("\(ep.code) · \(ep.title)")
                                                    .font(.headline)
                                                    .lineLimit(1)
                                                    .frame(width: 380, alignment: .leading)

                                                if !ep.overview.isEmpty {
                                                    Text(ep.overview)
                                                        .font(.caption)
                                                        .foregroundStyle(.secondary)
                                                        .lineLimit(2)
                                                        .frame(width: 380, alignment: .leading)
                                                }
                                            }
                                        }
                                        .buttonStyle(.card)
                                    }
                                }
                                .padding(.horizontal, 80)
                                .padding(.vertical, 14)
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 80)
        }
        .background(Color(red: 0.04, green: 0.045, blue: 0.065).ignoresSafeArea())
        .onExitCommand(perform: onDismiss)
        .task { await loadInitial() }
    }

    private func loadInitial() async {
        let type = item.isSeries ? "series" : "movie"
        if let resp = try? await api.fetchDetails(type: type, id: item.id) {
            details = resp
            episodes = resp.episodes
            if let s = resp.resume?.season, s > 0 {
                selectedSeason = s
            } else if let first = resp.meta.seasons?.first?.seasonNumber {
                selectedSeason = first
            }
        }
    }

    private func loadSeason(_ season: Int) async {
        isLoadingSeason = true
        if let resp = try? await api.fetchDetails(type: "series", id: item.id, season: season) {
            episodes = resp.episodes
        }
        isLoadingSeason = false
    }

    private func launchPrimary() {
        if meta.isSeries {
            let s = details?.resume?.season ?? episodes.first?.season ?? 1
            let e = details?.resume?.episode ?? episodes.first?.episode ?? 1
            let epObj = episodes.first(where: { $0.season == s && $0.episode == e })
            onPlay(PlaybackLaunchRequest(
                contentId: meta.id,
                mediaType: "series",
                title: meta.name,
                poster: meta.poster,
                season: s,
                episode: e,
                episodeTitle: epObj?.title,
                nextSeason: s,
                nextEpisode: e + 1
            ))
        } else {
            onPlay(PlaybackLaunchRequest(
                contentId: meta.id,
                mediaType: "movie",
                title: meta.name,
                poster: meta.poster,
                season: nil,
                episode: nil,
                episodeTitle: nil,
                nextSeason: nil,
                nextEpisode: nil
            ))
        }
    }

    private func launchEpisode(_ ep: EpisodeItem) {
        onPlay(PlaybackLaunchRequest(
            contentId: meta.id,
            mediaType: "series",
            title: meta.name,
            poster: meta.poster,
            season: ep.season,
            episode: ep.episode,
            episodeTitle: ep.title,
            nextSeason: ep.season,
            nextEpisode: ep.episode + 1
        ))
    }
}
