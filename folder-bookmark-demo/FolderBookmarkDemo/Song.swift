import Foundation

/// One audio file found inside the user-chosen folder.
///
/// `url` is the original file URL under the bookmarked folder. The file
/// itself is never copied and never read into memory as `Data`; playback
/// and metadata both work from this URL while the folder's security
/// scope is active.
struct Song: Identifiable, Equatable {
    /// Stable identity: the file path. Two files cannot share a path in
    /// one flat folder, and this avoids the integer-ID collisions that
    /// broke the earlier batch-import list.
    var id: String { url.path }

    let url: URL

    /// Shown immediately after enumeration, before metadata loads.
    var fileName: String { url.deletingPathExtension().lastPathComponent }

    var title: String
    var artist: String
    var duration: TimeInterval?
    var isMetadataLoaded: Bool

    /// Per-file bookmark, only used by the multi-file fallback
    /// (way 3): when the folder picker itself will not confirm a
    /// folder, each picked file gets its own bookmark so playback
    /// and metadata can resolve that file directly.
    var fileBookmarkData: Data? = nil

    init(url: URL) {
        self.url = url
        self.title = url.deletingPathExtension().lastPathComponent
        self.artist = "未知歌手"
        self.duration = nil
        self.isMetadataLoaded = false
    }

    var durationText: String {
        guard let duration, duration.isFinite, duration > 0 else { return "--:--" }
        let total = Int(duration)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    var subtitle: String {
        if isMetadataLoaded {
            return "\(artist) · \(durationText)"
        }
        return "正在读取元数据…"
    }
}
