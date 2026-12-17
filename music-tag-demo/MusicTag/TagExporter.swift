import Foundation

/// Writes matched tags into a COPY of the original file.
///
/// The original file is never touched. MP3 gets a new ID3v2.3 tag,
/// FLAC gets a rebuilt VORBIS_COMMENT + PICTURE block, and every
/// other format is copied as-is with a cover.jpg and .lrc sidecar
/// next to it. No third-party libraries: all of this is byte
/// manipulation on Data.
///
/// WARNING (unverified locally): there is no Mac / Swift toolchain
/// in the build environment, so this writer has NOT been compiled
/// or run. It must be verified on a real device: export one MP3
/// and one FLAC, then check the copy in another player / tag
/// reader (title, artist, album, lyrics, cover).
enum TagExporter {
    struct ExportInput {
        let title: String
        let artist: String
        let album: String
        let lyrics: String?
        let coverData: Data?
        let coverMime: String
    }

    struct ExportResult {
        let fileName: String
        let kind: String
        let note: String
    }

    // MARK: - Entry point

    /// Exports one song. Returns the written files' results.
    /// - Parameters:
    ///   - originalData: the original file's bytes (read while its
    ///     security scope is active).
    ///   - ext: original file extension, lowercased, without dot.
    ///   - baseName: output file name without extension
    ///     ("歌手 - 歌名").
    ///   - input: matched tags, cover and lyrics.
    ///   - directory: the export directory (created if needed).
    static func export(originalData: Data, ext: String, baseName: String,
                       input: ExportInput, directory: URL) throws -> [ExportResult] {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let safeBase = sanitize(baseName)
        switch ext {
        case "mp3":
            let tagged = writeMP3(data: originalData, input: input)
            let url = directory.appendingPathComponent("\(safeBase).mp3")
            try tagged.write(to: url)
            return [ExportResult(fileName: url.lastPathComponent, kind: "MP3 内嵌 ID3v2.3",
                                 note: "标题/歌手/专辑/歌词/封面已写入副本")]
        case "flac":
            let tagged = writeFLAC(data: originalData, input: input)
            let url = directory.appendingPathComponent("\(safeBase).flac")
            try tagged.write(to: url)
            return [ExportResult(fileName: url.lastPathComponent, kind: "FLAC 内嵌标签",
                                 note: "VORBIS_COMMENT + 封面已写入副本")]
        default:
            // Other formats: copy as-is, plus sidecars.
            let url = directory.appendingPathComponent("\(safeBase).\(ext)")
            try originalData.write(to: url)
            var results = [ExportResult(fileName: url.lastPathComponent, kind: "原样复制",
                                        note: "此格式未内嵌标签，已导出封面和歌词文件")]
            if let cover = input.coverData {
                let coverURL = directory.appendingPathComponent("\(safeBase).cover.jpg")
                try cover.write(to: coverURL)
                results.append(ExportResult(fileName: coverURL.lastPathComponent, kind: "封面文件", note: ""))
            }
            if let lyrics = input.lyrics, !lyrics.isEmpty {
                let lrcURL = directory.appendingPathComponent("\(safeBase).lrc")
                try lyrics.write(to: lrcURL, atomically: true, encoding: .utf8)
                results.append(ExportResult(fileName: lrcURL.lastPathComponent, kind: "歌词文件", note: ""))
            }
            return results
        }
    }

    /// "歌手 - 歌名" -> a file-system-safe base name.
    static func sanitize(_ name: String) -> String {
        let bad: [Character] = ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]
        var out = name
        for ch in bad { out = out.replacingOccurrences(of: String(ch), with: "-") }
        out = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return out.isEmpty ? "未知歌曲" : out
    }

    // MARK: - Byte helpers

    private static func u32BE(_ value: UInt32) -> Data {
        Data([UInt8((value >> 24) & 0xFF), UInt8((value >> 16) & 0xFF),
              UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF)])
    }

    private static func u32LE(_ value: UInt32) -> Data {
        Data([UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF),
              UInt8((value >> 16) & 0xFF), UInt8((value >> 24) & 0xFF)])
    }

    /// ID3 synchsafe size: 4 bytes, 7 bits each.
    private static func synchsafe(_ value: Int) -> Data {
        Data([UInt8((value >> 21) & 0x7F), UInt8((value >> 14) & 0x7F),
              UInt8((value >> 7) & 0x7F), UInt8(value & 0x7F)])
    }

    private static func readSynchsafe(_ data: Data, offset: Int) -> Int {
        let b0 = Int(data[offset]) & 0x7F
        let b1 = Int(data[offset + 1]) & 0x7F
        let b2 = Int(data[offset + 2]) & 0x7F
        let b3 = Int(data[offset + 3]) & 0x7F
        return (b0 << 21) | (b1 << 14) | (b2 << 7) | b3
    }

    private static func readU32BE(_ data: Data, offset: Int) -> UInt32 {
        (UInt32(data[offset]) << 24) | (UInt32(data[offset + 1]) << 16)
            | (UInt32(data[offset + 2]) << 8) | UInt32(data[offset + 3])
    }

    private static func readU32LE(_ data: Data, offset: Int) -> UInt32 {
        UInt32(data[offset]) | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16) | (UInt32(data[offset + 3]) << 24)
    }

    private static func readU16BE(_ data: Data, offset: Int) -> UInt16 {
        (UInt16(data[offset]) << 8) | UInt16(data[offset + 1])
    }

    /// UTF-16LE with BOM, as ID3v2.3 encoding 3 requires.
    private static func utf16WithBOM(_ string: String) -> Data {
        var out = Data([0xFF, 0xFE])
        if let encoded = string.data(using: .utf16LittleEndian) {
            out.append(encoded)
        }
        return out
    }

    // MARK: - MP3 / ID3v2.3

    /// One ID3v2.3 frame: 4-byte ID + 4-byte big-endian size
    /// + 2-byte flags (0) + payload.
    private static func id3Frame(id: String, payload: Data) -> Data {
        var frame = Data()
        frame.append(Data(id.utf8))
        frame.append(u32BE(UInt32(payload.count)))
        frame.append(Data([0, 0]))
        frame.append(payload)
        return frame
    }

    /// Text frame, encoding 3 (UTF-16 with BOM), terminated 00 00.
    /// Encoding 3 — NOT ISO-8859-1, or Chinese turns to garbage.
    private static func textFrame(id: String, text: String) -> Data? {
        guard !text.isEmpty else { return nil }
        var payload = Data([3])
        payload.append(utf16WithBOM(text))
        payload.append(Data([0, 0]))
        return id3Frame(id: id, payload: payload)
    }

    /// USLT (unsynchronised lyrics): encoding 3, language "eng",
    /// empty content descriptor (UTF-16, terminated), then lyrics.
    private static func usltFrame(lyrics: String) -> Data? {
        guard !lyrics.isEmpty else { return nil }
        var payload = Data([3])
        payload.append(Data("eng".utf8))
        payload.append(Data([0xFF, 0xFE, 0, 0])) // empty descriptor
        payload.append(utf16WithBOM(lyrics))
        return id3Frame(id: "USLT", payload: payload)
    }

    /// APIC (attached picture): encoding 3, mime + 00, type 3
    /// (front cover), empty UTF-16 description, image bytes.
    private static func apicFrame(cover: Data, mime: String) -> Data? {
        guard !cover.isEmpty else { return nil }
        var payload = Data([3])
        payload.append(Data(mime.utf8))
        payload.append(Data([0]))
        payload.append(Data([3]))
        payload.append(Data([0xFF, 0xFE, 0, 0])) // empty description
        payload.append(cover)
        return id3Frame(id: "APIC", payload: payload)
    }

    private static func writeMP3(data: Data, input: ExportInput) -> Data {
        var audio = data
        // Strip an existing ID3v2 header (10-byte header +
        // synchsafe size). The old tag's frames are dropped.
        if audio.count >= 10,
           audio[0] == 0x49, audio[1] == 0x44, audio[2] == 0x33 { // "ID3"
            let tagSize = readSynchsafe(audio, offset: 6)
            let total = 10 + tagSize
            if total <= audio.count {
                audio = audio.subdata(in: total..<audio.count)
            }
        }
        // Strip a trailing ID3v1 tag (128 bytes, starts with "TAG").
        if audio.count >= 128,
           audio[audio.count - 128] == 0x54, audio[audio.count - 127] == 0x41,
           audio[audio.count - 126] == 0x47 {
            audio = audio.subdata(in: 0..<(audio.count - 128))
        }

        var frames = Data()
        if let frame = textFrame(id: "TIT2", text: input.title) { frames.append(frame) }
        if let frame = textFrame(id: "TPE1", text: input.artist) { frames.append(frame) }
        if let frame = textFrame(id: "TALB", text: input.album) { frames.append(frame) }
        if let lyrics = input.lyrics, let frame = usltFrame(lyrics: lyrics) { frames.append(frame) }
        if let cover = input.coverData, let frame = apicFrame(cover: cover, mime: input.coverMime) {
            frames.append(frame)
        }

        var out = Data()
        out.append(Data("ID3".utf8))
        out.append(Data([3, 0, 0])) // version 2.3, flags 0
        out.append(synchsafe(frames.count))
        out.append(frames)
        out.append(audio)
        return out
    }

    // MARK: - FLAC

    /// Width/height of a JPEG or PNG, for the PICTURE block.
    /// Returns (0, 0) when the format is unknown; the picture
    /// still embeds fine, players just don't know its size upfront.
    static func imageSize(of data: Data) -> (width: Int, height: Int) {
        // PNG: IHDR at bytes 16..23, big-endian.
        if data.count >= 24,
           data[0] == 0x89, data[1] == 0x50, data[2] == 0x4E, data[3] == 0x47 {
            return (Int(readU32BE(data, offset: 16)), Int(readU32BE(data, offset: 20)))
        }
        // JPEG: scan markers for a SOF0/1/2 frame.
        guard data.count > 4, data[0] == 0xFF, data[1] == 0xD8 else { return (0, 0) }
        var offset = 2
        while offset + 9 < data.count {
            guard data[offset] == 0xFF else { break }
            let marker = data[offset + 1]
            if marker == 0xD9 || marker == 0xDA { break } // EOI / SOS
            let length = Int(readU16BE(data, offset: offset + 2))
            if length < 2 || offset + 2 + length > data.count { break }
            if marker == 0xC0 || marker == 0xC1 || marker == 0xC2 {
                let height = Int(readU16BE(data, offset: offset + 5))
                let width = Int(readU16BE(data, offset: offset + 7))
                return (width, height)
            }
            offset += 2 + length
        }
        return (0, 0)
    }

    private static func vorbisCommentBlock(input: ExportInput) -> Data {
        var body = Data()
        let vendor = Data("MusicTag".utf8)
        body.append(u32LE(UInt32(vendor.count)))
        body.append(vendor)
        var comments: [String] = []
        if !input.title.isEmpty { comments.append("TITLE=\(input.title)") }
        if !input.artist.isEmpty { comments.append("ARTIST=\(input.artist)") }
        if !input.album.isEmpty { comments.append("ALBUM=\(input.album)") }
        if let lyrics = input.lyrics, !lyrics.isEmpty { comments.append("LYRICS=\(lyrics)") }
        body.append(u32LE(UInt32(comments.count)))
        for comment in comments {
            let bytes = Data(comment.utf8)
            body.append(u32LE(UInt32(bytes.count)))
            body.append(bytes)
        }
        return body
    }

    private static func pictureBlock(cover: Data, mime: String) -> Data {
        let size = imageSize(of: cover)
        var body = Data()
        body.append(u32BE(3)) // picture type 3: front cover
        let mimeData = Data(mime.utf8)
        body.append(u32BE(UInt32(mimeData.count)))
        body.append(mimeData)
        body.append(u32BE(0)) // empty description
        body.append(u32BE(UInt32(size.width)))
        body.append(u32BE(UInt32(size.height)))
        body.append(u32BE(24)) // colour depth
        body.append(u32BE(0)) // colours (0 = unknown)
        body.append(u32BE(UInt32(cover.count)))
        body.append(cover)
        return body
    }

    private static func writeFLAC(data: Data, input: ExportInput) -> Data {
        // Not a FLAC file at all: return the bytes unchanged and
        // let the caller fall back to copy + sidecars. (The caller
        // only routes .flac here, so this is a safety net.)
        guard data.count >= 4,
              data[0] == 0x66, data[1] == 0x4C, data[2] == 0x61, data[3] == 0x43 else { // "fLaC"
            return data
        }
        // Parse existing metadata blocks: 1-byte header (last flag
        // + type) + 3-byte big-endian length + payload. Keep every
        // block except VORBIS_COMMENT (4) and PICTURE (6); the
        // audio frames start right after the last metadata block.
        struct Block { let type: Int; let payload: Data }
        var kept: [Block] = []
        var offset = 4
        var audioStart = data.count
        while offset + 4 <= data.count {
            let header = data[offset]
            let type = Int(header & 0x7F)
            let isLast = (header & 0x80) != 0
            let length = (Int(data[offset + 1]) << 16) | (Int(data[offset + 2]) << 8) | Int(data[offset + 3])
            let payloadStart = offset + 4
            let payloadEnd = min(payloadStart + length, data.count)
            if type != 4 && type != 6 {
                kept.append(Block(type: type, payload: data.subdata(in: payloadStart..<payloadEnd)))
            }
            offset = payloadEnd
            if isLast {
                audioStart = offset
                break
            }
        }
        // If parsing broke, give up cleanly: return the original.
        if audioStart > data.count { return data }

        var newBlocks: [Block] = kept
        newBlocks.append(Block(type: 4, payload: vorbisCommentBlock(input: input)))
        if let cover = input.coverData, !cover.isEmpty {
            newBlocks.append(Block(type: 6, payload: pictureBlock(cover: cover, mime: input.coverMime)))
        }

        var out = Data("fLaC".utf8)
        for (index, block) in newBlocks.enumerated() {
            let isLast = index == newBlocks.count - 1
            var header = UInt8(block.type & 0x7F)
            if isLast { header |= 0x80 }
            out.append(Data([header]))
            let length = block.payload.count
            out.append(Data([UInt8((length >> 16) & 0xFF), UInt8((length >> 8) & 0xFF), UInt8(length & 0xFF)]))
            out.append(block.payload)
        }
        out.append(data.subdata(in: audioStart..<data.count))
        return out
    }
}
