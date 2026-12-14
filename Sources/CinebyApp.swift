import SwiftUI

@main
struct CinebyApp: App {
    @StateObject private var api = CompanionAPI.shared

    var body: some Scene {
        WindowGroup {
            RootShellView()
                .environmentObject(api)
                .preferredColorScheme(.dark)
        }
    }
}

struct RootShellView: View {
    @State private var selectedTab = 0
    @State private var showSplash = true
    @State private var activePlayback: PlaybackLaunchRequest?
    @State private var selectedDetail: MediaItem?
    @State private var selectedCollection: CollectionBrowseTarget?

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.045, blue: 0.065),
                    Color(red: 0.02, green: 0.022, blue: 0.032),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            TabView(selection: $selectedTab) {
                HomeView(
                    onSelectItem: { selectedDetail = $0 },
                    onPlayNow: { activePlayback = $0 },
                    onSelectCollection: { selectedCollection = $0 }
                )
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(0)

                FavoritesView(onSelectItem: { selectedDetail = $0 })
                    .tabItem { Label("My List", systemImage: "heart.fill") }
                    .tag(1)

                DiscoverView(onSelectItem: { selectedDetail = $0 })
                    .tabItem { Label("Discover", systemImage: "sparkles") }
                    .tag(2)

                SearchView(onSelectItem: { selectedDetail = $0 })
                    .tabItem { Label("Search", systemImage: "magnifyingglass") }
                    .tag(3)

                CalendarView(onSelectItem: { selectedDetail = $0 })
                    .tabItem { Label("Calendar", systemImage: "calendar") }
                    .tag(4)
            }
            .fullScreenCover(item: $selectedCollection) { target in
                CollectionBrowseView(
                    target: target,
                    onSelectItem: { item in
                        selectedCollection = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            selectedDetail = item
                        }
                    },
                    onDismiss: { selectedCollection = nil }
                )
            }
            .fullScreenCover(item: $selectedDetail) { item in
                DetailView(
                    item: item,
                    onPlay: { req in
                        selectedDetail = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            activePlayback = req
                        }
                    },
                    onSelectRecommendation: { rec in
                        selectedDetail = rec
                    },
                    onDismiss: { selectedDetail = nil }
                )
            }
            .fullScreenCover(item: $activePlayback) { req in
                PlayerView(request: req, onDismiss: { activePlayback = nil })
            }

            if showSplash {
                CinebySplashOverlay()
                    .transition(.opacity)
                    .zIndex(99)
            }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(700))
            withAnimation(.easeOut(duration: 0.3)) {
                showSplash = false
            }
        }
    }
}

private struct CinebySplashOverlay: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.045, blue: 0.065),
                    Color(red: 0.02, green: 0.022, blue: 0.032),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            HStack(spacing: 22) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.96, green: 0.20, blue: 0.36),
                                    Color(red: 0.98, green: 0.56, blue: 0.18),
                                    Color(red: 0.54, green: 0.28, blue: 0.94),
                                    Color(red: 0.16, green: 0.80, blue: 0.96),
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 72, height: 72)
                        .shadow(color: Color(red: 0.54, green: 0.28, blue: 0.94).opacity(0.65), radius: 24)

                    Image(systemName: "play.fill")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(.white)
                        .offset(x: 2)
                }

                Text("Vivid")
                    .font(.system(size: 70, weight: .bold, design: .rounded))
                    .tracking(-1.5)
                    .foregroundStyle(.white)
            }
        }
    }
}
