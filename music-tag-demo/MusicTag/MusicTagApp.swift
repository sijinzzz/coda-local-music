import SwiftUI

/// MusicTag v1 — identify songs, match cover + lyrics, export
/// tagged copies. The original files are never modified.
@main
struct MusicTagApp: App {
    @StateObject private var store = SongTagStore.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .onAppear {
                    store.loadOnLaunch()
                }
                // Share / Open-in-Place entry: in the Files app,
                // long-press a song -> Share -> MusicTag. This path
                // bypasses the document picker entirely, so it works
                // even if the picker never presents. The URL arrives
                // security-scoped; handlePickedFiles -> addFiles calls
                // startAccessingSecurityScopedResource before reading
                // it and creating the bookmark.
                .onOpenURL { url in
                    store.logger.log("从文件 App 分享/打开进来的文件：\(url.lastPathComponent)")
                    store.handlePickedFiles(urls: [url])
                }
        }
    }
}
