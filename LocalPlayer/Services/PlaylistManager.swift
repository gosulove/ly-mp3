import Foundation

@MainActor
final class PlaylistManager: ObservableObject {
    @Published private(set) var playlists: [Playlist] = []

    private let storageURL: URL

    init() {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        let folder = appSupport.appendingPathComponent("LocalPlayer", isDirectory: true)
        if !fm.fileExists(atPath: folder.path) {
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        self.storageURL = folder.appendingPathComponent("playlists.json")
        loadPlaylists()
    }

    @discardableResult
    func createPlaylist(name: String) -> Playlist? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let playlist = Playlist(name: trimmed)
        playlists.insert(playlist, at: 0)
        savePlaylists()
        return playlist
    }

    func renamePlaylist(_ playlist: Playlist, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = playlists.firstIndex(where: { $0.id == playlist.id }) else {
            return
        }
        playlists[index].name = trimmed
        savePlaylists()
    }

    func deletePlaylist(_ playlist: Playlist) {
        playlists.removeAll { $0.id == playlist.id }
        savePlaylists()
    }

    func playlist(withID id: UUID) -> Playlist? {
        playlists.first { $0.id == id }
    }

    func containsTrack(_ trackFilename: String, in playlistID: UUID) -> Bool {
        guard let playlist = playlist(withID: playlistID) else { return false }
        return playlist.trackFilenames.contains(trackFilename)
    }

    func toggleTrack(_ trackFilename: String, in playlistID: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        if let existingIndex = playlists[index].trackFilenames.firstIndex(of: trackFilename) {
            playlists[index].trackFilenames.remove(at: existingIndex)
        } else {
            playlists[index].trackFilenames.append(trackFilename)
        }
        savePlaylists()
    }

    func addTracks(_ trackFilenames: [String], to playlistID: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        var existing = Set(playlists[index].trackFilenames)
        var changed = false
        for filename in trackFilenames where !existing.contains(filename) {
            playlists[index].trackFilenames.append(filename)
            existing.insert(filename)
            changed = true
        }
        if changed {
            savePlaylists()
        }
    }

    func removeTrack(_ trackFilename: String, from playlistID: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        playlists[index].trackFilenames.removeAll { $0 == trackFilename }
        savePlaylists()
    }

    func tracks(for playlist: Playlist, from allTracks: [AudioTrack]) -> [AudioTrack] {
        let currentPlaylist = self.playlist(withID: playlist.id) ?? playlist
        let trackMap = Dictionary(uniqueKeysWithValues: allTracks.map { ($0.relativePath, $0) })
        return currentPlaylist.trackFilenames.compactMap { trackMap[$0] }
    }

    func trackCount(for playlist: Playlist, in allTracks: [AudioTrack]) -> Int {
        let availableKeys = Set(allTracks.map(\.relativePath))
        return playlist.trackFilenames.reduce(0) { count, key in
            count + (availableKeys.contains(key) ? 1 : 0)
        }
    }

    func handleTrackRenamed(from oldFilename: String, to newFilename: String) {
        guard oldFilename != newFilename else { return }
        var changed = false
        for idx in playlists.indices {
            for trackIdx in playlists[idx].trackFilenames.indices {
                if playlists[idx].trackFilenames[trackIdx] == oldFilename {
                    playlists[idx].trackFilenames[trackIdx] = newFilename
                    changed = true
                }
            }
        }
        if changed {
            savePlaylists()
        }
    }

    func handleTrackDeleted(_ trackFilename: String) {
        var changed = false
        for idx in playlists.indices {
            let before = playlists[idx].trackFilenames.count
            playlists[idx].trackFilenames.removeAll { $0 == trackFilename }
            if playlists[idx].trackFilenames.count != before {
                changed = true
            }
        }
        if changed {
            savePlaylists()
        }
    }

    // MARK: - Persistence

    private func loadPlaylists() {
        guard let data = try? Data(contentsOf: storageURL) else {
            playlists = []
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([Playlist].self, from: data) {
            playlists = decoded
        }
    }

    private func savePlaylists() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(playlists) {
            try? data.write(to: storageURL, options: [.atomic])
        }
    }
}
