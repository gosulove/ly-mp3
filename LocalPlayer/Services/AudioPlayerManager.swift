import AVFoundation
import Combine
import Foundation
import MediaPlayer
import UIKit

enum RepeatMode: String, CaseIterable {
    case off
    case all
    case one
}

@MainActor
final class AudioPlayerManager: ObservableObject {
    @Published private(set) var queue: [AudioTrack] = []
    @Published private(set) var currentTrack: AudioTrack?
    @Published private(set) var activePlaylistID: UUID?
    @Published private(set) var isPlaying: Bool = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published var isShuffleEnabled: Bool = false {
        didSet {
            rebuildPlayOrder(keeping: currentTrack)
        }
    }
    @Published var repeatMode: RepeatMode = .off

    private var playOrder: [AudioTrack] = []
    private var player: AVPlayer?
    private var timeObserver: Any?
    private var itemEndObserver: NSObjectProtocol?
    private var itemStatusCancellable: AnyCancellable?
    private var interruptionObserver: NSObjectProtocol?
    private var routeChangeObserver: NSObjectProtocol?
    private var cachedArtwork: MPMediaItemArtwork?
    private var cachedArtworkTrackID: String?
    private var isSeeking: Bool = false
    private var seekGeneration: Int = 0
    private var pendingSeekTime: TimeInterval?

    private static let fallbackArtworkImage: UIImage = {
        let size = CGSize(width: 600, height: 600)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { ctx in
            let cgContext = ctx.cgContext
            let colors = [
                UIColor(red: 0.10, green: 0.11, blue: 0.30, alpha: 1.0).cgColor,
                UIColor(red: 0.36, green: 0.18, blue: 1.00, alpha: 1.0).cgColor,
                UIColor(red: 1.00, green: 0.24, blue: 0.47, alpha: 1.0).cgColor
            ]
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors as CFArray,
                locations: [0.0, 0.5, 1.0]
            ) {
                cgContext.drawLinearGradient(
                    gradient,
                    start: .zero,
                    end: CGPoint(x: size.width, y: size.height),
                    options: []
                )
            }
            let symbolConfig = UIImage.SymbolConfiguration(pointSize: 220, weight: .semibold)
            if let symbol = UIImage(systemName: "music.note", withConfiguration: symbolConfig)?
                .withTintColor(.white, renderingMode: .alwaysOriginal) {
                let symbolSize = symbol.size
                let origin = CGPoint(
                    x: (size.width - symbolSize.width) / 2,
                    y: (size.height - symbolSize.height) / 2
                )
                symbol.draw(at: origin)
            }
        }
    }()

    init() {
        configureAudioSession()
        configureRemoteCommands()
        observeAudioSessionNotifications()
    }

    func syncLibrary(_ tracks: [AudioTrack]) {
        let updatedByID = Dictionary(uniqueKeysWithValues: tracks.map { ($0.id, $0) })

        if let current = currentTrack {
            if let refreshed = updatedByID[current.id] {
                currentTrack = refreshed
                updateNowPlayingInfo()
            } else {
                stopAndClear()
            }
        }

        if activePlaylistID != nil {
            // Keep playback strictly scoped to the active playlist; only refresh existing track entries.
            queue = queue.compactMap { updatedByID[$0.id] }
            playOrder = playOrder.compactMap { updatedByID[$0.id] }
            return
        }

        if queue.isEmpty {
            queue = tracks
            rebuildPlayOrder(keeping: currentTrack)
        } else {
            let preserved = queue.compactMap { updatedByID[$0.id] }
            let existingIDs = Set(preserved.map(\.id))
            let newlyAdded = tracks.filter { !existingIDs.contains($0.id) }
            queue = preserved + newlyAdded
            rebuildPlayOrder(keeping: currentTrack)
        }
    }

    func syncPlaylistQueue(playlistID: UUID, tracks: [AudioTrack]) {
        guard activePlaylistID == playlistID else { return }
        queue = tracks
        rebuildPlayOrder(keeping: currentTrack)
    }

    func handleTrackRenamed(oldID: String, updatedTrack: AudioTrack) {
        queue = queue.map { $0.id == oldID ? updatedTrack : $0 }
        playOrder = playOrder.map { $0.id == oldID ? updatedTrack : $0 }

        if currentTrack?.id == oldID {
            currentTrack = updatedTrack
            if cachedArtworkTrackID == oldID {
                cachedArtworkTrackID = updatedTrack.id
            }
            updateNowPlayingInfo()
        }
    }

    func play(track: AudioTrack, in trackList: [AudioTrack], playlistID: UUID? = nil) {
        activePlaylistID = playlistID
        if !trackList.isEmpty {
            queue = trackList
            rebuildPlayOrder(keeping: track)
        } else if !queue.contains(where: { $0.id == track.id }) {
            queue.append(track)
            rebuildPlayOrder(keeping: track)
        }

        startPlaying(track)
    }

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func pause() {
        player?.pause()
        isPlaying = false
        updateNowPlayingInfo()
    }

    func resume() {
        guard currentTrack != nil else {
            if let first = playOrder.first ?? queue.first {
                startPlaying(first)
            }
            return
        }
        activateAudioSession()
        player?.play()
        isPlaying = true
        updateNowPlayingInfo()
    }

    func nextTrack() {
        guard !playOrder.isEmpty else { return }
        guard let current = currentTrack,
              let index = playOrder.firstIndex(where: { $0.id == current.id }) else {
            if let first = playOrder.first {
                startPlaying(first)
            }
            return
        }
        let nextIndex = (index + 1) % playOrder.count
        startPlaying(playOrder[nextIndex])
    }

    func previousTrack() {
        if currentTime > 3.0 {
            seek(to: 0)
            return
        }
        guard !playOrder.isEmpty else { return }
        guard let current = currentTrack,
              let index = playOrder.firstIndex(where: { $0.id == current.id }) else {
            if let first = playOrder.first {
                startPlaying(first)
            }
            return
        }
        let previousIndex = (index - 1 + playOrder.count) % playOrder.count
        startPlaying(playOrder[previousIndex])
    }

    func seek(to time: TimeInterval) {
        let itemDurationSeconds = player?.currentItem.map { CMTimeGetSeconds($0.duration) } ?? 0
        let validItemDuration = (itemDurationSeconds.isFinite && itemDurationSeconds > 0) ? itemDurationSeconds : 0
        let effectiveDuration = max(validItemDuration, duration, currentTrack?.duration ?? 0)
        if validItemDuration > 0, abs(validItemDuration - duration) > 0.5 {
            duration = validItemDuration
        }

        let clamped = max(0, min(time, max(effectiveDuration, 0)))
        currentTime = clamped
        updateNowPlayingInfo()

        guard let player else { return }

        isSeeking = true
        seekGeneration += 1
        let activeGeneration = seekGeneration

        if player.currentItem?.status != .readyToPlay {
            pendingSeekTime = clamped
        } else {
            pendingSeekTime = nil
        }

        let targetTime = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: targetTime, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
            Task { @MainActor [weak self] in
                guard let self, self.seekGeneration == activeGeneration else { return }

                if self.player?.currentItem?.status != .readyToPlay, self.pendingSeekTime != nil {
                    self.currentTime = clamped
                    self.updateNowPlayingInfo()
                    return
                }

                self.isSeeking = false
                self.pendingSeekTime = nil

                if finished {
                    let actualSeconds = self.player.map { CMTimeGetSeconds($0.currentTime()) } ?? clamped
                    if actualSeconds.isFinite, actualSeconds >= 0 {
                        self.currentTime = min(actualSeconds, max(self.duration, actualSeconds))
                    } else {
                        self.currentTime = clamped
                    }
                } else {
                    self.currentTime = clamped
                }

                self.updateNowPlayingInfo()
            }
        }
    }

    func handleTrackDeleted(_ track: AudioTrack) {
        queue.removeAll { $0.id == track.id }
        playOrder.removeAll { $0.id == track.id }
        if currentTrack?.id == track.id {
            stopAndClear()
        }
    }

    func toggleShuffle() {
        isShuffleEnabled.toggle()
    }

    func cycleRepeatMode() {
        switch repeatMode {
        case .off:
            repeatMode = .all
        case .all:
            repeatMode = .one
        case .one:
            repeatMode = .off
        }
    }

    // MARK: - Private Playback Engine

    private func startPlaying(_ track: AudioTrack) {
        tearDownPlayer()
        activateAudioSession()

        // Synchronously initialize track metadata and duration before async AVPlayerItem readiness.
        isSeeking = false
        pendingSeekTime = nil
        seekGeneration += 1
        currentTrack = track
        currentTime = 0
        duration = track.duration
        isPlaying = true
        cachedArtwork = nil
        cachedArtworkTrackID = nil

        let asset = AVURLAsset(
            url: track.url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]
        )
        let item = AVPlayerItem(asset: asset)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.automaticallyWaitsToMinimizeStalling = false
        self.player = newPlayer

        itemStatusCancellable = item.publisher(for: \.status)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                guard status == .readyToPlay else { return }
                Task { @MainActor [weak self] in
                    guard let self, let currentItem = self.player?.currentItem else { return }
                    let itemSeconds = CMTimeGetSeconds(currentItem.duration)
                    if itemSeconds.isFinite, itemSeconds > 0 {
                        self.duration = itemSeconds
                        self.updateNowPlayingInfo()
                    }
                    if let pending = self.pendingSeekTime {
                        self.pendingSeekTime = nil
                        self.seek(to: pending)
                    }
                }
            }

        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = newPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            let seconds = CMTimeGetSeconds(time)
            Task { @MainActor [weak self] in
                self?.handlePeriodicTime(seconds)
            }
        }

        itemEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handlePlaybackEnded()
            }
        }

        newPlayer.play()
        updateNowPlayingInfo()
    }

    private func handlePeriodicTime(_ seconds: TimeInterval) {
        guard !isSeeking, seconds.isFinite, seconds >= 0 else { return }
        currentTime = seconds
        if let itemDuration = player?.currentItem?.duration {
            let itemSeconds = CMTimeGetSeconds(itemDuration)
            if itemSeconds.isFinite, itemSeconds > 0, abs(itemSeconds - duration) > 0.5 {
                duration = itemSeconds
                updateNowPlayingInfo()
            }
        }
    }

    private func handlePlaybackEnded() {
        switch repeatMode {
        case .one:
            seek(to: 0)
            player?.play()
            isPlaying = true
            updateNowPlayingInfo()

        case .all:
            nextTrack()

        case .off:
            guard let current = currentTrack,
                  let index = playOrder.firstIndex(where: { $0.id == current.id }),
                  index + 1 < playOrder.count else {
                // Reached end of current queue/playlist: stop and reset to 0:00 paused.
                player?.pause()
                isPlaying = false
                seek(to: 0)
                return
            }
            startPlaying(playOrder[index + 1])
        }
    }

    private func stopAndClear() {
        tearDownPlayer()
        isSeeking = false
        pendingSeekTime = nil
        seekGeneration += 1
        currentTrack = nil
        isPlaying = false
        currentTime = 0
        duration = 0
        cachedArtwork = nil
        cachedArtworkTrackID = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    private func tearDownPlayer() {
        itemStatusCancellable?.cancel()
        itemStatusCancellable = nil

        if let observer = timeObserver, let player {
            player.removeTimeObserver(observer)
        }
        timeObserver = nil

        if let itemEndObserver {
            NotificationCenter.default.removeObserver(itemEndObserver)
        }
        itemEndObserver = nil

        player?.pause()
        player = nil
    }

    private func rebuildPlayOrder(keeping track: AudioTrack?) {
        guard !queue.isEmpty else {
            playOrder = []
            return
        }
        if isShuffleEnabled {
            var remaining = queue
            if let track, let idx = remaining.firstIndex(where: { $0.id == track.id }) {
                let current = remaining.remove(at: idx)
                remaining.shuffle()
                playOrder = [current] + remaining
            } else {
                playOrder = remaining.shuffled()
            }
        } else {
            playOrder = queue
        }
    }

    // MARK: - Audio Session

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            // Audio session activation will be retried when playback starts.
        }
    }

    private func activateAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            // Ignore transient activation errors.
        }
    }

    private func observeAudioSessionNotifications() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let typeRaw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsRaw = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor [weak self] in
                guard let self, let typeRaw,
                      let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
                switch type {
                case .began:
                    self.pause()
                case .ended:
                    if let optionsRaw {
                        let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
                        if options.contains(.shouldResume) {
                            self.resume()
                        }
                    }
                @unknown default:
                    break
                }
            }
        }

        routeChangeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let reasonRaw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor [weak self] in
                guard let self, let reasonRaw,
                      let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw) else { return }
                if reason == .oldDeviceUnavailable, self.isPlaying {
                    self.pause()
                }
            }
        }
    }

    // MARK: - Now Playing & Remote Commands

    private func configureRemoteCommands() {
        UIApplication.shared.beginReceivingRemoteControlEvents()
        let commandCenter = MPRemoteCommandCenter.shared()

        commandCenter.playCommand.isEnabled = true
        commandCenter.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.resume()
            }
            return .success
        }

        commandCenter.pauseCommand.isEnabled = true
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pause()
            }
            return .success
        }

        commandCenter.togglePlayPauseCommand.isEnabled = true
        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.togglePlayPause()
            }
            return .success
        }

        commandCenter.nextTrackCommand.isEnabled = true
        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.nextTrack()
            }
            return .success
        }

        commandCenter.previousTrackCommand.isEnabled = true
        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.previousTrack()
            }
            return .success
        }

        commandCenter.changePlaybackPositionCommand.isEnabled = true
        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let targetTime = positionEvent.positionTime
            Task { @MainActor [weak self] in
                self?.seek(to: targetTime)
            }
            return .success
        }
    }

    private func updateNowPlayingInfo() {
        guard let track = currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0
        ]

        if let album = track.album {
            info[MPMediaItemPropertyAlbumTitle] = album
        }

        if cachedArtworkTrackID != track.id {
            let image = track.artworkImage ?? Self.fallbackArtworkImage
            cachedArtwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            cachedArtworkTrackID = track.id
        }

        if let artwork = cachedArtwork {
            info[MPMediaItemPropertyArtwork] = artwork
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
