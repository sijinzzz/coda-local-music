import Foundation

/// On-screen diagnostic log.
///
/// Every step of the folder-bookmark chain writes here, in order, so a
/// failure on the device is diagnosable from the log alone instead of
/// "nothing happened". Kept in memory only; nothing is written to disk.
final class Logger: ObservableObject {
    @Published private(set) var lines: [String] = []

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    func log(_ message: String) {
        let stamp = Self.timeFormatter.string(from: Date())
        let line = "[\(stamp)] \(message)"
        print(line)
        if Thread.isMainThread {
            lines.append(line)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.lines.append(line)
            }
        }
    }

    func logError(_ message: String, error: Error? = nil) {
        if let error {
            log("❌ \(message)：\(error.localizedDescription)")
        } else {
            log("❌ \(message)")
        }
    }

    var fullText: String { lines.joined(separator: "\n") }

    func clear() {
        lines.removeAll()
    }
}
