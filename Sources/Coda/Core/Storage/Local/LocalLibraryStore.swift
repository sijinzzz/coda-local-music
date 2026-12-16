import Foundation
import AVFoundation
import Combine

/// Imports, persists, deduplicates, and maps locally imported audio files.
///
/// Playback remains owned by `PlayerService`. This store only manages sandboxed
/// files, metadata, and the mapping from `LocalTrackRecord` to `Track`.
@MainActor
final class LocalLibraryStore: ObservableObject {
    static let shared = LocalLibraryStore()

    @Published private(set) var records: [LocalTrackRecord] = []

    private let fileManager = FileManager.default
    private let libraryDirectory: URL
    private let coverDirectory: URL
    private let metadataFile: URL

    private static let supportedExtensions: Set<String> = ["mp3", "m4a", "aac", "flac", "wav", "ogg"]

    private init() {
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        libraryDirectory = documents.appendingPathComponent("LocalLibrary", isDirectory: true)
        coverDirectory = libraryDirectory.appendingPathComponent("covers", isDirectory: true)
        metadataFile = support.appendingPathComponent("LocalLibrary/library.json")
    }

    // MARK: - Startup

    func start() async {
        createDirectoriesIfNeeded()
        loadSnapshot()
    }

    private func loadSnapshot() {
        guard let data = try? Data(contentsOf: metadataFile),
              let snapshot = try? JSONDecoder().decode(LocalLibrarySnapshot.self, from: data) else {
            records = []
            return
        }
        records = snapshot.records.sorted { $0.importedAt > $1.importedAt }
    }

    private func persist() {
        createDirectoriesIfNeeded()
        let snapshot = LocalLibrarySnapshot(version: 1, records: records)
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: metadataFile, options: .atomic)
    }

    private func createDirectoriesIfNeeded() {
        try? fileManager.createDirectory(at: libraryDirectory, withIntermediateDirectories: true)
        try? fileManager.createDirectory(at: coverDirectory, withIntermediateDirectories: true)
        try? fileManager.createDirectory(at: metadataFile.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    // MARK: - Import

    func importFiles(urls: [URL]) async {
        for url in urls {
            await importOne(url: url)
        }
        persist()
    }

    private func importOne(url: URL) async {
        let ext = url.pathExtension.lowercased()
        guard Self.supportedExtensions.contains(ext) else { return }

        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url) else { return }
        let hash = LocalTrackRecord.sha256Hex(of: data)
        guard !records.contains(where: { $0.fileHash == hash }) else { return }

        let fileURL = libraryDirectory.appendingPathComponent("\(hash).\(ext)")
        try? data.write(to: fileURL, options: .atomic)

        let metadata = await readMetadata(url: fileURL, fileExtension: ext)
        let uuid = UUID()
        let coverPath: String? = await exportArtwork(assetURL: fileURL, recordID: uuid.uuidString)
        let fallbackName = url.deletingPathExtension().lastPathComponent
        let fallback = Self.splitFileName(fallbackName)

        let record = LocalTrackRecord(
            localID: uuid.uuidString,
            fileHash: hash,
            fileName: fileURL.lastPathComponent,
            title: metadata.title ?? fallback.title,
            artist: metadata.artist ?? fallback.artist,
            album: metadata.album ?? "",
            durationMS: Int(metadata.duration * 1000),
            coverRelativePath: coverPath,
            fileExtension: ext,
            importedAt: Date(),
            trackID: LocalTrackRecord.makeTrackID(from: uuid)
        )
        records.insert(record, at: 0)
    }

    // MARK: - Metadata

    private struct AssetMetadata {
        let title: String?
        let artist: String?
        let album: String?
        let duration: TimeInterval
        let artworkData: Data?
    }

    private func readMetadata(url: URL, fileExtension: String) async -> AssetMetadata {
        let asset = AVAsset(url: url)
        do {
            let duration = try await asset.load(.duration).seconds
            let items = try await asset.load(.metadata)
            let title = try? await AVMetadataItem.metadataItems(
                from: items, filteredByIdentifier: .commonIdentifierTitle
            ).first?.load(.stringValue)
            let artist = try? await AVMetadataItem.metadataItems(
                from: items, filteredByIdentifier: .commonIdentifierArtist
            ).first?.load(.stringValue)
            let album = try? await AVMetadataItem.metadataItems(
                from: items, filteredByIdentifier: .commonIdentifierAlbumName
            ).first?.load(.stringValue)
            let artwork = try? await AVMetadataItem.metadataItems(
                from: items, filteredByIdentifier: .commonIdentifierArtwork
            ).first?.load(.dataValue)
            return AssetMetadata(title: title, artist: artist, album: album,
                                 duration: duration, artworkData: artwork)
        } catch {
            return AssetMetadata(title: nil, artist: nil, album: nil, duration: 0, artworkData: nil)
        }
    }

    private func exportArtwork(assetURL: URL, recordID: String) async -> String? {
        let asset = AVAsset(url: assetURL)
        guard let items = try? await asset.load(.metadata),
              let artworkItem = AVMetadataItem.metadataItems(
                from: items, filteredByIdentifier: .commonIdentifierArtwork
              ).first,
              let data = try? await artworkItem.load(.dataValue) else { return nil }
        let coverURL = coverDirectory.appendingPathComponent("\(recordID).jpg")
        try? data.write(to: coverURL, options: .atomic)
        return coverURL.lastPathComponent
    }

    static func splitFileName(_ name: String) -> (artist: String, title: String) {
        let parts = name.components(separatedBy: " - ")
        if parts.count >= 2 {
            return (artist: parts[0].trimmingCharacters(in: .whitespaces),
                    title: parts[1...].joined(separator: " - ").trimmingCharacters(in: .whitespaces))
        }
        return (artist: "", title: name.trimmingCharacters(in: .whitespaces))
    }

    // MARK: - Track mapping

    func makeTrack(for record: LocalTrackRecord) -> Track {
        let url = audioFileURL(record: record)
        let coverURL = coverURL(record: record)
        let artistName = record.artist.isEmpty ? "未知歌手" : record.artist
        let artistRef = ArtistRef(id: 0, name: artistName)
        let albumRef = AlbumRef(id: 0, name: record.album, picUrl: coverURL?.absoluteString)
        return Track(localRecord: record, fileURL: url, coverFileURL: coverURL, artist: artistRef, album: albumRef)
    }

    // MARK: - Removal

    func remove(localID: String) {
        guard let index = records.firstIndex(where: { $0.localID == localID }) else { return }
        let record = records[index]
        records.remove(at: index)

        try? fileManager.removeItem(at: audioFileURL(record: record))
        if let coverPath = record.coverRelativePath {
            try? fileManager.removeItem(at: coverDirectory.appendingPathComponent(coverPath))
        }
        persist()
    }

    func remove(matching fileURL: URL) {
        guard let record = records.first(where: { audioFileURL(record: $0) == fileURL }) else { return }
        remove(localID: record.localID)
    }

    func audioFileURL(record: LocalTrackRecord) -> URL {
        libraryDirectory.appendingPathComponent(record.fileName)
    }

    func coverURL(record: LocalTrackRecord) -> URL? {
        guard let coverPath = record.coverRelativePath else { return nil }
        return coverDirectory.appendingPathComponent(coverPath)
    }
}
