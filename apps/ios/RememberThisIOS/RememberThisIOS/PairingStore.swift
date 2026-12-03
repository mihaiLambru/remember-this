import CryptoKit
import Foundation
import Security

@MainActor
final class PairingStore: ObservableObject {
    @Published private(set) var pairedMacs: [PairedMac] = []

    static let appGroup = "group.app.rememberthis"
    private let defaults = UserDefaults(suiteName: PairingStore.appGroup) ?? .standard
    private let defaultsKey = "paired-macs-v1"
    private let keychain = PhoneIdentityKeychain()
    private let encryptedStore = EncryptedPairingStore()

    init() {
        pairedMacs = encryptedStore.load(from: defaults, key: defaultsKey)
    }

    var phoneID: UUID { keychain.loadOrCreateDeviceID() }
    var signingPublicKey: Data { keychain.loadOrCreateSigningKey().publicKey.rawRepresentation }

    func save(_ mac: PairedMac) {
        pairedMacs.removeAll { $0.id == mac.id }
        pairedMacs.append(mac)
        encryptedStore.save(pairedMacs, to: defaults, key: defaultsKey)
    }

    func remove(_ mac: PairedMac) {
        pairedMacs.removeAll { $0.id == mac.id }
        encryptedStore.save(pairedMacs, to: defaults, key: defaultsKey)
    }
}

struct PairedMac: Codable, Identifiable, Hashable {
    let id: String
    let pairingID: String
    let name: String
    let signingPublicKey: Data
    let tlsSPKISHA256: Data
    let tlsPSK: Data
}

struct QRPairingInvitation {
    let receiverID: String
    let receiverSigningPublicKey: Data
    let receiverTLSPKISHA256: Data
    let secret: Data
    let expiresAt: Date

    init(url: URL) throws {
        guard url.scheme == "rememberthis", url.host == "pair",
              let encoded = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "d" })?.value,
              let data = Data(base64URLEncoded: encoded) else { throw PairingError.invalidQRCode }
        let fields = try ProtobufFields(data: data)
        guard fields.varint(1) == 1,
              let receiverID = fields.string(2), UUID(uuidString: receiverID) != nil,
              let publicKey = fields.data(3), publicKey.count == 32,
              let tlsPin = fields.data(4), tlsPin.count == 32,
              let secret = fields.data(5), secret.count == 32,
              let expiry = fields.varint(6) else { throw PairingError.invalidQRCode }
        let expiresAt = Date(timeIntervalSince1970: TimeInterval(expiry))
        guard expiresAt > Date() else { throw PairingError.expiredQRCode }
        self.receiverID = receiverID
        receiverSigningPublicKey = publicKey
        receiverTLSPKISHA256 = tlsPin
        self.secret = secret
        self.expiresAt = expiresAt
    }
}

enum PairingError: LocalizedError {
    case invalidQRCode, expiredQRCode, receiverUnavailable, secureConnectionFailed, pairingRejected
    var errorDescription: String? {
        switch self {
        case .invalidQRCode: "This is not a valid Remember This pairing code."
        case .expiredQRCode: "This pairing code has expired. Generate a new code on the Mac."
        case .receiverUnavailable: "This Mac is not reachable on the local network."
        case .secureConnectionFailed: "The Mac’s secure identity could not be verified."
        case .pairingRejected: "The Mac rejected the pairing request."
        }
    }
}

private final class PhoneIdentityKeychain {
    private let service = "app.rememberthis.ios.identity"

    func loadOrCreateDeviceID() -> UUID {
        if let data = read("device-id"), let string = String(data: data, encoding: .utf8), let id = UUID(uuidString: string) { return id }
        let id = UUID(); save(Data(id.uuidString.lowercased().utf8), account: "device-id"); return id
    }

    func loadOrCreateSigningKey() -> Curve25519.Signing.PrivateKey {
        if let data = read("ed25519-private-key"), let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: data) { return key }
        let key = Curve25519.Signing.PrivateKey(); save(key.rawRepresentation, account: "ed25519-private-key"); return key
    }

    private func read(_ account: String) -> Data? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    private func save(_ data: Data, account: String) {
        let values: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account, kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemAdd(values as CFDictionary, nil)
        guard status != errSecDuplicateItem else { return }
        precondition(status == errSecSuccess)
    }
}

/// App Group preferences are shared with the extension, so the complete pairing
/// record is encrypted before it is stored there. Its AES key is only in the
/// shared Keychain access group.
private final class EncryptedPairingStore {
    private let keychain = SharedPairingKeychain()

    func load(from defaults: UserDefaults, key: String) -> [PairedMac] {
        guard let sealed = defaults.data(forKey: key),
              let box = try? AES.GCM.SealedBox(combined: sealed),
              let plaintext = try? AES.GCM.open(box, using: keychain.loadOrCreateKey()),
              let records = try? JSONDecoder().decode([PairedMac].self, from: plaintext) else { return [] }
        return records
    }

    func save(_ pairings: [PairedMac], to defaults: UserDefaults, key: String) {
        guard let plaintext = try? JSONEncoder().encode(pairings),
              let sealed = try? AES.GCM.seal(plaintext, using: keychain.loadOrCreateKey()).combined else { return }
        defaults.set(sealed, forKey: key)
    }
}

private final class SharedPairingKeychain {
    private let service = "app.rememberthis.ios.pairing-encryption"
    private let account = "v1"

    func loadOrCreateKey() -> SymmetricKey {
        if let data = read(), data.count == 32 { return SymmetricKey(data: data) }
        let key = SymmetricKey(size: .bits256)
        let data = key.withUnsafeBytes { Data($0) }
        save(data)
        return key
    }

    private var accessGroup: String? {
        guard let task = SecTaskCreateFromSelf(nil),
              let groups = SecTaskCopyValueForEntitlement(task, "keychain-access-groups" as CFString, nil) as? [String] else { return nil }
        return groups.first(where: { $0.hasSuffix(".app.rememberthis.shared") })
    }

    private func read() -> Data? {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        if let accessGroup { query[kSecAttrAccessGroup as String] = accessGroup }
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    private func save(_ data: Data) {
        var attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        if let accessGroup { attributes[kSecAttrAccessGroup as String] = accessGroup }
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status != errSecDuplicateItem else { return }
        precondition(status == errSecSuccess)
    }
}

private struct ProtobufFields {
    private var values: [UInt64: Data] = [:]
    private var integers: [UInt64: UInt64] = [:]

    init(data: Data) throws {
        var index = data.startIndex
        while index < data.endIndex {
            let key = try data.readVarint(&index)
            let field = key >> 3
            switch key & 7 {
            case 0: integers[field] = try data.readVarint(&index)
            case 2:
                let count = try data.readVarint(&index)
                guard count <= UInt64(data.distance(from: index, to: data.endIndex)), let end = data.index(index, offsetBy: Int(count), limitedBy: data.endIndex) else { throw PairingError.invalidQRCode }
                values[field] = data[index..<end]; index = end
            default: throw PairingError.invalidQRCode
            }
        }
    }
    func data(_ field: UInt64) -> Data? { values[field] }
    func string(_ field: UInt64) -> String? { values[field].flatMap { String(data: $0, encoding: .utf8) } }
    func varint(_ field: UInt64) -> UInt64? { integers[field] }
}

extension Data {
    init?(base64URLEncoded value: String) {
        let normalized = value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        self.init(base64Encoded: normalized + String(repeating: "=", count: (4 - normalized.count % 4) % 4))
    }
    func readVarint(_ index: inout Data.Index) throws -> UInt64 {
        var result: UInt64 = 0; var shift: UInt64 = 0
        while index < endIndex, shift < 64 {
            let byte = self[index]; index = self.index(after: index)
            result |= UInt64(byte & 0x7f) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
        }
        throw PairingError.invalidQRCode
    }

    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
