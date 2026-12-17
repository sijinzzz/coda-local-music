import SwiftUI
import UniformTypeIdentifiers

/// On-device audio library page. Imported files are referenced through security-scoped
/// bookmarks, and played through `PlayerService` using the original file URLs.
struct LocalLibraryView: View {
    @StateObject private var store = LocalLibraryStore.shared
    private let player = PlayerService.shared
    private var trackLayout = MusicLibraryTrackLayout()
    private var phoneLayout = PhonePageLayout()

    @State private var filter = ""
    @State private var sort: MusicLibrarySort = .original
    @State private var showCloudDrive = false
    @State private var showAudioImporter = false
    @State private var importError: String?
    @State private var isSelecting = false
    @State private var selectedIDs: Set<Int> = []
    @State private var confirmRemoval = false
    @State private var pendingRemoval: Set<Int> = []
    @State private var isRemoving = false

    private var tracks: [Track] {
        let filtered = store.records.filter { record in
            filter.isEmpty
                || record.title.localizedCaseInsensitiveContains(filter)
                || record.artist.localizedCaseInsensitiveContains(filter)
                || record.album.localizedCaseInsensitiveContains(filter)
        }
        return filtered.map(store.makeTrack(for:))
    }

    private var displayedTracks: [Track] {
        sort.tracks(tracks, matching: filter)
    }

    var body: some View {
        SongCollectionSplitPage {
            if isSelecting && phoneLayout.isEnabled {
                selectionHeader(tracks: displayedTracks)
            } else {
                MusicLibraryHeader(
                    title: "本地文件",
                    icon: "folder.fill",
                    tracks: tracks,
                    filter: $filter,
                    sort: $sort,
                    selectDownloads: {
                        selectedIDs = []
                        isSelecting = true
                    }
                ) {
                    playAll()
                }
            }
        } content: {
            if tracks.isEmpty {
                EmptyStateView(
                    icon: "folder",
                    title: "还没有导入本地歌曲",
                    subtitle: "从「文件」App 选择歌曲；音频保留在原位置，不会复制进 App"
                )
                .frame(minHeight: 300)
            } else if displayedTracks.isEmpty {
                EmptyStateView(
                    icon: "magnifyingglass",
                    title: "没有匹配的歌曲",
                    subtitle: "试试其他歌名、歌手或专辑"
                )
                .frame(minHeight: 180)
            } else {
                MusicTrackPanel(
                    tracks: displayedTracks,
                    rowIDs: displayedTracks.map { $0.localFileURL?.absoluteString ?? String($0.id) },
                    source: .none,
                    showsLikeButton: false,
                    onRemoved: { track in
                        guard let localURL = track.localFileURL else { return }
                        store.remove(matching: localURL)
                    },
                    selection: isSelecting ? $selectedIDs : nil
                )
                .disabled(isRemoving)
            }
        }
        .phoneCoverFlow(
            title: "本地文件",
            tracks: displayedTracks,
            isLoading: false,
            cover: nil,
            source: .none,
            context: nil
        )
        .musicLibraryArtworkBackground(tracks.first?.album.picUrl)
        .musicLibraryNavigationTitle("本地文件", enabled: trackLayout.usesPanel)
        #if os(iOS)
        .navigationBarTitleDisplayMode(trackLayout.usesPanel ? .inline : .large)
        #endif
        .panelRefresh(key: "local-library") { _ in
            await store.start()
        }
        .toolbar {
            if !trackLayout.usesPanel || isSelecting {
                ToolbarItem(placement: .secondaryAction) {
                    Button(isSelecting ? "完成" : "选择") {
                        selectedIDs = []
                        isSelecting.toggle()
                    }
                    .disabled(isRemoving || (!isSelecting && displayedTracks.isEmpty))
                    .accessibilityIdentifier("select-local-tracks")
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button {
                    showCloudDrive = true
                } label: {
                    Label("网盘", systemImage: "cloud")
                }
                .accessibilityIdentifier("open-cloud-drive-hub")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    presentImport()
                } label: {
                    Label("导入", systemImage: "folder.badge.plus")
                }
                .accessibilityIdentifier("import-local-files")
            }
        }
        .onChange(of: displayedTracks.map(\.id)) { ids in
            selectedIDs.formIntersection(ids)
            if ids.isEmpty { isSelecting = false }
        }
        .alert("移除所选的 \(pendingRemoval.count) 首本地歌曲？", isPresented: $confirmRemoval) {
            Button("移除歌曲", role: .destructive) { removeSelection() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("仅移除 App 内的封面缓存和本地记录，不会删除原始音频文件。")
        }
        .sheet(isPresented: $showCloudDrive) {
            CloudDriveHubView()
        }
        .fileImporter(
            isPresented: $showAudioImporter,
            allowedContentTypes: [.audio],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                guard !urls.isEmpty else { return }
                Task { await store.importFiles(urls: urls) }
            case .failure(let error):
                importError = error.localizedDescription
            }
        }
        .alert("导入本地歌曲失败", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("好", role: .cancel) { importError = nil }
        } message: {
            Text(importError ?? "")
        }
        .task { await store.start() }
    }

    // MARK: - Import

    private func presentImport() {
        showAudioImporter = true
    }

    // MARK: - Playback

    private func playAll() {
        guard !displayedTracks.isEmpty else { return }
        player.play(tracks: displayedTracks, source: .none)
    }

    // MARK: - Selection

    private func selectionHeader(tracks: [Track]) -> some View {
        HStack(spacing: Theme.Spacing.control) {
            Text("已选择 \(selectedIDs.count) 首")
                .font(Theme.Typography.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 8)
            let ids = Set(tracks.map(\.id))
            let allSelected = !ids.isEmpty && ids.isSubset(of: selectedIDs)
            Button(allSelected ? "取消全选" : "全选") {
                selectedIDs = allSelected ? [] : ids
            }
            .accessibilityIdentifier("select-all-local-tracks")
            Button("移除歌曲", role: .destructive) {
                pendingRemoval = selectedIDs.intersection(ids)
                confirmRemoval = true
            }
            .disabled(selectedIDs.isEmpty)
            .accessibilityIdentifier("remove-selected-local-tracks")
            if !phoneLayout.isEnabled {
                Button("完成") {
                    selectedIDs = []
                    isSelecting = false
                }
                .accessibilityIdentifier("finish-select-local-tracks")
            }
        }
        .font(Theme.Typography.body.weight(.medium))
        .buttonStyle(.borderless)
        .disabled(isRemoving)
        .padding(.horizontal, Theme.Layout.contentInset)
        .pageHeaderTopPadding(Theme.Spacing.control)
    }

    private func removeSelection() {
        let ids = pendingRemoval
        guard !ids.isEmpty else { return }
        isRemoving = true
        Task {
            defer { isRemoving = false }
            store.remove(trackIDs: ids)
            selectedIDs.subtract(ids)
            pendingRemoval = []
        }
    }
}
