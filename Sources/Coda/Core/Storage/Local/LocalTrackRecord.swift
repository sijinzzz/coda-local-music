import Foundation
import CryptoKit

/// Persisted record for an audio file imported into the on-device local library.
///
/// The file lives in the app sandbox; playback receives its `fileURL` directly.
/// It is not registered in `OfflineStore` and does not request an offline lease.
struct LocalTrackRecord: Codable, Identifiable, Hashable {
    /// UUID string, primary key for the local record.
    let localID: String
    /// SHA256 hex digest used for duplicate detection.
    let fileHash: String
    /// Audio file name relative to `Documents/LocalLibrary`.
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

    var id: String { localID }

    init(localID: String,
         fileHash: String,
         fileName: String,
         title: String,
         artist: String,
         album: String,
         durationMS: Int,
         coverRelativePath: String?,
         fileExtension: String,
         importedAt: Date,
         trackID: Int) {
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
