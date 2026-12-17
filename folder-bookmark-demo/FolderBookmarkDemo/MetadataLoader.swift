import AVFoundation
import Foundation

/// Reads audio metadata without copying or fully loading any file.
///
/// `AVURLAsset` reads only the header/metadata; it never does
/// `Data(contentsOf:)`. Loading runs on a background task and reports
/// back in batches of 20, so ~600 songs cannot block the UI the way the
/// earlier main-thread, file-by-file import did.
///
/// The caller is responsible for the security scope: each batch resolves
/// the folder bookmark, starts accessing it, loads that batch, then
/// stops accessing it. That keeps every batch self-contained and makes
/// a stale-bookmark failure visible per batch instead of silently
/// producing empty metadata for all 600 songs.
enum MetadataLoader {
    static func loadMetadata(
        for songs: [Song],
        bookmarkData: Data?,
        logger: Logger,
        onBatch: @escaping ([Song]) -> Void
    ) async {
        guard !songs.isEmpty else { return }
        logger.log("开始读取元数据，共 \(songs.count) 首，每 20 首回主线程更新一次")

        for (batchIndex, batch) in songs.chunked(into: 20).enumerated() {
            var folderURL: URL?
            var didStartAccessing = false

            if let bookmarkData {
                do {
                    var isStale = false
                    let resolved = try URL(
                        resolvingBookmarkData: bookmarkData,
                        options: [],
                        relativeTo: nil,
                        bookmarkDataIsStale: &isStale
                    )
                    folderURL = resolved
                    didStartAccessing = resolved.startAccessingSecurityScopedResource()
                    logger.log("元数据第 \(batchIndex + 1) 批：解析书签成功，stale=\(isStale)，startAccessing=\(didStartAccessing)")
                } catch {
                    logger.logError("元数据第 \(batchIndex + 1) 批：解析书签失败，跳过本批", error: error)
                    continue
                }
            }

            defer {
                if didStartAccessing, let folderURL {
                    folderURL.stopAccessingSecurityScopedResource()
                }
            }

            var updated: [Song] = []
            for song in batch {
                // Re-derive the file URL from the freshly resolved folder
                // so it is valid under this batch's security scope.
                let fileURL: URL
                var fileAccessURL: URL?
                var didStartFileAccess = false
                if let folderURL {
                    fileURL = folderURL.appendingPathComponent(song.url.lastPathComponent)
                } else if let fileBookmark = song.fileBookmarkData {
                    // Way 3: resolve this file's own bookmark.
                    do {
                        var isStale = false
                        let resolvedFile = try URL(
                            resolvingBookmarkData: fileBookmark,
                            options: [],
                            relativeTo: nil,
                            bookmarkDataIsStale: &isStale
                        )
                        fileURL = resolvedFile
                        fileAccessURL = resolvedFile
                        didStartFileAccess = resolvedFile.startAccessingSecurityScopedResource()
                    } catch {
                        logger.log("⚠️ 元数据：逐文件书签解析失败（保留文件名）：\(song.fileName)")
                        continue
                    }
                } else {
                    fileURL = song.url
                }

                var copy = song
                let asset = AVURLAsset(url: fileURL)
                do {
                    let metadata = try await asset.load(.commonMetadata)
                    if let title = metadata.first(where: { $0.identifier == .commonIdentifierTitle })?.stringValue,
                       !title.isEmpty {
                        copy.title = title
                    }
                    if let artist = metadata.first(where: { $0.identifier == .commonIdentifierArtist })?.stringValue,
                       !artist.isEmpty {
                        copy.artist = artist
                    }
                    let duration = try await asset.load(.duration)
                    if duration.seconds.isFinite, duration.seconds > 0 {
                        copy.duration = duration.seconds
                    }
                    copy.isMetadataLoaded = true
                } catch {
                    // One unreadable file must not abort the other 599.
                    logger.log("⚠️ 元数据读取失败（保留文件名）：\(song.fileName)")
                }
                updated.append(copy)
                if didStartFileAccess, let fileAccessURL {
                    fileAccessURL.stopAccessingSecurityScopedResource()
                }
            }

            // `defer` above runs at the end of this loop iteration, after
            // the batch has been loaded and before the next batch starts.
            // Report the batch on the main thread first.
            let finished = updated
            await MainActor.run { onBatch(finished) }
            logger.log("元数据第 \(batchIndex + 1) 批完成：\(finished.count) 首")
        }

        logger.log("元数据读取全部完成")
    }
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0 else { return [self] }
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}
