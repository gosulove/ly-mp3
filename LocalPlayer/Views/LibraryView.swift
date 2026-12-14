import SwiftUI
import UniformTypeIdentifiers

enum LibrarySegment: String, CaseIterable, Identifiable {
    case playlists = "Playlists"
    case recentlyAdded = "Recently Added"
    case allTracks = "All Tracks"

    var id: String { rawValue }
}

struct LibraryView: View {
    @ObservedObject var library: AudioLibraryManager
    @ObservedObject var player: AudioPlayerManager
    @ObservedObject var playlistManager: PlaylistManager

    @State private var selectedSegment: LibrarySegment = .playlists
    @State private var searchText: String = ""
    @State private var isShowingImporter: Bool = false
    @State private var isShowingNowPlaying: Bool = false

    // Single-track rename state
    @State private var trackToRename: AudioTrack?
    @State private var renameTrackText: String = ""

    // Track -> Playlist assignment sheet
    @State private var trackForPlaylistSheet: AudioTrack?

    // Playlist create / rename state
    @State private var isShowingNewPlaylistAlert: Bool = false
    @State private var newPlaylistName: String = ""
    @State private var playlistToRename: Playlist?
    @State private var renamePlaylistText: String = ""

    private var displayedTracks: [AudioTrack] {
        let sorted: [AudioTrack]
        switch selectedSegment {
        case .allTracks, .playlists:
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

    private var displayedPlaylists: [Playlist] {
        let trimmedQuery = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return playlistManager.playlists }
        return playlistManager.playlists.filter {
            $0.name.localizedCaseInsensitiveContains(trimmedQuery)
        }
    }

    private var searchPrompt: String {
        selectedSegment == .playlists ? "Search playlists" : "Search tracks"
    }

    var body: some View {
        NavigationStack {
            Group {
                if selectedSegment == .playlists {
                    playlistsView
                } else if library.tracks.isEmpty && !library.isScanning {
                    emptyLibraryView
                } else if displayedTracks.isEmpty && !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(spacing: 0) {
                        headerControls
                        Spacer()
                        ContentUnavailableView.search(text: searchText)
                        Spacer()
                    }
                    .background(Color(.systemGroupedBackground))
                } else {
                    trackListView
                }
            }
            .navigationTitle("LY MP3 Player")
            .navigationBarTitleDisplayMode(.large)
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: searchPrompt
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            isShowingImporter = true
                        } label: {
                            Label("Add Song", systemImage: "music.note")
                        }

                        Button {
                            newPlaylistName = ""
                            isShowingNewPlaylistAlert = true
                        } label: {
                            Label("Add Playlist", systemImage: "text.badge.plus")
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityLabel("Add")
                }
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
        .sheet(item: $trackForPlaylistSheet) { track in
            AddToPlaylistSheet(
                track: track,
                library: library,
                player: player,
                playlistManager: playlistManager
            )
        }
        .alert(
            "Rename Track",
            isPresented: Binding(
                get: { trackToRename != nil },
                set: { if !$0 { trackToRename = nil } }
            )
        ) {
            TextField("Track Name", text: $renameTrackText)
            Button("Cancel", role: .cancel) {
                trackToRename = nil
                renameTrackText = ""
            }
            Button("Save") {
                if let track = trackToRename {
                    performTrackRename(track, newName: renameTrackText)
                }
                trackToRename = nil
                renameTrackText = ""
            }
        } message: {
            Text("Enter a new name for this audio file.")
        }
        .alert("New Playlist", isPresented: $isShowingNewPlaylistAlert) {
            TextField("Playlist Name", text: $newPlaylistName)
            Button("Cancel", role: .cancel) {
                newPlaylistName = ""
            }
            Button("Create") {
                playlistManager.createPlaylist(name: newPlaylistName)
                newPlaylistName = ""
            }
        } message: {
            Text("Enter a name for your new playlist.")
        }
        .alert(
            "Rename Playlist",
            isPresented: Binding(
                get: { playlistToRename != nil },
                set: { if !$0 { playlistToRename = nil } }
            )
        ) {
            TextField("Playlist Name", text: $renamePlaylistText)
            Button("Cancel", role: .cancel) {
                playlistToRename = nil
                renamePlaylistText = ""
            }
            Button("Save") {
                if let playlist = playlistToRename {
                    playlistManager.renamePlaylist(playlist, to: renamePlaylistText)
                }
                playlistToRename = nil
                renamePlaylistText = ""
            }
        } message: {
            Text("Enter a new name for this playlist.")
        }
        .alert(
            "Error",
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
            Picker("Library View", selection: $selectedSegment) {
                ForEach(LibrarySegment.allCases) { segment in
                    Text(segment.rawValue).tag(segment)
                }
            }
            .pickerStyle(.segmented)

            if selectedSegment == .allTracks {
                statusCapsule
            }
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

    private var listHeaderSection: some View {
        VStack(spacing: 12) {
            Picker("Library View", selection: $selectedSegment) {
                ForEach(LibrarySegment.allCases) { segment in
                    Text(segment.rawValue).tag(segment)
                }
            }
            .pickerStyle(.segmented)

            if selectedSegment == .allTracks {
                statusCapsule
            }
        }
        .textCase(nil)
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 12, trailing: 0))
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
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            deleteTrack(track)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }

                        Button {
                            beginTrackRename(track)
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                        .tint(.orange)

                        Button {
                            trackForPlaylistSheet = track
                        } label: {
                            Label("Playlist", systemImage: "text.badge.plus")
                        }
                        .tint(.indigo)
                    }
                    .contextMenu {
                        Button {
                            trackForPlaylistSheet = track
                        } label: {
                            Label("Add to Playlist...", systemImage: "text.badge.plus")
                        }

                        Button {
                            beginTrackRename(track)
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }

                        Divider()

                        Button(role: .destructive) {
                            deleteTrack(track)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            } header: {
                listHeaderSection
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await library.scanDocuments()
        }
    }

    @ViewBuilder
    private var playlistsView: some View {
        if displayedPlaylists.isEmpty {
            ScrollView {
                VStack(spacing: 0) {
                    headerControls

                    if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        VStack(spacing: 16) {
                            ZStack {
                                Circle()
                                    .fill(Color.accentColor.opacity(0.12))
                                    .frame(width: 84, height: 84)

                                Image(systemName: "music.note.list")
                                    .font(.system(size: 34, weight: .semibold))
                                    .foregroundStyle(Color.accentColor)
                            }
                            .padding(.top, 56)

                            VStack(spacing: 8) {
                                Text("No Playlists Yet")
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(.primary)

                                Text("Tap + above and choose Add Playlist to organize your tracks.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 32)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        ContentUnavailableView.search(text: searchText)
                            .padding(.top, 48)
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .refreshable {
                await library.scanDocuments()
            }
        } else {
            List {
                Section {
                    ForEach(displayedPlaylists) { playlist in
                        let count = playlistManager.trackCount(for: playlist, in: library.tracks)

                        NavigationLink {
                            PlaylistDetailView(
                                playlistID: playlist.id,
                                library: library,
                                player: player,
                                playlistManager: playlistManager,
                                onOpenNowPlaying: { isShowingNowPlaying = true }
                            )
                        } label: {
                            HStack(spacing: 12) {
                                PlaylistIconView(size: 50, cornerRadius: 10, symbolSize: 20)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(playlist.name)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)

                                    Text("\(count) \(count == 1 ? "track" : "tracks")")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer(minLength: 8)
                            }
                            .padding(.vertical, 3)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                playlistManager.deletePlaylist(playlist)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }

                            Button {
                                renamePlaylistText = playlist.name
                                playlistToRename = playlist
                            } label: {
                                Label("Rename", systemImage: "pencil")
                            }
                            .tint(.orange)
                        }
                        .contextMenu {
                            Button {
                                renamePlaylistText = playlist.name
                                playlistToRename = playlist
                            } label: {
                                Label("Rename", systemImage: "pencil")
                            }

                            Button(role: .destructive) {
                                playlistManager.deletePlaylist(playlist)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    listHeaderSection
                }
            }
            .listStyle(.insetGrouped)
            .refreshable {
                await library.scanDocuments()
            }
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

                        Text("Drop MP3s into Files > On My iPhone > MP3 Player, or tap + above to import.")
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
        if player.currentTrack?.id == track.id && player.activePlaylistID == nil {
            if player.isPlaying {
                isShowingNowPlaying = true
            } else {
                player.resume()
            }
        } else {
            player.play(track: track, in: displayedTracks, playlistID: nil)
        }
    }

    private func beginTrackRename(_ track: AudioTrack) {
        renameTrackText = track.title
        trackToRename = track
    }

    private func performTrackRename(_ track: AudioTrack, newName: String) {
        let oldID = track.id
        let oldRelativePath = track.relativePath
        guard let updatedTrack = library.renameTrack(track, to: newName) else { return }
        playlistManager.handleTrackRenamed(from: oldRelativePath, to: updatedTrack.relativePath)
        player.handleTrackRenamed(oldID: oldID, updatedTrack: updatedTrack)
    }

    private func deleteTrack(_ track: AudioTrack) {
        player.handleTrackDeleted(track)
        playlistManager.handleTrackDeleted(track.relativePath)
        library.deleteTrack(track)
    }
}
