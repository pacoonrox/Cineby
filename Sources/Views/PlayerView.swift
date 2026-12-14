import SwiftUI
import AVFoundation
import UIKit

enum PlayerRemoteEvent {
    case leftDown, leftUp
    case rightDown, rightUp
    case up, down, select, playPause, menu
}

struct PlayerView: View {
    enum ControlID: Hashable {
        case scrubber, back15, playPause, fwd15, nextEpisode, tracks, switchServer
    }

    enum CenterMenu: Equatable {
        case none, audioSubs, switchServer, nextEpisode
    }

    struct CenterMenuRow: Identifiable {
        let id: String
        let title: String
        let subtitle: String?
        let badge: String?
        let isSelected: Bool
        let action: () -> Void
    }

    @EnvironmentObject private var api: CompanionAPI
    let request: PlaybackLaunchRequest
    let onDismiss: () -> Void

    @State private var activeRequest: PlaybackLaunchRequest
    @State private var streams: [StreamOption] = []
    @State private var currentIndex = 0
    @State private var player: AVPlayer?
    @State private var isPreparing = true
    @State private var isBuffering = false
    @State private var isPlaying = false
    @State private var showHUD = true
    @State private var activeMenu: CenterMenu = .none
    @State private var menuIndex: Int = 0
    @State private var isAutoServer = true
    @State private var statusText = "Preparing playback…"
    @State private var errorText: String?

    @State private var currentTime: Double = 0
    @State private var duration: Double = 0
    @State private var scrubPreviewTime: Double?
    @State private var scrubStreak: Int = 0
    @State private var lastScrubTapDate: Date = .distantPast
    @State private var holdScrubTask: Task<Void, Never>?
    @State private var scrubCommitTask: Task<Void, Never>?

    @State private var audioOptions: [AVMediaSelectionOption] = []
    @State private var subtitleOptions: [AVMediaSelectionOption] = []
    @State private var selectedAudioName = "Default"
    @State private var selectedSubtitleName = "Off"

    @State private var activeControl: ControlID = .scrubber

    // Auto-Play Next Episode & "Are You Still Watching?" guard (5 episodes or 3 hours continuous)
    @State private var continuousEpisodesPlayed = 0
    @State private var continuousSessionStart = Date()
    @State private var autoplayCountdown: Int? = nil
    @State private var autoplayDismissed = false
    @State private var showStillWatchingPrompt = false
    @State private var autoplayTask: Task<Void, Never>?
    @State private var endObserver: NSObjectProtocol?

    @State private var heartbeatTask: Task<Void, Never>?
    @State private var hudHideTask: Task<Void, Never>?
    @State private var probeGuardTask: Task<Void, Never>?
    @State private var stallGuardTask: Task<Void, Never>?
    @State private var timeObserver: Any?
    @State private var statusObserver: NSKeyValueObservation?
    @State private var timeControlObserver: NSKeyValueObservation?
    @State private var lastKnownPosition: Double = 0

    init(request: PlaybackLaunchRequest, onDismiss: @escaping () -> Void) {
        self.request = request
        self.onDismiss = onDismiss
        _activeRequest = State(initialValue: request)
    }

    private var activeServerLabel: String {
        guard currentIndex < streams.count else { return "" }
        let s = streams[currentIndex]
        let srv = s.server ?? "Server \(currentIndex + 1)"
        let q = s.quality ?? "Auto"
        return "\(srv) · \(q)"
    }

    private var displayedTime: Double {
        scrubPreviewTime ?? currentTime
    }

    private var visibleControls: [ControlID] {
        var list: [ControlID] = [.back15, .playPause, .fwd15]
        if activeRequest.mediaType == "series" { list.append(.nextEpisode) }
        if !audioOptions.isEmpty || !subtitleOptions.isEmpty { list.append(.tracks) }
        if streams.count > 1 { list.append(.switchServer) }
        return list
    }

    private var isCapturingHardwareRemote: Bool {
        !isPreparing && errorText == nil && !showStillWatchingPrompt
    }

    private var currentMenuTitle: String {
        switch activeMenu {
        case .audioSubs: return "Audio & Subtitles"
        case .switchServer: return "Switch Server"
        case .nextEpisode: return "Episodes"
        case .none: return ""
        }
    }

    private var currentMenuRows: [CenterMenuRow] {
        switch activeMenu {
        case .none:
            return []
        case .switchServer:
            var rows: [CenterMenuRow] = []
            let topStream = streams.first
            let topLabel = [topStream?.server, topStream?.quality].compactMap { $0 }.joined(separator: " · ")
            rows.append(CenterMenuRow(
                id: "srv-auto",
                title: "Automatic (Best Available)",
                subtitle: topLabel.isEmpty ? "Automatically selects highest-priority stream" : "Best right now: \(topLabel)",
                badge: "AUTO",
                isSelected: isAutoServer,
                action: {
                    isAutoServer = true
                    if currentIndex != 0 {
                        currentIndex = 0
                        loadStream(at: 0)
                    }
                }
            ))
            for (idx, opt) in streams.enumerated() {
                let srvName = opt.server ?? "Server \(idx + 1)"
                let q = opt.quality ?? "Auto"
                rows.append(CenterMenuRow(
                    id: "srv-\(idx)-\(opt.url)",
                    title: srvName,
                    subtitle: opt.title,
                    badge: q,
                    isSelected: !isAutoServer && currentIndex == idx,
                    action: {
                        isAutoServer = false
                        if currentIndex != idx {
                            currentIndex = idx
                            loadStream(at: idx)
                        }
                    }
                ))
            }
            return rows
        case .audioSubs:
            var rows: [CenterMenuRow] = []
            for opt in audioOptions {
                rows.append(CenterMenuRow(
                    id: "aud-\(opt.displayName)",
                    title: opt.displayName,
                    subtitle: "Audio Track",
                    badge: "AUDIO",
                    isSelected: opt.displayName == selectedAudioName,
                    action: { selectAudio(opt) }
                ))
            }
            rows.append(CenterMenuRow(
                id: "sub-off",
                title: "Subtitles Off",
                subtitle: "Subtitles",
                badge: "SUB",
                isSelected: selectedSubtitleName == "Off",
                action: { selectSubtitle(nil) }
            ))
            for opt in subtitleOptions {
                rows.append(CenterMenuRow(
                    id: "sub-\(opt.displayName)",
                    title: opt.displayName,
                    subtitle: "Subtitle Track",
                    badge: "SUB",
                    isSelected: opt.displayName == selectedSubtitleName,
                    action: { selectSubtitle(opt) }
                ))
            }
            return rows
        case .nextEpisode:
            return [
                CenterMenuRow(
                    id: "ep-next",
                    title: "Play Next Episode (\(nextEpisodeCodeLabel))",
                    subtitle: activeRequest.title,
                    badge: "NEXT",
                    isSelected: false,
                    action: {
                        activeMenu = .none
                        playNextEpisode(isAutoplay: false)
                    }
                ),
                CenterMenuRow(
                    id: "ep-restart",
                    title: "Restart Current Episode",
                    subtitle: activeRequest.episodeTitle ?? activeRequest.title,
                    badge: "0:00",
                    isSelected: false,
                    action: {
                        activeMenu = .none
                        seekToAbsolute(0)
                    }
                ),
            ]
        }
    }

    private var nextEpisodeCodeLabel: String {
        let nextS = activeRequest.nextSeason ?? activeRequest.season ?? 1
        let nextE = activeRequest.nextEpisode ?? ((activeRequest.episode ?? 1) + 1)
        return String(format: "S%02dE%02d", nextS, nextE)
    }

    private var shouldAskStillWatching: Bool {
        continuousEpisodesPlayed >= 5 || Date().timeIntervalSince(continuousSessionStart) >= 3 * 3600
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Hardware UIKit AVPlayerLayer + Siri Remote responder (pressesBegan/pressesEnded/swipes)
            // Captures 100% of Apple TV remote presses reliably with ZERO white focus overlay!
            RemotePlayerHost(
                player: player,
                isCapturingRemote: isCapturingHardwareRemote,
                onRemoteEvent: handleRemoteEvent
            )
            .ignoresSafeArea()

            // Minimal buffering pill
            if isPreparing || isBuffering {
                VStack(spacing: 14) {
                    ProgressView()
                        .scaleEffect(1.2)
                    Text(statusText)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .padding(.horizontal, 34)
                .padding(.vertical, 22)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }

            // Error state only shown after ALL servers genuinely fail
            if let errorText, !isPreparing {
                VStack(spacing: 20) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(.yellow)
                    Text(errorText)
                        .font(.title3.bold())
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 700)
                    HStack(spacing: 18) {
                        Button("Try Again") { Task { await startPlaybackFlow(for: activeRequest) } }
                            .buttonStyle(.borderedProminent)
                            .tint(Color(red: 0.90, green: 0.08, blue: 0.14))
                        Button("Close", action: stopAndDismiss)
                            .buttonStyle(.bordered)
                    }
                }
                .padding(36)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            }

            // "Are You Still Watching?" overlay (triggered after 5 continuous episodes or 3 continuous hours)
            if showStillWatchingPrompt {
                ZStack {
                    Color.black.opacity(0.75).ignoresSafeArea()
                    VStack(spacing: 24) {
                        Image(systemName: "tv.and.mediabox")
                            .font(.system(size: 52))
                            .foregroundStyle(.white)
                        Text("Are you still watching?")
                            .font(.system(size: 40, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("Up Next: \(activeRequest.title) · \(nextEpisodeCodeLabel)")
                            .font(.callout)
                            .foregroundStyle(.white.opacity(0.75))
                        HStack(spacing: 20) {
                            Button("Yes, Continue Watching") {
                                showStillWatchingPrompt = false
                                continuousEpisodesPlayed = 0
                                continuousSessionStart = Date()
                                playNextEpisode(isAutoplay: false)
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: true))

                            Button("Back to Details") {
                                showStillWatchingPrompt = false
                                stopAndDismiss()
                            }
                            .buttonStyle(VividPillButtonStyle(isSelected: false))
                        }
                        .padding(.top, 8)
                    }
                    .padding(48)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                }
            }

            // Sleek bottom-right Auto-Play "Up Next" countdown card
            if let countdown = autoplayCountdown, !showStillWatchingPrompt, !isPreparing, errorText == nil {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        VStack(alignment: .leading, spacing: 10) {
                            Text("UP NEXT IN \(countdown)s")
                                .font(.caption.weight(.heavy))
                                .tracking(1.4)
                                .foregroundStyle(.white.opacity(0.75))
                            Text("\(activeRequest.title) · \(nextEpisodeCodeLabel)")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("Press Select to play now  ·  Back to cancel")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.65))
                        }
                        .padding(.horizontal, 26)
                        .padding(.vertical, 20)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.32), lineWidth: 1.5)
                        )
                        .padding(.trailing, 68)
                        .padding(.bottom, showHUD ? 190 : 60)
                    }
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }

            // Centered translucent glass menu overlay (video keeps playing live behind it!)
            if activeMenu != .none && !isPreparing && errorText == nil {
                let rows = currentMenuRows
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text(currentMenuTitle)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("▲ ▼ Choose   Select   Back to close")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.62))
                    }

                    ScrollViewReader { proxy in
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: 10) {
                                ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
                                    let isHighlighted = (idx == menuIndex)
                                    HStack(spacing: 14) {
                                        Image(systemName: row.isSelected ? "checkmark.circle.fill" : "circle")
                                            .font(.callout.weight(.semibold))
                                            .foregroundStyle(isHighlighted ? Color(red: 0.06, green: 0.07, blue: 0.10) : (row.isSelected ? .white : .white.opacity(0.35)))

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(row.title)
                                                .font(.callout.weight(.semibold))
                                                .foregroundStyle(isHighlighted ? Color(red: 0.06, green: 0.07, blue: 0.10) : .white)
                                                .lineLimit(1)
                                            if let sub = row.subtitle, !sub.isEmpty {
                                                Text(sub)
                                                    .font(.caption2)
                                                    .foregroundStyle(isHighlighted ? Color(red: 0.16, green: 0.18, blue: 0.24) : .white.opacity(0.65))
                                                    .lineLimit(1)
                                            }
                                        }

                                        Spacer()

                                        if let badge = row.badge {
                                            Text(badge)
                                                .font(.caption2.weight(.heavy))
                                                .foregroundStyle(isHighlighted ? .white : .white.opacity(0.9))
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 4)
                                                .background(
                                                    isHighlighted ? Color(red: 0.08, green: 0.10, blue: 0.16) : Color.white.opacity(0.16),
                                                    in: Capsule()
                                                )
                                        }
                                    }
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 13)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(isHighlighted ? Color.white : Color.white.opacity(0.08))
                                    )
                                    .id(idx)
                                }
                            }
                        }
                        .frame(maxHeight: 420)
                        .onChange(of: menuIndex) { _, newIdx in
                            withAnimation(.easeOut(duration: 0.15)) {
                                proxy.scrollTo(newIdx, anchor: .center)
                            }
                        }
                    }
                }
                .padding(32)
                .frame(width: 760)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.24), lineWidth: 1.5)
                )
                .shadow(color: .black.opacity(0.65), radius: 32, y: 14)
                .allowsHitTesting(false)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

            // Polished Vivid HUD overlay driven directly by hardware remote events
            if showHUD && !isPreparing && errorText == nil {
                VStack {
                    // Top bar
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(activeRequest.title)
                                .font(.title3.bold())
                            if let s = activeRequest.season, let e = activeRequest.episode {
                                let epLine = String(format: "S%02d · E%02d", s, e)
                                Text(activeRequest.episodeTitle.map { "\(epLine) — \($0)" } ?? epLine)
                                    .font(.callout)
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                        }

                        Spacer()

                        if !activeServerLabel.isEmpty {
                            Text(activeServerLabel)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Color.white.opacity(0.14), in: Capsule())
                        }
                    }
                    .padding(.horizontal, 68)
                    .padding(.top, 46)
                    .padding(.bottom, 30)
                    .background(
                        LinearGradient(
                            colors: [.black.opacity(0.78), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    Spacer()

                    // Bottom Scrubber & Controls bar
                    VStack(spacing: 20) {
                        let isScrubberFocused = (activeControl == .scrubber)
                        let activeTime = displayedTime
                        let pct = duration > 0 ? min(1, max(0, activeTime / duration)) : 0

                        VStack(spacing: 8) {
                            GeometryReader { geo in
                                let thumbX = max(0, min(geo.size.width, geo.size.width * pct))
                                ZStack(alignment: .leading) {
                                    if isScrubberFocused {
                                        Text(formatTime(activeTime))
                                            .font(.caption.monospacedDigit().weight(.bold))
                                            .foregroundStyle(.black)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 4)
                                            .background(.white, in: Capsule())
                                            .shadow(color: .black.opacity(0.5), radius: 6)
                                            .position(
                                                x: min(max(40, thumbX), max(40, geo.size.width - 40)),
                                                y: -16
                                            )
                                    }

                                    Capsule()
                                        .fill(Color.white.opacity(isScrubberFocused ? 0.34 : 0.22))
                                        .frame(height: isScrubberFocused ? 10 : 6)

                                    Capsule()
                                        .fill(Color.white.opacity(0.92))
                                        .frame(width: max(0, thumbX), height: isScrubberFocused ? 10 : 6)

                                    Circle()
                                        .fill(.white)
                                        .frame(
                                            width: isScrubberFocused ? 22 : 14,
                                            height: isScrubberFocused ? 22 : 14
                                        )
                                        .shadow(
                                            color: .black.opacity(isScrubberFocused ? 0.6 : 0.3),
                                            radius: isScrubberFocused ? 8 : 3
                                        )
                                        .offset(x: max(0, thumbX - (isScrubberFocused ? 11 : 7)))
                                }
                                .frame(maxHeight: .infinity, alignment: .center)
                            }
                            .frame(height: 26)
                            .padding(.top, 26)

                            HStack {
                                Text(formatTime(activeTime))
                                    .font(.caption.monospacedDigit().weight(isScrubberFocused ? .bold : .regular))
                                    .foregroundStyle(.white.opacity(isScrubberFocused ? 1.0 : 0.85))
                                Spacer()
                                Text(isScrubberFocused ? "◀ ▶ Scrub (±15s)   ▼ Controls   ▲ Hide" : "▲ Timeline   ◀ ▶ Navigate   Select")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.65))
                                Spacer()
                                Text(duration > 0 ? "-\(formatTime(max(0, duration - activeTime)))" : "--:--")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.72))
                            }
                        }
                        .animation(.easeOut(duration: 0.14), value: isScrubberFocused)

                        // Transport & utility buttons (visually highlighted by activeControl)
                        HStack(spacing: 18) {
                            hudPill(
                                id: .back15,
                                icon: "gobackward.15",
                                title: "15s"
                            )

                            hudPill(
                                id: .playPause,
                                icon: isPlaying ? "pause.fill" : "play.fill",
                                title: isPlaying ? "Pause" : "Play",
                                isPrimary: true
                            )

                            hudPill(
                                id: .fwd15,
                                icon: "goforward.15",
                                title: "15s"
                            )

                            Spacer()

                            if activeRequest.mediaType == "series" {
                                hudPill(
                                    id: .nextEpisode,
                                    icon: "forward.end.fill",
                                    title: "Next Episode"
                                )
                            }

                            if !audioOptions.isEmpty || !subtitleOptions.isEmpty {
                                hudPill(
                                    id: .tracks,
                                    icon: "captions.bubble.fill",
                                    title: "Audio & Subs"
                                )
                            }

                            if streams.count > 1 {
                                hudPill(
                                    id: .switchServer,
                                    icon: "arrow.triangle.2.circlepath",
                                    title: "Switch Server"
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 68)
                    .padding(.top, 36)
                    .padding(.bottom, 48)
                    .background(
                        LinearGradient(
                            colors: [.clear, .black.opacity(0.86)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .onExitCommand {
            if activeMenu != .none {
                withAnimation(.easeOut(duration: 0.18)) { activeMenu = .none }
                scheduleHUDAutoHide()
            } else if showHUD && errorText == nil && !isPreparing {
                hideHUD()
            } else {
                stopAndDismiss()
            }
        }
        .task { await startPlaybackFlow(for: activeRequest) }
        .onDisappear { cleanup(sendFinalPulse: true) }
    }

    @ViewBuilder
    private func hudPill(id: ControlID, icon: String, title: String, isPrimary: Bool = false) -> some View {
        let isHighlighted = (activeControl == id)
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.callout.weight(.bold))
            Text(title)
                .font(.callout.weight(.semibold))
        }
        .foregroundStyle(isHighlighted ? Color(red: 0.05, green: 0.06, blue: 0.10) : Color.white)
        .padding(.horizontal, isPrimary ? 24 : 18)
        .padding(.vertical, 12)
        .background(
            Group {
                if isHighlighted {
                    Capsule().fill(Color.white)
                } else if isPrimary {
                    Capsule().fill(Color.white.opacity(0.28))
                } else {
                    Capsule().fill(Color.white.opacity(0.14))
                }
            }
        )
        .overlay(
            Capsule().strokeBorder(
                isHighlighted ? Color.white : Color.white.opacity(0.24),
                lineWidth: isHighlighted ? 2 : 1
            )
        )
        .shadow(color: .black.opacity(isHighlighted ? 0.55 : 0.2), radius: isHighlighted ? 14 : 4, y: isHighlighted ? 6 : 2)
        .scaleEffect(isHighlighted ? 1.08 : 1.0)
        .animation(.spring(response: 0.2, dampingFraction: 0.78), value: isHighlighted)
    }

    // MARK: - Hardware Remote Event State Machine

    private func handleRemoteEvent(_ event: PlayerRemoteEvent) {
        // Any active user remote interaction confirms the viewer is still present
        continuousEpisodesPlayed = 0
        continuousSessionStart = Date()

        // When a centered transparent menu is open, route Up/Down/Select/Back to the menu
        // while keeping the video playing live behind it!
        if activeMenu != .none {
            let count = currentMenuRows.count
            switch event {
            case .up:
                if count > 0 { menuIndex = max(0, menuIndex - 1) }
            case .down:
                if count > 0 { menuIndex = min(count - 1, menuIndex + 1) }
            case .select:
                if menuIndex >= 0 && menuIndex < count {
                    currentMenuRows[menuIndex].action()
                }
            case .menu:
                withAnimation(.easeOut(duration: 0.18)) { activeMenu = .none }
                scheduleHUDAutoHide()
            case .playPause:
                togglePlayPause()
            default:
                break
            }
            return
        }

        switch event {
        case .playPause:
            togglePlayPause()
            revealHUD(focus: .scrubber)

        case .menu:
            if autoplayCountdown != nil {
                cancelAutoplayCountdown(markDismissed: true)
            } else if showHUD {
                hideHUD()
            } else {
                stopAndDismiss()
            }

        case .leftDown:
            if !showHUD {
                revealHUD(focus: .scrubber)
                beginScrubHold(direction: -1)
            } else if activeControl == .scrubber {
                beginScrubHold(direction: -1)
            } else {
                moveControlHorizontal(-1)
            }

        case .leftUp:
            endScrubHold()

        case .rightDown:
            if !showHUD {
                revealHUD(focus: .scrubber)
                beginScrubHold(direction: 1)
            } else if activeControl == .scrubber {
                beginScrubHold(direction: 1)
            } else {
                moveControlHorizontal(1)
            }

        case .rightUp:
            endScrubHold()

        case .down:
            if !showHUD {
                revealHUD(focus: .playPause)
            } else if activeControl == .scrubber {
                commitPendingScrub()
                activeControl = .playPause
                scheduleHUDAutoHide()
            }

        case .up:
            if !showHUD {
                revealHUD(focus: .scrubber)
            } else if activeControl == .scrubber {
                hideHUD()
            } else {
                activeControl = .scrubber
                scheduleHUDAutoHide()
            }

        case .select:
            if autoplayCountdown != nil && !showHUD {
                cancelAutoplayCountdown(markDismissed: false)
                playNextEpisode(isAutoplay: false)
            } else if !showHUD {
                revealHUD(focus: .scrubber)
            } else {
                activateCurrentControl()
            }
        }
    }

    private func moveControlHorizontal(_ delta: Int) {
        let list = visibleControls
        guard let idx = list.firstIndex(of: activeControl) else {
            activeControl = .playPause
            scheduleHUDAutoHide()
            return
        }
        let next = max(0, min(list.count - 1, idx + delta))
        activeControl = list[next]
        scheduleHUDAutoHide()
    }

    private func activateCurrentControl() {
        switch activeControl {
        case .scrubber:
            if scrubPreviewTime != nil {
                commitPendingScrub()
            } else {
                togglePlayPause()
            }
        case .back15:
            seekBy(-15)
        case .playPause:
            togglePlayPause()
        case .fwd15:
            seekBy(15)
        case .nextEpisode:
            openCenterMenu(.nextEpisode)
        case .tracks:
            openCenterMenu(.audioSubs)
        case .switchServer:
            openCenterMenu(.switchServer)
        }
    }

    private func openCenterMenu(_ menu: CenterMenu) {
        // Ensure video keeps playing when opening Audio & Subs, Switch Server, or Next Episode
        if let p = player, p.rate == 0 {
            p.play()
            isPlaying = true
            emitHeartbeat(state: "playing")
        }
        hudHideTask?.cancel()
        menuIndex = 0
        withAnimation(.easeOut(duration: 0.18)) {
            activeMenu = menu
        }
    }

    private func seekToAbsolute(_ target: Double) {
        guard let player else { return }
        currentTime = target
        lastKnownPosition = target
        player.seek(
            to: CMTime(seconds: target, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
        scheduleHUDAutoHide()
    }

    private func beginScrubHold(direction: Double) {
        holdScrubTask?.cancel()
        scrubCommitTask?.cancel()
        let now = Date()
        if now.timeIntervalSince(lastScrubTapDate) < 0.45 {
            scrubStreak = min(scrubStreak + 1, 20)
        } else {
            scrubStreak = 0
        }
        lastScrubTapDate = now
        stepScrubOnce(direction: direction)

        // If button stays held down, smoothly scrub forward/backward at ramping speed
        holdScrubTask = Task {
            try? await Task.sleep(for: .milliseconds(360))
            while !Task.isCancelled {
                scrubStreak = min(scrubStreak + 1, 20)
                lastScrubTapDate = Date()
                stepScrubOnce(direction: direction)
                try? await Task.sleep(for: .milliseconds(160))
            }
        }
    }

    private func endScrubHold() {
        holdScrubTask?.cancel()
        holdScrubTask = nil
        // Debounce 650ms after release so rapid taps accumulate into ONE clean seek
        // instead of flushing AVPlayer's 4K buffer on every single tap! (Press Select to jump immediately.)
        if scrubPreviewTime != nil {
            scrubCommitTask?.cancel()
            scrubCommitTask = Task {
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled, holdScrubTask == nil else { return }
                commitPendingScrub()
            }
        }
    }

    private func stepScrubOnce(direction: Double) {
        let step: Double
        switch scrubStreak {
        case 0...4: step = 15
        case 5...9: step = 30
        default: step = 60
        }
        let base = scrubPreviewTime ?? currentTime
        let maxTime = duration > 0 ? max(0, duration - 1) : max(0, base + step)
        let target = max(0, min(maxTime, base + direction * step))
        scrubPreviewTime = target
        scheduleHUDAutoHide()

        // Fallback commit timer for swipe gestures that don't emit a separate keyUp
        scrubCommitTask?.cancel()
        scrubCommitTask = Task {
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled, holdScrubTask == nil else { return }
            commitPendingScrub()
        }
    }

    private func commitPendingScrub() {
        scrubCommitTask?.cancel()
        scrubCommitTask = nil
        guard let target = scrubPreviewTime, let player else { return }
        scrubPreviewTime = nil
        scrubStreak = 0
        currentTime = target
        lastKnownPosition = target
        player.seek(
            to: CMTime(seconds: target, preferredTimescale: 600),
            toleranceBefore: CMTime(seconds: 0.15, preferredTimescale: 600),
            toleranceAfter: CMTime(seconds: 0.15, preferredTimescale: 600)
        )
        scheduleHUDAutoHide()
    }

    // MARK: - Playback Pipeline

    private func startPlaybackFlow(for req: PlaybackLaunchRequest) async {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        cleanup(sendFinalPulse: false)
        isPreparing = true
        isBuffering = false
        errorText = nil
        statusText = "Finding best stream…"
        currentTime = 0
        duration = 0

        var fetched: PlayResponse?
        var lastError: Error?

        for attempt in 1...2 {
            do {
                let resp = try await api.fetchPlayableStreams(
                    type: req.mediaType,
                    id: req.contentId,
                    season: req.season,
                    episode: req.episode
                )
                if !resp.streams.isEmpty {
                    fetched = resp
                    break
                }
                fetched = resp
            } catch {
                lastError = error
            }
            if attempt == 1 {
                statusText = "Checking backup servers…"
                try? await Task.sleep(for: .milliseconds(1200))
                guard !Task.isCancelled else { return }
            }
        }

        guard let resp = fetched else {
            isPreparing = false
            errorText = lastError != nil ? "Unable to connect to stream server." : "No playable streams are available for this title right now."
            return
        }

        streams = resp.streams
        lastKnownPosition = req.startFromBeginning ? 0 : resp.resumePositionSec
        guard !streams.isEmpty else {
            isPreparing = false
            errorText = "No playable streams are available for this title right now."
            return
        }
        currentIndex = 0
        loadStream(at: 0)
    }

    private func loadStream(at index: Int, capBitrate: Double? = nil) {
        probeGuardTask?.cancel()
        stallGuardTask?.cancel()
        guard index < streams.count else {
            isPreparing = false
            isBuffering = false
            errorText = "Unable to play this title on available servers."
            player = nil
            return
        }

        let option = streams[index]
        guard let url = URL(string: option.url) else {
            failoverToNext(failedUrl: option.url)
            return
        }

        isPreparing = true
        statusText = "Connecting to \(option.server ?? "Server \(index + 1)")…"

        var options: [String: Any] = [:]
        if let headers = option.headers, !headers.isEmpty {
            options["AVURLAssetHTTPHeaderFieldsKey"] = headers
        }
        let asset = AVURLAsset(url: url, options: options)
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 15
        item.canUseNetworkResourcesForLiveStreamingWhilePaused = true
        if let capBitrate {
            item.preferredPeakBitRate = capBitrate
        }

        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.automaticallyWaitsToMinimizeStalling = true

        if let existingEnd = endObserver {
            NotificationCenter.default.removeObserver(existingEnd)
            endObserver = nil
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { _ in
            Task { @MainActor in
                handleEpisodeReachedEnd()
            }
        }

        probeGuardTask = Task {
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            if isPreparing && item.status != .readyToPlay {
                failoverToNext(failedUrl: option.directUrl ?? option.url)
            }
        }

        statusObserver?.invalidate()
        statusObserver = item.observe(\.status, options: [.new]) { observedItem, _ in
            Task { @MainActor in
                switch observedItem.status {
                case .readyToPlay:
                    probeGuardTask?.cancel()
                    isPreparing = false
                    isBuffering = false
                    let dur = observedItem.duration.seconds
                    if dur.isFinite && dur > 0 { duration = dur }
                    if lastKnownPosition > 5 && (duration == 0 || lastKnownPosition < duration - 10) {
                        await avPlayer.seek(
                            to: CMTime(seconds: lastKnownPosition, preferredTimescale: 600),
                            toleranceBefore: .zero,
                            toleranceAfter: .zero
                        )
                    }
                    avPlayer.play()
                    isPlaying = true
                    loadMediaTracks(from: asset, item: observedItem)
                    attachTimeObserver(to: avPlayer)
                    startHeartbeatLoop()
                    revealHUD(focus: .scrubber)
                case .failed:
                    probeGuardTask?.cancel()
                    failoverToNext(failedUrl: option.directUrl ?? option.url)
                default:
                    break
                }
            }
        }

        timeControlObserver?.invalidate()
        timeControlObserver = avPlayer.observe(\.timeControlStatus, options: [.new]) { p, _ in
            Task { @MainActor in
                switch p.timeControlStatus {
                case .playing:
                    isPlaying = true
                    isBuffering = false
                    stallGuardTask?.cancel()
                case .paused:
                    isPlaying = false
                    isBuffering = false
                    stallGuardTask?.cancel()
                case .waitingToPlayAtSpecifiedRate:
                    if !isPreparing {
                        isBuffering = true
                        statusText = "Buffering…"
                        stallGuardTask?.cancel()
                        stallGuardTask = Task {
                            try? await Task.sleep(for: .seconds(7))
                            guard !Task.isCancelled, p.timeControlStatus == .waitingToPlayAtSpecifiedRate else { return }
                            if item.preferredPeakBitRate == 0 || item.preferredPeakBitRate > 7_000_000 {
                                item.preferredPeakBitRate = 6_500_000
                                statusText = "Adjusting quality for smooth playback…"
                            } else {
                                failoverToNext(failedUrl: option.directUrl ?? option.url)
                            }
                        }
                    }
                @unknown default:
                    break
                }
            }
        }

        player = avPlayer
    }

    private func loadMediaTracks(from asset: AVAsset, item: AVPlayerItem) {
        Task {
            if let audioGroup = try? await asset.loadMediaSelectionGroup(for: .audible) {
                audioOptions = audioGroup.options
                if let current = item.currentMediaSelection.selectedMediaOption(in: audioGroup) {
                    selectedAudioName = current.displayName
                }
            }
            if let subGroup = try? await asset.loadMediaSelectionGroup(for: .legible) {
                subtitleOptions = subGroup.options
                if let current = item.currentMediaSelection.selectedMediaOption(in: subGroup) {
                    selectedSubtitleName = current.displayName
                } else {
                    selectedSubtitleName = "Off"
                }
            }
        }
    }

    private func selectAudio(_ option: AVMediaSelectionOption) {
        guard let item = player?.currentItem else { return }
        Task {
            if let group = try? await item.asset.loadMediaSelectionGroup(for: .audible) {
                item.select(option, in: group)
                selectedAudioName = option.displayName
            }
        }
    }

    private func selectSubtitle(_ option: AVMediaSelectionOption?) {
        guard let item = player?.currentItem else { return }
        Task {
            if let group = try? await item.asset.loadMediaSelectionGroup(for: .legible) {
                item.select(option, in: group)
                selectedSubtitleName = option?.displayName ?? "Off"
            }
        }
    }

    private func attachTimeObserver(to avPlayer: AVPlayer) {
        if let obs = timeObserver {
            avPlayer.removeTimeObserver(obs)
            timeObserver = nil
        }
        timeObserver = avPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { time in
            Task { @MainActor in
                let sec = time.seconds
                if sec.isFinite && sec >= 0 {
                    currentTime = sec
                    lastKnownPosition = sec
                }
                if let d = avPlayer.currentItem?.duration.seconds, d.isFinite && d > 0 {
                    duration = d
                    // Start sleek 10s Up Next countdown near the end of TV episodes when Auto-Play is enabled
                    if activeRequest.mediaType == "series",
                       api.autoplayEnabled,
                       !autoplayDismissed,
                       autoplayCountdown == nil,
                       !showStillWatchingPrompt,
                       d > 120,
                       (d - sec) <= 20,
                       (d - sec) > 1 {
                        if !shouldAskStillWatching {
                            startAutoplayCountdown()
                        }
                    }
                }
            }
        }
    }

    private func togglePlayPause() {
        guard let player else { return }
        if player.rate > 0 {
            player.pause()
            isPlaying = false
            emitHeartbeat(state: "paused")
        } else {
            player.play()
            isPlaying = true
            emitHeartbeat(state: "playing")
        }
        scheduleHUDAutoHide()
    }

    private func seekBy(_ delta: Double) {
        guard let player else { return }
        let target = max(0, min(duration > 0 ? duration - 1 : currentTime + delta, currentTime + delta))
        currentTime = target
        lastKnownPosition = target
        player.seek(
            to: CMTime(seconds: target, preferredTimescale: 600),
            toleranceBefore: CMTime(seconds: 0.5, preferredTimescale: 600),
            toleranceAfter: CMTime(seconds: 0.5, preferredTimescale: 600)
        )
        scheduleHUDAutoHide()
    }

    private func switchToNextServerManually() {
        guard streams.count > 1 else { return }
        let nextIdx = (currentIndex + 1) % streams.count
        currentIndex = nextIdx
        loadStream(at: nextIdx)
    }

    private func handleEpisodeReachedEnd() {
        guard activeRequest.mediaType == "series", api.autoplayEnabled else { return }
        if shouldAskStillWatching {
            cancelAutoplayCountdown(markDismissed: false)
            player?.pause()
            isPlaying = false
            showHUD = false
            showStillWatchingPrompt = true
        } else {
            cancelAutoplayCountdown(markDismissed: false)
            playNextEpisode(isAutoplay: true)
        }
    }

    private func startAutoplayCountdown() {
        autoplayTask?.cancel()
        autoplayCountdown = 10
        autoplayTask = Task {
            for remaining in stride(from: 10, through: 1, by: -1) {
                guard !Task.isCancelled else { return }
                autoplayCountdown = remaining
                try? await Task.sleep(for: .seconds(1))
            }
            guard !Task.isCancelled else { return }
            autoplayCountdown = nil
            if shouldAskStillWatching {
                player?.pause()
                isPlaying = false
                showHUD = false
                showStillWatchingPrompt = true
            } else {
                playNextEpisode(isAutoplay: true)
            }
        }
    }

    private func cancelAutoplayCountdown(markDismissed: Bool) {
        autoplayTask?.cancel()
        autoplayTask = nil
        autoplayCountdown = nil
        if markDismissed { autoplayDismissed = true }
    }

    private func playNextEpisode(isAutoplay: Bool = false) {
        guard activeRequest.mediaType == "series" else { return }
        cancelAutoplayCountdown(markDismissed: false)
        autoplayDismissed = false
        if isAutoplay {
            continuousEpisodesPlayed += 1
        } else {
            continuousEpisodesPlayed = 0
            continuousSessionStart = Date()
        }
        emitHeartbeat(state: "stopped")
        let nextS = activeRequest.nextSeason ?? activeRequest.season ?? 1
        let nextE = activeRequest.nextEpisode ?? ((activeRequest.episode ?? 1) + 1)
        let nextReq = PlaybackLaunchRequest(
            contentId: activeRequest.contentId,
            mediaType: "series",
            title: activeRequest.title,
            poster: activeRequest.poster,
            season: nextS,
            episode: nextE,
            episodeTitle: nil,
            nextSeason: nextS,
            nextEpisode: nextE + 1
        )
        activeRequest = nextReq
        Task { await startPlaybackFlow(for: nextReq) }
    }

    private func failoverToNext(failedUrl: String) {
        api.reportStreamFailure(url: failedUrl)
        currentIndex += 1
        loadStream(at: currentIndex)
    }

    private func revealHUD(focus target: ControlID = .scrubber) {
        activeControl = target
        withAnimation(.easeInOut(duration: 0.2)) { showHUD = true }
        scheduleHUDAutoHide()
    }

    private func hideHUD() {
        holdScrubTask?.cancel()
        holdScrubTask = nil
        commitPendingScrub()
        hudHideTask?.cancel()
        withAnimation(.easeOut(duration: 0.22)) { showHUD = false }
    }

    private func scheduleHUDAutoHide() {
        hudHideTask?.cancel()
        hudHideTask = Task {
            try? await Task.sleep(for: .seconds(5.0))
            guard !Task.isCancelled, isPlaying, activeMenu == .none, holdScrubTask == nil else { return }
            hideHUD()
        }
    }

    private func startHeartbeatLoop() {
        heartbeatTask?.cancel()
        heartbeatTask = Task {
            while !Task.isCancelled {
                emitHeartbeat(state: isPlaying ? "playing" : "paused")
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private func emitHeartbeat(state: String) {
        api.sendHeartbeat(
            contentId: activeRequest.contentId,
            contentType: activeRequest.mediaType,
            title: activeRequest.title,
            poster: activeRequest.poster,
            season: activeRequest.season,
            episode: activeRequest.episode,
            episodeTitle: activeRequest.episodeTitle,
            nextSeason: activeRequest.nextSeason,
            nextEpisode: activeRequest.nextEpisode,
            positionSec: lastKnownPosition,
            durationSec: duration,
            state: state
        )
    }

    private func stopAndDismiss() {
        cleanup(sendFinalPulse: true)
        onDismiss()
    }

    private func cleanup(sendFinalPulse: Bool) {
        if sendFinalPulse && lastKnownPosition > 0 {
            emitHeartbeat(state: "stopped")
        }
        heartbeatTask?.cancel()
        hudHideTask?.cancel()
        probeGuardTask?.cancel()
        stallGuardTask?.cancel()
        holdScrubTask?.cancel()
        scrubCommitTask?.cancel()
        autoplayTask?.cancel()
        autoplayTask = nil
        autoplayCountdown = nil
        scrubPreviewTime = nil
        if let obs = endObserver {
            NotificationCenter.default.removeObserver(obs)
            endObserver = nil
        }
        if let obs = timeObserver, let p = player {
            p.removeTimeObserver(obs)
        }
        timeObserver = nil
        statusObserver?.invalidate()
        statusObserver = nil
        timeControlObserver?.invalidate()
        timeControlObserver = nil
        player?.pause()
        player = nil
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

private struct TrackSelectionSheet: View {
    let audioOptions: [AVMediaSelectionOption]
    let subtitleOptions: [AVMediaSelectionOption]
    let selectedAudioName: String
    let selectedSubtitleName: String
    let onSelectAudio: (AVMediaSelectionOption) -> Void
    let onSelectSubtitle: (AVMediaSelectionOption?) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if !audioOptions.isEmpty {
                    Section("Audio") {
                        ForEach(audioOptions, id: \.displayName) { opt in
                            Button {
                                onSelectAudio(opt)
                                dismiss()
                            } label: {
                                HStack {
                                    Text(opt.displayName)
                                    Spacer()
                                    if opt.displayName == selectedAudioName {
                                        Image(systemName: "checkmark").foregroundStyle(.red)
                                    }
                                }
                            }
                        }
                    }
                }

                Section("Subtitles") {
                    Button {
                        onSelectSubtitle(nil)
                        dismiss()
                    } label: {
                        HStack {
                            Text("Off")
                            Spacer()
                            if selectedSubtitleName == "Off" {
                                Image(systemName: "checkmark").foregroundStyle(.red)
                            }
                        }
                    }

                    ForEach(subtitleOptions, id: \.displayName) { opt in
                        Button {
                            onSelectSubtitle(opt)
                            dismiss()
                        } label: {
                            HStack {
                                Text(opt.displayName)
                                Spacer()
                                if opt.displayName == selectedSubtitleName {
                                    Image(systemName: "checkmark").foregroundStyle(.red)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Audio & Subtitles")
        }
    }
}

/// Hardware-level UIViewController hosting AVPlayerLayer + Siri Remote button/swipe capture.
private struct RemotePlayerHost: UIViewControllerRepresentable {
    let player: AVPlayer?
    let isCapturingRemote: Bool
    let onRemoteEvent: (PlayerRemoteEvent) -> Void

    func makeUIViewController(context: Context) -> RemotePlayerViewController {
        let vc = RemotePlayerViewController()
        vc.onRemoteEvent = onRemoteEvent
        vc.isCapturingRemote = isCapturingRemote
        vc.setPlayer(player)
        return vc
    }

    func updateUIViewController(_ uiViewController: RemotePlayerViewController, context: Context) {
        uiViewController.onRemoteEvent = onRemoteEvent
        uiViewController.isCapturingRemote = isCapturingRemote
        uiViewController.setPlayer(player)
        if isCapturingRemote && !uiViewController.isFirstResponder {
            DispatchQueue.main.async {
                uiViewController.becomeFirstResponder()
            }
        }
    }
}

final class RemotePlayerViewController: UIViewController {
    var onRemoteEvent: ((PlayerRemoteEvent) -> Void)?
    var isCapturingRemote: Bool = false

    private let playerLayer = AVPlayerLayer()

    override var canBecomeFirstResponder: Bool { isCapturingRemote }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        playerLayer.videoGravity = .resizeAspect
        view.layer.addSublayer(playerLayer)

        for (dir, event): (UISwipeGestureRecognizer.Direction, PlayerRemoteEvent) in [
            (.left, .leftDown),
            (.right, .rightDown),
            (.up, .up),
            (.down, .down),
        ] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipe(_:)))
            swipe.direction = dir
            view.addGestureRecognizer(swipe)
            _ = event
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if isCapturingRemote {
            becomeFirstResponder()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        playerLayer.frame = view.bounds
    }

    func setPlayer(_ player: AVPlayer?) {
        if playerLayer.player !== player {
            playerLayer.player = player
        }
    }

    @objc private func handleSwipe(_ gr: UISwipeGestureRecognizer) {
        guard isCapturingRemote else { return }
        switch gr.direction {
        case .left:
            onRemoteEvent?(.leftDown)
            onRemoteEvent?(.leftUp)
        case .right:
            onRemoteEvent?(.rightDown)
            onRemoteEvent?(.rightUp)
        case .up:
            onRemoteEvent?(.up)
        case .down:
            onRemoteEvent?(.down)
        default:
            break
        }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard isCapturingRemote else {
            super.pressesBegan(presses, with: event)
            return
        }
        var handled = false
        for press in presses {
            switch press.type {
            case .leftArrow:
                onRemoteEvent?(.leftDown)
                handled = true
            case .rightArrow:
                onRemoteEvent?(.rightDown)
                handled = true
            case .upArrow:
                onRemoteEvent?(.up)
                handled = true
            case .downArrow:
                onRemoteEvent?(.down)
                handled = true
            case .select:
                onRemoteEvent?(.select)
                handled = true
            case .playPause:
                onRemoteEvent?(.playPause)
                handled = true
            case .menu:
                onRemoteEvent?(.menu)
                handled = true
            default:
                break
            }
        }
        if !handled {
            super.pressesBegan(presses, with: event)
        }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard isCapturingRemote else {
            super.pressesEnded(presses, with: event)
            return
        }
        var handled = false
        for press in presses {
            switch press.type {
            case .leftArrow:
                onRemoteEvent?(.leftUp)
                handled = true
            case .rightArrow:
                onRemoteEvent?(.rightUp)
                handled = true
            default:
                break
            }
        }
        if !handled {
            super.pressesEnded(presses, with: event)
        }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard isCapturingRemote else {
            super.pressesCancelled(presses, with: event)
            return
        }
        for press in presses {
            if press.type == .leftArrow { onRemoteEvent?(.leftUp) }
            if press.type == .rightArrow { onRemoteEvent?(.rightUp) }
        }
        super.pressesCancelled(presses, with: event)
    }
}
