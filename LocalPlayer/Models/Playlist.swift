import Foundation

struct Playlist: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var name: String
    var trackFilenames: [String]
    let createdDate: Date

    init(
        id: UUID = UUID(),
        name: String,
        trackFilenames: [String] = [],
        createdDate: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.trackFilenames = trackFilenames
        self.createdDate = createdDate
    }
}
