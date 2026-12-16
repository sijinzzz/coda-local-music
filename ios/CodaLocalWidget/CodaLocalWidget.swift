import SwiftUI
import WidgetKit

#if canImport(UIKit)
import UIKit
typealias PlatformImage = UIImage
#elseif canImport(AppKit)
import AppKit
typealias PlatformImage = NSImage
#endif

extension Image {
    init(platformImage: PlatformImage) {
        #if canImport(UIKit)
        self.init(uiImage: platformImage)
        #else
        self.init(nsImage: platformImage)
        #endif
    }
}

@main
struct CodaLocalWidgetBundle: WidgetBundle {
    var body: some Widget {
        CodaLocalMusicWidget()
    }
}

struct CodaLocalMusicWidget: Widget {
    static let kind = "CodaLocalMusicWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: PlaybackProvider()) { entry in
            PlaybackWidgetView(entry: entry)
                .widgetBackground(WidgetBackgroundView())
        }
        .configurationDisplayName("Coda 本地音乐")
        .description("显示当前播放的歌曲、封面和播放控制。")
        .supportedFamilies([.systemMedium, .systemSmall])
    }
}

private struct PlaybackState: Codable, Equatable {
    let title: String
    let artist: String
    let coverFileURL: String?
    let coverRemoteURL: String?
    let isPlaying: Bool
    let updatedAt: Date
}

private struct PlaybackEntry: TimelineEntry {
    let date: Date
    let state: PlaybackState?
}

private struct PlaybackProvider: TimelineProvider {
    private static let groupIdentifier = "group.wow.caicai.coda.local"
    private static let stateKey = "widget.playback-state.v1"

    private static func loadState() -> PlaybackState? {
        guard let defaults = UserDefaults(suiteName: groupIdentifier),
              let data = defaults.data(forKey: stateKey) else { return nil }
        return try? JSONDecoder().decode(PlaybackState.self, from: data)
    }

    func placeholder(in context: Context) -> PlaybackEntry {
        PlaybackEntry(date: Date(), state: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (PlaybackEntry) -> Void) {
        completion(PlaybackEntry(date: Date(), state: Self.loadState()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PlaybackEntry>) -> Void) {
        let entry = PlaybackEntry(date: Date(), state: Self.loadState())
        let policy: TimelineReloadPolicy = .after(Date().addingTimeInterval(15 * 60))
        completion(Timeline(entries: [entry], policy: policy))
    }
}

private struct PlaybackWidgetView: View {
    let entry: PlaybackEntry
    private var state: PlaybackState? { entry.state }
    private var title: String { state?.title ?? "" }
    private var artist: String { state?.artist ?? "" }

    var body: some View {
        HStack(spacing: 14) {
            coverView
            VStack(alignment: .leading, spacing: 6) {
                Text(title.isEmpty ? "未在播放" : title)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(artist.isEmpty ? "Coda 本地音乐" : artist)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)

                Spacer(minLength: 0)

                HStack(spacing: 22) {
                    widgetButton("backward.fill", action: "previous")
                    widgetButton(state?.isPlaying == true ? "pause.fill" : "play.fill", action: "toggle")
                    widgetButton("forward.fill", action: "next")
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(.vertical, 14)
        }
        .padding(14)
        .widgetURL(URL(string: "codalocal://open"))
    }

    @ViewBuilder
    private var coverView: some View {
        if let fileURLString = state?.coverFileURL, let url = URL(string: fileURLString),
           let image = widgetImage(contentsOf: url) {
            Image(platformImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        } else if let remote = state?.coverRemoteURL, let url = URL(string: remote) {
            RemoteCoverImageView(url: url)
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        } else {
            RoundedRectangle(cornerRadius: 14)
                .fill(.white.opacity(0.12))
                .frame(width: 96, height: 96)
                .overlay {
                    Image(systemName: "music.note")
                        .font(.title)
                        .foregroundStyle(.white.opacity(0.55))
                }
        }
    }

    private func widgetButton(_ symbol: String, action: String) -> some View {
        Link(destination: URL(string: "codalocal://player/\(action)")!) {
            Image(systemName: symbol)
                .font(symbol == "play.fill" || symbol == "pause.fill" ? .title2 : .body)
                .foregroundStyle(.white)
                .frame(width: symbol == "play.fill" || symbol == "pause.fill" ? 44 : 30,
                       height: symbol == "play.fill" || symbol == "pause.fill" ? 44 : 30)
                .background {
                    if symbol == "play.fill" || symbol == "pause.fill" {
                        Circle().fill(.white.opacity(0.14))
                    }
                }
        }
        .buttonStyle(.plain)
    }

    private func widgetImage(contentsOf url: URL) -> PlatformImage? {
        #if canImport(UIKit)
        UIImage(contentsOfFile: url.path)
        #else
        NSImage(contentsOf: url)
        #endif
    }
}

private struct WidgetBackgroundView: View {
    var body: some View {
        LinearGradient(colors: [Color(red: 0.16, green: 0.09, blue: 0.08), Color.black],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

private struct RemoteCoverImageView: View {
    let url: URL
    @State private var image: PlatformImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.12))
            if let image {
                Image(platformImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            }
        }
        .task {
            guard let (data, _) = try? await URLSession.shared.data(from: url) else { return }
            #if canImport(UIKit)
            image = UIImage(data: data)
            #else
            image = NSImage(data: data)
            #endif
        }
    }
}

extension View {
    @ViewBuilder
    func widgetBackground(_ background: some View) -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) { background }
        } else {
            self.background(background)
        }
    }
}
