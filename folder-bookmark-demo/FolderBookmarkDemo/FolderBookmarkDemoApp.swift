import SwiftUI

/// Entry point. The app owns one `FolderBookmarkStore` and passes it
/// down; the store (and the picker delegate) are singletons, so the
/// picker callback can never outlive its delegate.
@main
struct FolderBookmarkDemoApp: App {
    @StateObject private var store = FolderBookmarkStore.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .onAppear {
                    // Load the saved bookmark once, on first appearance.
                    // Guarded by the empty-song check so a later
                    // re-appearance does not re-enumerate 600 songs.
                    if store.songs.isEmpty {
                        store.loadBookmarkOnLaunch()
                    }
                }
        }
    }
}
