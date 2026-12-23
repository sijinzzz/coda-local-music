import Foundation

/// One poem from the bundled library.
///
/// The JSON file lives in BOTH the app bundle and the widget bundle,
/// so this file is duplicated into both targets on purpose — the app
/// and the widget are separate bundles and cannot share code.
struct Poem: Codable, Identifiable, Hashable {
    let title: String
    let author: String
    let dynasty: String
    let lines: [String]
    let famous: String

    var id: String { title }
}

enum PoemStore {
    /// Rotation starts on this date: day 0 = poems[0].
    private static let epochComponents = DateComponents(year: 2026, month: 12, day: 24)

    /// Fallback shown if the bundled JSON cannot be read (never blank).
    static let fallback = Poem(
        title: "静夜思",
        author: "李白",
        dynasty: "唐",
        lines: ["床前明月光，", "疑是地上霜。", "举头望明月，", "低头思故乡。"],
        famous: "床前明月光，疑是地上霜"
    )

    static let all: [Poem] = {
        guard
            let url = Bundle.main.url(forResource: "poems", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let library = try? JSONDecoder().decode(PoemLibrary.self, from: data),
            !library.poems.isEmpty
        else { return [fallback] }
        return library.poems
    }()

    /// Deterministic daily rotation: index = days since 2026-12-24 mod count.
    /// No storage, no network, no App Groups — the widget computes the
    /// poem from the date alone, so app and widget always agree.
    static func poem(for date: Date, calendar: Calendar = .current) -> Poem {
        let poems = all
        guard !poems.isEmpty else { return fallback }
        return poems[index(for: date, calendar: calendar)]
    }

    static func index(for date: Date, calendar: Calendar = .current) -> Int {
        let poems = all
        guard !poems.isEmpty else { return 0 }
        let epoch = calendar.date(from: epochComponents) ?? Date()
        let start = calendar.startOfDay(for: epoch)
        let day = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: start, to: day).day ?? 0
        return ((days % poems.count) + poems.count) % poems.count
    }
}

private struct PoemLibrary: Codable {
    let poems: [Poem]
}
