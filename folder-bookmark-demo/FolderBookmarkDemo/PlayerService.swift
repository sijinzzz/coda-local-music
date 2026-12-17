import AVFoundation
import Foundation
import MediaPlayer

/// Plays audio straight from the original file URL.
///
/// No copy, no download, no intermediate file. The only thing that
/// makes the URL readable is the folder's security scope, which this
/// service (re-)starts from the stored bookmark before playing and
/// keeps active while playback is running. Stopping access while a
/// song is playing would cut playback off, so access is *not* stopped
/// on pause — only when another folder is chosen or the player is torn
/// down.
final class PlayerService: ObservableObject {
    @Published private(set) var isPlaying = false
    @Published private(set) var currentURL: URL?

    private var player: AVPlayer?
    private var folderAccessURL: URL?
    private var itemObserver: NSObjectProtocol?

    private let logger: Logger

    init(logger: Logger) {
        self.logger = logger
    }

    deinit {
        stopFolderAccess()
        if let itemObserver {
            NotificationCenter.default.removeObserver(itemObserver)
        }
    }

    func play(song: Song, bookmarkData: Data?) {
        do {
            try configureAudioSession()
        } catch {
            logger.logError("配置 AVAudioSession 失败", error: error)
        }

        // Resolve the folder again so playback does not depend on an
        // access scope opened during enumeration and already closed.
        var fileURL = song.url
        if let bookmarkData {
            do {
                var isStale = false
                let folderURL = try URL(
                    resolvingBookmarkData: bookmarkData,
                    options: [],
                    relativeTo: nil,
                    bookmarkDataIsStale: &isStale
                )
                logger.log("播放：解析书签成功，stale=\(isStale)")
                if isStale {
                    logger.log("⚠️ 播放：书签已过期（stale），本次仍尝试播放，下次启动可能需要重新选择文件夹")
                }
                if folderAccessURL != folderURL {
                    stopFolderAccess()
                }
                if folderAccessURL == nil {
                    let granted = folderURL.startAccessingSecurityScopedResource()
                    logger.log("播放：startAccessingSecurityScopedResource=\(granted)")
                    if granted {
                        folderAccessURL = folderURL
                    } else {
                        logger.log("⚠️ 播放：未能取得文件夹访问权限，仍尝试用原 URL 播放")
                    }
                }
                fileURL = folderURL.appendingPathComponent(song.url.lastPathComponent)
            } catch {
                logger.logError("播放：解析书签失败，改用枚举时得到的原 URL", error: error)
            }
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
                logger.log("播放：解析逐文件书签成功，stale=\(isStale)")
                if folderAccessURL != resolvedFile {
                    stopFolderAccess()
                }
                if folderAccessURL == nil {
                    let granted = resolvedFile.startAccessingSecurityScopedResource()
                    logger.log("播放：startAccessingSecurityScopedResource=\(granted)")
                    if granted {
                        folderAccessURL = resolvedFile
                    }
                }
                fileURL = resolvedFile
            } catch {
                logger.logError("播放：解析逐文件书签失败，改用原 URL", error: error)
            }
        }

        logger.log("播放：\(song.fileName)")
        logger.log("播放 URL：\(fileURL.path)")

        let item = AVPlayerItem(url: fileURL)
        if let itemObserver {
            NotificationCenter.default.removeObserver(itemObserver)
        }
        itemObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] notification in
            let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
            self?.logger.logError("播放失败（AVPlayerItemFailedToPlayToEndTime）", error: error)
            self?.isPlaying = false
        }

        if player == nil {
            player = AVPlayer()
        }
        player?.replaceCurrentItem(with: item)
        player?.play()
        currentURL = fileURL
        isPlaying = true
        updateNowPlaying(song: song)
    }

    func pause() {
        player?.pause()
        isPlaying = false
        logger.log("已暂停")
    }

    func toggle(song: Song, bookmarkData: Data?) {
        if isPlaying, currentURL?.lastPathComponent == song.url.lastPathComponent {
            pause()
        } else {
            play(song: song, bookmarkData: bookmarkData)
        }
    }

    private func configureAudioSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [])
        try session.setActive(true)
        logger.log("AVAudioSession：category=playback，已激活（支持锁屏/后台）")
    }

    private func updateNowPlaying(song: Song) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
        ]
        if let duration = song.duration {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func stopFolderAccess() {
        if let folderAccessURL {
            folderAccessURL.stopAccessingSecurityScopedResource()
            logger.log("播放：已停止文件夹 security scope 访问")
            self.folderAccessURL = nil
        }
    }
}
