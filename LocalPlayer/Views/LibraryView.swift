import SwiftUI
import UniformTypeIdentifiers

enum LibrarySegment: String, CaseIterable, Identifiable {
    case allTracks = "All Tracks"
    case recentlyAdded = "Recently Added"

    var id: String { rawValue }
}

struct LibraryView: View {
    @ObservedObject var library: AudioLibraryManager
    @ObservedObject var player: AudioPlayerManager

    @State private var selectedSegment: LibrarySegment = .allTracks
    @State private var searchText: String = ""
    @State private var isShowingImporter: Bool = false
    @State private var isShowingNowPlaying: Bool = false

    private var displayedTracks: [AudioTrack] {
        let sorted: [AudioTrack]
        switch selectedSegment {
        case .allTracks:
            sorted = library.tracks.sorted {
                $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        case .recentlyAdded:
            sorted = library.tracks.sorted { lhs, rhs in
                if lhs.dateAdded != rhs.dateAdded {
                    return lhs.dateAdded > rhs.dateAdded
                }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
        }

        let trimmedQuery = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return sorted }

        return sorted.filter { track in
            track.title.localizedCaseInsensitiveContains(trimmedQuery) ||
            track.artist.localizedCaseInsensitiveContains(trimmedQuery) ||
            track.fileName.localizedCaseInsensitiveContains(trimmedQuery)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if library.tracks.isEmpty && !library.isScanning {
                    emptyLibraryView
                } else if displayedTracks.isEmpty && !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(spacing: 0) {
                        headerControls
                        Spacer()
                        ContentUnavailableView.search(text: searchText)
                        Spacer()
                    }
                } else {
                    trackListView
                }
            }
            .navigationTitle("LocalPlayer")
            .navigationBarTitleDisplayMode(.large)
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search tracks or artists"
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingImporter = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityLabel("Import Audio Files")
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if player.currentTrack != nil {
                    MiniPlayerView(player: player) {
                        isShowingNowPlaying = true
                    }
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: player.currentTrack?.id)
        }
        .fileImporter(
            isPresented: $isShowingImporter,
            allowedContentTypes: AudioLibraryManager.supportedContentTypes,
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                Task {
                    await library.importFiles(from: urls)
                }
            case .failure(let error):
                library.errorMessage = "Unable to open file picker: \(error.localizedDescription)"
            }
        }
        .fullScreenCover(isPresented: $isShowingNowPlaying) {
            NowPlayingView(player: player)
        }
        .alert(
            "Import Error",
            isPresented: Binding(
                get: { library.errorMessage != nil },
                set: { if !$0 { library.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                library.errorMessage = nil
            }
        } message: {
            Text(library.errorMessage ?? "")
        }
    }

    // MARK: - Subviews

    private var headerControls: some View {
        VStack(spacing: 12) {
            Picker("Sort Order", selection: $selectedSegment) {
                ForEach(LibrarySegment.allCases) { segment in
                    Text(segment.rawValue).tag(segment)
                }
            }
            .pickerStyle(.segmented)

            statusCapsule
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private var statusCapsule: some View {
        HStack(spacing: 6) {
            Image(systemName: "folder.fill")
                .font(.caption2)
                .foregroundStyle(Color.accentColor)

            Text(library.statusSummaryText)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemGroupedBackground), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
        )
    }

    private var trackListView: some View {
        List {
            Section {
                ForEach(displayedTracks) { track in
                    let isCurrent = player.currentTrack?.id == track.id
                    TrackRowView(
                        track: track,
                        isCurrent: isCurrent,
                        isPlaying: isCurrent && player.isPlaying
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        handleTrackTap(track)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            deleteTrack(track)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            } header: {
                VStack(spacing: 12) {
                    Picker("Sort Order", selection: $selectedSegment) {
                        ForEach(LibrarySegment.allCases) { segment in
                            Text(segment.rawValue).tag(segment)
                        }
                    }
                    .pickerStyle(.segmented)

                    statusCapsule
                }
                .textCase(nil)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 12, trailing: 0))
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await library.scanDocuments()
        }
    }

    private var emptyLibraryView: some View {
        ScrollView {
            VStack(spacing: 0) {
                headerControls

                VStack(spacing: 18) {
                    ZStack {
                        Circle()
                            .fill(Color.accentColor.opacity(0.12))
                            .frame(width: 88, height: 88)

                        Image(systemName: "music.note.list")
                            .font(.system(size: 36, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    .padding(.top, 56)

                    VStack(spacing: 8) {
                        Text("No MP3 Files Found")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.primary)

                        Text("Drop MP3s into Files > On My iPhone > LocalPlayer, or tap + above to import.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)
                    }

                    Button {
                        isShowingImporter = true
                    } label: {
                        Label("Import Audio Files", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .clipShape(Capsule())
                    .padding(.top, 6)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .background(Color(.systemGroupedBackground))
        .refreshable {
            await library.scanDocuments()
        }
    }

    // MARK: - Actions

    private func handleTrackTap(_ track: AudioTrack) {
        if player.currentTrack?.id == track.id {
            if player.isPlaying {
                isShowingNowPlaying = true
            } else {
                player.resume()
            }
        } else {
            player.play(track: track, in: displayedTracks)
        }
    }

    private func deleteTrack(_ track: AudioTrack) {
        player.handleTrackDeleted(track)
        library.deleteTrack(track)
    }
}

private struct TrackRowView: View {
    let track: AudioTrack
    let isCurrent: Bool
    let isPlaying: Bool

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(artworkData: track.artworkData, cornerRadius: 10, symbolSize: 20)
                .frame(width: 50, height: 50)
                .overlay {
                    if isCurrent {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.accentColor, lineWidth: 2)
                    }
                }

            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(.body.weight(isCurrent ? .semibold : .medium))
                    .foregroundStyle(isCurrent ? Color.accentColor : .primary)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    Text(track.artist)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 10) {
                if isCurrent {
                    WaveformIndicatorView(isPlaying: isPlaying, color: .accentColor)
                }

                Text(track.formattedDuration)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(isCurrent ? Color.accentColor : .secondary)
            }
        }
        .padding(.vertical, 3)
    }
}
