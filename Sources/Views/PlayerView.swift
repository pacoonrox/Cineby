import SwiftUI
import AVKit
import AVFoundation

struct PlayerView: View {
    @EnvironmentObject private var api: CompanionAPI
    let request: PlaybackLaunchRequest
    let onDismiss: () -> Void

    @State private var streams: [StreamOption] = []
    @State private var currentIndex = 0
    @State private var resumeSec: Double = 0
    @State private var player: AVPlayer?
    @State private var statusText = "Connecting to best server…"
    @State private var errorText: String?
    @State private var heartbeatTask: Task<Void, Never>?
    @State private var statusObserver: NSKeyValueObservation?
    @State private var lastKnownPosition: Double = 0
    @State private var lastKnownDuration: Double = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let player {
                AVPlayerControllerRepresentable(player: player)
                    .ignoresSafeArea()
            } else if let errorText {
                VStack(spacing: 22) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 54))
                        .foregroundStyle(.yellow)
                    Text(errorText)
                        .font(.title3.bold())
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 720)
                    HStack(spacing: 20) {
                        Button("Retry") { Task { await startPlaybackFlow() } }
                            .buttonStyle(.borderedProminent)
                        Button("Close", action: stopAndDismiss)
                            .buttonStyle(.bordered)
                    }
                }
            } else {
                VStack(spacing: 20) {
                    ProgressView()
                    Text(statusText)
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .onExitCommand(perform: stopAndDismiss)
        .task { await startPlaybackFlow() }
        .onDisappear { cleanup(sendFinalPulse: true) }
    }

    private func startPlaybackFlow() async {
        errorText = nil
        statusText = "Finding best stream…"
        do {
            let resp = try await api.fetchPlayableStreams(
                type: request.mediaType,
                id: request.contentId,
                season: request.season,
                episode: request.episode
            )
            streams = resp.streams
            resumeSec = resp.resumePositionSec
            lastKnownPosition = resumeSec
            guard !streams.isEmpty else {
                errorText = "No playable streams found right now."
                return
            }
            currentIndex = 0
            loadStream(at: 0)
        } catch {
            errorText = "Unable to load streams: \(error.localizedDescription)"
        }
    }

    private func loadStream(at index: Int) {
        guard index < streams.count else {
            errorText = "All available servers failed to play this title."
            player = nil
            return
        }

        let option = streams[index]
        guard let url = URL(string: option.url) else {
            failoverToNext(failedUrl: option.url)
            return
        }

        statusText = "Starting \(option.server ?? "Server \(index + 1)") (\(option.quality ?? "Auto"))…"

        var options: [String: Any] = [:]
        if let headers = option.headers, !headers.isEmpty {
            options["AVURLAssetHTTPHeaderFieldsKey"] = headers
        }
        let asset = AVURLAsset(url: url, options: options)
        let item = AVPlayerItem(asset: asset)
        let avPlayer = AVPlayer(playerItem: item)

        statusObserver?.invalidate()
        statusObserver = item.observe(\.status, options: [.new]) { observedItem, _ in
            Task { @MainActor in
                switch observedItem.status {
                case .readyToPlay:
                    let dur = observedItem.duration.seconds
                    if dur.isFinite && dur > 0 { lastKnownDuration = dur }
                    if lastKnownPosition > 5 && (lastKnownDuration == 0 || lastKnownPosition < lastKnownDuration - 10) {
                        await avPlayer.seek(to: CMTime(seconds: lastKnownPosition, preferredTimescale: 600))
                    }
                    avPlayer.play()
                    startHeartbeatLoop()
                case .failed:
                    failoverToNext(failedUrl: option.directUrl ?? option.url)
                default:
                    break
                }
            }
        }

        player = avPlayer
    }

    private func failoverToNext(failedUrl: String) {
        api.reportStreamFailure(url: failedUrl)
        if let cur = player?.currentTime().seconds, cur.isFinite && cur > lastKnownPosition {
            lastKnownPosition = cur
        }
        currentIndex += 1
        loadStream(at: currentIndex)
    }

    private func startHeartbeatLoop() {
        heartbeatTask?.cancel()
        heartbeatTask = Task {
            while !Task.isCancelled {
                emitHeartbeat(state: (player?.rate ?? 0) > 0 ? "playing" : "paused")
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private func emitHeartbeat(state: String) {
        if let cur = player?.currentTime().seconds, cur.isFinite && cur >= 0 {
            lastKnownPosition = cur
        }
        if let dur = player?.currentItem?.duration.seconds, dur.isFinite && dur > 0 {
            lastKnownDuration = dur
        }
        api.sendHeartbeat(
            contentId: request.contentId,
            contentType: request.mediaType,
            title: request.title,
            poster: request.poster,
            season: request.season,
            episode: request.episode,
            episodeTitle: request.episodeTitle,
            nextSeason: request.nextSeason,
            nextEpisode: request.nextEpisode,
            positionSec: lastKnownPosition,
            durationSec: lastKnownDuration,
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
        heartbeatTask = nil
        statusObserver?.invalidate()
        statusObserver = nil
        player?.pause()
        player = nil
    }
}

private struct AVPlayerControllerRepresentable: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.player = player
        vc.showsPlaybackControls = true
        return vc
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        if uiViewController.player !== player {
            uiViewController.player = player
        }
    }
}
