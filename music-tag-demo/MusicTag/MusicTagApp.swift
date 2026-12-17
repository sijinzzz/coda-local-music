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
        }
    }
}
