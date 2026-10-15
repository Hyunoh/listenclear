import Foundation
import Security

/// API 키를 이 기기의 Keychain에 저장한다 (TRD 2장, 12장).
/// 잠금 상태에서도 클라우드 엔진이 키를 읽을 수 있도록 AfterFirstUnlockThisDeviceOnly를 쓴다.
enum KeychainStore {
    enum Key: String, CaseIterable {
        case deepgram = "api.deepgram"
        case openai = "api.openai"
        case deepl = "api.deepl"
        case anthropic = "api.anthropic"

        var label: String {
            switch self {
            case .deepgram: return "Deepgram"
            case .openai: return "OpenAI"
            case .deepl: return "DeepL"
            case .anthropic: return "Anthropic"
            }
        }
    }

    private static let service = "com.listenclear.apikeys"

    static func get(_ key: Key) -> String? {
        var query = baseQuery(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8),
              !value.isEmpty else { return nil }
        return value
    }

    @discardableResult
    static func set(_ value: String?, for key: Key) -> Bool {
        SecItemDelete(baseQuery(key) as CFDictionary)
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return true }
        var query = baseQuery(key)
        query[kSecValueData as String] = Data(value.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    /// tools/setup-mac.sh가 빌드에 넣어 준 API 키를 첫 실행 때 이 기기 Keychain으로 옮긴다.
    /// (스크립트에서 키를 바꾸고 다시 설치하면 새 키로 갱신된다)
    static func importBundledKeys() {
        let bundled: [(infoKey: String, key: Key)] = [("LCDeepgramAPIKey", .deepgram)]
        for item in bundled {
            guard let value = Bundle.main.object(forInfoDictionaryKey: item.infoKey) as? String else { continue }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("$("), get(item.key) != trimmed else { continue }
            set(trimmed, for: item.key)
        }
    }

    /// 화면 표시용: 마지막 4자리만
    static func masked(_ key: Key) -> String? {
        guard let value = get(key) else { return nil }
        return "••••" + String(value.suffix(4))
    }

    private static func baseQuery(_ key: Key) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue
        ]
    }
}
