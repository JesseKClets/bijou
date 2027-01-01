import BijouCore
import Foundation
import Observation
import Security

/// The user's add-ons. Their links can hold keys, so they live in the Keychain.
@MainActor @Observable
final class AddonLibrary {
    /// Titles and posters, always there.
    static let cinemeta = try? AddonAddress(pasted: "https://v3-cinemeta.strem.io/manifest.json")

    private(set) var list = AddonList()

    /// Everyone to ask: Cinemeta first, then the user's add-ons.
    var addresses: [AddonAddress] { [Self.cinemeta].compactMap { $0 } + list.addons.map(\.address) }

    /// Until the saved add-ons are read, nothing may be saved over them.
    private var isLoaded = false

    init() {
        load()
    }

    private func load() {
        guard !isLoaded else { return }
        switch AddonVault.load() {
        case .data(let json):
            guard let saved = try? AddonList(json: json) else { return }
            list = saved
            isLoaded = true
        case .empty:
            isLoaded = true
        case .unreadable:
            break
        }
    }

    /// Returns whether it was saved.
    func add(_ addon: Addon) -> Bool {
        load()
        var changed = list
        changed.add(addon)
        return save(changed)
    }

    func remove(_ id: Addon.ID) -> Bool {
        load()
        var changed = list
        changed.remove(id)
        return save(changed)
    }

    private func save(_ changed: AddonList) -> Bool {
        guard isLoaded, let json = try? changed.json(), AddonVault.save(json) else { return false }
        list = changed
        return true
    }
}

private enum AddonVault {
    enum Loaded { case data(Data), empty, unreadable }

    private static var item: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "add-ons", kSecAttrAccount: "list"]
    }

    static func load() -> Loaded {
        var found: CFTypeRef?
        let query = item.merging([kSecReturnData: true]) { $1 }
        switch SecItemCopyMatching(query as CFDictionary, &found) {
        case errSecSuccess: return (found as? Data).map { .data($0) } ?? .unreadable
        case errSecItemNotFound: return .empty
        default: return .unreadable
        }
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
