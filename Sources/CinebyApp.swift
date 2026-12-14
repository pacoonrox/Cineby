import SwiftUI
import AVFoundation

@main
struct CinebyApp: App {
    @StateObject private var api = CompanionAPI.shared

    init() {
        // Configure tvOS moviePlayback audio session so HDMI/eARC/Wireless Audio Sync
        // applies proper A/V lip-sync latency compensation.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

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
    @State private var showExitPrompt = false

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

            // Active Tab Body:
            // On scrollable tabs (Home, My List, Discover, Calendar), VividTopHeaderBar lives
            // at the top of the ScrollView so it scrolls away naturally as you browse down
            // instead of staying pinned on screen.
            Group {
                switch selectedTab {
                case 0:
                    HomeView(
                        onSelectItem: { pushDetail($0) },
                        onSelectProgress: { item, s, e in pushDetail(item, season: s, episode: e) },
                        onPlayNow: { activePlayback = $0 },
                        onSelectCollection: { pushCollection($0) },
                        header: { onHeaderFocused in
                            VividTopHeaderBar(
                                selectedTab: $selectedTab,
                                showHomeExtras: true,
                                onOpenAccounts: { navStack.append(.accounts) },
                                onHeaderFocused: onHeaderFocused
                            )
                        }
                    )
                    .id("home-\(api.activeProfileId)")
                case 1:
                    FavoritesView(
                        onSelectItem: { pushDetail($0) },
                        header: {
                            VividTopHeaderBar(
                                selectedTab: $selectedTab,
                                showHomeExtras: false,
                                onOpenAccounts: { navStack.append(.accounts) }
                            )
                        }
                    )
                    .id("fav-\(api.activeProfileId)")
                case 2:
                    DiscoverView(
                        onSelectItem: { pushDetail($0) },
                        header: {
                            VividTopHeaderBar(
                                selectedTab: $selectedTab,
                                showHomeExtras: false,
                                onOpenAccounts: { navStack.append(.accounts) }
                            )
                        }
                    )
                case 3:
                    VStack(spacing: 0) {
                        VividTopHeaderBar(
                            selectedTab: $selectedTab,
                            showHomeExtras: false,
                            onOpenAccounts: { navStack.append(.accounts) }
                        )
                        SearchView(onSelectItem: { pushDetail($0) })
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                default:
                    CalendarView(
                        onSelectItem: { pushDetail($0) },
                        header: {
                            VividTopHeaderBar(
                                selectedTab: $selectedTab,
                                showHomeExtras: false,
                                onOpenAccounts: { navStack.append(.accounts) }
                            )
                        }
                    )
                    .id("cal-\(api.activeProfileId)")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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

struct VividTopHeaderBar: View {
    enum FocusTarget: Hashable {
        case account
        case tab(Int)
    }

    @EnvironmentObject private var api: CompanionAPI
    @Binding var selectedTab: Int
    let showHomeExtras: Bool
    let onOpenAccounts: () -> Void
    var onHeaderFocused: (() -> Void)? = nil

    @FocusState private var headerFocus: FocusTarget?

    private let tabs: [(id: Int, title: String, icon: String)] = [
        (0, "Home", "house.fill"),
        (1, "My List", "heart.fill"),
        (2, "Discover", "sparkles"),
        (3, "Search", "magnifyingglass"),
        (4, "Calendar", "calendar"),
    ]

    var body: some View {
        HStack(alignment: .center, spacing: 18) {
            // Very top-left: 2x circular Account Switcher (Home page only)
            if showHomeExtras {
                Button {
                    onOpenAccounts()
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

            // Centered 5-tab header bar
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
            if showHomeExtras {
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
        .onChange(of: headerFocus) { oldVal, newVal in
            // When moving Up into the header bar from content below (oldVal == nil),
            // never land on the far-left Account avatar — always default to the active tab (Home).
            // Pressing Left from Home (oldVal == .tab(0)) moves to Account normally.
            if oldVal == nil && newVal == .account {
                headerFocus = .tab(selectedTab)
            }
            if newVal != nil {
                onHeaderFocused?()
            }
        }
        .padding(.horizontal, 60)
        .padding(.top, 26)
        .padding(.bottom, 10)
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
