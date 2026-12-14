import SwiftUI

struct AddToPlaylistSheet: View {
    let track: AudioTrack
    @ObservedObject var library: AudioLibraryManager
    @ObservedObject var player: AudioPlayerManager
    @ObservedObject var playlistManager: PlaylistManager

    @Environment(\.dismiss) private var dismiss
    @State private var isShowingNewPlaylistAlert = false
    @State private var newPlaylistName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        ArtworkView(artworkData: track.artworkData, cornerRadius: 8, symbolSize: 18)
                            .frame(width: 44, height: 44)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Text(track.artist)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.vertical, 2)
                }

                Section {
                    Button {
                        newPlaylistName = ""
                        isShowingNewPlaylistAlert = true
                    } label: {
                        Label("New Playlist", systemImage: "plus.circle.fill")
                            .font(.body.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                    }
                }

                if playlistManager.playlists.isEmpty {
                    Section {
                        Text("No playlists yet. Create one above to add this track.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section("Select Playlists") {
                        ForEach(playlistManager.playlists) { playlist in
                            let isIncluded = playlistManager.containsTrack(track.relativePath, in: playlist.id)
                            let count = playlistManager.trackCount(for: playlist, in: library.tracks)

                            Button {
                                playlistManager.toggleTrack(track.relativePath, in: playlist.id)
                                let updatedTracks = playlistManager.tracks(for: playlist, from: library.tracks)
                                player.syncPlaylistQueue(playlistID: playlist.id, tracks: updatedTracks)
                            } label: {
                                HStack(spacing: 12) {
                                    PlaylistIconView(size: 40, cornerRadius: 9, symbolSize: 16)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(playlist.name)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text("\(count) \(count == 1 ? "track" : "tracks")")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Image(systemName: isIncluded ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(isIncluded ? Color.accentColor : Color.secondary.opacity(0.45))
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Add to Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .alert("New Playlist", isPresented: $isShowingNewPlaylistAlert) {
                TextField("Playlist Name", text: $newPlaylistName)
                Button("Cancel", role: .cancel) {
                    newPlaylistName = ""
                }
                Button("Create") {
                    if let created = playlistManager.createPlaylist(name: newPlaylistName) {
                        playlistManager.addTracks([track.relativePath], to: created.id)
                    }
                    newPlaylistName = ""
                }
            } message: {
                Text("Enter a name for your new playlist.")
            }
        }
    }
}

struct PlaylistIconView: View {
    var size: CGFloat = 50
    var cornerRadius: CGFloat = 10
    var symbolSize: CGFloat = 20

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.24, green: 0.16, blue: 0.62),
                    Color(red: 0.48, green: 0.20, blue: 0.92),
                    Color(red: 0.96, green: 0.25, blue: 0.50)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: "music.note.list")
                .font(.system(size: symbolSize, weight: .semibold))
                .foregroundStyle(.white.opacity(0.94))
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 0.5)
        )
    }
}
