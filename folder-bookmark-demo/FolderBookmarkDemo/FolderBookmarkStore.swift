import Foundation
import UIKit
import UniformTypeIdentifiers

/// Owns the whole verification chain:
///
/// choose folder (UIKit picker, singleton delegate)
///   → security-scoped bookmark → UserDefaults
///   → resolve on launch → single-layer enumeration
///   → background metadata (batches of 20) → AVPlayer from original URL
///
/// The store is a singleton held by the app (`@StateObject` in
/// `FolderBookmarkDemoApp`). The picker delegate is a *separate*
/// singleton (`FolderPickerDelegate.shared`); neither is a transient
/// SwiftUI coordinator, so neither can be released while the picker
/// or a callback is in flight.
final class FolderBookmarkStore: ObservableObject {
    static let shared = FolderBookmarkStore()

    let logger = Logger()

    @Published private(set) var songs: [Song] = []
    @Published private(set) var bookmarkStatus: String = "未选择文件夹"
    @Published private(set) var folderName: String = "—"
    @Published private(set) var isScanning = false
    @Published private(set) var isLoadingMetadata = false
    @Published private(set) var currentSong: Song?
    @Published private(set) var isPlaying = false

    private static let bookmarkKey = "folderBookmarkData"
    private static let audioExtensions: Set<String> = [
        "mp3", "m4a", "aac", "flac", "wav", "ogg",
    ]

    private let player: PlayerService
    private var bookmarkData: Data?
    private var metadataTask: Task<Void, Never>?

    private init() {
        self.player = PlayerService(logger: logger)
        // Playback state for the UI is owned by this store
        // (`isPlaying` / `currentSong` set in `play` / `pause`).
        // PlayerService only logs failures; it does not drive the UI,
        // so no Combine subscription between the two is needed.
        // Intentionally *not* loading the bookmark synchronously here:
        // `loadBookmarkOnLaunch()` is called from the app's
        // `.onAppear` so its logs appear in the on-screen log in order.
    }

    // MARK: - Launch

    func loadBookmarkOnLaunch() {
        logger.log("App 启动：开始解析已保存的书签")
        guard let data = UserDefaults.standard.data(forKey: Self.bookmarkKey) else {
            logger.log("App 启动：UserDefaults 里没有书签，请点「选择音乐文件夹」")
            bookmarkStatus = "未选择文件夹"
            return
        }
        logger.log("App 启动：找到已保存的书签，长度 \(data.count) 字节")
        bookmarkData = data
        loadFromBookmark()
    }

    // MARK: - Folder picker (UIKit, singleton delegate)

    func presentFolderPicker() {
        logger.log("点「选择音乐文件夹」：准备弹出 UIDocumentPickerViewController")
        logger.log("选择器配置：contentTypes=[.folder]，asCopy=false，只选文件夹")

        guard let rootViewController = Self.topViewController() else {
            logger.logError("找不到用于弹出选择器的 view controller")
            return
        }

        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [UTType.folder],
            asCopy: false
        )
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true

        let delegate = FolderPickerDelegate.shared
        delegate.onPicked = { [weak self] urls in
            self?.handlePickedFolder(urls: urls)
        }
        delegate.onCancelled = { [weak self] in
            self?.logger.log("选择器已取消（documentPickerWasCancelled），没有选文件夹")
        }
        picker.delegate = delegate

        logger.log("选择器已创建，delegate=FolderPickerDelegate.shared（单例，强持有）")
        rootViewController.present(picker, animated: true) {
            self.logger.log("选择器已弹出，等待用户在文件 App 里选文件夹")
        }
    }

    private func handlePickedFolder(urls: [URL]) {
        logger.log("✅ 回调触发：documentPicker:didPickDocumentsAt:，拿到 \(urls.count) 个 URL")
        guard let folderURL = urls.first else {
            logger.logError("回调拿到 0 个 URL，无法继续")
            return
        }
        logger.log("选中的文件夹：\(folderURL.path)")

        // 1. Security scope for bookmark creation.
        let granted = folderURL.startAccessingSecurityScopedResource()
        logger.log("startAccessingSecurityScopedResource=\(granted)")
        defer { folderURL.stopAccessingSecurityScopedResource() }

        // 2. Bookmark. This is the whole point of the demo: the bookmark
        // is what survives app restarts; the raw URL does not.
        // NOTE: `.withSecurityScope` is macOS-only and does not compile
        // on iOS (Xcode 27 build 6b23825e failed on it). On iOS use
        // `options: []` here and when resolving; the picked URL is
        // already security-scoped, and `startAccessingSecurityScopedResource`
        // is still the call that opens access.
        do {
            let data = try folderURL.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            logger.log("✅ bookmarkData 生成成功，长度 \(data.count) 字节")
            UserDefaults.standard.set(data, forKey: Self.bookmarkKey)
            logger.log("书签已存入 UserDefaults（key=\(Self.bookmarkKey)）")
            bookmarkData = data
            bookmarkStatus = "书签已保存"
            folderName = folderURL.lastPathComponent
        } catch {
            logger.logError("bookmarkData 生成失败", error: error)
            bookmarkStatus = "书签生成失败，请重新选择"
            return
        }

        // 3. Prove the bookmark chain end-to-end in this same session:
        // resolve the bookmark we just saved and enumerate from the
        // resolved URL, not from the picked URL.
        logger.log("开始用刚保存的书签重新解析并枚举（验证书签链）")
        loadFromBookmark()
    }

    // MARK: - Resolve + enumerate (single layer, no recursion)

    private func loadFromBookmark() {
        guard let data = bookmarkData ?? UserDefaults.standard.data(forKey: Self.bookmarkKey) else {
            bookmarkStatus = "未选择文件夹"
            return
        }
        bookmarkData = data

        let resolvedURL: URL
        do {
            var isStale = false
            resolvedURL = try URL(
                resolvingBookmarkData: data,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            logger.log("✅ 解析书签成功：\(resolvedURL.path)，stale=\(isStale)")
            if isStale {
                logger.log("⚠️ 书签已过期（stale=true），本次仍尝试枚举，建议重新选择文件夹生成新书签")
                bookmarkStatus = "书签已过期，请重新选择"
            } else {
                bookmarkStatus = "书签有效"
            }
            folderName = resolvedURL.lastPathComponent
        } catch {
            logger.logError("解析书签失败，请重新选择文件夹", error: error)
            bookmarkStatus = "书签解析失败，请重新选择"
            return
        }

        isScanning = true
        defer { isScanning = false }

        let granted = resolvedURL.startAccessingSecurityScopedResource()
        logger.log("枚举：startAccessingSecurityScopedResource=\(granted)")
        defer { resolvedURL.stopAccessingSecurityScopedResource() }

        let contents: [URL]
        do {
            // Single layer only. The confirmed test folder is flat
            // (~600 songs, no subfolders); recursion is deliberately
            // out of scope for this verification.
            contents = try FileManager.default.contentsOfDirectory(
                at: resolvedURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
            logger.log("枚举完成：文件夹内共 \(contents.count) 项（单层，不递归）")
        } catch {
            logger.logError("contentsOfDirectory 失败", error: error)
            bookmarkStatus = "枚举文件夹失败"
            return
        }

        var found: [Song] = []
        var skippedDirectories = 0
        var skippedNonAudio = 0
        for url in contents {
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
            if values?.isDirectory == true {
                skippedDirectories += 1
                continue
            }
            let ext = url.pathExtension.lowercased()
            guard Self.audioExtensions.contains(ext) else {
                skippedNonAudio += 1
                continue
            }
            found.append(Song(url: url))
        }
        found.sort { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
        logger.log("过滤完成：音频 \(found.count) 首，跳过目录 \(skippedDirectories) 个，非音频 \(skippedNonAudio) 个")
        if found.isEmpty {
            logger.log("⚠️ 枚举到 0 首音频：请确认选的是音乐文件夹，且文件扩展名在 mp3/m4a/aac/flac/wav/ogg 范围内")
        }

        songs = found
        startMetadataLoading()
    }

    // MARK: - Metadata (background, batches of 20)

    private func startMetadataLoading() {
        metadataTask?.cancel()
        guard !songs.isEmpty else { return }
        isLoadingMetadata = true
        let snapshot = songs
        let data = bookmarkData
        let logger = logger
        metadataTask = Task {
            await MetadataLoader.loadMetadata(for: snapshot, bookmarkData: data, logger: logger) { [weak self] batch in
                guard let self else { return }
                // Merge the batch back by file path.
                var merged = self.songs
                for updated in batch {
                    if let index = merged.firstIndex(where: { $0.url == updated.url }) {
                        merged[index] = updated
                    }
                }
                self.songs = merged
            }
            await MainActor.run { [weak self] in
                self?.isLoadingMetadata = false
            }
        }
    }

    // MARK: - Playback

    func play(song: Song) {
        currentSong = song
        isPlaying = true
        player.play(song: song, bookmarkData: bookmarkData)
        // PlayerService owns `isPlaying` truth; reflect it after play.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.isPlaying = self?.player.isPlaying ?? false
        }
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    func toggle(song: Song) {
        if isPlaying, currentSong?.url == song.url {
            pause()
        } else {
            play(song: song)
        }
    }

    func copyLog() {
        UIPasteboard.general.string = logger.fullText
        logger.log("日志已复制到剪贴板（共 \(logger.lines.count) 行）")
    }

    // MARK: - Helpers

    private static func topViewController() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
            let window = scene.windows.first(where: { $0.isKeyWindow }),
            let root = window.rootViewController
        else { return nil }
        var top = root
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }
}
