import BijouCore
import Foundation
import Observation
import Security

/// The user's add-ons. Their links can hold keys, so they live in the Keychain.
@MainActor @Observable
final class AddonLibrary {
    /// Titles and posters, always there.
    static let cinemeta = try? AddonAddress(pasted: "https://v3-cinemeta.strem.io/manifest.json")

    private(set) var list: AddonList

    init() {
        list = AddonVault.load().flatMap { try? AddonList(json: $0) } ?? AddonList()
    }

    /// Returns whether it was saved.
    func add(_ addon: Addon) -> Bool {
        var changed = list
        changed.add(addon)
        return save(changed)
    }

    func remove(_ id: Addon.ID) -> Bool {
        var changed = list
        changed.remove(id)
        return save(changed)
    }

    private func save(_ changed: AddonList) -> Bool {
        guard let json = try? changed.json(), AddonVault.save(json) else { return false }
        list = changed
        return true
    }
}

private enum AddonVault {
    private static let item: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword, kSecAttrService: "add-ons", kSecAttrAccount: "list",
    ]

    static func load() -> Data? {
        var found: CFTypeRef?
        let query = item.merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess else { return nil }
        return found as? Data
    }

    static func save(_ data: Data) -> Bool {
        let values: [CFString: Any] = [
            kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(item as CFDictionary, values as CFDictionary)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        return SecItemAdd(item.merging(values) { $1 } as CFDictionary, nil) == errSecSuccess
    }
}
