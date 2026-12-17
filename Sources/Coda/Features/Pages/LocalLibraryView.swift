import SwiftUI
import UniformTypeIdentifiers

/// On-device audio library page. Imported folders are referenced through security-scoped
/// bookmarks, and their files are played through `PlayerService` using the original URLs.
struct LocalLibraryView: View {
    @StateObject private var store = LocalLibraryStore.shared
    @State private var showFolderImporter = false
    private let player = PlayerService.shared
    private var trackLayout = MusicLibraryTrackLayout()
    private var phoneLayout = PhonePageLayout()

    @State private var filter = ""
    @State private var sort: MusicLibrarySort = .original
    @State private var showCloudDrive = false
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
                    subtitle: "从「文件」App 选择一个或多个存放歌曲的文件夹后，会在这里显示"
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
            Text("将同时删除 App 沙盒内的音频文件和封面。")
        }
        .sheet(isPresented: $showCloudDrive) {
            CloudDriveHubView()
        }
        .fileImporter(
            isPresented: $showFolderImporter,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            Task { await store.importFolders(urls: urls) }
        }
        .task { await store.start() }
    }

    // MARK: - Import

    private func presentImport() {
        showFolderImporter = true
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
