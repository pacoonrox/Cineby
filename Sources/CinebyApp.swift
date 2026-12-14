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
    @EnvironmentObject private var api: CompanionAPI
    @State private var selectedTab = 0
    @State private var showSplash = true
    @State private var showProfilePicker = false
    @State private var activePlayback: PlaybackLaunchRequest?
    @State private var navStack: [NavDestination] = []

    private func pushDetail(_ item: MediaItem, season: Int? = nil, episode: Int? = nil) {
        navStack.append(.detail(item, initialSeason: season, initialEpisode: episode))
    }

    private func pushCollection(_ target: CollectionBrowseTarget) {
        navStack.append(.collection(target))
    }

    private func popNavigation() {
        if !navStack.isEmpty {
            navStack.removeLast()
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.045, blue: 0.075),
                    Color(red: 0.02, green: 0.022, blue: 0.036),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            TabView(selection: $selectedTab) {
                HomeView(
                    onSelectItem: { pushDetail($0) },
                    onSelectProgress: { item, s, e in pushDetail(item, season: s, episode: e) },
                    onPlayNow: { activePlayback = $0 },
                    onSelectCollection: { pushCollection($0) },
                    onOpenAccounts: { navStack.append(.accounts) }
                )
                .id("home-\(api.activeProfileId)")
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(0)

                FavoritesView(onSelectItem: { pushDetail($0) })
                    .id("fav-\(api.activeProfileId)")
                    .tabItem { Label("My List", systemImage: "heart.fill") }
                    .tag(1)

                DiscoverView(onSelectItem: { pushDetail($0) })
                    .tabItem { Label("Discover", systemImage: "sparkles") }
                    .tag(2)

                SearchView(onSelectItem: { pushDetail($0) })
                    .tabItem { Label("Search", systemImage: "magnifyingglass") }
                    .tag(3)

                CalendarView(onSelectItem: { pushDetail($0) })
                    .id("cal-\(api.activeProfileId)")
                    .tabItem { Label("Calendar", systemImage: "calendar") }
                    .tag(4)
            }
            .disabled(!navStack.isEmpty || showProfilePicker)
            .opacity(navStack.isEmpty && !showProfilePicker ? 1 : 0)

            // True multi-level navigation stack: going forward 4 pages & back 1 leaves you on page 3,
            // and exiting PlayerView always returns to the exact Detail/Episode page you launched from.
            if let top = navStack.last, !showProfilePicker {
                Group {
                    switch top {
                    case .collection(let target):
                        CollectionBrowseView(
                            target: target,
                            onSelectItem: { item in pushDetail(item) },
                            onDismiss: { popNavigation() }
                        )
                    case .detail(let item, let initSeason, let initEpisode):
                        DetailView(
                            item: item,
                            initialSeason: initSeason,
                            initialEpisode: initEpisode,
                            onPlay: { req in
                                // Keep DetailView on the stack so exiting PlayerView returns right here!
                                activePlayback = req
                            },
                            onSelectRecommendation: { rec in
                                pushDetail(rec)
                            },
                            onDismiss: { popNavigation() }
                        )
                    case .accounts:
                        AccountsView(
                            onSwitchProfile: {
                                navStack.removeAll()
                                selectedTab = 0
                            },
                            onDismiss: { popNavigation() }
                        )
                    }
                }
                .id(top.id)
                .transition(.opacity)
                .zIndex(20)
            }

            if showProfilePicker {
                ProfilePickerOverlay { _ in
                    withAnimation(.easeOut(duration: 0.25)) {
                        showProfilePicker = false
                    }
                }
                .transition(.opacity)
                .zIndex(50)
            }

            if showSplash {
                CinebySplashOverlay()
                    .transition(.opacity)
                    .zIndex(99)
            }
        }
        .fullScreenCover(item: $activePlayback) { req in
            PlayerView(request: req, onDismiss: { activePlayback = nil })
        }
        .task {
            let loaded = await api.fetchProfiles()
            try? await Task.sleep(for: .milliseconds(650))
            // Only prompt "Who's Watching?" if 2 or more accounts exist!
            if loaded.count >= 2 {
                showProfilePicker = true
            }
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
