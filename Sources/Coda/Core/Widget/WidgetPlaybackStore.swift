#if os(iOS)
import Foundation
import CryptoKit
import WidgetKit

/// Playback snapshot shared by the main app and its home-screen widget.
///
/// The widget extension runs in a separate process, so it cannot read the
/// main player's published state directly. On a provisioned installation the
/// two targets share this App Group container; without that entitlement the
/// widget falls back to its empty placeholder.
struct WidgetPlaybackState: Codable, Equatable {
    var title: String
    var artist: String
    /// Absolute file URL inside the shared App Group container.
    var coverFileURL: String?
    /// Remote artwork URL for online tracks; unused for imported local files.
    var coverRemoteURL: String?
    var isPlaying: Bool
    var updatedAt: Date
}

@MainActor
final class WidgetPlaybackStore {
    static let shared = WidgetPlaybackStore()

    nonisolated static let groupIdentifier = "group.wow.caicai.coda.local"
    private nonisolated static let stateKey = "widget.playback-state.v1"
    private nonisolated static let coverDirectoryName = "WidgetCovers"

    private var defaults: UserDefaults? { UserDefaults(suiteName: Self.groupIdentifier) }

    func publish(track: Track?, isPlaying: Bool) {
        guard let track else {
            clear()
            return
        }

        let coverURL = sharedCoverURL(for: track)
        let state = WidgetPlaybackState(
            title: track.name,
            artist: track.artistNames,
            coverFileURL: coverURL.fileURL?.absoluteString,
            coverRemoteURL: coverURL.remoteURL,
            isPlaying: isPlaying,
            updatedAt: Date()
        )

        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults?.set(data, forKey: Self.stateKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func clear() {
        defaults?.removeObject(forKey: Self.stateKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    nonisolated static func loadState() -> WidgetPlaybackState? {
        guard let defaults = UserDefaults(suiteName: groupIdentifier),
              let data = defaults.data(forKey: stateKey) else { return nil }
        return try? JSONDecoder().decode(WidgetPlaybackState.self, from: data)
    }

    private func sharedCoverURL(for track: Track) -> (fileURL: URL?, remoteURL: String?) {
        let remoteString = track.album.picUrl
        guard let sourceURL = track.localCoverFileURL ?? remoteString.flatMap(URL.init(string:)) else {
            return (nil, remoteString)
        }

        if sourceURL.isFileURL {
            guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.groupIdentifier),
                  let data = try? Data(contentsOf: sourceURL) else {
                return (nil, remoteString)
            }
            let coverDirectory = container
                .appendingPathComponent("Library/Caches", isDirectory: true)
                .appendingPathComponent(Self.coverDirectoryName, isDirectory: true)
            try? FileManager.default.createDirectory(at: coverDirectory, withIntermediateDirectories: true)

            let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            let ext = sourceURL.pathExtension.isEmpty ? "jpg" : sourceURL.pathExtension
            let fileURL = coverDirectory.appendingPathComponent("\(hash).\(ext)")
            if !FileManager.default.fileExists(atPath: fileURL.path) {
                try? data.write(to: fileURL, options: .atomic)
            }
            return (fileURL, nil)
        }

        return (nil, remoteString)
    }
}

@MainActor
public enum WidgetDeepLinkHandler {
    public static func handle(_ url: URL) {
        guard url.scheme == "codalocal" else { return }
        let player = PlayerService.shared
        switch url.host {
        case "player":
            switch url.path {
            case "/toggle": player.togglePlayPause()
            case "/next": player.next()
            case "/previous": player.previous()
            default: break
            }
        default: break
        }
    }
}
#endif
