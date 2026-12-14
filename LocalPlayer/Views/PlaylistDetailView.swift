import SwiftUI

struct PlaylistDetailView: View {
    let playlistID: UUID
    @ObservedObject var library: AudioLibraryManager
    @ObservedObject var player: AudioPlayerManager
    @ObservedObject var playlistManager: PlaylistManager
    let onOpenNowPlaying: () -> Void

    @State private var isShowingAddTracks = false
    @State private var isShowingRenameAlert = false
    @State private var renameText = ""

    private var playlist: Playlist? {
        playlistManager.playlist(withID: playlistID)
    }

    private var playlistTracks: [AudioTrack] {
        guard let playlist else { return [] }
        return playlistManager.tracks(for: playlist, from: library.tracks)
    }

    private var formattedTotalSize: String {
        let totalBytes = playlistTracks.reduce(0) { $0 + $1.fileSize }
        if totalBytes == 0 { return "0 KB" }
        return ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
    }

    var body: some View {
        Group {
            if let playlist {
                if playlistTracks.isEmpty {
                    emptyPlaylistView
                } else {
                    trackListView(for: playlist)
                }
            } else {
                ContentUnavailableView(
                    "Playlist Unavailable",
                    systemImage: "music.note.list",
                    description: Text("This playlist has been deleted.")
                )
            }
        }
        .navigationTitle(playlist?.name ?? "Playlist")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if let playlist {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            renameText = playlist.name
                            isShowingRenameAlert = true
                        } label: {
                            Label("Rename Playlist", systemImage: "pencil")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Playlist Options")

                    Button {
                        isShowingAddTracks = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityLabel("Add Tracks")
                }
            }
        }
        .sheet(isPresented: $isShowingAddTracks) {
            if let playlist {
                AddTracksToPlaylistSheet(
                    playlist: playlist,
                    library: library,
                    player: player,
                    playlistManager: playlistManager
                )
            }
        }
        .alert("Rename Playlist", isPresented: $isShowingRenameAlert) {
            TextField("Playlist Name", text: $renameText)
            Button("Cancel", role: .cancel) {
                renameText = ""
            }
            Button("Save") {
                if let playlist {
                    playlistManager.renamePlaylist(playlist, to: renameText)
                }
                renameText = ""
            }
        } message: {
            Text("Enter a new name for this playlist.")
        }
    }

    // MARK: - Subviews

    private func trackListView(for playlist: Playlist) -> some View {
        List {
            Section {
                ForEach(playlistTracks) { track in
                    let isCurrent = player.currentTrack?.id == track.id
                    TrackRowView(
                        track: track,
                        isCurrent: isCurrent,
                        isPlaying: isCurrent && player.isPlaying
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        handleTrackTap(track, in: playlist)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            removeTrackFromPlaylist(track, playlist: playlist)
                        } label: {
                            Label("Remove from Playlist", systemImage: "minus.circle")
                        }
                    }
                    .contextMenu {
                        Button(role: .destructive) {
                            removeTrackFromPlaylist(track, playlist: playlist)
                        } label: {
                            Label("Remove from Playlist", systemImage: "minus.circle")
                        }
                    }
                }
            } header: {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Button {
                            if let first = playlistTracks.first {
                                player.isShuffleEnabled = false
                                player.play(track: first, in: playlistTracks, playlistID: playlist.id)
                            }
                        } label: {
                            Label("Play", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.borderedProminent)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                        Button {
                            if let randomTrack = playlistTracks.randomElement() {
                                player.isShuffleEnabled = true
                                player.play(track: randomTrack, in: playlistTracks, playlistID: playlist.id)
                            }
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.bordered)
                        .tint(.accentColor)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    HStack(spacing: 6) {
                        Image(systemName: "music.note.list")
                            .font(.caption2)
                            .foregroundStyle(Color.accentColor)

                        let count = playlistTracks.count
                        Text("\(count) \(count == 1 ? "track" : "tracks") • \(formattedTotalSize)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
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
                .textCase(nil)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 12, trailing: 0))
            }
        }
        .listStyle(.insetGrouped)
    }

    private var emptyPlaylistView: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.12))
                    .frame(width: 84, height: 84)

                Image(systemName: "music.note.list")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }

            VStack(spacing: 8) {
                Text("No Tracks Yet")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)

                Text("Tap + above to add MP3 tracks from your library to this playlist.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Button {
                isShowingAddTracks = true
            } label: {
                Label("Add Tracks", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .clipShape(Capsule())
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }

    // MARK: - Actions

    private func handleTrackTap(_ track: AudioTrack, in playlist: Playlist) {
        if player.currentTrack?.id == track.id && player.activePlaylistID == playlist.id {
            if player.isPlaying {
                onOpenNowPlaying()
            } else {
                player.resume()
            }
        } else {
            player.play(track: track, in: playlistTracks, playlistID: playlist.id)
        }
    }

    private func removeTrackFromPlaylist(_ track: AudioTrack, playlist: Playlist) {
        playlistManager.removeTrack(track.relativePath, from: playlist.id)
        let updated = playlistManager.tracks(for: playlist, from: library.tracks)
        player.syncPlaylistQueue(playlistID: playlist.id, tracks: updated)
    }
}

private struct AddTracksToPlaylistSheet: View {
    let playlist: Playlist
    @ObservedObject var library: AudioLibraryManager
    @ObservedObject var player: AudioPlayerManager
    @ObservedObject var playlistManager: PlaylistManager

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var selectedKeys: Set<String> = []

    private var alreadyInPlaylistKeys: Set<String> {
        let current = playlistManager.playlist(withID: playlist.id) ?? playlist
        return Set(current.trackFilenames)
    }

    private var filteredTracks: [AudioTrack] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return library.tracks }
        return library.tracks.filter {
            $0.title.localizedCaseInsensitiveContains(query) ||
            $0.artist.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if library.tracks.isEmpty {
                    ContentUnavailableView(
                        "No Local Tracks",
                        systemImage: "music.note",
                        description: Text("Import MP3 files into your library first.")
                    )
                } else {
                    List(filteredTracks) { track in
                        let isAlreadyAdded = alreadyInPlaylistKeys.contains(track.relativePath)
                        let isSelected = isAlreadyAdded || selectedKeys.contains(track.relativePath)

                        Button {
                            guard !isAlreadyAdded else { return }
                            if selectedKeys.contains(track.relativePath) {
                                selectedKeys.remove(track.relativePath)
                            } else {
                                selectedKeys.insert(track.relativePath)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(
                                        isAlreadyAdded
                                            ? Color.secondary.opacity(0.5)
                                            : (isSelected ? Color.accentColor : Color.secondary.opacity(0.45))
                                    )

                                ArtworkView(artworkData: track.artworkData, cornerRadius: 8, symbolSize: 16)
                                    .frame(width: 44, height: 44)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.title)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(isAlreadyAdded ? .secondary : .primary)
                                        .lineLimit(1)

                                    Text(isAlreadyAdded ? "Already in playlist" : track.artist)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                Text(track.formattedDuration)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(isAlreadyAdded)
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Add Tracks")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search tracks or artists"
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(selectedKeys.isEmpty ? "Add" : "Add (\(selectedKeys.count))") {
                        let orderedKeys = library.tracks
                            .map(\.relativePath)
                            .filter { selectedKeys.contains($0) }
                        playlistManager.addTracks(orderedKeys, to: playlist.id)
                        let updated = playlistManager.tracks(for: playlist, from: library.tracks)
                        player.syncPlaylistQueue(playlistID: playlist.id, tracks: updated)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(selectedKeys.isEmpty)
                }
            }
        }
    }
}
