import AVKit
import SwiftUI
import UIKit

struct NowPlayingView: View {
    @ObservedObject var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss

    @State private var isScrubbing = false
    @State private var scrubbingTime: TimeInterval = 0
    @State private var dragOffset: CGFloat = 0

    private var displayedTime: TimeInterval {
        isScrubbing ? scrubbingTime : player.currentTime
    }

    private var effectiveDuration: TimeInterval {
        max(player.duration, player.currentTrack?.duration ?? 0, 1)
    }

    var body: some View {
        ZStack {
            fixedBackground

            if let track = player.currentTrack {
                GeometryReader { proxy in
                    let coverSize = min(max(proxy.size.width - 52, 220), 316)

                    VStack(spacing: 0) {
                        headerBar(track: track)
                            .padding(.top, 8)

                        Spacer(minLength: 16)

                        artworkSection(track: track, size: coverSize)

                        Spacer(minLength: 24)

                        trackMetadata(track: track)
                            .padding(.bottom, 20)

                        scrubberSection
                            .padding(.bottom, 26)

                        transportControls
                            .padding(.bottom, 26)

                        bottomUtilityBar
                            .padding(.bottom, 12)
                    }
                    .padding(.horizontal, 26)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .offset(y: max(0, dragOffset))
                }
            } else {
                VStack(spacing: 16) {
                    Text("Not Playing")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                    Button("Close") {
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: player.currentTrack) { _, newTrack in
            if newTrack == nil {
                dismiss()
            }
        }
    }

    // MARK: - Subviews

    private var fixedBackground: some View {
        LinearGradient(
            colors: [
                Color(red: 30.0 / 255.0, green: 17.0 / 255.0, blue: 54.0 / 255.0), // #1E1136
                Color(red: 18.0 / 255.0, green: 12.0 / 255.0, blue: 34.0 / 255.0),
                Color(red: 10.0 / 255.0, green: 8.0 / 255.0, blue: 18.0 / 255.0)   // #0A0812
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    private func headerBar(track: AudioTrack) -> some View {
        VStack(spacing: 10) {
            Capsule()
                .fill(.white.opacity(0.32))
                .frame(width: 40, height: 5)

            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(.white.opacity(0.14), in: Circle())
                }
                .accessibilityLabel("Dismiss Now Playing")

                Spacer()

                VStack(spacing: 2) {
                    Text("NOW PLAYING")
                        .font(.caption2.weight(.bold))
                        .tracking(1.4)
                        .foregroundStyle(.white.opacity(0.75))

                    Text("\(track.uppercaseFormat) • \(track.formattedFileSize)")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.55))
                }

                Spacer()

                Color.clear
                    .frame(width: 36, height: 36)
            }
        }
        .contentShape(Rectangle())
        .gesture(dismissDragGesture)
    }

    private func artworkSection(track: AudioTrack, size: CGFloat) -> some View {
        ArtworkView(artworkData: track.artworkData, cornerRadius: 20, symbolSize: 84)
            .frame(width: size, height: size)
            .clipped()
            .scaleEffect(player.isPlaying ? 1.0 : 0.92)
            .shadow(color: .black.opacity(player.isPlaying ? 0.45 : 0.25), radius: player.isPlaying ? 26 : 12, y: 14)
            .animation(.spring(response: 0.42, dampingFraction: 0.8), value: player.isPlaying)
            .frame(width: size, height: size)
            .gesture(dismissDragGesture)
    }

    private func trackMetadata(track: AudioTrack) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(track.title)
                .font(.title2.bold())
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)

            Text(track.artist)
                .font(.body.weight(.medium))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 56, alignment: .topLeading)
    }

    private var scrubberSection: some View {
        VStack(spacing: 4) {
            InteractiveProgressBar(
                currentTime: displayedTime,
                duration: effectiveDuration,
                isScrubbing: $isScrubbing,
                onScrubChanged: { targetTime in
                    scrubbingTime = targetTime
                },
                onScrubEnded: { targetTime in
                    scrubbingTime = targetTime
                    player.seek(to: targetTime)
                }
            )

            HStack {
                Text(AudioTrack.formatTime(displayedTime))
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(.white.opacity(0.72))

                Spacer()

                Text(AudioTrack.formatRemainingTime(current: displayedTime, duration: effectiveDuration))
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(.white.opacity(0.72))
            }
        }
    }

    private var transportControls: some View {
        HStack(spacing: 0) {
            Button {
                player.toggleShuffle()
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "shuffle")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(player.isShuffleEnabled ? .white : .white.opacity(0.55))
                    Circle()
                        .fill(player.isShuffleEnabled ? .white : .clear)
                        .frame(width: 4, height: 4)
                }
                .frame(width: 44, height: 44)
                .background(
                    Circle()
                        .fill(player.isShuffleEnabled ? .white.opacity(0.16) : .clear)
                )
                .contentShape(Rectangle())
            }
            .accessibilityLabel(player.isShuffleEnabled ? "Disable Shuffle" : "Enable Shuffle")

            Spacer()

            Button {
                player.previousTrack()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Previous Track")

            Spacer()

            Button {
                player.togglePlayPause()
            } label: {
                ZStack {
                    Circle()
                        .fill(.white)
                        .frame(width: 72, height: 72)
                        .shadow(color: .black.opacity(0.28), radius: 10, y: 4)

                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(.black)
                        .offset(x: player.isPlaying ? 0 : 2)
                }
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")

            Spacer()

            Button {
                player.nextTrack()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Next Track")

            Spacer()

            Button {
                player.cycleRepeatMode()
            } label: {
                let isActive = player.repeatMode != .off
                VStack(spacing: 4) {
                    Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(isActive ? .white : .white.opacity(0.55))
                    Circle()
                        .fill(isActive ? .white : .clear)
                        .frame(width: 4, height: 4)
                }
                .frame(width: 44, height: 44)
                .background(
                    Circle()
                        .fill(isActive ? .white.opacity(0.16) : .clear)
                )
                .contentShape(Rectangle())
            }
            .accessibilityLabel(repeatAccessibilityLabel)
        }
    }

    private var repeatAccessibilityLabel: String {
        switch player.repeatMode {
        case .off:
            return "Repeat Off"
        case .all:
            return "Repeat All"
        case .one:
            return "Repeat One"
        }
    }

    private var bottomUtilityBar: some View {
        HStack {
            Spacer()
            AirPlayRoutePicker()
                .frame(width: 36, height: 36)
                .accessibilityLabel("Audio Output")
            Spacer()
        }
    }

    private var dismissDragGesture: some Gesture {
        DragGesture(minimumDistance: 16, coordinateSpace: .local)
            .onChanged { value in
                if value.translation.height > 0 {
                    dragOffset = value.translation.height
                }
            }
            .onEnded { value in
                if value.translation.height > 110 || value.predictedEndTranslation.height > 200 {
                    dismiss()
                } else {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        dragOffset = 0
                    }
                }
            }
    }
}

private struct InteractiveProgressBar: View {
    let currentTime: TimeInterval
    let duration: TimeInterval
    @Binding var isScrubbing: Bool
    let onScrubChanged: (TimeInterval) -> Void
    let onScrubEnded: (TimeInterval) -> Void

    private var progress: Double {
        guard duration > 0 else { return 0 }
        return min(max(currentTime / duration, 0), 1)
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let trackHeight: CGFloat = isScrubbing ? 7 : 5
            let thumbSize: CGFloat = isScrubbing ? 18 : 14
            let filledWidth = max(0, min(width, width * progress))
            let thumbOffsetX = max(0, min(max(width - thumbSize, 0), filledWidth - thumbSize / 2))

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(0.24))
                    .frame(height: trackHeight)

                Capsule()
                    .fill(.white)
                    .frame(width: max(filledWidth, thumbSize / 2), height: trackHeight)

                Circle()
                    .fill(.white)
                    .frame(width: thumbSize, height: thumbSize)
                    .shadow(
                        color: .black.opacity(isScrubbing ? 0.40 : 0.25),
                        radius: isScrubbing ? 6 : 3,
                        y: 1
                    )
                    .offset(x: thumbOffsetX)
            }
            .frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28, alignment: .leading)
            .animation(.interactiveSpring(response: 0.22, dampingFraction: 0.8), value: isScrubbing)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        guard duration > 0, width > 0 else { return }
                        let fraction = min(max(Double(value.location.x / width), 0), 1)
                        if !isScrubbing {
                            isScrubbing = true
                        }
                        onScrubChanged(fraction * duration)
                    }
                    .onEnded { value in
                        guard duration > 0, width > 0 else {
                            isScrubbing = false
                            return
                        }
                        let fraction = min(max(Double(value.location.x / width), 0), 1)
                        let targetTime = fraction * duration
                        onScrubEnded(targetTime)
                        isScrubbing = false
                    }
            )
        }
        .frame(height: 28)
        .accessibilityElement()
        .accessibilityLabel("Playback Position")
        .accessibilityValue("\(AudioTrack.formatTime(currentTime)) of \(AudioTrack.formatTime(duration))")
        .accessibilityAdjustableAction { direction in
            guard duration > 0 else { return }
            let step: TimeInterval = 10
            switch direction {
            case .increment:
                onScrubEnded(min(currentTime + step, duration))
            case .decrement:
                onScrubEnded(max(currentTime - step, 0))
            @unknown default:
                break
            }
        }
    }
}

private struct AirPlayRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = UIColor.white
        picker.activeTintColor = UIColor.white
        picker.prioritizesVideoDevices = false
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
