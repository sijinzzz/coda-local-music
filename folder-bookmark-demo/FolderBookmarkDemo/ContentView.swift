import SwiftUI
import UniformTypeIdentifiers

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
    @State private var showFolderImporter = false
    @State private var showFileImporter = false
    @State private var showSingleFileImporter = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                statusCard
                nowPlayingCard
                chooseFolderButton
                chooseFolderButton2
                chooseFilesButton
                chooseSingleFileButton
                logCard
                songList
            }
            .padding(.horizontal)
            .navigationTitle("FolderBookmarkDemo")
            .navigationBarTitleDisplayMode(.inline)
        }
        .fileImporter(
            isPresented: $showFolderImporter,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            store.logger.log("方式二回调：fileImporter 文件夹，result=\(result)")
            switch result {
            case .success(let urls):
                store.handlePickedFolder(urls: urls)
            case .failure(let error):
                store.logger.logError("方式二：fileImporter 文件夹失败", error: error)
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            store.logger.log("方式三回调：fileImporter 多选文件，result=\(result)")
            switch result {
            case .success(let urls):
                store.handlePickedFiles(urls: urls)
            case .failure(let error):
                store.logger.logError("方式三：fileImporter 多选文件失败", error: error)
            }
        }
        .fileImporter(
            isPresented: $showSingleFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false
        ) { result in
            // NOTE: Apple 文档明确说明，用户取消时 onCompletion
            // 不会被调用，所以这里没有取消日志是正常的；只有
            // 选到文件（成功）或出错时才会有回调。
            store.logger.log("方式四回调：fileImporter 单选文件，result=\(result)")
            switch result {
            case .success(let urls):
                store.handlePickedFiles(urls: urls)
            case .failure(let error):
                store.logger.logError("方式四：fileImporter 单选文件失败", error: error)
            }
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
            Label("方式一：选择音乐文件夹", systemImage: "folder")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }

    private var chooseFolderButton2: some View {
        Button {
            store.logger.log("点「方式二」：打开 SwiftUI fileImporter 选文件夹")
            showFolderImporter = true
        } label: {
            Label("方式二：系统导入选文件夹", systemImage: "folder.badge.plus")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }

    private var chooseFilesButton: some View {
        Button {
            store.logger.log("点「方式三」：打开多选文件，在音乐文件夹里全选歌曲文件")
            showFileImporter = true
        } label: {
            Label("方式三：多选歌曲文件（备用）", systemImage: "music.note.list")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }

    private var chooseSingleFileButton: some View {
        Button {
            store.logger.log("点「方式四」：打开单选文件，点一首歌就自动回来，不用按「打开」")
            showSingleFileImporter = true
        } label: {
            Label("方式四：单选一首歌（点一下就回）", systemImage: "music.note")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .buttonStyle(.bordered)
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
                    Text("方式一/二选文件夹，点「打开」确认；如果点了「打开」没反应，试方式四：单选一首歌，点一下就自动回来，Demo 会从这首歌所在的文件夹派生出整个歌单。")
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
