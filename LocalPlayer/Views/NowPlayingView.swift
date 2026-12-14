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
            ambientBackground

            if let track = player.currentTrack {
                VStack(spacing: 0) {
                    headerBar(track: track)
                        .padding(.top, 8)

                    Spacer(minLength: 16)

                    artworkSection(track: track)

                    Spacer(minLength: 24)

                    trackMetadata(track: track)
                        .padding(.bottom, 20)

                    scrubberSection
                        .padding(.bottom, 26)

                    transportControls
                        .padding(.bottom, 28)

                    bottomUtilityBar
                        .padding(.bottom, 12)
                }
                .padding(.horizontal, 26)
                .offset(y: max(0, dragOffset))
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

    @ViewBuilder
    private var ambientBackground: some View {
        ZStack {
            Color(red: 0.06, green: 0.06, blue: 0.10)
                .ignoresSafeArea()

            if let data = player.currentTrack?.artworkData,
               let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 72)
                    .scaleEffect(1.3)
                    .opacity(0.45)
                    .ignoresSafeArea()
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.14, green: 0.12, blue: 0.36).opacity(0.95),
                        Color(red: 0.25, green: 0.10, blue: 0.42).opacity(0.85),
                        Color(red: 0.06, green: 0.06, blue: 0.10)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            }

            LinearGradient(
                colors: [
                    Color.black.opacity(0.25),
                    Color.black.opacity(0.50),
                    Color.black.opacity(0.82)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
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
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: 36, height: 36)
                        .background(.white.opacity(0.12), in: Circle())
                }
                .accessibilityLabel("Dismiss Now Playing")

                Spacer()

                VStack(spacing: 2) {
                    Text("NOW PLAYING")
                        .font(.caption2.weight(.bold))
                        .tracking(1.4)
                        .foregroundStyle(.white.opacity(0.68))

                    Text("\(track.uppercaseFormat) • \(track.formattedFileSize)")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.5))
                }

                Spacer()

                Color.clear
                    .frame(width: 36, height: 36)
            }
        }
        .contentShape(Rectangle())
        .gesture(dismissDragGesture)
    }

    private func artworkSection(track: AudioTrack) -> some View {
        ArtworkView(artworkData: track.artworkData, cornerRadius: 24, symbolSize: 84)
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 340)
            .scaleEffect(player.isPlaying ? 1.0 : 0.90)
            .shadow(color: .black.opacity(player.isPlaying ? 0.45 : 0.25), radius: player.isPlaying ? 28 : 12, y: 14)
            .animation(.spring(response: 0.45, dampingFraction: 0.78), value: player.isPlaying)
            .gesture(dismissDragGesture)
    }

    private func trackMetadata(track: AudioTrack) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(track.title)
                .font(.title2.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(2)

            Text(track.artist)
                .font(.body.weight(.medium))
                .foregroundStyle(.white.opacity(0.72))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                        .foregroundStyle(player.isShuffleEnabled ? Color.accentColor : .white.opacity(0.75))
                    Circle()
                        .fill(player.isShuffleEnabled ? Color.accentColor : .clear)
                        .frame(width: 4, height: 4)
                }
                .frame(width: 44, height: 44)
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
                        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)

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
                player.toggleRepeatOne()
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "repeat.1")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(player.isRepeatOneEnabled ? Color.accentColor : .white.opacity(0.75))
                    Circle()
                        .fill(player.isRepeatOneEnabled ? Color.accentColor : .clear)
                        .frame(width: 4, height: 4)
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(player.isRepeatOneEnabled ? "Disable Repeat One" : "Enable Repeat One")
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
            let trackHeight: CGFloat = isScrubbing ? 8 : 5
            let thumbSize: CGFloat = isScrubbing ? 18 : 14
            let filledWidth = max(0, min(width, width * progress))
            let thumbOffsetX = max(0, min(max(width - thumbSize, 0), filledWidth - thumbSize / 2))

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(0.24))
                    .frame(height: trackHeight)

                Capsule()
                    .fill(.white)
                    .frame(width: filledWidth, height: trackHeight)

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
            .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32, alignment: .leading)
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
        .frame(height: 32)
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
        picker.tintColor = UIColor.white.withAlphaComponent(0.75)
        picker.activeTintColor = UIColor(named: "AccentColor") ?? .systemPink
        picker.prioritizesVideoDevices = false
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
