import Foundation
import AVFoundation
import Combine

/// References, persists, deduplicates, and maps audio files in a user-selected folder.
///
/// Playback remains owned by `PlayerService`. This store manages folder bookmarks,
/// metadata, exported thumbnails, and the mapping from `LocalTrackRecord` to `Track`.
@MainActor
final class LocalLibraryStore: ObservableObject {
    static let shared = LocalLibraryStore()

    @Published private(set) var records: [LocalTrackRecord] = []

    private let fileManager = FileManager.default
    private let libraryDirectory: URL
    private let coverDirectory: URL
    private let metadataFile: URL
    private var activeFolderURL: URL?
    private var activeAccessing = false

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
        cleanupLegacySandboxRecords()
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

    func importFolders(urls: [URL]) async {
        createDirectoriesIfNeeded()

        for url in urls {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }

            guard let bookmarkData = makeFolderBookmark(for: url) else { continue }
            let audioURLs = audioFiles(in: url)

            for fileURL in audioURLs {
                let relativePath = self.relativePath(of: fileURL, in: url)
                guard !records.contains(where: {
                    $0.folderBookmarkData == bookmarkData && $0.relativePath == relativePath
                }) else { continue }

                let fileExtension = fileURL.pathExtension.lowercased()
                let metadata = await readMetadata(url: fileURL, fileExtension: fileExtension)
                let uuid = UUID()
                let coverPath: String? = await exportArtwork(assetURL: fileURL, recordID: uuid.uuidString)
                let fallback = Self.splitFileName(fileURL.deletingPathExtension().lastPathComponent)

                let record = LocalTrackRecord(
                    localID: uuid.uuidString,
                    fileName: fileURL.lastPathComponent,
                    title: metadata.title ?? fallback.title,
                    artist: metadata.artist ?? fallback.artist,
                    album: metadata.album ?? "",
                    durationMS: Int(metadata.duration * 1000),
                    coverRelativePath: coverPath,
                    fileExtension: fileExtension,
                    importedAt: Date(),
                    trackID: LocalTrackRecord.makeTrackID(from: uuid),
                    folderBookmarkData: bookmarkData,
                    relativePath: relativePath
                )
                records.insert(record, at: 0)
            }
        }
        persist()
    }

    func importFolder(url: URL) async {
        await importFolders(urls: [url])
    }

    private func makeFolderBookmark(for folderURL: URL) -> Data? {
        #if os(macOS)
        let options: URL.BookmarkCreationOptions = .withSecurityScope
        #else
        let options: URL.BookmarkCreationOptions = .minimalBookmark
        #endif
        return try? folderURL.bookmarkData(
            options: options,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    private func audioFiles(in folderURL: URL) -> [URL] {
        guard let enumerator = fileManager.enumerator(
            at: folderURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles],
            errorHandler: nil
        ) else { return [] }

        var urls: [URL] = []
        while let item = enumerator.nextObject() as? URL {
            guard !item.hasDirectoryPath,
                  Self.supportedExtensions.contains(item.pathExtension.lowercased()) else { continue }
            urls.append(item)
        }
        return urls
    }

    private func relativePath(of fileURL: URL, in folderURL: URL) -> String {
        let folderPath = folderURL.standardizedFileURL.path
        let filePath = fileURL.standardizedFileURL.path
        guard filePath.hasPrefix(folderPath) else { return fileURL.lastPathComponent }
        return String(filePath.dropFirst(folderPath.count).dropFirst())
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

    func record(for trackID: Int) -> LocalTrackRecord? {
        records.first { $0.trackID == trackID }
    }

    func makeTrack(for record: LocalTrackRecord) -> Track {
        let url = resolvedFileURL(for: record)
        let coverURL = coverURL(record: record)
        let artistName = record.artist.isEmpty ? "未知歌手" : record.artist
        let artistRef = ArtistRef(id: 0, name: artistName)
        let albumRef = AlbumRef(id: 0, name: record.album, picUrl: coverURL?.absoluteString)
        return Track(
            localRecord: record,
            fileURL: url,
            coverFileURL: coverURL,
            artist: artistRef,
            album: albumRef
        )
    }

    // MARK: - Security-scoped source folder access

    func resolvedFileURL(for record: LocalTrackRecord) -> URL? {
        releaseAccess()
        guard let bookmarkData = record.folderBookmarkData,
              let relativePath = record.relativePath else { return nil }

        #if os(macOS)
        let resolutionOptions: URL.BookmarkResolutionOptions = [.withSecurityScope, .withoutUI]
        #else
        let resolutionOptions: URL.BookmarkResolutionOptions = .withoutUI
        #endif
        var isStale = false
        guard let folderURL = try? URL(
            resolvingBookmarkData: bookmarkData,
            options: resolutionOptions,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else { return nil }
        guard folderURL.startAccessingSecurityScopedResource() else { return nil }

        activeFolderURL = folderURL
        activeAccessing = true
        return folderURL.appendingPathComponent(relativePath)
    }

    func releaseAccess() {
        if activeAccessing, let folderURL = activeFolderURL {
            folderURL.stopAccessingSecurityScopedResource()
        }
        activeAccessing = false
        activeFolderURL = nil
    }

    // MARK: - Removal

    private func cleanupLegacySandboxRecords() {
        let legacy = records.filter { $0.folderBookmarkData == nil }
        guard !legacy.isEmpty else { return }

        for record in legacy {
            try? fileManager.removeItem(at: libraryDirectory.appendingPathComponent(record.fileName))
            if let coverPath = record.coverRelativePath {
                try? fileManager.removeItem(at: coverDirectory.appendingPathComponent(coverPath))
            }
        }
        records.removeAll { $0.folderBookmarkData == nil }
        persist()
    }

    func remove(localID: String) {
        guard let index = records.firstIndex(where: { $0.localID == localID }) else { return }
        let record = records[index]
        records.remove(at: index)

        // The audio file belongs to the user's source folder; only the exported
        // thumbnail copy in this app's sandbox is removed here.
        if let coverPath = record.coverRelativePath {
            try? fileManager.removeItem(at: coverDirectory.appendingPathComponent(coverPath))
        }
        persist()
    }

    func remove(matching fileURL: URL) {
        guard let record = records.first(where: {
            $0.relativePath == fileURL.lastPathComponent || $0.fileName == fileURL.lastPathComponent
        }) else { return }
        remove(localID: record.localID)
    }

    func remove(trackIDs: Set<Int>) {
        guard !trackIDs.isEmpty else { return }
        let matching = records.filter { trackIDs.contains($0.trackID) }
        for record in matching {
            remove(localID: record.localID)
        }
    }

    func audioFileURL(record: LocalTrackRecord) -> URL? {
        resolvedFileURL(for: record)
    }

    func coverURL(record: LocalTrackRecord) -> URL? {
        guard let coverPath = record.coverRelativePath else { return nil }
        return coverDirectory.appendingPathComponent(coverPath)
    }
}
