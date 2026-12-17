import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Single-screen UI.
///
/// Layout, top to bottom:
/// 1. Pick buttons: multi-file / single-file / folder
/// 2. Export button + results
/// 3. Song list (tap for detail: edit tags, switch candidate,
///    read lyrics)
/// 4. On-screen log (scrollable, with a Copy Log button)
struct ContentView: View {
    @EnvironmentObject private var store: SongTagStore
    @State private var showMultiImporter = false
    @State private var showSingleImporter = false
    @State private var showFolderImporter = false
    @State private var selectedSong: SongItem?

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                pickButtons
                exportButton
                songList
                logCard
            }
            .padding(.horizontal)
            .navigationTitle("MusicTag")
            .navigationBarTitleDisplayMode(.inline)
        }
        .fileImporter(
            isPresented: $showMultiImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            // NOTE: Apple docs say onCompletion is NOT called when
            // the user cancels, so no cancel log here is expected.
            store.logger.log("多选回调：fileImporter，result=\(result)")
            switch result {
            case .success(let urls): store.handlePickedFiles(urls: urls)
            case .failure(let error): store.logger.logError("多选文件失败", error: error)
            }
        }
        .fileImporter(
            isPresented: $showSingleImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false
        ) { result in
            store.logger.log("单选回调：fileImporter，result=\(result)")
            switch result {
            case .success(let urls): store.handlePickedFiles(urls: urls)
            case .failure(let error): store.logger.logError("单选文件失败", error: error)
            }
        }
        .fileImporter(
            isPresented: $showFolderImporter,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            store.logger.log("文件夹回调：fileImporter，result=\(result)")
            switch result {
            case .success(let urls): store.handlePickedFolder(urls: urls)
            case .failure(let error): store.logger.logError("选文件夹失败", error: error)
            }
        }
        .sheet(item: $selectedSong) { song in
            SongDetailView(song: song)
                .environmentObject(store)
        }
    }

    // MARK: - Pick buttons

    private var pickButtons: some View {
        VStack(spacing: 8) {
            Button {
                store.logger.log("点「多选歌曲」")
                showMultiImporter = true
            } label: {
                Label("多选歌曲文件", systemImage: "music.note.list")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            HStack(spacing: 8) {
                Button {
                    store.logger.log("点「单选一首歌」：点一首歌就自动回来，不用按「打开」")
                    showSingleImporter = true
                } label: {
                    Label("单选一首歌", systemImage: "music.note")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    store.logger.log("点「选文件夹」")
                    showFolderImporter = true
                } label: {
                    Label("选文件夹", systemImage: "folder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.large)
        }
    }

    // MARK: - Export

    private var exportButton: some View {
        VStack(spacing: 6) {
            Button {
                store.exportAll()
            } label: {
                Label(store.isExporting ? "导出中…" : "导出带标签的副本（\(store.songs.count) 首）",
                      systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(store.songs.isEmpty || store.isExporting)

            if !store.exportResults.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(store.exportResults.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("再次分享导出文件") { store.showShare = true }
                    .font(.caption)
                    .disabled(store.exportURLs.isEmpty)
            }
        }
        .sheet(isPresented: $store.showShare) {
            if !store.exportURLs.isEmpty {
                ActivityView(activityItems: store.exportURLs)
            }
        }
    }

    // MARK: - Song list

    private var songList: some View {
        Group {
            if store.songs.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "music.note.list")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("还没有歌曲")
                        .font(.headline)
                    Text("点上面选歌，在文件 App 里选音乐文件。单选一首歌点一下就回来；多选和选文件夹要点右上角「打开」确认。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(store.songs) { song in
                        Button { selectedSong = song } label: {
                            HStack(spacing: 10) {
                                coverThumb(for: song)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(song.artist) - \(song.title)")
                                        .lineLimit(1)
                                    Text(song.album.isEmpty ? song.fileName : "专辑《\(song.album)》")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    HStack(spacing: 6) {
                                        Text(song.status.rawValue)
                                            .font(.caption2)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(statusColor(for: song.status).opacity(0.2))
                                            .clipShape(Capsule())
                                        Text(song.hasLyrics ? "有歌词" : "无歌词")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button("删除", role: .destructive) {
                                store.removeSong(songID: song.id)
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private func coverThumb(for song: SongItem) -> some View {
        Group {
            if let data = song.coverData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 48, height: 48)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func statusColor(for status: SongItem.MatchStatus) -> Color {
        switch status {
        case .matched: return .green
        case .unmatched: return .red
        case .matching: return .orange
        case .pending: return .gray
        }
    }

    // MARK: - Log

    private var logCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("日志（按顺序记录每一步）", systemImage: "list.clipboard")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Spacer()
                Button("复制日志") { store.logger.copyLog() }
                    .font(.caption)
                    .buttonStyle(.bordered)
                Button("清空") { store.logger.clear() }
                    .font(.caption)
                    .buttonStyle(.bordered)
            }
            ScrollView {
                ScrollViewReader { proxy in
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(store.logger.lines.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                        }
                        Color.clear.frame(height: 1).id("log-bottom")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onChange(of: store.logger.lines.count) { _ in
                        withAnimation {
                            proxy.scrollTo("log-bottom", anchor: .bottom)
                        }
                    }
                }
            }
            .frame(height: 140)
            .padding(8)
            .background(Color(.systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color(.separator), lineWidth: 1)
            )
        }
        .padding(12)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Song detail: edit tags, switch candidate, read lyrics

struct SongDetailView: View {
    @EnvironmentObject private var store: SongTagStore
    @Environment(\.dismiss) private var dismiss
    let song: SongItem

    @State private var title: String
    @State private var artist: String
    @State private var album: String

    init(song: SongItem) {
        self.song = song
        _title = State(initialValue: song.title)
        _artist = State(initialValue: song.artist)
        _album = State(initialValue: song.album)
    }

    private var liveSong: SongItem? {
        store.songs.first { $0.id == song.id }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    coverSection
                    editSection
                    candidatesSection
                    lyricsSection
                }
                .padding()
            }
            .navigationTitle("歌曲详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        store.updateSong(songID: song.id, title: title, artist: artist, album: album)
                        dismiss()
                    }
                }
            }
        }
    }

    private var coverSection: some View {
        HStack(spacing: 12) {
            if let data = liveSong?.coverData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 96, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                Image(systemName: "music.note")
                    .font(.largeTitle)
                    .frame(width: 96, height: 96)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(liveSong?.fileName ?? song.fileName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("原标签：\(song.localArtist.isEmpty ? "无" : song.localArtist) - \(song.localTitle.isEmpty ? "无" : song.localTitle)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("状态：\(liveSong?.status.rawValue ?? song.status.rawValue)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var editSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("标签（可改）").font(.headline)
            TextField("标题", text: $title)
                .textFieldStyle(.roundedBorder)
            TextField("歌手", text: $artist)
                .textFieldStyle(.roundedBorder)
            TextField("专辑", text: $album)
                .textFieldStyle(.roundedBorder)
            Button("按改好的重新匹配") {
                store.updateSong(songID: song.id, title: title, artist: artist, album: album)
                store.rematch(songID: song.id)
            }
            .buttonStyle(.bordered)
        }
    }

    private var candidatesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("匹配候选（网易云搜索前 5 条）").font(.headline)
            if let candidates = liveSong?.candidates, !candidates.isEmpty {
                ForEach(candidates) { candidate in
                    Button {
                        store.selectCandidate(songID: song.id, candidateID: candidate.id)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(candidate.artist) - \(candidate.title)")
                                    .font(.subheadline)
                                Text("专辑《\(candidate.album)》 · \(candidate.durationText)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if candidate.id == liveSong?.selectedCandidateID {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
            } else {
                Text("暂无候选，点「按改好的重新匹配」再试一次。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var lyricsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("歌词").font(.headline)
            if let lyrics = liveSong?.lyrics, !lyrics.isEmpty {
                Text(lyrics)
                    .font(.body)
                    .textSelection(.enabled)
            } else {
                Text("没有歌词。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Share sheet

struct ActivityView: UIViewControllerRepresentable {
    let activityItems: [URL]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Logger clipboard helper

extension Logger {
    func copyLog() {
        UIPasteboard.general.string = fullText
        log("日志已复制到剪贴板（共 \(lines.count) 行）")
    }
}
