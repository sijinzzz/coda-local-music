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

    /// Titles repeat across the library (several 玉楼春, 贺新郎, ...),
    /// so the identity is title + author + full text.
    var id: String { title + "|" + author + "|" + lines.joined() }
}

enum PoemStore {
    /// Day-number origin for the daily random seed.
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

    /// Daily random pick, deterministic per date: the day number (days
    /// since 2026-12-24) seeds a SplitMix64 generator, so the same date
    /// always picks the same poem — app, widget and the 08:00
    /// notification agree — while different days pick (pseudo-)randomly.
    /// No storage, no network, no App Groups: the poem is computed from
    /// the date alone.
    static func poem(for date: Date, calendar: Calendar = .current) -> Poem {
        let poems = all
        guard !poems.isEmpty else { return fallback }
        return poems[randomIndex(for: date, calendar: calendar)]
    }

    static func randomIndex(for date: Date, calendar: Calendar = .current) -> Int {
        let poems = all
        guard !poems.isEmpty else { return 0 }
        var state = UInt64(bitPattern: Int64(daysSinceEpoch(for: date, calendar: calendar)))
            &+ 0x9E3779B97F4A7C15
        return Int(splitMix64(&state) % UInt64(poems.count))
    }

    static func daysSinceEpoch(for date: Date, calendar: Calendar = .current) -> Int {
        let epoch = calendar.date(from: epochComponents) ?? Date()
        let start = calendar.startOfDay(for: epoch)
        let day = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: start, to: day).day ?? 0
    }

    /// SplitMix64: a tiny deterministic PRNG (the Swift standard library
    /// has no seedable random generator).
    private static func splitMix64(_ state: inout UInt64) -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

private struct PoemLibrary: Codable {
    let poems: [Poem]
}
