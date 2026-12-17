import SwiftUI

/// Single-screen verification UI.
///
/// Layout, top to bottom:
/// 1. Bookmark status + folder + song count
/// 2. Now playing + Play/Pause
/// 3. "选择音乐文件夹" button
/// 4. On-screen log (scrollable, with a Copy Log button)
/// 5. Song list (tap to play / pause)
///
/// Nothing here touches the file system or the picker directly; all
/// of that lives in `FolderBookmarkStore` / `FolderPickerDelegate`.
struct ContentView: View {
    @EnvironmentObject private var store: FolderBookmarkStore

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                statusCard
                nowPlayingCard
                chooseFolderButton
                logCard
                songList
            }
            .padding(.horizontal)
            .navigationTitle("FolderBookmarkDemo")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - Status

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("书签状态：\(store.bookmarkStatus)", systemImage: "bookmark")
                .font(.subheadline)
                .fontWeight(.semibold)
            Text("文件夹：\(store.folderName)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("歌曲：\(store.songs.count) 首" + (store.isScanning ? "（正在枚举…）" : "") + (store.isLoadingMetadata ? " · 元数据读取中…" : ""))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Now playing

    private var nowPlayingCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("正在播放")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(store.currentSong?.title ?? "未播放")
                    .font(.headline)
                    .lineLimit(1)
                Text(store.currentSong?.artist ?? "点下面列表里的歌开始播放")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if let current = store.currentSong {
                Button(store.isPlaying ? "暂停" : "播放") {
                    store.toggle(song: current)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Picker button

    private var chooseFolderButton: some View {
        Button {
            store.presentFolderPicker()
        } label: {
            Label("选择音乐文件夹", systemImage: "folder")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }

    // MARK: - Log

    private var logCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("日志（按顺序记录每一步）", systemImage: "list.clipboard")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Spacer()
                Button("复制日志") { store.copyLog() }
                    .font(.caption)
                    .buttonStyle(.bordered)
                Button("清空") { store.logger.clear() }
                    .font(.caption)
                    .buttonStyle(.bordered)
            }
            ScrollView {
                ScrollViewReader { proxy in
                    VStack(alignment: .leading, spacing: 2) {
                        // Index-based IDs: two log lines can share the
                        // same timestamp (same second), so `id: \.self`
                        // would be a duplicate ID.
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
            .frame(height: 180)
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

    // MARK: - Songs

    private var songList: some View {
        Group {
            if store.songs.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "music.note.list")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("还没有歌曲")
                        .font(.headline)
                    Text("点「选择音乐文件夹」，在文件 App 里选「我的 iPhone」下的音乐文件夹。只选文件夹，不要单选文件。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(store.songs) { song in
                    Button {
                        store.toggle(song: song)
                    } label: {
                        HStack {
                            Image(systemName: store.currentSong?.url == song.url && store.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title)
                                    .lineLimit(1)
                                Text(song.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(song.durationText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.plain)
            }
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(FolderBookmarkStore.shared)
}
