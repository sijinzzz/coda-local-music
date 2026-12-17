import AVFoundation
import Foundation
import UniformTypeIdentifiers

/// One song being tagged.
struct SongItem: Identifiable, Equatable, Sendable {
    let id = UUID()
    let fileName: String
    let ext: String
    var fileBookmarkData: Data?

    // Local metadata read from the file itself (may be empty).
    var localTitle: String
    var localArtist: String
    var localAlbum: String
    var duration: TimeInterval?

    // Editable working tags: start as local metadata, fall back
    // to the filename parse.
    var title: String
    var artist: String
    var album: String

    // Online match.
    var candidates: [MatchCandidate] = []
    var selectedCandidateID: Int?
    var coverData: Data?
    var coverMime: String = "image/jpeg"
    var lyrics: String?
    var status: MatchStatus = .pending

    var selectedCandidate: MatchCandidate? {
        candidates.first { $0.id == selectedCandidateID }
    }

    var hasLyrics: Bool { !(lyrics ?? "").isEmpty }

    enum MatchStatus: String, Sendable {
        case pending = "待匹配"
        case matching = "匹配中…"
        case matched = "已匹配"
        case unmatched = "未匹配"
    }
}

/// Owns the whole v1 chain:
///
/// pick files -> per-file bookmark (UserDefaults) -> local metadata
/// -> NetEase search, one song at a time -> cover + lyrics
/// -> user edits / picks a candidate -> export a tagged copy
/// (original file untouched) -> share sheet.
///
/// Matching is serial on purpose: the NetEase endpoint is an
/// unofficial one, so one request at a time instead of hammering it.
@MainActor
final class SongTagStore: ObservableObject {
    static let shared = SongTagStore()

    let logger = Logger()

    @Published private(set) var songs: [SongItem] = []
    @Published private(set) var isMatching = false
    @Published private(set) var isExporting = false
    @Published private(set) var exportResults: [String] = []
    @Published private(set) var exportURLs: [URL] = []
    @Published var showShare = false

    static let audioExtensions: Set<String> = [
        "mp3", "m4a", "aac", "flac", "ape", "wav", "wma", "ogg",
    ]
    private static let bookmarksKey = "musictag.fileBookmarks"

    private init() {}

    // MARK: - Picking

    /// Multi-file / single-file picker results end up here.
    func handlePickedFiles(urls: [URL]) {
        logger.log("✅ 选歌回调：共 \(urls.count) 个 URL")
        let audioURLs = urls.filter { Self.audioExtensions.contains($0.pathExtension.lowercased()) }
        logger.log("过滤音频文件：\(audioURLs.count) 首")
        guard !audioURLs.isEmpty else {
            logger.log("⚠️ 选到的文件里没有音频文件")
            return
        }
        Task { await addFiles(audioURLs) }
    }

    /// Folder picker result: enumerate one layer, then treat every
    /// audio file inside exactly like a picked file (each file gets
    /// its own bookmark).
    func handlePickedFolder(urls: [URL]) {
        guard let folderURL = urls.first else { return }
        logger.log("✅ 选文件夹回调：\(folderURL.path)")
        Task {
            let granted = folderURL.startAccessingSecurityScopedResource()
            defer { if granted { folderURL.stopAccessingSecurityScopedResource() } }
            do {
                let contents = try FileManager.default.contentsOfDirectory(
                    at: folderURL,
                    includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles]
                )
                let audioURLs = contents.filter {
                    (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true
                        && Self.audioExtensions.contains($0.pathExtension.lowercased())
                }
                logger.log("文件夹枚举：\(contents.count) 项，音频 \(audioURLs.count) 首")
                await addFiles(audioURLs)
            } catch {
                logger.logError("枚举文件夹失败", error: error)
            }
        }
    }

    /// Adds files: per-file bookmark, local metadata, then serial matching.
    private func addFiles(_ urls: [URL]) async {
        var newSongs: [SongItem] = []
        for url in urls {
            if songs.contains(where: { $0.fileName == url.lastPathComponent }) {
                logger.log("跳过已在列表里的：\(url.lastPathComponent)")
                continue
            }
            let granted = url.startAccessingSecurityScopedResource()
            defer { if granted { url.stopAccessingSecurityScopedResource() } }
            var bookmark: Data?
            do {
                bookmark = try url.bookmarkData(
                    options: [],
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )
            } catch {
                logger.logError("书签生成失败：\(url.lastPathComponent)", error: error)
            }
            let (localTitle, localArtist, localAlbum, duration) = await readLocalMetadata(url: url)
            let parsed = FilenameParser.parse(fileName: url.lastPathComponent)
            let title = localTitle.isEmpty ? parsed.title : localTitle
            let artist = localArtist.isEmpty ? parsed.artist : localArtist
            let album = localAlbum
            newSongs.append(SongItem(
                fileName: url.lastPathComponent,
                ext: url.pathExtension.lowercased(),
                fileBookmarkData: bookmark,
                localTitle: localTitle,
                localArtist: localArtist,
                localAlbum: localAlbum,
                duration: duration,
                title: title,
                artist: artist,
                album: album
            ))
            logger.log("已加入：\(url.lastPathComponent)（标题：\(title)，歌手：\(artist)）")
        }
        songs.append(contentsOf: newSongs)
        saveBookmarks()
        await matchAll()
    }

    /// Reads AVFoundation common metadata (title/artist/album)
    /// and duration. Never reads the file into memory as Data.
    private func readLocalMetadata(url: URL) async -> (String, String, String, TimeInterval?) {
        let asset = AVURLAsset(url: url)
        var title = "", artist = "", album = ""
        var duration: TimeInterval?
        do {
            let metadata = try await asset.load(.commonMetadata)
            for item in metadata {
                guard let value = item.stringValue, !value.isEmpty else { continue }
                switch item.identifier {
                case .commonIdentifierTitle: title = value
                case .commonIdentifierArtist: artist = value
                case .commonIdentifierAlbumName: album = value
                default: break
                }
            }
            let loaded = try await asset.load(.duration)
            if loaded.seconds.isFinite, loaded.seconds > 0 { duration = loaded.seconds }
        } catch {
            logger.log("⚠️ 本地元数据读取失败（用文件名解析）：\(url.lastPathComponent)")
        }
        return (title, artist, album, duration)
    }

    // MARK: - Bookmarks (per file, options: [])

    private func saveBookmarks() {
        let list = songs.compactMap { $0.fileBookmarkData }
        if let encoded = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(encoded, forKey: Self.bookmarksKey)
        }
    }

    /// On launch: resolve saved per-file bookmarks and rebuild the
    /// list, then resume matching for anything still unmatched.
    func loadOnLaunch() {
        logger.log("App 启动：开始解析已保存的逐文件书签")
        guard let encoded = UserDefaults.standard.data(forKey: Self.bookmarksKey),
              let list = try? JSONDecoder().decode([Data].self, from: encoded),
              !list.isEmpty else {
            logger.log("App 启动：没有已保存的歌曲，请选歌")
            return
        }
        logger.log("App 启动：找到逐文件书签 \(list.count) 个")
        Task {
            var restored: [SongItem] = []
            for data in list {
                do {
                    var isStale = false
                    let url = try URL(resolvingBookmarkData: data, options: [],
                                      relativeTo: nil, bookmarkDataIsStale: &isStale)
                    let granted = url.startAccessingSecurityScopedResource()
                    defer { if granted { url.stopAccessingSecurityScopedResource() } }
                    let (localTitle, localArtist, localAlbum, duration) = await readLocalMetadata(url: url)
                    let parsed = FilenameParser.parse(fileName: url.lastPathComponent)
                    let title = localTitle.isEmpty ? parsed.title : localTitle
                    let artist = localArtist.isEmpty ? parsed.artist : localArtist
                    restored.append(SongItem(
                        fileName: url.lastPathComponent,
                        ext: url.pathExtension.lowercased(),
                        fileBookmarkData: data,
                        localTitle: localTitle,
                        localArtist: localArtist,
                        localAlbum: localAlbum,
                        duration: duration,
                        title: title,
                        artist: artist,
                        album: localAlbum
                    ))
                } catch {
                    logger.logError("逐文件书签解析失败，跳过 1 个", error: error)
                }
            }
            songs = restored
            logger.log("恢复歌曲：\(restored.count) 首")
            await matchAll()
        }
    }

    // MARK: - Matching (serial)

    func matchAll() async {
        guard !isMatching else { return }
        isMatching = true
        defer { isMatching = false }
        for song in songs where song.candidates.isEmpty {
            await matchOne(songID: song.id)
        }
        logger.log("匹配完成：\(songs.filter { !$0.candidates.isEmpty }.count)/\(songs.count) 首有候选")
    }

    func rematch(songID: UUID) {
        Task {
            if let index = songs.firstIndex(where: { $0.id == songID }) {
                songs[index].candidates = []
                songs[index].selectedCandidateID = nil
                songs[index].coverData = nil
                songs[index].lyrics = nil
                songs[index].status = .pending
            }
            await matchOne(songID: songID)
        }
    }

    private func matchOne(songID: UUID) async {
        guard let index = songs.firstIndex(where: { $0.id == songID }) else { return }
        songs[index].status = .matching
        let title = songs[index].title
        let artist = songs[index].artist
        logger.log("匹配：\(artist) - \(title)")
        do {
            let candidates = try await TagMatcher.searchNetEase(artist: artist, title: title)
            if candidates.isEmpty {
                songs[index].status = .unmatched
                logger.log("⚠️ 未匹配：\(artist) - \(title)（网易云无结果）")
                return
            }
            songs[index].candidates = candidates
            let first = candidates[0]
            songs[index].selectedCandidateID = first.id
            songs[index].status = .matched
            logger.log("✅ 匹配：\(first.artist) - \(first.title)，专辑《\(first.album)》")
            await applyCandidate(songID: songID, candidate: first)
        } catch {
            songs[index].status = .unmatched
            logger.logError("匹配失败：\(artist) - \(title)", error: error)
        }
    }

    /// Applies a candidate: adopt its title/artist/album, fetch
    /// cover, fetch lyrics (NetEase, then LRCLIB).
    private func applyCandidate(songID: UUID, candidate: MatchCandidate) async {
        guard let index = songs.firstIndex(where: { $0.id == songID }) else { return }
        songs[index].title = candidate.title
        songs[index].artist = candidate.artist
        songs[index].album = candidate.album
        songs[index].selectedCandidateID = candidate.id

        let (cover, mime) = await TagMatcher.coverData(for: candidate)
        if let cover {
            songs[index].coverData = cover
            songs[index].coverMime = mime
            logger.log("封面已下载：\(cover.count) 字节（\(mime)）")
        } else {
            logger.log("⚠️ 封面下载失败：\(candidate.title)")
        }

        var lyrics: String?
        do {
            lyrics = try await TagMatcher.lyricsNetEase(songId: candidate.id)
            if lyrics != nil { logger.log("歌词已取到（网易云）") }
        } catch {
            logger.log("⚠️ 网易云歌词失败，试 LRCLIB")
        }
        if lyrics == nil {
            do {
                lyrics = try await TagMatcher.lyricsLRCLIB(artist: candidate.artist, title: candidate.title)
                if lyrics != nil { logger.log("歌词已取到（LRCLIB）") }
            } catch {
                logger.log("⚠️ LRCLIB 歌词也失败")
            }
        }
        songs[index].lyrics = lyrics
        if lyrics == nil {
            logger.log("⚠️ 这首歌没有歌词：\(candidate.title)")
        }
    }

    /// User picks another candidate from the search results.
    func selectCandidate(songID: UUID, candidateID: Int) {
        Task {
            guard let index = songs.firstIndex(where: { $0.id == songID }),
                  let candidate = songs[index].candidates.first(where: { $0.id == candidateID }) else { return }
            logger.log("换候选：\(candidate.artist) - \(candidate.title)")
            await applyCandidate(songID: songID, candidate: candidate)
        }
    }

    /// User edits title/artist/album by hand.
    func updateSong(songID: UUID, title: String, artist: String, album: String) {
        guard let index = songs.firstIndex(where: { $0.id == songID }) else { return }
        songs[index].title = title
        songs[index].artist = artist
        songs[index].album = album
        logger.log("已改标签：\(artist) - \(title)《\(album)》")
    }

    func removeSong(songID: UUID) {
        songs.removeAll { $0.id == songID }
        saveBookmarks()
    }

    // MARK: - Export (tagged copies; originals untouched)

    private struct ExportJob: Sendable {
        let fileName: String
        let ext: String
        let bookmark: Data?
        let title: String
        let artist: String
        let album: String
        let lyrics: String?
        let coverData: Data?
        let coverMime: String
    }

    func exportAll() {
        guard !isExporting, !songs.isEmpty else { return }
        isExporting = true
        exportResults = []
        exportURLs = []
        logger.log("开始导出 \(songs.count) 首，目标：Documents/MusicTagExport/")
        let jobs = songs.map { song in
            ExportJob(fileName: song.fileName, ext: song.ext, bookmark: song.fileBookmarkData,
                      title: song.title, artist: song.artist, album: song.album,
                      lyrics: song.lyrics, coverData: song.coverData, coverMime: song.coverMime)
        }
        Task {
            let outcome = await Task.detached(priority: .userInitiated) { () -> (urls: [URL], lines: [String]) in
                var urls: [URL] = []
                var lines: [String] = []
                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
                let exportDir = docs.appendingPathComponent("MusicTagExport")
                for job in jobs {
                    guard let bookmark = job.bookmark else {
                        lines.append("❌ \(job.fileName)：没有书签，跳过")
                        continue
                    }
                    do {
                        var isStale = false
                        let originalURL = try URL(resolvingBookmarkData: bookmark, options: [],
                                                  relativeTo: nil, bookmarkDataIsStale: &isStale)
                        let granted = originalURL.startAccessingSecurityScopedResource()
                        defer { if granted { originalURL.stopAccessingSecurityScopedResource() } }
                        let originalData = try Data(contentsOf: originalURL)
                        let baseName = "\(job.artist) - \(job.title)"
                        let input = TagExporter.ExportInput(
                            title: job.title, artist: job.artist, album: job.album,
                            lyrics: job.lyrics, coverData: job.coverData, coverMime: job.coverMime)
                        let results = try TagExporter.export(
                            originalData: originalData, ext: job.ext, baseName: baseName,
                            input: input, directory: exportDir)
                        for result in results {
                            urls.append(exportDir.appendingPathComponent(result.fileName))
                            lines.append("✅ \(result.fileName)：\(result.kind)" +
                                         (result.note.isEmpty ? "" : "（\(result.note)）"))
                        }
                    } catch {
                        lines.append("❌ \(job.fileName)：导出失败：\(error.localizedDescription)")
                    }
                }
                return (urls, lines)
            }.value
            exportURLs = outcome.urls
            exportResults = outcome.lines
            for line in outcome.lines { logger.log(line) }
            logger.log("导出完成：\(outcome.urls.count) 个文件")
            isExporting = false
            if !outcome.urls.isEmpty { showShare = true }
        }
    }
}
