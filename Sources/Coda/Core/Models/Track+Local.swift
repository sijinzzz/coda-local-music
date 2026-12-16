import Foundation

extension Track {
    /// Construct a playable track from a local-library record.
    ///
    /// `platformSong` stays nil and `localFileURL` points at the referenced audio
    /// file in the user-selected source folder. `PlayerService` handles that
    /// file before any online source lookup.
    init(localRecord: LocalTrackRecord, fileURL: URL?, coverFileURL: URL?, artist: ArtistRef, album: AlbumRef) {
        self.id = localRecord.trackID
        self.name = localRecord.title
        self.platformSong = nil
        self.artists = [artist]
        self.album = album
        self.durationMS = localRecord.durationMS
        self.alias = []
        self.transNames = []
        self.fee = 0
        self.mvID = 0
        self.trackNo = 0
        self.disc = nil
        self.noCopyright = false
        self.isCloud = false
        self.embeddedPrivilege = nil
        self.localFileURL = fileURL
        self.localBookmarkData = localRecord.folderBookmarkData
        self.localRelativePath = localRecord.relativePath
        self.localCoverFileURL = coverFileURL
    }
}
