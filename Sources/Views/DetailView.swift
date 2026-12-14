import SwiftUI

struct DetailView: View {
    @EnvironmentObject private var api: CompanionAPI
    let item: MediaItem
    var initialSeason: Int? = nil
    var initialEpisode: Int? = nil
    let onPlay: (PlaybackLaunchRequest) -> Void
    let onSelectRecommendation: (MediaItem) -> Void
    let onDismiss: () -> Void

    @State private var details: DetailsResponse?
    @State private var selectedSeason: Int = 1
    @State private var episodes: [EpisodeItem] = []
    @State private var isLoadingSeason = false
    @State private var isFavorite = false
    @State private var showResumePrompt = false

    private var meta: MediaItem { details?.meta ?? item }

    private var formattedResumeClock: String {
        let secs = Int(details?.resume?.position_sec ?? 0)
        let h = secs / 3600
        let m = (secs % 3600) / 60
        let s = secs % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    private var watchedEpisodeKeys: Set<String> {
        let rows = details?.seriesProgress?.episodes ?? []
        var keys: Set<String> = []
        for r in rows {
            let isDone = (r.completed ?? 0) != 0 || (r.duration_sec > 0 && r.position_sec / r.duration_sec >= 0.9)
            if isDone {
                keys.insert("S\(r.season)E\(r.episode)")
            }
        }
        return keys
    }

    private var activeResumeEpisode: EpisodeItem? {
        guard meta.isSeries else { return nil }
        let s = initialSeason ?? details?.resume?.season ?? 0
        let e = initialEpisode ?? details?.resume?.episode ?? 0
        guard s > 0, e > 0 else { return nil }
        return episodes.first(where: { $0.season == s && $0.episode == e })
    }

    private var hasResumeProgress: Bool {
        (details?.resume?.position_sec ?? 0) > 5
    }

    private var primaryButtonTitle: String {
        if let resume = details?.resume {
            if let code = resume.episodeCode {
                return resume.position_sec > 5 ? "Resume \(code)" : "Play \(code)"
            }
            if resume.position_sec > 5 {
                return "Resume"
            }
        }
        if let s = initialSeason, let e = initialEpisode {
            return String(format: "Play S%02dE%02d", s, e)
        }
        return meta.isSeries ? "Play S01E01" : "Play"
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 44) {
                // Infuse-inspired full-bleed backdrop hero
                ZStack(alignment: .bottomLeading) {
                    AsyncImage(url: URL(string: meta.background ?? meta.poster ?? "")) { phase in
                        if let img = phase.image {
                            img.resizable().aspectRatio(contentMode: .fill)
                        } else {
                            Color(white: 0.08)
                        }
                    }
                    .frame(height: 620)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .overlay(
                        LinearGradient(
                            colors: [
                                .clear,
                                Color(red: 0.04, green: 0.045, blue: 0.065).opacity(0.62),
                                Color(red: 0.04, green: 0.045, blue: 0.065),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        LinearGradient(
                            colors: [Color(red: 0.04, green: 0.045, blue: 0.065).opacity(0.92), .clear],
                            startPoint: .leading,
                            endPoint: .center
                        )
                    )

                    VStack(alignment: .leading, spacing: 14) {
                        Text(meta.name)
                            .font(.system(size: 50, weight: .bold, design: .rounded))
                            .lineLimit(2)
                            .frame(maxWidth: 940, alignment: .leading)

                        // Infuse metadata pill bar
                        HStack(spacing: 14) {
                            if meta.isComingSoon {
                                HStack(spacing: 6) {
                                    Image(systemName: "calendar.badge.clock")
                                    Text(meta.formattedReleaseDate.map { "COMING SOON · \($0)" } ?? "COMING SOON")
                                }
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(Color(red: 0.90, green: 0.30, blue: 0.15).opacity(0.9), in: Capsule())
                            }
                            if let cert = meta.certification, !cert.isEmpty {
                                Text(cert)
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .stroke(Color.white.opacity(0.45), lineWidth: 1.2)
                                    )
                            }
                            if let year = meta.releaseInfo, !year.isEmpty {
                                Text(year)
                            }
                            if let runtime = meta.runtime, !runtime.isEmpty {
                                Text(runtime)
                            }
                            if let rating = meta.imdbRating, !rating.isEmpty {
                                HStack(spacing: 5) {
                                    Image(systemName: "star.fill").foregroundStyle(.yellow)
                                    Text(rating).foregroundStyle(.white)
                                }
                            }
                            if let genres = meta.genres, !genres.isEmpty {
                                Text(genres.prefix(3).joined(separator: " · "))
                            }
                        }
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.76))

                        if let tagline = meta.tagline, !tagline.isEmpty {
                            Text(tagline)
                                .font(.callout.italic())
                                .foregroundStyle(.white.opacity(0.65))
                                .lineLimit(1)
                        }

                        if let ep = activeResumeEpisode {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 10) {
                                    Text(ep.code)
                                        .font(.caption.weight(.bold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 3)
                                        .background(Color.white.opacity(0.18), in: Capsule())
                                    Text(ep.title)
                                        .font(.headline.weight(.bold))
                                        .foregroundStyle(.white)
                                    if let resume = details?.resume, resume.position_sec > 5 {
                                        Text("· \(resume.remainingText)")
                                            .font(.callout.weight(.medium))
                                            .foregroundStyle(.white.opacity(0.75))
                                    }
                                }
                                if !ep.overview.isEmpty {
                                    Text(ep.overview)
                                        .font(.callout)
                                        .foregroundStyle(.white.opacity(0.88))
                                        .lineLimit(3)
                                        .frame(maxWidth: 860, alignment: .leading)
                                }
                            }
                            .padding(.vertical, 4)
                        } else if let desc = meta.description, !desc.isEmpty {
                            Text(desc)
                                .font(.callout)
                                .foregroundStyle(.white.opacity(0.88))
                                .lineLimit(4)
                                .frame(maxWidth: 860, alignment: .leading)
                        }

                        if let director = meta.director, !director.isEmpty {
                            Text("\(meta.isSeries ? "Created by" : "Directed by") \(director)")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.58))
                        }

                        // Compact Infuse-style Play/Resume + Favorite action row
                        HStack(spacing: 16) {
                            if meta.isComingSoon {
                                HStack(spacing: 10) {
                                    Image(systemName: "clock.fill")
                                        .font(.system(size: 18, weight: .bold))
                                    Text(meta.formattedReleaseDate.map { "Releases \($0)" } ?? "Not Yet Released")
                                        .font(.system(size: 20, weight: .semibold))
                                }
                                .foregroundStyle(.white.opacity(0.75))
                                .padding(.horizontal, 22)
                                .padding(.vertical, 12)
                                .background(Color.white.opacity(0.14), in: Capsule())
                            } else {
                                Button {
                                    if hasResumeProgress {
                                        showResumePrompt = true
                                    } else {
                                        launchPrimary(startFromBeginning: false)
                                    }
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "play.fill")
                                            .font(.system(size: 16, weight: .bold))
                                        Text(primaryButtonTitle)
                                    }
                                }
                                .buttonStyle(VividPillButtonStyle(isSelected: true))
                                .confirmationDialog(
                                    "Would you like to resume or start from the beginning?",
                                    isPresented: $showResumePrompt,
                                    titleVisibility: .visible
                                ) {
                                    Button("Resume at \(formattedResumeClock)") {
                                        launchPrimary(startFromBeginning: false)
                                    }
                                    Button("Start from Beginning") {
                                        launchPrimary(startFromBeginning: true)
                                    }
                                    Button("Cancel", role: .cancel) {}
                                }
                            }

                            Button { toggleFavorite() } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                                    Text(isFavorite ? "In My List" : "My List")
                                }
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: isFavorite))

                            Button(action: onDismiss) {
                                Text("Back")
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: false))
                        }
                        .padding(.top, 8)
                    }
                    .padding(.horizontal, 80)
                    .padding(.bottom, 40)
                }

                // Series Seasons & Episodes with rich metadata
                if meta.isSeries, let seasons = meta.seasons, !seasons.isEmpty {
                    VStack(alignment: .leading, spacing: 22) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                ForEach(seasons) { s in
                                    Button(s.name) {
                                        selectedSeason = s.seasonNumber
                                        Task { await loadSeason(s.seasonNumber) }
                                    }
                                    .buttonStyle(VividPillButtonStyle(isSelected: selectedSeason == s.seasonNumber))
                                }
                            }
                            .padding(.horizontal, 80)
                        }

                        if isLoadingSeason {
                            ProgressView().padding(.horizontal, 80)
                        } else {
                            ScrollViewReader { epProxy in
                                ScrollView(.horizontal, showsIndicators: false) {
                                    LazyHStack(spacing: 28) {
                                        ForEach(episodes) { ep in
                                            let isCurrentEp = (activeResumeEpisode?.id == ep.id)
                                            let isWatched = watchedEpisodeKeys.contains(ep.id)
                                            VStack(alignment: .leading, spacing: 12) {
                                                Button { launchEpisode(ep) } label: {
                                                    ZStack {
                                                        AsyncImage(url: URL(string: ep.still ?? meta.background ?? "")) { phase in
                                                            if let img = phase.image {
                                                                img.resizable().aspectRatio(contentMode: .fill)
                                                            } else {
                                                                Color(white: 0.14)
                                                            }
                                                        }
                                                        .frame(width: 390, height: 219)
                                                        .clipped()
                                                        .overlay(
                                                            LinearGradient(
                                                                colors: [.clear, .black.opacity(0.75)],
                                                                startPoint: .center,
                                                                endPoint: .bottom
                                                            )
                                                        )

                                                        // Top-left CURRENT badge & top-right white watched checkmark
                                                        VStack {
                                                            HStack {
                                                                if isCurrentEp {
                                                                    Text("CURRENT")
                                                                        .font(.system(size: 11, weight: .heavy))
                                                                        .tracking(0.8)
                                                                        .foregroundStyle(Color(red: 0.06, green: 0.07, blue: 0.10))
                                                                        .padding(.horizontal, 10)
                                                                        .padding(.vertical, 4)
                                                                        .background(Color.white.opacity(0.92), in: Capsule())
                                                                }
                                                                Spacer()
                                                                if isWatched {
                                                                    Image(systemName: "checkmark.circle.fill")
                                                                        .font(.system(size: 24, weight: .semibold))
                                                                        .foregroundStyle(.white)
                                                                        .shadow(color: .black.opacity(0.7), radius: 5)
                                                                }
                                                            }
                                                            .padding(14)

                                                            Spacer()

                                                            // Bottom row: S01E01 + runtime + single-line star rating
                                                            HStack(spacing: 10) {
                                                                Text(ep.code)
                                                                    .font(.caption.weight(.bold))
                                                                    .foregroundStyle(.white)
                                                                    .padding(.horizontal, 10)
                                                                    .padding(.vertical, 4)
                                                                    .background(Color.black.opacity(0.68), in: Capsule())
                                                                    .overlay(
                                                                        Capsule().strokeBorder(Color.white.opacity(isCurrentEp ? 0.65 : 0.2), lineWidth: 1)
                                                                    )
                                                                    .fixedSize(horizontal: true, vertical: false)

                                                                if ep.isComingSoon {
                                                                    Text("UPCOMING")
                                                                        .font(.caption2.weight(.heavy))
                                                                        .foregroundStyle(.white)
                                                                        .padding(.horizontal, 8)
                                                                        .padding(.vertical, 4)
                                                                        .background(Color.black.opacity(0.72), in: Capsule())
                                                                        .fixedSize(horizontal: true, vertical: false)
                                                                } else if ep.runtime > 0 {
                                                                    Text("\(ep.runtime)m")
                                                                        .font(.caption.weight(.medium))
                                                                        .foregroundStyle(.white.opacity(0.88))
                                                                        .fixedSize(horizontal: true, vertical: false)
                                                                }

                                                                Spacer(minLength: 8)

                                                                if let r = ep.rating, !r.isEmpty {
                                                                    HStack(spacing: 4) {
                                                                        Image(systemName: "star.fill")
                                                                            .font(.caption2)
                                                                            .foregroundStyle(.yellow)
                                                                        Text(r)
                                                                            .font(.caption.weight(.semibold))
                                                                            .foregroundStyle(.white)
                                                                    }
                                                                    .lineLimit(1)
                                                                    .fixedSize(horizontal: true, vertical: false)
                                                                }
                                                            }
                                                            .padding(14)
                                                        }
                                                    }
                                                    .frame(width: 390, height: 219)
                                                }
                                                .buttonStyle(InfuseFocusStyle(cornerRadius: 18, scale: 1.05))

                                                Text(ep.title)
                                                    .font(.headline)
                                                    .lineLimit(1)
                                                    .frame(width: 390, alignment: .leading)

                                                if !ep.overview.isEmpty {
                                                    Text(ep.overview)
                                                        .font(.caption)
                                                        .foregroundStyle(.secondary)
                                                        .lineLimit(2)
                                                        .frame(width: 390, alignment: .leading)
                                                }
                                            }
                                            .id(ep.id)
                                        }
                                    }
                                    .padding(.horizontal, 80)
                                    .padding(.vertical, 14)
                                }
                                .onAppear {
                                    if let cur = activeResumeEpisode {
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                            epProxy.scrollTo(cur.id, anchor: .leading)
                                        }
                                    }
                                }
                                .onChange(of: episodes.count) { _, _ in
                                    if let cur = activeResumeEpisode {
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                            epProxy.scrollTo(cur.id, anchor: .leading)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Cast Strip
                if let cast = meta.cast, !cast.isEmpty {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Cast")
                            .font(.title3.weight(.bold))
                            .padding(.horizontal, 80)

                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 28) {
                                ForEach(cast) { person in
                                    VStack(spacing: 10) {
                                        AsyncImage(url: URL(string: person.profile ?? "")) { phase in
                                            if let img = phase.image {
                                                img.resizable().aspectRatio(contentMode: .fill)
                                            } else {
                                                ZStack {
                                                    Color(white: 0.16)
                                                    Image(systemName: "person.fill")
                                                        .font(.title2)
                                                        .foregroundStyle(.secondary)
                                                }
                                            }
                                        }
                                        .frame(width: 136, height: 136)
                                        .clipShape(Circle())

                                        Text(person.name)
                                            .font(.caption.weight(.semibold))
                                            .lineLimit(1)
                                            .frame(width: 150)

                                        if !person.character.isEmpty {
                                            Text(person.character)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                                .frame(width: 150)
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 80)
                            .padding(.vertical, 8)
                        }
                    }
                }

                // More Like This
                if let recs = meta.recommendations, !recs.isEmpty {
                    PosterShelfView(
                        title: "More Like This",
                        items: recs,
                        onSelect: onSelectRecommendation
                    )
                }
            }
            .padding(.bottom, 80)
        }
        .background(Color(red: 0.04, green: 0.045, blue: 0.065).ignoresSafeArea())
        .onExitCommand(perform: onDismiss)
        .task(id: item.id) { await loadInitial() }
    }

    private func loadInitial() async {
        let type = item.isSeries ? "series" : "movie"
        if let resp = try? await api.fetchDetails(type: type, id: item.id, season: initialSeason) {
            details = resp
            episodes = resp.episodes
            isFavorite = resp.isFavorite ?? false
            if let s = initialSeason, s > 0 {
                selectedSeason = s
            } else if let s = resp.resume?.season, s > 0 {
                selectedSeason = s
            } else if let first = resp.meta.seasons?.first?.seasonNumber {
                selectedSeason = first
            }
        }
    }

    private func toggleFavorite() {
        let next = !isFavorite
        isFavorite = next
        Task {
            if next {
                await api.addFavorite(meta)
            } else {
                await api.removeFavorite(contentId: meta.id)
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

    private func launchPrimary(startFromBeginning: Bool = false) {
        if meta.isSeries {
            let s = initialSeason ?? details?.resume?.season ?? episodes.first?.season ?? 1
            let e = initialEpisode ?? details?.resume?.episode ?? episodes.first?.episode ?? 1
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
                nextEpisode: e + 1,
                startFromBeginning: startFromBeginning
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
                nextEpisode: nil,
                startFromBeginning: startFromBeginning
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
