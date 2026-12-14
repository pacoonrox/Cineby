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
    enum HeaderFocus: Hashable {
        case account
        case tab(Int)
    }

    @EnvironmentObject private var api: CompanionAPI
    @State private var selectedTab = 0
    @State private var showSplash = true
    @State private var showProfilePicker = false
    @State private var activePlayback: PlaybackLaunchRequest?
    @State private var navStack: [NavDestination] = []
    @State private var showExitPrompt = false
    @FocusState private var headerFocus: HeaderFocus?

    private let tabs: [(id: Int, title: String, icon: String)] = [
        (0, "Home", "house.fill"),
        (1, "My List", "heart.fill"),
        (2, "Discover", "sparkles"),
        (3, "Search", "magnifyingglass"),
        (4, "Calendar", "calendar"),
    ]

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

            // Unified single-row top header bar + active tab content:
            // On Home, the 2x circular Account icon (very top-left), the 5 centered header tabs,
            // and the local TV clock (very top-right) are ALL IN ONE LINE — pressing Up goes
            // straight to the header row with zero extra step!
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 18) {
                    // Very top-left: 2x circular Account Switcher (Home page only)
                    if selectedTab == 0 {
                        Button {
                            navStack.append(.accounts)
                        } label: {
                            ProfileAvatarView(
                                avatarUrl: api.activeProfile?.avatar_url,
                                avatarColor: api.activeProfile?.avatar_color,
                                fallbackInitials: api.activeProfile?.initials,
                                size: 96,
                                usePersonGlyphWhenEmpty: true
                            )
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.white.opacity(0.45), lineWidth: 2)
                            )
                        }
                        .buttonStyle(InfuseFocusStyle(cornerRadius: 48, scale: 1.08))
                        .focused($headerFocus, equals: .account)
                    } else {
                        Color.clear.frame(width: 96, height: 96)
                    }

                    Spacer()

                    // Centered 5-tab header bar (default Up target from Home; press Left from Home for Accounts)
                    HStack(spacing: 14) {
                        ForEach(tabs, id: \.id) { tab in
                            Button {
                                selectedTab = tab.id
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: tab.icon)
                                        .font(.callout.weight(.semibold))
                                    Text(tab.title)
                                }
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: selectedTab == tab.id))
                            .focused($headerFocus, equals: .tab(tab.id))
                        }
                    }
                    .focusSection()

                    Spacer()

                    // Very top-right: live Apple TV local time, header font size (Home page only)
                    if selectedTab == 0 {
                        TimelineView(.periodic(from: .now, by: 15)) { context in
                            Text(context.date.formatted(date: .omitted, time: .shortened))
                                .font(.callout.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.white.opacity(0.86))
                                .frame(minWidth: 96, alignment: .trailing)
                        }
                    } else {
                        Color.clear.frame(width: 96, height: 1)
                    }
                }
                .defaultFocus($headerFocus, .tab(selectedTab))
                .padding(.horizontal, 60)
                .padding(.top, 26)
                .padding(.bottom, 10)

                // Active Tab Body
                Group {
                    switch selectedTab {
                    case 0:
                        HomeView(
                            onSelectItem: { pushDetail($0) },
                            onSelectProgress: { item, s, e in pushDetail(item, season: s, episode: e) },
                            onPlayNow: { activePlayback = $0 },
                            onSelectCollection: { pushCollection($0) }
                        )
                        .id("home-\(api.activeProfileId)")
                    case 1:
                        FavoritesView(onSelectItem: { pushDetail($0) })
                            .id("fav-\(api.activeProfileId)")
                    case 2:
                        DiscoverView(onSelectItem: { pushDetail($0) })
                    case 3:
                        SearchView(onSelectItem: { pushDetail($0) })
                    default:
                        CalendarView(onSelectItem: { pushDetail($0) })
                            .id("cal-\(api.activeProfileId)")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        .onExitCommand {
            if !navStack.isEmpty {
                popNavigation()
            } else if selectedTab != 0 {
                selectedTab = 0
            } else if !showProfilePicker && !showSplash {
                showExitPrompt = true
            }
        }
        .alert("Exit Vivid?", isPresented: $showExitPrompt) {
            Button("Cancel", role: .cancel) {}
            Button("Exit", role: .destructive) {
                UIControl().sendAction(#selector(URLSessionTask.suspend), to: UIApplication.shared, for: nil)
            }
        } message: {
            Text("Are you sure you want to leave Vivid and return to the Apple TV Home Screen?")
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
