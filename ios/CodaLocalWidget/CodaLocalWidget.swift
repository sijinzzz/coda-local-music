import SwiftUI
import WidgetKit
import CoreImage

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

extension PlatformImage {
    convenience init?(data: Data) {
        #if canImport(UIKit)
        self.init(data: data)
        #else
        self.init(data: data)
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

private struct WidgetPalette {
    let background: Color
    let secondary: Color

    #if canImport(UIKit)
    init?(image: UIImage) {
        guard let cgImage = image.cgImage else { return nil }
        let ciImage = CIImage(cgImage: cgImage)
        guard let filter = CIFilter(
            name: "CIAreaAverage",
            parameters: [
                kCIInputImageKey: ciImage,
                kCIInputExtentKey: CIVector(cgRect: ciImage.extent)
            ]
        ), let outputImage = filter.outputImage else { return nil }

        var rgba: [UInt8] = [0, 0, 0, 0]
        CIContext().render(
            outputImage,
            toBitmap: &rgba,
            rowBytes: 16,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )

        let average = UIColor(
            red: CGFloat(rgba[0]) / 255,
            green: CGFloat(rgba[1]) / 255,
            blue: CGFloat(rgba[2]) / 255,
            alpha: 1
        )
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0
        average.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)

        let secondary = UIColor(
            hue: hue,
            saturation: min(saturation, 0.65),
            brightness: max(brightness * 0.32, 0.12),
            alpha: 1
        )
        let background = UIColor(
            hue: hue,
            saturation: min(saturation, 0.55),
            brightness: max(brightness * 0.18, 0.07),
            alpha: 1
        )
        self.secondary = Color(secondary)
        self.background = Color(background)
    }
    #else
    init?(image: NSImage) {
        return nil
    }
    #endif
}

private struct PlaybackWidgetView: View {
    let entry: PlaybackEntry
    @State private var coverImage: PlatformImage?
    @State private var palette: WidgetPalette?

    private var state: PlaybackState? { entry.state }
    private var title: String { state?.title ?? "" }
    private var artist: String { state?.artist ?? "" }
    private let openURL = URL(string: "codalocal://open")!

    var body: some View {
        ZStack {
            backgroundLayer
            content
        }
        .widgetBackground(backgroundLayer)
        .onAppear(perform: loadCover)
        .onChange(of: state?.coverFileURL ?? "") { _ in loadCover() }
        .onChange(of: state?.coverRemoteURL ?? "") { _ in loadCover() }
    }

    private var content: some View {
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
    }

    private var backgroundLayer: some View {
        ZStack {
            if let coverImage {
                Image(platformImage: coverImage)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 20)
                    .opacity(0.35)
                    .clipped()
            }
            LinearGradient(
                colors: [
                    palette?.secondary ?? Color(red: 0.16, green: 0.09, blue: 0.08),
                    palette?.background ?? Color.black
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Color.black.opacity(0.22)
        }
    }

    @ViewBuilder
    private var coverView: some View {
        Link(destination: openURL) {
            Group {
                if let coverImage {
                    Image(platformImage: coverImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 92, height: 92)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 4)
                } else {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(.white.opacity(0.12))
                        .frame(width: 92, height: 92)
                        .overlay {
                            Image(systemName: "music.note")
                                .font(.title)
                                .foregroundStyle(.white.opacity(0.55))
                        }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func loadCover() {
        if let fileString = state?.coverFileURL,
           let url = URL(string: fileString),
           let image = widgetImage(contentsOf: url) {
            coverImage = image
            palette = WidgetPalette(image: image)
            return
        }

        coverImage = nil
        palette = nil

        guard let remote = state?.coverRemoteURL, let url = URL(string: remote) else { return }
        Task {
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = PlatformImage(data: data) else { return }
            await MainActor.run {
                coverImage = image
                palette = WidgetPalette(image: image)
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
