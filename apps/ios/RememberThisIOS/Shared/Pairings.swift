import Foundation
import RememberThisClient
import Security

/// This iPhone's identity and the Macs that accepted it.
///
/// Kept as one Keychain item that never leaves the device. It lands in the
/// first group of `keychain-access-groups`, which the app and the Share
/// extension have in common. Only the app writes it.
struct Pairings: Codable {
    let identity: SenderIdentity
    var macs: [PairedMac]

    private static var item: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "app.rememberthis.ios.pairings",
            kSecAttrAccount: "v2"
        ]
    }

    /// Returns nil only if nothing was ever saved. Any other problem is an
    /// error: a new identity in its place would lose every pairing.
    static func load() throws -> Pairings? {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(item.merging([kSecReturnData: true]) { $1 } as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw KeychainError(status: status) }
        return try JSONDecoder().decode(Pairings.self, from: data)
    }

    func save() throws {
        let values: [CFString: Any] = [
            kSecValueData: try JSONEncoder().encode(self),
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(Self.item as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(Self.item.merging(values) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }
}

struct KeychainError: LocalizedError {
    let status: OSStatus
    var errorDescription: String? { "The Keychain could not be used (error \(status))." }
}
