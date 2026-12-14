import AVFoundation
import Foundation
import UIKit
import UniformTypeIdentifiers

@MainActor
final class AudioLibraryManager: ObservableObject {
    static let supportedExtensions: Set<String> = ["mp3", "m4a", "wav", "aac", "flac"]

    static let supportedContentTypes: [UTType] = {
        var types: [UTType] = [.mp3, .mpeg4Audio, .wav, .audio]
        for ext in ["flac", "aac", "m4a"] {
            if let type = UTType(filenameExtension: ext), !types.contains(type) {
                types.append(type)
            }
        }
        return types
    }()

    @Published private(set) var tracks: [AudioTrack] = []
    @Published private(set) var isScanning: Bool = false
    @Published var errorMessage: String?

    var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var totalSizeBytes: Int64 {
        tracks.reduce(0) { $0 + $1.fileSize }
    }

    var formattedTotalSize: String {
        if totalSizeBytes == 0 {
            return "0 KB"
        }
        return ByteCountFormatter.string(fromByteCount: totalSizeBytes, countStyle: .file)
    }

    var statusSummaryText: String {
        let count = tracks.count
        let trackLabel = count == 1 ? "track" : "tracks"
        return "\(count) \(trackLabel) • \(formattedTotalSize) • Auto-synced with Files"
    }

    init() {
        ensureDocumentsDirectoryExists()
    }

    private func ensureDocumentsDirectoryExists() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: documentsURL.path) {
            try? fm.createDirectory(at: documentsURL, withIntermediateDirectories: true)
        }
    }

    func scanDocuments() async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }

        ensureDocumentsDirectoryExists()
        let rootURL = documentsURL
        let audioURLs = Self.discoverAudioFiles(in: rootURL)

        var loadedTracks: [AudioTrack] = []
        loadedTracks.reserveCapacity(audioURLs.count)

        await withTaskGroup(of: AudioTrack?.self) { group in
            for url in audioURLs {
                group.addTask {
                    await Self.extractTrack(from: url)
                }
            }
            for await track in group {
                if let track {
                    loadedTracks.append(track)
                }
            }
        }

        loadedTracks.sort {
            $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }

        self.tracks = loadedTracks
    }

    func importFiles(from urls: [URL]) async {
        ensureDocumentsDirectoryExists()
        let fm = FileManager.default
        let destinationRoot = documentsURL.standardizedFileURL
        var failedCount = 0

        for sourceURL in urls {
            let accessing = sourceURL.startAccessingSecurityScopedResource()
            defer {
                if accessing {
                    sourceURL.stopAccessingSecurityScopedResource()
                }
            }

            let ext = sourceURL.pathExtension.lowercased()
            guard Self.supportedExtensions.contains(ext) else {
                continue
            }

            let standardizedSource = sourceURL.standardizedFileURL
            if standardizedSource.deletingLastPathComponent() == destinationRoot {
                continue
            }

            let destinationURL = uniqueDestinationURL(for: sourceURL.lastPathComponent, in: destinationRoot)
            do {
                try fm.copyItem(at: sourceURL, to: destinationURL)
            } catch {
                failedCount += 1
            }
        }

        if failedCount > 0 {
            errorMessage = "Could not import \(failedCount) file\(failedCount == 1 ? "" : "s"). Please try again."
        }

        await scanDocuments()
    }

    func handleIncomingURL(_ url: URL) async {
        await importFiles(from: [url])
    }

    func deleteTrack(_ track: AudioTrack) {
        let fm = FileManager.default
        do {
            if fm.fileExists(atPath: track.url.path) {
                try fm.removeItem(at: track.url)
            }
            tracks.removeAll { $0.id == track.id }
        } catch {
            errorMessage = "Failed to delete \"\(track.title)\": \(error.localizedDescription)"
        }
    }

    private func uniqueDestinationURL(for fileName: String, in directory: URL) -> URL {
        let fm = FileManager.default
        var candidate = directory.appendingPathComponent(fileName)
        guard fm.fileExists(atPath: candidate.path) else {
            return candidate
        }

        let baseName = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        var index = 1
        while fm.fileExists(atPath: candidate.path) {
            let newName = ext.isEmpty ? "\(baseName) (\(index))" : "\(baseName) (\(index)).\(ext)"
            candidate = directory.appendingPathComponent(newName)
            index += 1
        }
        return candidate
    }

    nonisolated private static func discoverAudioFiles(in rootURL: URL) -> [URL] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .creationDateKey, .contentModificationDateKey]
        guard let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return []
        }

        var results: [URL] = []
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey]),
                  values.isRegularFile == true else {
                continue
            }
            if supportedExtensions.contains(fileURL.pathExtension.lowercased()) {
                results.append(fileURL)
            }
        }
        return results
    }

    nonisolated private static func extractTrack(from url: URL) async -> AudioTrack? {
        let fileNameWithoutExtension = url.deletingPathExtension().lastPathComponent
        let fileExt = url.pathExtension.lowercased()

        let resourceValues = try? url.resourceValues(forKeys: [
            .fileSizeKey,
            .creationDateKey,
            .contentModificationDateKey
        ])
        let fileSize = Int64(resourceValues?.fileSize ?? 0)
        let dateAdded = resourceValues?.creationDate ?? resourceValues?.contentModificationDate ?? Date.distantPast

        let asset = AVURLAsset(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]
        )

        var durationSeconds: TimeInterval = 0
        if let duration = try? await asset.load(.duration) {
            let seconds = CMTimeGetSeconds(duration)
            if seconds.isFinite, seconds > 0 {
                durationSeconds = seconds
            }
        }

        var embeddedTitle: String?
        var embeddedArtist: String?
        var embeddedAlbum: String?
        var artworkData: Data?

        if let commonMetadata = try? await asset.load(.commonMetadata) {
            for item in commonMetadata {
                guard let key = item.commonKey else { continue }
                switch key {
                case .commonKeyTitle:
                    if let value = try? await item.load(.stringValue)?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !value.isEmpty {
                        embeddedTitle = value
                    }
                case .commonKeyArtist, .commonKeyCreator:
                    if embeddedArtist == nil,
                       let value = try? await item.load(.stringValue)?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !value.isEmpty {
                        embeddedArtist = value
                    }
                case .commonKeyAlbumName:
                    if let value = try? await item.load(.stringValue)?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !value.isEmpty {
                        embeddedAlbum = value
                    }
                case .commonKeyArtwork:
                    if artworkData == nil,
                       let data = try? await item.load(.dataValue),
                       !data.isEmpty {
                        artworkData = downsampleArtworkIfNeeded(data, maxDimension: 800)
                    }
                default:
                    break
                }
            }
        }

        let resolvedTitle = embeddedTitle ?? fileNameWithoutExtension
        let resolvedArtist = embeddedArtist ?? "Unknown Artist"

        return AudioTrack(
            id: url.standardizedFileURL.path,
            url: url,
            fileName: fileNameWithoutExtension,
            fileExtension: fileExt,
            title: resolvedTitle,
            artist: resolvedArtist,
            album: embeddedAlbum,
            duration: durationSeconds,
            fileSize: fileSize,
            dateAdded: dateAdded,
            artworkData: artworkData
        )
    }

    nonisolated private static func downsampleArtworkIfNeeded(_ data: Data, maxDimension: CGFloat) -> Data {
        guard let image = UIImage(data: data) else { return data }
        let maxSide = max(image.size.width, image.size.height)
        guard maxSide > maxDimension else { return data }

        let scale = maxDimension / maxSide
        let targetSize = CGSize(
            width: (image.size.width * scale).rounded(),
            height: (image.size.height * scale).rounded()
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: 0.85) ?? data
    }
}
