import SwiftUI

/// Placeholder hub for the two planned cloud-drive sections.
///
/// Login, file browsing and streaming are intentionally disabled until the
/// official OAuth/API route and required developer credentials are available.
struct CloudDriveHubView: View {
    @ObservedObject private var store = CloudDriveSessionStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(CloudDriveProvider.allCases) { provider in
                    Section {
                        row(for: provider)
                    }
                }
            }
            .navigationTitle("网盘")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func row(for provider: CloudDriveProvider) -> some View {
        let session = store.session(for: provider)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Image(systemName: provider.icon)
                    .frame(width: 32, height: 32)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(provider.title)
                        .font(.headline)
                    Text(provider.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(session == nil ? "未接入" : "已登录")
                    .font(.caption)
                    .foregroundStyle(session == nil ? Color.secondary : Color.green)
            }

            Text(notice(for: provider))
                .font(.footnote)
                .foregroundStyle(.secondary)

            Button {
                // Official OAuth/device-code authorization will be enabled here.
            } label: {
                Label("登录暂未开放", systemImage: "lock.shield")
            }
            .disabled(true)
        }
    }

    private func notice(for provider: CloudDriveProvider) -> String {
        switch provider {
        case .pan115:
            return "115 开放平台接口状态需以官方公告为准；当前不使用网页 Cookie 逆向方式，避免账号被风控。"
        case .baidu:
            return "百度网盘需在开放平台创建应用并开通 netdisk 权限；客户端 Secret 不适合直接写进纯手机 App，正式接入建议配合后端。"
        }
    }
}
