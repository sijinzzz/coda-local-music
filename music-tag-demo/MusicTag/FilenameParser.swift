import Foundation

/// Parses a song's title/artist out of its file name.
///
/// Real-world files in the user's library look like
/// `[51ape.com]张杰 - 量身订做.mp3` or `911 - I Do.mp3`:
/// an optional `[...]` site prefix, then `歌手 - 歌名`.
///
/// This is only a fallback. Local AVFoundation metadata wins when
/// it exists; the filename parse is used when the file has no
/// embedded tags at all.
enum FilenameParser {
    /// Returns (artist, title). Artist is "未知歌手" when the
    /// filename carries no ` - ` separator.
    static func parse(fileName: String) -> (artist: String, title: String) {
        var base = (fileName as NSString).deletingPathExtension
        // Strip leading "[...]" prefixes, repeatedly, e.g.
        // "[51ape.com]张杰 - 量身订做" -> "张杰 - 量身订做".
        while base.hasPrefix("[") {
            guard let close = base.firstIndex(of: "]") else { break }
            base = String(base[base.index(after: close)...])
                .trimmingCharacters(in: .whitespaces)
        }
        base = base.trimmingCharacters(in: .whitespaces)
        if let range = base.range(of: " - ") {
            let artist = String(base[..<range.lowerBound])
                .trimmingCharacters(in: .whitespaces)
            let title = String(base[range.upperBound...])
                .trimmingCharacters(in: .whitespaces)
            if !artist.isEmpty, !title.isEmpty {
                return (artist, title)
            }
        }
        return ("未知歌手", base.isEmpty ? fileName : base)
    }
}
