import SwiftUI
import UIKit

@main
struct LocalPlayerApp: App {
    @StateObject private var library = AudioLibraryManager()
    @StateObject private var player = AudioPlayerManager()
    @StateObject private var playlistManager = PlaylistManager()

    var body: some Scene {
        WindowGroup {
            LibraryView(
                library: library,
                player: player,
                playlistManager: playlistManager
            )
            .task {
                await library.scanDocuments()
                player.syncLibrary(library.tracks)
            }
            .onChange(of: library.tracks) { _, newTracks in
                player.syncLibrary(newTracks)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                Task {
                    await library.scanDocuments()
                }
            }
            .onOpenURL { url in
                Task {
                    await library.handleIncomingURL(url)
                    if let imported = library.tracks.first(where: {
                        $0.url.lastPathComponent == url.lastPathComponent
                    }) {
                        player.play(track: imported, in: library.tracks)
                    }
                }
            }
        }
    }
}
