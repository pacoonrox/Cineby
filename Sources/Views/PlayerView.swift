import SwiftUI
import AVFoundation

struct PlayerView: View {
    enum ControlID: Hashable {
        case back10, playPause, fwd10, nextEpisode, tracks, switchServer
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
    @State private var showTrackSheet = false
    @State private var statusText = "Preparing playback…"
    @State private var errorText: String?

    @State private var currentTime: Double = 0
    @State private var duration: Double = 0
    @State private var audioOptions: [AVMediaSelectionOption] = []
    @State private var subtitleOptions: [AVMediaSelectionOption] = []
    @State private var selectedAudioName = "Default"
    @State private var selectedSubtitleName = "Off"

    @FocusState private var focusedControl: ControlID?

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

    private var showNextEpisodePrompt: Bool {
        activeRequest.mediaType == "series" && duration > 120 && (duration - currentTime) <= 35 && (duration - currentTime) > 1
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Pure non-focusable AVPlayerLayer so Siri Remote focus goes 100% to our HUD buttons
            if let player {
                PlayerLayerSurface(player: player)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            // Invisible wake button when HUD is hidden so tapping Select or directional pad wakes controls cleanly
            if !showHUD && !isPreparing && errorText == nil {
                Button {
                    revealHUD()
                } label: {
                    Color.clear
                }
                .buttonStyle(.plain)
                .ignoresSafeArea()
                .onMoveCommand { _ in
                    revealHUD()
                }
            }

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

            // Netflix-style polished custom HUD overlay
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

                    // Bottom Netflix-style progress bar & navigable controls
                    VStack(spacing: 18) {
                        VStack(spacing: 8) {
                            GeometryReader { geo in
                                let pct = duration > 0 ? min(1, max(0, currentTime / duration)) : 0
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.white.opacity(0.24))
                                        .frame(height: 6)
                                    Capsule()
                                        .fill(Color(red: 0.90, green: 0.08, blue: 0.14))
                                        .frame(width: geo.size.width * pct, height: 6)
                                    Circle()
                                        .fill(.white)
                                        .frame(width: 14, height: 14)
                                        .offset(x: max(0, geo.size.width * pct - 7))
                                }
                            }
                            .frame(height: 14)

                            HStack {
                                Text(formatTime(currentTime))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.85))
                                Spacer()
                                Text(duration > 0 ? "-\(formatTime(max(0, duration - currentTime)))" : "--:--")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.72))
                            }
                        }

                        // Navigable transport & utility bar
                        HStack(spacing: 18) {
                            Button { seekBy(-10) } label: {
                                Label("10s", systemImage: "gobackward.10")
                                    .font(.callout.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .focused($focusedControl, equals: .back10)

                            Button { togglePlayPause() } label: {
                                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                    .font(.title3.weight(.bold))
                                    .frame(width: 44, height: 28)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color(red: 0.90, green: 0.08, blue: 0.14))
                            .focused($focusedControl, equals: .playPause)

                            Button { seekBy(10) } label: {
                                Label("10s", systemImage: "goforward.10")
                                    .font(.callout.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .focused($focusedControl, equals: .fwd10)

                            Spacer()

                            if activeRequest.mediaType == "series" {
                                Button { playNextEpisode() } label: {
                                    Label("Next Episode", systemImage: "forward.end.fill")
                                        .font(.callout.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .focused($focusedControl, equals: .nextEpisode)
                            }

                            if !audioOptions.isEmpty || !subtitleOptions.isEmpty {
                                Button {
                                    showTrackSheet = true
                                    hudHideTask?.cancel()
                                } label: {
                                    Label("Audio & Subs", systemImage: "captions.bubble.fill")
                                        .font(.callout.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .focused($focusedControl, equals: .tracks)
                            }

                            if streams.count > 1 {
                                Button { switchToNextServerManually() } label: {
                                    Label("Switch Server", systemImage: "arrow.triangle.2.circlepath")
                                        .font(.callout.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .focused($focusedControl, equals: .switchServer)
                            }
                        }
                        .focusSection()
                        .defaultFocus($focusedControl, .playPause)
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
                .transition(.opacity)
                .onChange(of: focusedControl) { _, _ in
                    scheduleHUDAutoHide()
                }
            }

            if showNextEpisodePrompt && !showHUD {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button { playNextEpisode() } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "forward.end.fill")
                                Text("Next Episode")
                                    .font(.headline)
                            }
                            .padding(.horizontal, 24)
                            .padding(.vertical, 14)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.white)
                        .foregroundStyle(.black)
                        .padding(.trailing, 68)
                        .padding(.bottom, 64)
                    }
                }
            }
        }
        .sheet(isPresented: $showTrackSheet, onDismiss: { scheduleHUDAutoHide() }) {
            TrackSelectionSheet(
                audioOptions: audioOptions,
                subtitleOptions: subtitleOptions,
                selectedAudioName: selectedAudioName,
                selectedSubtitleName: selectedSubtitleName,
                onSelectAudio: selectAudio,
                onSelectSubtitle: selectSubtitle
            )
        }
        .onPlayPauseCommand {
            togglePlayPause()
            revealHUD()
        }
        .onExitCommand {
            if showHUD {
                hideHUD()
            } else {
                stopAndDismiss()
            }
        }
        .task { await startPlaybackFlow(for: activeRequest) }
        .onDisappear { cleanup(sendFinalPulse: true) }
    }

    private func startPlaybackFlow(for req: PlaybackLaunchRequest) async {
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
        lastKnownPosition = resp.resumePositionSec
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
        // Snappy 4s forward buffer avoids 4K transition stalls while keeping scrubbing smooth
        item.preferredForwardBufferDuration = 4
        if let capBitrate {
            item.preferredPeakBitRate = capBitrate
        }

        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.automaticallyWaitsToMinimizeStalling = true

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
                    revealHUD()
                case .failed:
                    probeGuardTask?.cancel()
                    failoverToNext(failedUrl: option.directUrl ?? option.url)
                default:
                    break
                }
            }
        }

        // Observe real AVPlayer.timeControlStatus instead of isPlaybackLikelyToKeepUp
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
                        // If a 4K stream stalls >7s continuously, step down bitrate to smooth 1080p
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

    private func playNextEpisode() {
        guard activeRequest.mediaType == "series" else { return }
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

    private func revealHUD() {
        withAnimation(.easeInOut(duration: 0.2)) { showHUD = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            if focusedControl == nil {
                focusedControl = .playPause
            }
        }
        scheduleHUDAutoHide()
    }

    private func hideHUD() {
        hudHideTask?.cancel()
        focusedControl = nil
        withAnimation(.easeOut(duration: 0.25)) { showHUD = false }
    }

    private func scheduleHUDAutoHide() {
        hudHideTask?.cancel()
        hudHideTask = Task {
            try? await Task.sleep(for: .seconds(5.0))
            guard !Task.isCancelled, isPlaying, !showTrackSheet else { return }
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

/// Pure non-focusable AVPlayerLayer view so tvOS Siri Remote focus stays on SwiftUI HUD controls.
private struct PlayerLayerSurface: UIViewRepresentable {
    let player: AVPlayer

    final class PlayerUIView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeUIView(context: Context) -> PlayerUIView {
        let v = PlayerUIView()
        v.backgroundColor = .black
        v.isUserInteractionEnabled = false
        v.playerLayer.videoGravity = .resizeAspect
        v.playerLayer.player = player
        return v
    }

    func updateUIView(_ uiView: PlayerUIView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }
}
