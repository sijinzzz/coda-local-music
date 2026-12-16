import Combine
import Foundation

/// Cloud-drive account slots reserved for later official OAuth integration.
///
/// The store persists refresh tokens in the existing Keychain-backed credential
/// store. It deliberately does not call any web/cookie endpoint yet: official
/// platform credentials and API availability must be confirmed first.
enum CloudDriveProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case pan115
    case baidu

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pan115: return "115 网盘"
        case .baidu: return "百度网盘"
        }
    }

    var subtitle: String {
        switch self {
        case .pan115: return "开放平台接口恢复并取得授权后接入"
        case .baidu: return "需开放平台应用凭证与 netdisk 权限"
        }
    }

    var icon: String {
        switch self {
        case .pan115: return "cloud"
        case .baidu: return "cloud.fill"
        }
    }
}

struct CloudDriveSession: Codable, Equatable, Sendable {
    var provider: String
    var accessToken: String
    var refreshToken: String?
    var nickname: String
    var expiresAt: Date?
}

@MainActor
final class CloudDriveSessionStore: ObservableObject {
    static let shared = CloudDriveSessionStore()

    @Published private(set) var sessions: [CloudDriveProvider: CloudDriveSession] = [:]
    private let key = "cloud-drive-sessions.v1"

    private init() {
        load()
    }

    func session(for provider: CloudDriveProvider) -> CloudDriveSession? {
        sessions[provider]
    }

    func isLoggedIn(_ provider: CloudDriveProvider) -> Bool {
        sessions[provider] != nil
    }

    func save(_ session: CloudDriveSession) {
        guard let provider = CloudDriveProvider(rawValue: session.provider) else { return }
        sessions[provider] = session
        persist()
    }

    func clear(_ provider: CloudDriveProvider) {
        sessions[provider] = nil
        persist()
    }

    private func load() {
        guard let data = ProviderCredentialDefaults.shared.data(forKey: key),
              let saved = try? JSONDecoder().decode([CloudDriveSession].self, from: data) else { return }
        for item in saved {
            guard let provider = CloudDriveProvider(rawValue: item.provider) else { continue }
            sessions[provider] = item
        }
    }

    private func persist() {
        let items = Array(sessions.values)
        guard let data = try? JSONEncoder().encode(items) else { return }
        ProviderCredentialDefaults.shared.set(data, forKey: key)
    }
}
