import SwiftUI

/// Main view: two sections — the fixed sentence and the daily poem.
/// Tapping the poem widget deep-links here via lockscreenquote://poem.
struct ContentView: View {
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            QuoteTabView()
                .tabItem { Label("锁屏一句", systemImage: "text.quote") }
                .tag(0)
            PoemTabView()
                .tabItem { Label("每日诗词", systemImage: "book") }
                .tag(1)
        }
        .onOpenURL { url in
            if url.host == "poem" { selectedTab = 1 }
        }
        .task {
            PoemNotifications.requestAuthorizationAndSchedule()
        }
    }
}

/// Section 1: the fixed sentence + how to add the widget.
struct QuoteTabView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("何时忘却营营")
                    .font(.system(size: 36, weight: .bold))
                    .padding(.top, 48)

                Text("这句话会显示在锁屏小组件上。")
                    .font(.body)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 14) {
                    Text("添加到锁屏")
                        .font(.headline)

                    Text("1. 长按锁屏，进入编辑\n2. 点“自定”\n3. 选择“锁定屏幕”\n4. 点“添加小组件”\n5. 找到并选择“锁屏一句”")
                        .font(.body)
                        .lineSpacing(6)
                }

                Spacer()
            }
            .padding(.horizontal, 24)
        }
    }
}

/// Section 2: today's poem in full + a browsable list of all poems.
struct PoemTabView: View {
    private var today: Poem { PoemStore.poem(for: Date()) }

    var body: some View {
        NavigationStack {
            List {
                Section("今日诗词") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("《\(today.title)》")
                            .font(.title2.bold())
                        Text("\(today.dynasty) · \(today.author)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        ForEach(Array(today.lines.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 18))
                                .lineSpacing(4)
                        }
                    }
                    .padding(.vertical, 8)
                }

                Section("添加到锁屏") {
                    Text("长按锁屏 → 自定 → 锁定屏幕 → 添加小组件 → 选择“每日诗词”。每天自动换一首，早上 8 点还会推一条当天的诗句。")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }

                Section("全部诗词（\(PoemStore.all.count) 首）") {
                    ForEach(PoemStore.all) { poem in
                        NavigationLink {
                            PoemDetailView(poem: poem)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("《\(poem.title)》")
                                Text("\(poem.dynasty) · \(poem.author)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("每日诗词")
        }
    }
}

struct PoemDetailView: View {
    let poem: Poem

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("《\(poem.title)》")
                    .font(.title.bold())
                Text("\(poem.dynasty) · \(poem.author)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ForEach(Array(poem.lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 19))
                        .lineSpacing(5)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .navigationTitle(poem.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
