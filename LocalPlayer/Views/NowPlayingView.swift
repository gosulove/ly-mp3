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

    private var sliderDuration: TimeInterval {
        max(player.duration, 1)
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
        VStack(spacing: 6) {
            Slider(
                value: Binding(
                    get: { min(displayedTime, sliderDuration) },
                    set: { newValue in
                        scrubbingTime = newValue
                    }
                ),
                in: 0...sliderDuration,
                onEditingChanged: { editing in
                    isScrubbing = editing
                    if editing {
                        scrubbingTime = player.currentTime
                    } else {
                        player.seek(to: scrubbingTime)
                    }
                }
            )
            .tint(.white)

            HStack {
                Text(AudioTrack.formatTime(displayedTime))
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(.white.opacity(0.72))

                Spacer()

                Text(AudioTrack.formatRemainingTime(current: displayedTime, duration: player.duration))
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
