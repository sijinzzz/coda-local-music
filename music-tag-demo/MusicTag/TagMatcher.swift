import Foundation

/// One online match candidate for a song.
struct MatchCandidate: Identifiable, Equatable {
    let id: Int
    let title: String
    let artist: String
    let album: String
    let coverURL: URL?
    let durationMs: Int

    var durationText: String {
        guard durationMs > 0 else { return "--:--" }
        let total = durationMs / 1000
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Online matching: NetEase first, LRCLIB as the lyrics fallback.
///
/// Verified 2026-12-17 with curl (no API key needed):
/// - NetEase search works for Chinese songs; iTunes CN returned
///   0 results for the same query, so iTunes is NOT used.
/// - NetEase lyrics work; LRCLIB returned empty for
///   "张杰 量身订做" but works for e.g. "911 I Do", so lyrics
///   try NetEase first, then LRCLIB.
enum TagMatcher {
    private static let userAgent = "Mozilla/5.0"

    private static func getJSON(from url: URL) async throws -> [String: Any] {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw NSError(domain: "TagMatcher", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "TagMatcher", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "返回的不是 JSON"])
        }
        return json
    }

    /// NetEase cloud search. Returns up to 5 candidates.
    static func searchNetEase(artist: String, title: String) async throws -> [MatchCandidate] {
        let keyword: String
        if artist.isEmpty || artist == "未知歌手" {
            keyword = title
        } else {
            keyword = "\(artist) \(title)"
        }
        guard let encoded = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return []
        }
        let url = URL(string: "https://music.163.com/api/cloudsearch/pc?s=\(encoded)&type=1&limit=5")!
        let json = try await getJSON(from: url)
        guard let result = json["result"] as? [String: Any],
              let songs = result["songs"] as? [[String: Any]] else {
            return []
        }
        return songs.compactMap { song in
            guard let id = song["id"] as? Int,
                  let name = song["name"] as? String else { return nil }
            let artistName = ((song["ar"] as? [[String: Any]])?.first?["name"] as? String) ?? ""
            let album = song["al"] as? [String: Any] ?? [:]
            let albumName = album["name"] as? String ?? ""
            let picURLString = album["picUrl"] as? String ?? ""
            return MatchCandidate(
                id: id,
                title: name,
                artist: artistName,
                album: albumName,
                coverURL: URL(string: picURLString),
                durationMs: song["dt"] as? Int ?? 0
            )
        }
    }

    /// NetEase lyrics (LRC text) for one song id.
    static func lyricsNetEase(songId: Int) async throws -> String? {
        let url = URL(string: "https://music.163.com/api/song/lyric?id=\(songId)&lv=-1&kv=-1&tv=-1")!
        let json = try await getJSON(from: url)
        let lyric = (json["lrc"] as? [String: Any])?["lyric"] as? String
        let trimmed = lyric?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    /// LRCLIB lyrics fallback (plain lyrics preferred, synced otherwise).
    static func lyricsLRCLIB(artist: String, title: String) async throws -> String? {
        let artistEncoded = artist.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let titleEncoded = title.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let url = URL(string: "https://lrclib.net/api/get?artist_name=\(artistEncoded)&track_name=\(titleEncoded)")!
        let json = try await getJSON(from: url)
        let plain = (json["plainLyrics"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !plain.isEmpty { return plain }
        let synced = (json["syncedLyrics"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return synced.isEmpty ? nil : synced
    }

    /// Cover image data. Tries the 500px NetEase variant first
    /// (`?param=500y500`), falls back to the original picUrl.
    static func coverData(for candidate: MatchCandidate) async -> (data: Data?, mime: String) {
        guard let base = candidate.coverURL else { return (nil, "image/jpeg") }
        let sized = URL(string: base.absoluteString + "?param=500y500") ?? base
        for url in [sized, base] {
            var request = URLRequest(url: url, timeoutInterval: 20)
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                   !data.isEmpty {
                    let mime = (http.value(forHTTPHeaderField: "Content-Type") ?? "image/jpeg")
                        .split(separator: ";").first.map(String.init) ?? "image/jpeg"
                    return (data, mime == "image/png" ? "image/png" : "image/jpeg")
                }
            } catch {
                continue
            }
        }
        return (nil, "image/jpeg")
    }
}
