import Foundation
import CryptoKit

/// Persisted record for an audio file referenced from an on-device location.
///
/// Audio bytes stay at the selected original location. The record stores a
/// security-scoped file bookmark; older records may store a folder bookmark
/// plus a relative path. It is not registered in `OfflineStore` and does not
/// request an offline lease.
struct LocalTrackRecord: Codable, Identifiable, Hashable {
    /// UUID string, primary key for the local record.
    let localID: String
    /// Legacy SHA256 digest; retained for older records, no longer required for imports.
    let fileHash: String?
    /// Audio file name in the source folder.
    let fileName: String
    let title: String
    let artist: String
    let album: String
    /// Duration in milliseconds.
    let durationMS: Int
    /// Relative path for an exported embedded cover; nil when there is no cover.
    let coverRelativePath: String?
    let fileExtension: String
    let importedAt: Date
    /// Stable integer identifier mapped onto Coda `Track.id`.
    let trackID: Int
    /// Bookmark data for the selected source file, or a legacy source folder.
    let folderBookmarkData: Data?
    /// File name for a file bookmark, or path relative to a legacy folder bookmark.
    let relativePath: String?

    var id: String { localID }

    init(localID: String,
         fileHash: String? = nil,
         fileName: String,
         title: String,
         artist: String,
         album: String,
         durationMS: Int,
         coverRelativePath: String?,
         fileExtension: String,
         importedAt: Date,
         trackID: Int,
         folderBookmarkData: Data? = nil,
         relativePath: String? = nil) {
        self.localID = localID
        self.fileHash = fileHash
        self.fileName = fileName
        self.title = title
        self.artist = artist
        self.album = album
        self.durationMS = durationMS
        self.coverRelativePath = coverRelativePath
        self.fileExtension = fileExtension
        self.importedAt = importedAt
        self.trackID = trackID
        self.folderBookmarkData = folderBookmarkData
        self.relativePath = relativePath
    }

    static func makeTrackID(from uuid: UUID) -> Int {
        let bytes = uuid.uuid
        let value = withUnsafeBytes(of: bytes) { $0.load(as: UInt64.self) }
        return Int(bitPattern: UInt(value))
    }

    static func sha256Hex(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

/// Metadata container with a version field for future migrations.
struct LocalLibrarySnapshot: Codable {
    var version: Int
    var records: [LocalTrackRecord]
}
