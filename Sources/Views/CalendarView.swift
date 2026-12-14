import SwiftUI

struct CalendarView<Header: View>: View {
    @EnvironmentObject private var api: CompanionAPI
    let onSelectItem: (MediaItem) -> Void
    @ViewBuilder let header: () -> Header

    @State private var events: [CalendarEvent] = []
    @State private var isLoading = true

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 28) {
                header()

                Text("Upcoming Releases")
                    .font(.title2.bold())
                    .padding(.horizontal, 72)

                if isLoading {
                    HStack {
                        Spacer()
                        ProgressView("Checking tracked shows…")
                            .padding(.top, 80)
                        Spacer()
                    }
                } else if events.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 56))
                            .foregroundStyle(.secondary)
                        Text("No upcoming episodes or sequels yet")
                            .font(.title3.bold())
                        Text("Start watching a series or movie and future air dates will appear here automatically.")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 640)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 100)
                } else {
                    LazyVStack(spacing: 20) {
                        ForEach(events) { ev in
                            Button {
                                onSelectItem(MediaItem(
                                    id: ev.contentId,
                                    type: ev.type,
                                    name: ev.title,
                                    tagline: nil,
                                    certification: nil,
                                    director: nil,
                                    poster: ev.poster,
                                    background: nil,
                                    releaseInfo: String(ev.releaseDate.prefix(4)),
                                    releaseDate: ev.releaseDate,
                                    isUnreleased: nil,
                                    imdbRating: nil,
                                    voteCount: nil,
                                    genreIds: nil,
                                    description: ev.label,
                                    runtime: nil,
                                    genres: nil,
                                    cast: nil,
                                    recommendations: nil,
                                    seasons: nil
                                ))
                            } label: {
                                HStack(spacing: 26) {
                                    AsyncImage(url: URL(string: ev.poster ?? "")) { phase in
                                        if let img = phase.image {
                                            img.resizable().aspectRatio(contentMode: .fill)
                                        } else {
                                            Color(white: 0.14)
                                        }
                                    }
                                    .frame(width: 96, height: 144)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(ev.title)
                                            .font(.title3.bold())
                                        Text(ev.label)
                                            .font(.callout)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Text(ev.releaseDate)
                                        .font(.headline.monospacedDigit())
                                        .padding(.horizontal, 18)
                                        .padding(.vertical, 10)
                                        .background(Color.white.opacity(0.1), in: Capsule())
                                }
                                .padding(20)
                            }
                            .buttonStyle(.card)
                        }
                    }
                    .padding(.horizontal, 72)
                }
            }
            .padding(.top, 40)
            .padding(.bottom, 80)
        }
        .task {
            isLoading = true
            events = (try? await api.fetchCalendar()) ?? []
            isLoading = false
        }
    }
}
