import SwiftUI
import UniformTypeIdentifiers

/// On-device audio library page. Imported files are stored in the app sandbox
/// and played through `PlayerService` using their local file URLs.
struct LocalLibraryView: View {
    @StateObject private var store = LocalLibraryStore.shared
    @StateObject private var picker = FilePicker()
    private let player = PlayerService.shared
    private var trackLayout = MusicLibraryTrackLayout()
    private var phoneLayout = PhonePageLayout()

    @State private var filter = ""
    @State private var sort: MusicLibrarySort = .original
    @State private var showCloudDrive = false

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
            MusicLibraryHeader(
                title: "本地文件",
                icon: "folder.fill",
                tracks: tracks,
                filter: $filter,
                sort: $sort
            ) {
                playAll()
            }
        } content: {
            if tracks.isEmpty {
                EmptyStateView(
                    icon: "folder",
                    title: "还没有导入本地歌曲",
                    subtitle: "从「文件」App 选择音频导入后，会在这里显示"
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
                    source: .none,
                    showsLikeButton: false,
                    onRemoved: { track in
                        guard let localURL = track.localFileURL else { return }
                        store.remove(matching: localURL)
                    }
                )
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
        .sheet(isPresented: $showCloudDrive) {
            CloudDriveHubView()
        }
        .filePickerHost(picker)
        .task { await store.start() }
    }

    // MARK: - Import

    private func presentImport() {
        picker.present([.audio], asCopy: true, allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            Task { await store.importFiles(urls: urls) }
        }
    }

    // MARK: - Playback

    private func playAll() {
        guard !displayedTracks.isEmpty else { return }
        player.play(tracks: displayedTracks, source: .none)
    }
}
