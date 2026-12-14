import Foundation
import UIKit

struct AudioTrack: Identifiable, Hashable, Sendable {
    let id: String
    let relativePath: String
    let url: URL
    let fileName: String
    let fileExtension: String
    let title: String
    let artist: String
    let album: String?
    let duration: TimeInterval
    let fileSize: Int64
    let dateAdded: Date
    let artworkData: Data?

    var artworkImage: UIImage? {
        guard let artworkData else { return nil }
        return UIImage(data: artworkData)
    }

    var formattedDuration: String {
        Self.formatTime(duration)
    }

    var formattedFileSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    var uppercaseFormat: String {
        fileExtension.uppercased()
    }

    static func formatTime(_ time: TimeInterval) -> String {
        guard time.isFinite, time >= 0 else { return "0:00" }
        let totalSeconds = Int(time.rounded(.down))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    static func formatRemainingTime(current: TimeInterval, duration: TimeInterval) -> String {
        let remaining = max(0, duration - current)
        return "-\(formatTime(remaining))"
    }
}
