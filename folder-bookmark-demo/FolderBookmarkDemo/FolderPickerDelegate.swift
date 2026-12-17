import UIKit
import UniformTypeIdentifiers

/// The one and only `UIDocumentPickerDelegate` for the demo.
///
/// It is a singleton on purpose. The earlier Coda work failed repeatedly
/// with "tap Open and nothing happens", and one plausible cause is a
/// delegate owned only by a transient SwiftUI coordinator that is
/// released before the picker calls back. A static singleton lives for
/// the whole app lifetime, so the delegate cannot be deallocated
/// underneath the picker.
///
/// This object does no file work itself. It only forwards the callback
/// to the closure set by `FolderBookmarkStore`, which owns the logging.
final class FolderPickerDelegate: NSObject, UIDocumentPickerDelegate {
    static let shared = FolderPickerDelegate()

    /// Called on the main thread when the user picks a folder.
    var onPicked: (([URL]) -> Void)?

    /// Called on the main thread when the user dismisses without picking.
    var onCancelled: (() -> Void)?

    private override init() {
        super.init()
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        onPicked?(urls)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        onCancelled?()
    }
}
